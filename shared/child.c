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
    int pid, pipe, input_file, program_file, has_landlock, max_wait_ms, absolute_seek;
    int64_t child_deadline_ms, call_deadline_ms, pts;
    uint64_t cgroup_limit_bytes;
};
// The numbers here stand in child.blood too.
enum exit_code { CANNOT_TIE_TO_PARENT = 120, CANNOT_SET_OOM_SCORE, CANNOT_CLOSE_FILES, CANNOT_SET_LIMITS, CANNOT_USE_LANDLOCK, CANNOT_USE_SECCOMP, CANNOT_EXEC };
enum open_result { OPENED = 0, BUSY = 1, CANNOT_OPEN = -1, NO_MEMORY = -2, OPEN_TIMED_OUT = -3, NOT_STATIC = -4 };
enum start_what { VERSION_CHECK = -1, SOUND = -3 };
enum read_result { FINISHED = 0, READ_AGAIN = -1, READ_FAILED = -2, CHILD_TIMED_OUT = -3, CALL_TIMED_OUT = -4 };
enum { CALL_TIMEOUT_MS = 90000, CHILD_TIMEOUT_MS = 30000, VERSION_CHECK_TIMEOUT_MS = 5000, POLL_MS = 20 };
#ifndef SYS_landlock_create_ruleset
#define SYS_landlock_create_ruleset 444
#define SYS_landlock_add_rule 445
#define SYS_landlock_restrict_self 446
#endif
#ifndef SYS_close_range
#define SYS_close_range 436
#endif
static atomic_flag decoder_in_use = ATOMIC_FLAG_INIT;
#define LANDLOCK_VERSION 1
enum { MAY_EXECUTE = 1, MAY_READ_FILE = 4, PROGRAM_FD = 3 };
#define CHILD_MEMORY_BYTES 400000000UL

static int64_t now_ms(void) {
    struct timespec now;
    clock_gettime(CLOCK_MONOTONIC, &now);
    return now.tv_sec * 1000 + now.tv_nsec / 1000000;
}

#define NO_LIMIT UINT64_MAX

static uint64_t read_amount_or_no_limit(const char *path, const char *key) {
    char text[4096] = {0};
    int fd = open(path, O_RDONLY | O_CLOEXEC);
    if (fd < 0) return NO_LIMIT;
    ssize_t text_bytes = read(fd, text, sizeof text - 1);
    close(fd);
    if (text_bytes <= 0 || text[0] == 'm') return NO_LIMIT;
    if (!key) return strtoull(text, NULL, 10);
    char *key_start = strstr(text, key);
    return key_start ? strtoull(key_start + strlen(key), NULL, 10) : NO_LIMIT;
}

uint64_t hagel_video_left(uint64_t limit_bytes, uint64_t used_bytes, uint64_t file_bytes, uint64_t shmem_bytes) {
    // The kernel can take file pages back, such as the model, but not memfds, which count as shmem.
    if (file_bytes <= used_bytes && file_bytes > shmem_bytes) used_bytes -= file_bytes - shmem_bytes;
    return used_bytes < limit_bytes ? limit_bytes - used_bytes : 0;
}

// hagel's own work is not set aside here: memory.blood keeps that room.
static uint64_t free_cgroup_memory(uint64_t *limit) {
    *limit = NO_LIMIT;
    uint64_t room = NO_LIMIT;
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
        uint64_t max = read_amount_or_no_limit(path, NULL);
        if (max != NO_LIMIT) {
            if (max < *limit) *limit = max;
            snprintf(path, sizeof path, "/sys/fs/cgroup%s/memory.current", dir);
            uint64_t used = read_amount_or_no_limit(path, NULL);
            snprintf(path, sizeof path, "/sys/fs/cgroup%s/memory.stat", dir);
            uint64_t left = hagel_video_left(max, used, read_amount_or_no_limit(path, "\nfile "), read_amount_or_no_limit(path, "\nshmem "));
            if (left < room) room = left;
        }
        char *slash = strrchr(dir, '/');
        if (!slash) break;
        *slash = 0;
    }
    return room;
}

static void set_limit(int resource, uint64_t most) {
    struct rlimit limit = { most, most };
    if (setrlimit(resource, &limit)) _exit(CANNOT_SET_LIMITS);
}

// The child may open no other file, so a program that needs libraries cannot run.
static int is_static(int fd) {
    Elf64_Ehdr header;
    if (pread(fd, &header, sizeof header, 0) != sizeof header || memcmp(header.e_ident, ELFMAG, SELFMAG)) return 0;
    for (unsigned i = 0; i < header.e_phnum; ++i) {
        Elf64_Phdr segment;
        if (pread(fd, &segment, sizeof segment, header.e_phoff + i * sizeof segment) != sizeof segment || segment.p_type == PT_INTERP) return 0;
    }
    return 1;
}

static void allow_only_the_program_file(void) {
    uint64_t handled = (1 << 13) - 1;
    int rules = syscall(SYS_landlock_create_ruleset, &handled, sizeof handled, 0);
    struct { uint64_t access; int fd; } path = { MAY_EXECUTE | MAY_READ_FILE, PROGRAM_FD };
    if (rules < 0 || syscall(SYS_landlock_add_rule, rules, 1, &path, 0) || syscall(SYS_landlock_restrict_self, rules, 0)) _exit(CANNOT_USE_LANDLOCK);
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
static void allow_only_decoder_calls(void) {
    struct insn { uint16_t code; uint8_t yes, no; uint32_t value; } filter[] = {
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
        LOAD(0), EQ(SYS_execveat, 0, 3), LOAD(16), EQ(PROGRAM_FD, 0, 1), ALLOW,
        LOAD(0), EQ(SYS_clone3, 0, 1), RET(0x50000 | ENOSYS),
        EQ(SYS_clone, 0, 4), LOAD(16), MASK(CLONE_THREAD | CLONE_VM),
        EQ(CLONE_THREAD | CLONE_VM, 0, 1), ALLOW, DENY
    };
    struct { unsigned short len; struct insn *ptr; } prog = { sizeof filter / sizeof *filter, filter };
    if (prctl(PR_SET_SECCOMP, 2, &prog)) _exit(CANNOT_USE_SECCOMP);
}

static void run_sandboxed(int input, int output, int program_file, int has_landlock, int parent, char **args) {
    if (prctl(PR_SET_PDEATHSIG, SIGKILL) || getppid() != parent ||
        prctl(PR_SET_NO_NEW_PRIVS, 1, 0, 0, 0)) _exit(CANNOT_TIE_TO_PARENT);
    // When memory ends the kernel must take this child and not hagel. Its threads
    // cost kernel memory that no ceiling below counts.
    int oom = open("/proc/self/oom_score_adj", O_WRONLY | O_CLOEXEC);
    if (oom < 0 || write(oom, "1000", 4) != 4) _exit(CANNOT_SET_OOM_SCORE);
    close(oom);
    if (program_file < PROGRAM_FD) program_file = fcntl(program_file, F_DUPFD_CLOEXEC, 4);
    if (program_file < 0 || dup2(input, 0) < 0 || dup2(output, 1) < 0 ||
        (program_file != PROGRAM_FD && dup3(program_file, PROGRAM_FD, O_CLOEXEC) < 0)) _exit(CANNOT_CLOSE_FILES);
    close(2);
    if (syscall(SYS_close_range, 4, ~0u, 0)) _exit(CANNOT_CLOSE_FILES);
    set_limit(RLIMIT_CORE, 0);
    set_limit(RLIMIT_FSIZE, 0);
    set_limit(RLIMIT_NOFILE, 32);
    set_limit(RLIMIT_CPU, 15);
    // glibc uses this for each thread. Its default 8 MiB stacks can crowd out 4K Main 10.
    set_limit(RLIMIT_STACK, 1UL << 20);
    set_limit(RLIMIT_AS, CHILD_MEMORY_BYTES);
    if (has_landlock) allow_only_the_program_file();
    allow_only_decoder_calls();
    char *env[] = { NULL };
    syscall(SYS_execveat, PROGRAM_FD, "", args, env, AT_EMPTY_PATH);
    _exit(CANNOT_EXEC);
}

void hagel_video_begin(struct child *child) { child->call_deadline_ms = now_ms() + CALL_TIMEOUT_MS; }

// Returns BUSY to Blood while it waits, so that Blood can notice a hangup.
int hagel_video_open(struct child *child, const char *path, size_t path_bytes, _Bool is_version_check) {
    char program[4096];
    if (!path_bytes || *path != '/' || path_bytes >= sizeof program) return CANNOT_OPEN;
    if (!child->call_deadline_ms) child->call_deadline_ms = now_ms() + (child->max_wait_ms ? child->max_wait_ms : is_version_check ? VERSION_CHECK_TIMEOUT_MS : CALL_TIMEOUT_MS);
    if (now_ms() >= child->call_deadline_ms) return OPEN_TIMED_OUT;
    if (atomic_flag_test_and_set(&decoder_in_use)) { poll(NULL, 0, POLL_MS); return BUSY; }
    int is_sound = child->max_wait_ms != 0;
    if (is_sound) child->call_deadline_ms = now_ms() + CHILD_TIMEOUT_MS;
    memcpy(program, path, path_bytes);
    program[path_bytes] = 0;
    uint64_t room = free_cgroup_memory(&child->cgroup_limit_bytes);

    // Any other error than a missing Landlock stops the child, by name.
    child->has_landlock = syscall(SYS_landlock_create_ruleset, NULL, 0, LANDLOCK_VERSION) >= 0 || (errno != ENOSYS && errno != EOPNOTSUPP);
    child->program_file = open(program, O_RDONLY | O_CLOEXEC | O_NONBLOCK);
    int code = room <= CHILD_MEMORY_BYTES ? NO_MEMORY : child->program_file < 0 ? CANNOT_OPEN : !is_static(child->program_file) ? NOT_STATIC : OPENED;
    if (code) {
        if (child->program_file >= 0) close(child->program_file);
        atomic_flag_clear(&decoder_in_use);
    }
    return code;
}

void hagel_video_close(int fd) { close(fd); }

int hagel_video_file(struct child *child, const void *file, size_t file_bytes) {
    if (child->input_file >= 0) close(child->input_file);
    child->input_file = memfd_create("video", MFD_CLOEXEC | MFD_ALLOW_SEALING);
    // Without the x bit a child cannot run the video as a program.
    if (child->input_file < 0 || (file_bytes && write(child->input_file, file, file_bytes) != (ssize_t)file_bytes) || fchmod(child->input_file, 0400) ||
        fcntl(child->input_file, F_ADD_SEALS, F_SEAL_WRITE | F_SEAL_SHRINK | F_SEAL_GROW | F_SEAL_SEAL)) return -1;
    return 0;
}

// The speech server has no film commands.
extern int hagel_video_film(struct child *, int64_t, int, int64_t) __attribute__((weak));
int hagel_video_launch(struct child *, char **);

int hagel_video_start(struct child *child, int64_t timestamp) {
    char *version_check[] = { "ffmpeg", "-version", NULL };
    char *sound[] = { "ffmpeg", "-nostdin", "-v", "quiet", "-threads", "1",
        "-filter_threads", "1", "-max_pixels", "9437184", "-protocol_whitelist", "fd", "-i", "fd:",
        "-map", "0:a:0", "-ac", "1", "-rematrix_maxval", "1", "-ar", "16000", "-f", "f32le", "pipe:1", NULL };
    if (timestamp == VERSION_CHECK || timestamp == SOUND) return hagel_video_launch(child, timestamp == VERSION_CHECK ? version_check : sound);
    return hagel_video_film ? hagel_video_film(child, timestamp, child->absolute_seek, child->pts) : -1;
}

int hagel_video_launch(struct child *child, char **args) {
    int ends[2], parent = getpid();
    int64_t start = now_ms();
    if (start >= child->call_deadline_ms) return CHILD_TIMED_OUT;
    // A dup would share the previous decoder's position and file flags.
    char path[64];
    snprintf(path, sizeof path, "/proc/self/fd/%d", child->input_file);
    int input = open(path, O_RDONLY | O_CLOEXEC);
    if (input < 0) return -1;
    if (pipe2(ends, O_CLOEXEC)) { close(input); return -1; }
    int pid = fork();
    if (!pid) run_sandboxed(input, ends[1], child->program_file, child->has_landlock, parent, args);
    close(input);
    close(ends[1]);
    if (pid < 0) { close(ends[0]); return -1; }
    child->pid = pid;
    child->pipe = ends[0];
    child->child_deadline_ms = start + CHILD_TIMEOUT_MS;
    return 0;
}

// A byte count, a read_result, or a negative exit_code.
int64_t hagel_video_read(struct child *child, void *bytes, size_t max_bytes) {
    if (now_ms() >= child->call_deadline_ms) return CALL_TIMED_OUT;
    if (now_ms() >= child->child_deadline_ms) return CHILD_TIMED_OUT;
    struct pollfd waiting_pipe = { child->pipe, POLLIN, 0 };
    int ready = poll(&waiting_pipe, 1, POLL_MS);
    if (ready <= 0) return !ready || errno == EINTR ? READ_AGAIN : READ_FAILED;
    ssize_t read_bytes = read(child->pipe, bytes, max_bytes);
    if (read_bytes < 0) return errno == EINTR ? READ_AGAIN : READ_FAILED;
    if (read_bytes) return read_bytes;
    int status;
    int pid = waitpid(child->pid, &status, WNOHANG);
    if (!pid) { poll(NULL, 0, 2); return READ_AGAIN; }
    if (pid < 0) {
        if (errno == ECHILD) child->pid = 0;
        return errno == EINTR ? READ_AGAIN : READ_FAILED;
    }
    child->pid = 0;
    close(child->pipe);
    child->pipe = -1;
    if (WIFSIGNALED(status) && (WTERMSIG(status) == SIGXCPU || WTERMSIG(status) == SIGKILL)) return CHILD_TIMED_OUT;
    if (WIFEXITED(status) && WEXITSTATUS(status) >= CANNOT_TIE_TO_PARENT && WEXITSTATUS(status) <= CANNOT_EXEC) return -WEXITSTATUS(status);
    return status ? READ_FAILED : FINISHED;
}

void hagel_video_stop(struct child *child) {
    if (child->pipe >= 0) close(child->pipe);
    if (child->pid > 0) {
        kill(child->pid, SIGKILL);
        while (waitpid(child->pid, NULL, 0) < 0 && errno == EINTR) {}
    }
    if (child->input_file >= 0) close(child->input_file);
    close(child->program_file);
    atomic_flag_clear(&decoder_in_use);
}
