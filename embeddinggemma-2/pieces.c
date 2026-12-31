#define _GNU_SOURCE
#include <errno.h>
#include <fcntl.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>
#include <sys/mman.h>
#include <sys/stat.h>
#include <sys/syscall.h>
#include <unistd.h>

// Only the embedding server links the frame commands. The common launcher owns the sandbox.
struct child;
int hagel_video_launch(struct child *, char **);

int hagel_video_film(struct child *c, int64_t timestamp, int absolute_seek, int64_t pts) {
    char at[32];
    snprintf(at, sizeof at, "%ldus", (long)timestamp);
    char *list[] = { "ffmpeg", "-nostdin", "-v", "quiet", "-threads", "2", "-filter_threads", "1",
        "-max_pixels", "9437184", "-copyts", "-fflags", "+genpts", "-protocol_whitelist", "fd", "-i", "fd:",
        "-map", "0:V:0", "-c", "copy", "-copyinkf", "-copytb", "1", "-f", "framecrc", "pipe:1", NULL };
    char *absolute = absolute_seek ? "1" : "0";
    char *mp4[] = { "ffmpeg", "-nostdin", "-v", "quiet", "-xerror", "-threads", "2",
        "-filter_threads", "1", "-max_pixels", "9437184", "-protocol_whitelist", "fd",
        "-ignore_editlist", absolute, "-seek_timestamp", absolute,
        "-ss", at, "-f", "mov", "-apply_cropping", "codec", "-i", "fd:", "-map", "0:V:0", "-frames:v", "1",
        "-vf", "scale=in_chroma_loc=center", "-fps_mode", "passthrough", "-threads", "1",
        "-c:v", "rawvideo", "-pix_fmt", "rgb24", "-f", "rawvideo", "pipe:1", NULL };
    // A demuxer can land late. Accept only the exact presentation timestamp.
    char filter[96];
    snprintf(filter, sizeof filter, "select=eq(pts\\,%ld),scale=in_chroma_loc=center", (long)pts);
    char *pick[] = { "ffmpeg", "-ss", at, "-noaccurate_seek", "-nostdin", "-v", "quiet",
        "-threads", "2", "-filter_threads", "1", "-max_pixels", "9437184", "-copyts",
        "-protocol_whitelist", "fd", "-apply_cropping", "codec", "-i", "fd:", "-map", "0:V:0", "-vf", filter,
        "-frames:v", "1", "-fps_mode", "passthrough", "-threads", "1", "-c:v", "ppm",
        "-pix_fmt", "rgb24", "-f", "image2pipe", "pipe:1", NULL };
    // Omit all three seek arguments for a read from the beginning.
    if (!timestamp) memmove(pick + 1, pick + 4, sizeof pick - 4 * sizeof *pick);
    return hagel_video_launch(c, timestamp == -2 ? list : pts == INT64_MIN ? mp4 : pick);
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
