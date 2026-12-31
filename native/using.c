// Finds a program that is using something in a folder, which would break if the folder went:
// one that was started from there, works there, has a file open there, or was given something
// there to work on. A program that works in the project may also have loaded something from
// there. It only sees the programs of whoever runs leech.
#define _GNU_SOURCE
#include <fcntl.h>
#include <limits.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#ifdef __APPLE__
#include <libproc.h>
#include <sys/sysctl.h>
#else
#include <dirent.h>
#endif

typedef struct {
    char seen[PATH_MAX], real[PATH_MAX]; // As it was found, and as the system spells it.
    size_t seen_len, real_len, parent_len;
    char *text; // Room for a program's arguments.
    size_t room;
} Folder;

static int under(const char *path, const char *dir, size_t n) {
    return !strncmp(path, dir, n) && (path[n] == '/' || !path[n]);
}
static int holds(const Folder *f, const char *path) { return under(path, f->real, f->real_len); }
// Whether a program working in `cwd` is working on the project that holds the folder.
static int in_project(const Folder *f, const char *cwd) {
    return under(cwd, f->real, f->parent_len) || (cwd[0] && cwd[1] && under(f->real, cwd, strlen(cwd)));
}

// Whether an argument names something in the folder, by a full path or from `cwd`.
static int names(const Folder *f, const char *arg, const char *cwd) {
    const char *dirs[] = {f->real, f->seen};
    size_t lens[] = {f->real_len, f->seen_len};
    for (int i = 0; i < 2; i++)
        for (const char *p = arg; (p = strstr(p, dirs[i])); p++)
            if (under(p, dirs[i], lens[i])) return 1;
    if (*arg == '/' || *arg == '-' || !*cwd) return 0;
    while (arg[0] == '.' && arg[1] == '/') arg += 2;
    char full[PATH_MAX];
    int n = snprintf(full, sizeof full, "%s/%s", strcmp(cwd, "/") ? cwd : "", arg);
    return n > 0 && (size_t)n < sizeof full && holds(f, full);
}

#ifdef __APPLE__
// Goes from one file in memory to the next. The one in Apple's header stops at every region,
// which takes ten times as long.
#define NEXT_MAPPED_FILE 22

static int uses(Folder *f, pid_t pid, char exe[PATH_MAX]) {
    struct proc_vnodepathinfo at;
    if (proc_pidinfo(pid, PROC_PIDVNODEPATHINFO, 0, &at, sizeof at) != sizeof at) return 0;
    const char *cwd = at.pvi_cdir.vip_path;
    if (proc_pidpath(pid, exe, PATH_MAX) <= 0) return 0;
    if (holds(f, cwd) || holds(f, exe)) return 1;

    // The count, the path it was started by, some zeros, then its arguments and environment.
    int mib[] = {CTL_KERN, KERN_PROCARGS2, pid}, count;
    size_t n = f->room - 1;
    if (!sysctl(mib, 3, f->text, &n, NULL, 0) && n > sizeof count) {
        f->text[n] = 0;
        memcpy(&count, f->text, sizeof count);
        char *p = f->text + sizeof count, *end = f->text + n;
        // Python from a virtual environment is only a link, and this is where it shows.
        if (names(f, p, cwd)) return 1;
        p += strlen(p);
        while (p < end && !*p) p++;
        for (; count > 0 && p < end; count--, p += strlen(p) + 1)
            if (names(f, p, cwd)) return 1;
    }

    int size = proc_pidinfo(pid, PROC_PIDLISTFDS, 0, NULL, 0);
    struct proc_fdinfo *fds = size > 0 ? malloc((size_t)size) : NULL;
    int used = 0;
    if (fds) {
        size = proc_pidinfo(pid, PROC_PIDLISTFDS, 0, fds, size);
        for (int i = 0; !used && i < size / (int)sizeof *fds; i++) {
            struct vnode_fdinfowithpath file;
            if (fds[i].proc_fdtype != PROX_FDTYPE_VNODE) continue;
            if (proc_pidfdinfo(pid, fds[i].proc_fd, PROC_PIDFDVNODEPATHINFO, &file, sizeof file) != sizeof file) continue;
            // Something that only waits for changes doesn't mind.
            used = !(file.pfi.fi_openflags & O_EVTONLY) && holds(f, file.pvip.vip_path);
        }
        free(fds);
    }
    // The slow part, a hundred times the rest if done for every program.
    struct proc_regionwithpathinfo r;
    for (uint64_t a = 0; !used && in_project(f, cwd) && proc_pidinfo(pid, NEXT_MAPPED_FILE, a, &r, sizeof r) == sizeof r;) {
        used = holds(f, r.prp_vip.vip_path);
        uint64_t next = r.prp_prinfo.pri_address + r.prp_prinfo.pri_size;
        if (next <= a) break;
        a = next;
    }
    return used;
}
#else
static int link_of(const char *path, char out[PATH_MAX]) {
    ssize_t n = readlink(path, out, PATH_MAX - 1);
    if (n < 0) return 0;
    out[n] = 0;
    return 1;
}

static int uses(Folder *f, pid_t pid, char exe[PATH_MAX]) {
    char path[320], cwd[PATH_MAX], to[PATH_MAX];
    snprintf(path, sizeof path, "/proc/%d/exe", pid);
    if (!link_of(path, exe)) return 0;
    snprintf(path, sizeof path, "/proc/%d/cwd", pid);
    if (!link_of(path, cwd)) return 0;
    if (holds(f, cwd) || holds(f, exe)) return 1;

    snprintf(path, sizeof path, "/proc/%d/cmdline", pid);
    FILE *file = fopen(path, "r");
    if (file) {
        size_t n = fread(f->text, 1, f->room - 1, file);
        fclose(file);
        f->text[n] = 0;
        for (size_t i = 0; i < n; i += strlen(f->text + i) + 1)
            if (names(f, f->text + i, cwd)) return 1;
    }
    int used = 0;
    snprintf(path, sizeof path, "/proc/%d/fd", pid);
    DIR *dir = opendir(path);
    for (struct dirent *e; dir && !used && (e = readdir(dir));) {
        snprintf(path, sizeof path, "/proc/%d/fd/%s", pid, e->d_name);
        used = link_of(path, to) && holds(f, to);
    }
    if (dir) closedir(dir);
    snprintf(path, sizeof path, "/proc/%d/maps", pid);
    file = !used && in_project(f, cwd) ? fopen(path, "r") : NULL;
    char *line = NULL;
    size_t cap = 0;
    while (file && !used && getline(&line, &cap, file) > 0) {
        char *p = strchr(line, '/');
        if (!p) continue;
        p[strcspn(p, "\n")] = 0;
        used = holds(f, p);
    }
    free(line);
    if (file) fclose(file);
    return used;
}
#endif

// Writes the name of a program that is using something in the folder at `path` to `out`, and
// returns its length: 0 if there is none, -1 if that can't be told.
int32_t leech_program_using(const uint8_t *path, size_t n, uint8_t *out, size_t cap) {
    if (n < 2 || n >= PATH_MAX || path[0] != '/' || memchr(path, 0, n)) return -1;
    Folder f = {.room = 1 << 20};
    memcpy(f.seen, path, n);
    f.seen_len = n;
    if (!realpath(f.seen, f.real)) return -1;
    f.real_len = strlen(f.real);
    if (f.real_len < 2) return -1;
    f.parent_len = (size_t)(strrchr(f.real, '/') - f.real);
    pid_t *pids = NULL;
    int count = 0;
#ifdef __APPLE__
    int room = proc_listallpids(NULL, 0) + 64;
    pids = malloc((size_t)room * sizeof *pids);
    if (pids) count = proc_listallpids(pids, room * (int)sizeof *pids);
#else
    DIR *dir = opendir("/proc");
    int room = 0;
    for (struct dirent *e; dir && (e = readdir(dir));) {
        int pid = atoi(e->d_name);
        if (pid <= 0) continue;
        if (count == room) {
            pid_t *more = realloc(pids, (size_t)(room += 512) * sizeof *pids);
            if (!more) { count = 0; break; }
            pids = more;
        }
        pids[count++] = pid;
    }
    if (dir) closedir(dir);
#endif
    f.text = malloc(f.room);
    int32_t found = f.text && count > 0 ? 0 : -1;
    char exe[PATH_MAX];
    for (int i = 0; !found && i < count; i++) {
        if (pids[i] == getpid() || !uses(&f, pids[i], exe)) continue;
        const char *name = strrchr(exe, '/') ? strrchr(exe, '/') + 1 : exe;
        // It loads macros from `target` to read code, and builds them again by itself.
        if (!strncmp(name, "rust-analyzer", 13)) continue;
        size_t len = strlen(name);
        if (len > cap) len = cap;
        memcpy(out, name, len);
        found = (int32_t)len;
    }
    free(f.text);
    free(pids);
    return found;
}
