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

enum { LIST_FRAMES = -2 };
#define NO_LISTED_FRAME INT64_MIN
#define MAX_PIXELS_PER_FRAME "9437184"

struct child;
int hagel_video_launch(struct child *, char **);

int hagel_video_film(struct child *c, int64_t seek_us, int absolute_seek, int64_t listed_pts) {
    char seek[32];
    snprintf(seek, sizeof seek, "%ldus", (long)seek_us);
    char *list_frames[] = { "ffmpeg", "-nostdin", "-v", "quiet", "-threads", "2", "-filter_threads", "1",
        "-max_pixels", MAX_PIXELS_PER_FRAME, "-copyts", "-fflags", "+genpts", "-protocol_whitelist", "fd", "-i", "fd:",
        "-map", "0:V:0", "-c", "copy", "-copyinkf", "-copytb", "1", "-f", "framecrc", "pipe:1", NULL };
    char *absolute = absolute_seek ? "1" : "0";
    char *next_frame_after_seek[] = { "ffmpeg", "-nostdin", "-v", "quiet", "-xerror", "-threads", "2",
        "-filter_threads", "1", "-max_pixels", MAX_PIXELS_PER_FRAME, "-protocol_whitelist", "fd",
        "-ignore_editlist", absolute, "-seek_timestamp", absolute,
        "-ss", seek, "-f", "mov", "-apply_cropping", "codec", "-i", "fd:", "-map", "0:V:0", "-frames:v", "1",
        "-vf", "scale=in_chroma_loc=center", "-fps_mode", "passthrough", "-threads", "1",
        "-c:v", "rawvideo", "-pix_fmt", "rgb24", "-f", "rawvideo", "pipe:1", NULL };
    // A seek can land late, so only the frame with exactly this time is let through.
    char only_listed_frame[96];
    snprintf(only_listed_frame, sizeof only_listed_frame, "select=eq(pts\\,%ld),scale=in_chroma_loc=center", (long)listed_pts);
    char *listed_frame[] = { "ffmpeg", "-ss", seek, "-noaccurate_seek", "-nostdin", "-v", "quiet",
        "-threads", "2", "-filter_threads", "1", "-max_pixels", MAX_PIXELS_PER_FRAME, "-copyts",
        "-protocol_whitelist", "fd", "-apply_cropping", "codec", "-i", "fd:", "-map", "0:V:0", "-vf", only_listed_frame,
        "-frames:v", "1", "-fps_mode", "passthrough", "-threads", "1", "-c:v", "ppm",
        "-pix_fmt", "rgb24", "-f", "image2pipe", "pipe:1", NULL };
    enum { SEEK_ARGUMENTS = 3 };
    int from_the_beginning = !seek_us;
    if (from_the_beginning)
        memmove(listed_frame + 1, listed_frame + 1 + SEEK_ARGUMENTS, sizeof listed_frame - (1 + SEEK_ARGUMENTS) * sizeof *listed_frame);
    return hagel_video_launch(c, seek_us == LIST_FRAMES ? list_frames : listed_pts == NO_LISTED_FRAME ? next_frame_after_seek : listed_frame);
}

enum { SYSCALL_OPENAT2 = 437, BENEATH_FOLDER = 0x08, NO_MAGIC_LINKS = 0x02 };

static int find_beneath(int folder, const char *path) {
    uint64_t flags_mode_resolve[] = { O_PATH | O_CLOEXEC, 0, BENEATH_FOLDER | NO_MAGIC_LINKS };
    return syscall(SYSCALL_OPENAT2, folder, path, flags_mode_resolve, sizeof flags_mode_resolve);
}

static int copy_path(char *path, size_t capacity, const char *text, size_t length) {
    if (!length || length >= capacity || memchr(text, 0, length)) return -1;
    memcpy(path, text, length);
    path[length] = 0;
    return 0;
}

int hagel_video_open_folder(const char *text, size_t length) {
    char path[4096];
    if (copy_path(path, sizeof path, text, length) || path[0] != '/') return -1;
    int folder = open(path, O_PATH | O_DIRECTORY | O_CLOEXEC);
    if (folder < 0) return -1;
    int folder_or_no_openat2 = find_beneath(folder, ".");
    close(folder);
    return folder_or_no_openat2;
}

struct disk_file { int fd; uint64_t size; int64_t changed_sec, changed_ns; };

int hagel_video_open_in_folder(int folder, const char *text, size_t length, struct disk_file *opened) {
    char path[4096];
    if (copy_path(path, sizeof path, text, length)) return -1;
    // Found first and opened after: a device or FIFO must not be opened even briefly.
    int found = find_beneath(folder, path);
    if (found < 0) return -1;
    struct stat st;
    int fd = -1;
    if (!fstat(found, &st) && S_ISREG(st.st_mode)) {
        snprintf(path, sizeof path, "/proc/self/fd/%d", found);
        // A lease held by another program would block the open for up to 45 seconds.
        fd = open(path, O_RDONLY | O_CLOEXEC | O_NONBLOCK);
    }
    close(found);
    if (fd < 0) return -1;
    *opened = (struct disk_file){ fd, st.st_size, st.st_ctim.tv_sec, st.st_ctim.tv_nsec };
    return 0;
}

int hagel_video_share_with_decoder(int fd, int landlock_forbids_running) {
    struct stat st;
    if (fstat(fd, &st)) return -1;
    int is_executable = st.st_mode & 0111;
    if (is_executable && !landlock_forbids_running) return -1;
    enum { FIRST_FD_THE_DECODER_DOES_NOT_USE = 4 };
    return fcntl(fd, F_DUPFD_CLOEXEC, FIRST_FD_THE_DECODER_DOES_NOT_USE);
}

int hagel_video_read_if_unchanged(const struct disk_file *file, uint64_t at, void *into, size_t length) {
    struct stat st;
    return at > file->size || length > file->size - at || pread(file->fd, into, length, at) != (ssize_t)length ||
        fstat(file->fd, &st) || (uint64_t)st.st_size != file->size ||
        st.st_ctim.tv_sec != file->changed_sec || st.st_ctim.tv_nsec != file->changed_ns;
}

int hagel_video_create_memory_file(uint64_t size) {
    int fd = memfd_create("pieces", MFD_CLOEXEC | MFD_ALLOW_SEALING);
    if (fd < 0) return -1;
    enum { OWNER_MAY_ONLY_READ = 0400 };
    if (size > INT64_MAX || ftruncate(fd, size) || fchmod(fd, OWNER_MAY_ONLY_READ) ||
        fcntl(fd, F_ADD_SEALS, F_SEAL_SHRINK | F_SEAL_GROW | F_SEAL_SEAL)) {
        close(fd);
        return -1;
    }
    return fd;
}

int hagel_video_write(int fd, uint64_t at, const void *bytes, size_t length) {
    return pwrite(fd, bytes, length, at) != (ssize_t)length;
}
