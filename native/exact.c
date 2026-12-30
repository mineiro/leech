// Moves or removes one exact folder. A path can lead somewhere else between a check and its
// use, so each call opens the parent folders first, checks that they and the folder are the
// ones the caller saw, and works through those handles.
#define _GNU_SOURCE
#include <dirent.h>
#include <errno.h>
#include <fcntl.h>
#include <limits.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>
#include <sys/stat.h>
#include <unistd.h>
#ifdef __linux__
#include <sys/syscall.h>
#ifndef RENAME_NOREPLACE
#define RENAME_NOREPLACE 1
#endif
#endif

static int is(const struct stat *st, uint64_t dev, uint64_t ino) {
    return (uint64_t)st->st_dev == dev && (uint64_t)st->st_ino == ino;
}

// Opens the folder that holds `path`, if it is the one meant, and points `leaf` at the name in it.
static int open_parent(const uint8_t *path, size_t n, char *buf, const char **leaf,
                       uint64_t dev, uint64_t ino) {
    if (!n || n >= PATH_MAX || path[0] != '/' || memchr(path, 0, n)) return -1;
    memcpy(buf, path, n);
    buf[n] = 0;
    char *sep = strrchr(buf, '/');
    *leaf = sep + 1;
    if (!**leaf || !strcmp(*leaf, ".") || !strcmp(*leaf, "..")) return -1;
    *sep = 0;
    int fd = open(sep == buf ? "/" : buf, O_DIRECTORY | O_RDONLY | O_CLOEXEC);
    if (fd < 0) return -1;
    struct stat st;
    if (fstat(fd, &st) || !is(&st, dev, ino)) {
        close(fd);
        return -1;
    }
    return fd;
}

// Some disks can't refuse to replace: old ZFS, exFAT, some network ones. There, an empty
// folder made first holds the name. A folder can only take the place of an empty one, so
// whatever comes meanwhile stops the move and is kept.
static int move_over_empty(int src, const char *from, int dst, const char *to) {
    if (mkdirat(dst, to, 0700)) return -1;
    if (!renameat(src, from, dst, to)) return 0;
    unlinkat(dst, to, AT_REMOVEDIR);
    return -1;
}

static int move_new(int src, const char *from, int dst, const char *to) {
#ifdef __linux__
    if (!syscall(SYS_renameat2, src, from, dst, to, RENAME_NOREPLACE)) return 0;
    if (errno != EINVAL && errno != ENOSYS) return -1;
#else
    if (!renameatx_np(src, from, dst, to, RENAME_EXCL)) return 0;
    if (errno != ENOTSUP) return -1;
#endif
    return move_over_empty(src, from, dst, to);
}

// Returns 1 once the folder is at `to`, where nothing was, and 0 if nothing moved.
int32_t leech_move_folder(const uint8_t *from, size_t n, const uint8_t *to, size_t m,
                          uint64_t from_dev, uint64_t from_ino, uint64_t to_dev, uint64_t to_ino,
                          uint64_t dev, uint64_t ino) {
    char left[PATH_MAX], right[PATH_MAX];
    const char *source, *target;
    int src = open_parent(from, n, left, &source, from_dev, from_ino);
    if (src < 0) return 0;
    int dst = open_parent(to, m, right, &target, to_dev, to_ino);
    struct stat st;
    int ok = dst >= 0 && !fstatat(src, source, &st, AT_SYMLINK_NOFOLLOW)
        && S_ISDIR(st.st_mode) && is(&st, dev, ino) && !move_new(src, source, dst, target);
    if (dst >= 0) close(dst);
    close(src);
    return ok;
}

// A missing path is no proof that we removed anything, so each folder stays open until its
// own name is gone. Links are removed, never followed, and other disks are left alone.
static int remove_checked(int parent, const char *name, uint64_t dev, uint64_t ino,
                          unsigned depth, int *changed) {
    if (depth > 256) return 0;
    int fd = openat(parent, name, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC);
    if (fd < 0) return 0;
    struct stat st;
    if (fstat(fd, &st) || !is(&st, dev, ino)) {
        close(fd);
        return 0;
    }
    DIR *dir = fdopendir(fd);
    if (!dir) {
        close(fd);
        return 0;
    }
    fd = dirfd(dir);
    int ok = 0;
    for (;;) {
        errno = 0;
        struct dirent *e = readdir(dir);
        if (!e) {
            ok = !errno && !fstatat(parent, name, &st, AT_SYMLINK_NOFOLLOW) && is(&st, dev, ino)
                && !unlinkat(parent, name, AT_REMOVEDIR);
            if (ok) *changed = 1;
            break;
        }
        const char *child = e->d_name;
        if (!strcmp(child, ".") || !strcmp(child, "..")) continue;
        if (fstatat(fd, child, &st, AT_SYMLINK_NOFOLLOW) || (uint64_t)st.st_dev != dev) break;
        if (S_ISDIR(st.st_mode)) {
            if (!remove_checked(fd, child, dev, st.st_ino, depth + 1, changed)) break;
        } else {
            if (unlinkat(fd, child, 0)) break;
            *changed = 1;
        }
    }
    closedir(dir);
    return ok;
}

// Returns 1 once the folder is gone, 0 if nothing in it changed, and -1 if only part is gone.
int32_t leech_remove_folder(const uint8_t *path, size_t n, uint64_t parent_dev, uint64_t parent_ino,
                            uint64_t dev, uint64_t ino) {
    char buf[PATH_MAX];
    const char *leaf;
    int parent = open_parent(path, n, buf, &leaf, parent_dev, parent_ino);
    if (parent < 0) return 0;
    int changed = 0;
    int ok = parent_dev == dev && remove_checked(parent, leaf, dev, ino, 0, &changed);
    close(parent);
    return ok ? 1 : changed ? -1 : 0;
}
