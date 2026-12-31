// Linux x86-64. Keep the part between fork and exec free of allocation and locks.
// The musl build needs only libc headers, not a Linux kernel header tree.
#define _GNU_SOURCE
#include <elf.h>
#include <errno.h>
#include <fcntl.h>
#include <poll.h>
#include <sched.h>
#include <signal.h>
#include <stdint.h>
#include <stdatomic.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>
#include <sys/prctl.h>
#include <sys/resource.h>
#include <sys/stat.h>
#include <sys/syscall.h>
#include <sys/wait.h>
#include <time.h>
#include <unistd.h>

struct child {
    int pid, pipe, input, exe, landlock, limited, absolute;
    int64_t deadline, end, pts;
};
// A child that cannot be shut in ends with one of these. child.blood names them.
enum { ALONE = 120, OOM, FILES, LIMITS, LANDLOCK, SECCOMP, EXEC };
static atomic_flag busy = ATOMIC_FLAG_INIT;
#define MEMORY 400000000UL

static int64_t now_ms(void) {
    struct timespec t;
    clock_gettime(CLOCK_MONOTONIC, &t);
    return t.tv_sec * 1000 + t.tv_nsec / 1000000;
}

static uint64_t amount(const char *path, const char *key) {
    char buf[4096] = {0};
    int fd = open(path, O_RDONLY | O_CLOEXEC);
    if (fd < 0) return UINT64_MAX;
    ssize_t n = read(fd, buf, sizeof buf - 1);
    close(fd);
    if (n <= 0 || buf[0] == 'm') return UINT64_MAX;
    if (!key) return strtoull(buf, NULL, 10);
    char *at = strstr(buf, key);
    return at ? strtoull(at + strlen(key), NULL, 10) : UINT64_MAX;
}

// Reclaimable file pages include the mapped model. shmem includes memfds.
uint64_t hagel_video_left(uint64_t max, uint64_t used, uint64_t file, uint64_t shmem) {
    if (file <= used && file > shmem) used -= file - shmem;
    return used < max ? max - used : 0;
}

// Leave room for incoming frames and hagel's own work. UINT64_MAX says that no
// cgroup v2 limit can be read. The child's own ceiling is then all there is.
static uint64_t allowance(uint64_t workers) {
    uint64_t room = UINT64_MAX;
    char group[4096] = {0}, path[8192];
    int fd = open("/proc/self/cgroup", O_RDONLY | O_CLOEXEC);
    if (fd >= 0) {
        if (read(fd, group, sizeof group - 1) < 0) group[0] = 0;
        close(fd);
    }
    char *dir = group;
    if (!strncmp(dir, "0::/", 4)) dir += 3;
    else *dir = 0;
    dir[strcspn(dir, "\n")] = 0;
    for (;;) {
        snprintf(path, sizeof path, "/sys/fs/cgroup%s/memory.max", dir);
        uint64_t max = amount(path, NULL);
        if (max != UINT64_MAX) {
            snprintf(path, sizeof path, "/sys/fs/cgroup%s/memory.current", dir);
            uint64_t used = amount(path, NULL);
            snprintf(path, sizeof path, "/sys/fs/cgroup%s/memory.stat", dir);
            uint64_t left = hagel_video_left(max, used, amount(path, "\nfile "), amount(path, "\nshmem "));
            if (left < room) room = left;
        }
        char *slash = strrchr(dir, '/');
        if (!slash) break;
        *slash = 0;
    }
    if (room == UINT64_MAX) return room;
    uint64_t reserve = workers * (160UL << 20);
    return room > reserve ? room - reserve : 0;
}

static void ceiling(int resource, uint64_t n) {
    struct rlimit limit = { n, n };
    if (setrlimit(resource, &limit)) _exit(LIMITS);
}

// A static program needs no other file, so the child may open none.
static int is_static(int fd) {
    Elf64_Ehdr e;
    if (pread(fd, &e, sizeof e, 0) != sizeof e || memcmp(e.e_ident, ELFMAG, SELFMAG)) return 0;
    for (unsigned i = 0; i < e.e_phnum; ++i) {
        Elf64_Phdr p;
        if (pread(fd, &p, sizeof p, e.e_phoff + i * sizeof p) != sizeof p || p.p_type == PT_INTERP) return 0;
    }
    return 1;
}

// Landlock ABI 1. No paths but the executable itself.
static void landlock(void) {
    uint64_t handled = (1 << 13) - 1;
    int rules = syscall(444, &handled, sizeof handled, 0);
    struct { uint64_t access; int fd; } path = { 5, 3 }; // EXECUTE | READ_FILE
    if (rules < 0 || syscall(445, rules, 1, &path, 0) || syscall(446, rules, 0)) _exit(LANDLOCK);
    close(rules);
}

// Classic BPF over seccomp_data. Only thread creation, no subprocesses.
// clone3's flags are behind a pointer. Ask libc to use clone instead.
#define LOAD(offset) { 0x20, 0, 0, offset }
#define EQ(value, yes, no) { 0x15, yes, no, value }
#define MASK(bits) { 0x54, 0, 0, bits }
#define RET(value) { 6, 0, 0, value }
#define ALLOW RET(0x7fff0000)
#define DENY RET(0x50000 | EPERM)
#define OK(name) EQ(SYS_##name, 0, 1), ALLOW
static void seccomp(void) {
    struct insn { uint16_t code; uint8_t yes, no; uint32_t k; } filter[] = {
        LOAD(4), EQ(0xc000003e, 1, 0), RET(0), LOAD(0),
        // Other fcntl commands can have the kernel signal hagel. ffmpeg 9.1 uses these two.
        EQ(SYS_fcntl, 0, 5), LOAD(24), EQ(F_SETFD, 1, 0), EQ(F_DUPFD_CLOEXEC, 0, 1), ALLOW, DENY,
        OK(dup), OK(read), OK(pread64), OK(lseek), OK(close), OK(fstat), OK(newfstatat),
        OK(mmap), OK(mprotect), OK(munmap), OK(mremap), OK(brk), OK(madvise),
        OK(rt_sigaction), OK(rt_sigprocmask), OK(rt_sigreturn), OK(sigaltstack),
        OK(arch_prctl), OK(set_tid_address), OK(set_robust_list), OK(rseq),
        OK(futex), OK(sched_getaffinity), OK(sched_yield), OK(getrandom),
        OK(clock_gettime), OK(gettimeofday), OK(nanosleep), OK(clock_nanosleep),
        OK(getpid), OK(gettid), OK(getuid), OK(geteuid), OK(getgid), OK(getegid),
        OK(getrlimit), OK(exit), OK(exit_group),
        OK(write), OK(writev), OK(readv),
        EQ(SYS_prlimit64, 0, 3), LOAD(16), EQ(0, 0, 1), ALLOW,
        LOAD(0), EQ(SYS_execveat, 0, 3), LOAD(16), EQ(3, 0, 1), ALLOW,
        LOAD(0), EQ(SYS_clone3, 0, 1), RET(0x50000 | ENOSYS),
        EQ(SYS_clone, 0, 4), LOAD(16), MASK(CLONE_THREAD | CLONE_VM),
        EQ(CLONE_THREAD | CLONE_VM, 0, 1), ALLOW, DENY
    };
    struct { unsigned short len; struct insn *ptr; } prog = { sizeof filter / sizeof *filter, filter };
    if (prctl(PR_SET_SECCOMP, 2, &prog)) _exit(SECCOMP);
}

static void run(int input, int output, int exe, int locked, int parent, char **args) {
    if (prctl(PR_SET_PDEATHSIG, SIGKILL) || getppid() != parent ||
        prctl(PR_SET_NO_NEW_PRIVS, 1, 0, 0, 0)) _exit(ALONE);
    // When memory ends the kernel must take this child and not hagel. Its threads
    // cost kernel memory that no ceiling below counts.
    int oom = open("/proc/self/oom_score_adj", O_WRONLY | O_CLOEXEC);
    if (oom < 0 || write(oom, "1000", 4) != 4) _exit(OOM);
    close(oom);
    if (exe < 3) exe = fcntl(exe, F_DUPFD_CLOEXEC, 4);
    if (exe < 0 || dup2(input, 0) < 0 || dup2(output, 1) < 0 ||
        (exe != 3 && dup3(exe, 3, O_CLOEXEC) < 0)) _exit(FILES);
    close(2);
    if (syscall(436, 4, ~0u, 0)) _exit(FILES); // close_range
    ceiling(RLIMIT_CORE, 0);
    ceiling(RLIMIT_FSIZE, 0);
    ceiling(RLIMIT_NOFILE, 32);
    ceiling(RLIMIT_CPU, 15);
    // glibc uses this for each thread. Its default 8 MiB stacks can crowd out 4K Main 10.
    ceiling(RLIMIT_STACK, 1UL << 20);
    ceiling(RLIMIT_AS, MEMORY);
    if (locked) landlock();
    seccomp();
    char *env[] = { NULL };
    syscall(SYS_execveat, 3, "", args, env, AT_EMPTY_PATH);
    _exit(EXEC);
}

// Fetching the pieces counts against the same deadline as waiting and decoding.
void hagel_video_begin(struct child *c) { c->end = now_ms() + 90000; }

// Hold one place for the whole call. Return to Blood while waiting so it
// can notice a hangup. The same sealed file serves all seeks.
int hagel_video_open(struct child *c, const char *path, size_t len, uint64_t workers) {
    char program[4096];
    if (!len || *path != '/' || len >= sizeof program) return -1;
    if (!c->end) c->end = now_ms() + (workers ? 90000 : 5000);
    if (now_ms() >= c->end) return -3;
    if (atomic_flag_test_and_set(&busy)) { poll(NULL, 0, 20); return 1; }
    memcpy(program, path, len);
    program[len] = 0;
    uint64_t room = allowance(workers);
    c->limited = room != UINT64_MAX;
    // Ask for the ABI version. Any other error than a missing Landlock stops the child, by name.
    c->landlock = syscall(444, NULL, 0, 1) >= 0 || (errno != ENOSYS && errno != EOPNOTSUPP);
    c->exe = open(program, O_RDONLY | O_CLOEXEC | O_NONBLOCK);
    int code = room <= MEMORY ? -2 : c->exe < 0 ? -1 : !is_static(c->exe) ? -4 : 0;
    if (code) {
        if (c->exe >= 0) close(c->exe);
        atomic_flag_clear(&busy);
    }
    return code;
}

void hagel_video_close(int fd) { close(fd); }

int hagel_video_file(struct child *c, const void *file, size_t n) {
    if (c->input >= 0) close(c->input);
    c->input = memfd_create("video", MFD_CLOEXEC | MFD_ALLOW_SEALING);
    // Without the x bit a child cannot run the video as a program.
    if (c->input < 0 || (n && write(c->input, file, n) != (ssize_t)n) || fchmod(c->input, 0400) ||
        fcntl(c->input, F_ADD_SEALS, F_SEAL_WRITE | F_SEAL_SHRINK | F_SEAL_GROW | F_SEAL_SEAL)) return -1;
    return 0;
}

int hagel_video_start(struct child *c, int64_t timestamp) {
    char at[32];
    snprintf(at, sizeof at, "%ldus", (long)timestamp);
    char *probe[] = { "ffmpeg", "-version", NULL };
    char *list[] = { "ffmpeg", "-nostdin", "-v", "quiet", "-threads", "2", "-filter_threads", "1",
        "-max_pixels", "9437184", "-copyts", "-fflags", "+genpts", "-protocol_whitelist", "fd", "-i", "fd:",
        "-map", "0:V:0", "-c", "copy", "-copyinkf", "-copytb", "1", "-f", "framecrc", "pipe:1", NULL };
    char *absolute = c->absolute ? "1" : "0";
    char *mp4[] = { "ffmpeg", "-nostdin", "-v", "quiet", "-xerror", "-threads", "2",
        "-filter_threads", "1", "-max_pixels", "9437184", "-protocol_whitelist", "fd",
        "-ignore_editlist", absolute, "-seek_timestamp", absolute,
        "-ss", at, "-f", "mov", "-apply_cropping", "codec", "-i", "fd:", "-map", "0:V:0", "-frames:v", "1",
        "-vf", "scale=in_chroma_loc=center", "-fps_mode", "passthrough", "-threads", "1",
        "-c:v", "rawvideo", "-pix_fmt", "rgb24", "-f", "rawvideo", "pipe:1", NULL };
    // A demuxer can land late. Accept only the exact presentation timestamp.
    char filter[96];
    snprintf(filter, sizeof filter, "select=eq(pts\\,%ld),scale=in_chroma_loc=center", (long)c->pts);
    char *pick[] = { "ffmpeg", "-ss", at, "-noaccurate_seek", "-nostdin", "-v", "quiet",
        "-threads", "2", "-filter_threads", "1", "-max_pixels", "9437184", "-copyts",
        "-protocol_whitelist", "fd", "-apply_cropping", "codec", "-i", "fd:", "-map", "0:V:0", "-vf", filter,
        "-frames:v", "1", "-fps_mode", "passthrough", "-threads", "1", "-c:v", "ppm",
        "-pix_fmt", "rgb24", "-f", "image2pipe", "pipe:1", NULL };
    // Omit all three seek arguments for a read from the beginning.
    if (!timestamp) memmove(pick + 1, pick + 4, sizeof pick - 4 * sizeof *pick);
    char **args = timestamp == -2 ? list : timestamp < 0 ? probe :
        c->pts == INT64_MIN ? mp4 : pick;
    int ends[2], parent = getpid();
    int64_t start = now_ms();
    if (start >= c->end) return -3;
    // A dup would share the previous decoder's position and file flags.
    char path[64];
    snprintf(path, sizeof path, "/proc/self/fd/%d", c->input);
    int input = open(path, O_RDONLY | O_CLOEXEC);
    if (input < 0) return -1;
    if (pipe2(ends, O_CLOEXEC)) { close(input); return -1; }
    int pid = fork();
    if (!pid) run(input, ends[1], c->exe, c->landlock, parent, args);
    close(input);
    close(ends[1]);
    if (pid < 0) { close(ends[0]); return -1; }
    c->pid = pid;
    c->pipe = ends[0];
    c->deadline = start + 30000;
    return 0;
}

// Positive byte count, zero on successful exit, -1 to poll again, -2 error, -4 call timeout, -3 child timeout
// or killed, and -120 to -126 when the child could not be shut in or run.
int64_t hagel_video_read(struct child *c, void *bytes, size_t n) {
    if (now_ms() >= c->end) return -4;
    if (now_ms() >= c->deadline) return -3;
    struct pollfd p = { c->pipe, POLLIN, 0 };
    int r = poll(&p, 1, 20);
    if (r <= 0) return !r || errno == EINTR ? -1 : -2;
    ssize_t got = read(c->pipe, bytes, n);
    if (got < 0) return errno == EINTR ? -1 : -2;
    if (got) return got;
    int status;
    int pid = waitpid(c->pid, &status, WNOHANG);
    if (!pid) { poll(NULL, 0, 2); return -1; }
    if (pid < 0) {
        if (errno == ECHILD) c->pid = 0;
        return errno == EINTR ? -1 : -2;
    }
    c->pid = 0;
    close(c->pipe);
    c->pipe = -1;
    if (WIFSIGNALED(status) && (WTERMSIG(status) == SIGXCPU || WTERMSIG(status) == SIGKILL)) return -3;
    if (WIFEXITED(status) && WEXITSTATUS(status) >= ALONE && WEXITSTATUS(status) <= EXEC) return -WEXITSTATUS(status);
    return status ? -2 : 0;
}

void hagel_video_stop(struct child *c) {
    if (c->pipe >= 0) close(c->pipe);
    if (c->pid > 0) {
        kill(c->pid, SIGKILL);
        while (waitpid(c->pid, NULL, 0) < 0 && errno == EINTR) {}
    }
    if (c->input >= 0) close(c->input);
    close(c->exe);
    atomic_flag_clear(&busy);
}

// Pin the configured directory and require openat2 even on the first lookup.
static int beneath(int dir, const char *path) {
    uint64_t how[] = { O_PATH | O_CLOEXEC, 0, 0x08 | 0x02 }; // BENEATH | NO_MAGICLINKS
    return syscall(437, dir, path, how, sizeof how);
}

int hagel_video_folder(const char *s, size_t n) {
    char path[4096];
    if (!n || s[0] != '/' || n >= sizeof path || memchr(s, 0, n)) return -1;
    memcpy(path, s, n);
    path[n] = 0;
    int fd = open(path, O_PATH | O_DIRECTORY | O_CLOEXEC);
    if (fd < 0) return -1;
    int root = beneath(fd, ".");
    close(fd);
    return root;
}

struct disk_file { int fd; uint64_t size; int64_t sec, ns; };

int hagel_video_local(int dir, const char *s, size_t n, struct disk_file *out) {
    char path[4096];
    if (!n || n >= sizeof path || memchr(s, 0, n)) return -1;
    memcpy(path, s, n);
    path[n] = 0;
    int pin = beneath(dir, path);
    if (pin < 0) return -1;
    struct stat st;
    // Do not open a device or FIFO even briefly. Reopen only the pinned inode.
    int fd = -1;
    if (!fstat(pin, &st) && S_ISREG(st.st_mode)) {
        snprintf(path, sizeof path, "/proc/self/fd/%d", pin);
        // A lease held by another program would block the open for up to 45 seconds.
        fd = open(path, O_RDONLY | O_CLOEXEC | O_NONBLOCK);
    }
    close(pin);
    if (fd < 0) return -1;
    *out = (struct disk_file){ fd, st.st_size, st.st_ctim.tv_sec, st.st_ctim.tv_nsec };
    return 0;
}

// The parent owns this reference. Each child still gets its own fresh read-only open.
// Landlock already forbids running it. Without Landlock a film with an x bit could be run.
int hagel_video_pin(int fd, int locked) {
    struct stat st;
    if (fstat(fd, &st) || (!locked && (st.st_mode & 0111))) return -1;
    return fcntl(fd, F_DUPFD_CLOEXEC, 4);
}

int hagel_video_piece(const struct disk_file *file, uint64_t at, void *p, size_t n) {
    struct stat st;
    return at > file->size || n > file->size - at || pread(file->fd, p, n, at) != (ssize_t)n ||
        fstat(file->fd, &st) || (uint64_t)st.st_size != file->size ||
        st.st_ctim.tv_sec != file->sec || st.st_ctim.tv_nsec != file->ns;
}

int hagel_video_sparse(uint64_t size) {
    int fd = memfd_create("pieces", MFD_CLOEXEC | MFD_ALLOW_SEALING);
    if (fd < 0) return -1;
    // Only the parent keeps a writer. Each decoder gets a new read-only handle.
    if (size > INT64_MAX || ftruncate(fd, size) || fchmod(fd, 0400) ||
        fcntl(fd, F_ADD_SEALS, F_SEAL_SHRINK | F_SEAL_GROW | F_SEAL_SEAL)) {
        close(fd);
        return -1;
    }
    return fd;
}

int hagel_video_put(int fd, uint64_t at, const void *p, size_t n) {
    return pwrite(fd, p, n, at) != (ssize_t)n;
}
