// Metadata only. One worker, one replaceable request, a bounded stream of
// completed children. Nothing in the input loop waits for a directory read.
#include <dirent.h>
#include <errno.h>
#include <fcntl.h>
#include <limits.h>
#include <pthread.h>
#include <stdatomic.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <unistd.h>

typedef struct {
    char path[PATH_MAX];
    uint64_t dev, ino, generation;
} Request;
typedef struct { char name[NAME_MAX+1]; uint64_t bytes; int status; } Child;
static pthread_t thread;
static pthread_mutex_t lock = PTHREAD_MUTEX_INITIALIZER;
static pthread_cond_t changed = PTHREAD_COND_INITIALIZER;
static _Atomic uint64_t generation;
static Request pending;
static int running, stopping;
enum { CAP = 64 };
static Child queue[CAP];
static unsigned head, count;

static int send_child(uint64_t gen, Child *child) {
    pthread_mutex_lock(&lock);
    while (generation == gen && count == CAP) pthread_cond_wait(&changed, &lock);
    int ok = generation == gen;
    if (ok) {
        queue[(head + count) % CAP] = *child;
        count++;
    }
    pthread_mutex_unlock(&lock);
    return ok;
}

// Open every component separately. Neither the final name nor a swapped
// ancestor may redirect us. Recheck identity on the handle we will use.
static int directory(int parent, const char *name, uint64_t dev, uint64_t ino) {
    int fd = openat(parent, name, O_RDONLY | O_CLOEXEC | O_DIRECTORY | O_NOFOLLOW);
    if (fd < 0) return -1;
    struct stat st;
    if (fstat(fd, &st) || (uint64_t)st.st_dev != dev || st.st_ino != ino) {
        close(fd);
        return -1;
    }
    return fd;
}
static int root(Request *req) {
    char *part = req->path+1, *slash;
    int fd = open("/", O_RDONLY | O_CLOEXEC | O_DIRECTORY);
    while (fd >= 0) {
        slash = strchr(part, '/');
        if (slash) *slash = 0;
        if (!*part || !strcmp(part, ".") || !strcmp(part, "..")) { close(fd); return -1; }
        int next = slash ? openat(fd, part, O_RDONLY | O_CLOEXEC | O_DIRECTORY | O_NOFOLLOW)
                         : directory(fd, part, req->dev, req->ino);
        close(fd);
        if (!slash) return next;
        fd = next;
        part = slash+1;
    }
    return -1;
}
typedef struct { uint64_t *ids; size_t n, cap; int partial; } Seen;
static int fresh(Seen *s, uint64_t ino) {
    for (size_t i=0; i<s->n; i++) if (s->ids[i] == ino) return 0;
    if (s->n == s->cap) {
        size_t cap = s->cap ? 2*s->cap : 64;
        uint64_t *p = realloc(s->ids, cap*sizeof(*p));
        if (!p) { s->partial = 1; return 0; }
        s->ids = p;
        s->cap = cap;
    }
    s->ids[s->n++] = ino;
    return 1;
}

// Only immediate names cross the thread boundary. Descendants contribute
// to their parent's total. Ignore links, devices and mount boundaries.
static uint64_t measure(int fd, const Request *req, Seen *s, int depth) {
    DIR *dir = fdopendir(fd);
    if (!dir) { close(fd); s->partial = 1; return 0; }
    uint64_t total = 0;
    while (generation == req->generation) {
        errno = 0;
        struct dirent *ent = readdir(dir);
        if (!ent) { if (errno) s->partial = 1; break; }
        const char *name = ent->d_name;
        if (!strcmp(name, ".") || !strcmp(name, "..")) continue;
        struct stat st;
        if (fstatat(dirfd(dir), name, &st, AT_SYMLINK_NOFOLLOW)) { s->partial = 1; continue; }
        if ((uint64_t)st.st_dev != req->dev) { s->partial = 1; continue; }
        uint64_t bytes;
        if (S_ISREG(st.st_mode)) {
            if (st.st_nlink > 1 && !fresh(s, st.st_ino)) continue;
            bytes = st.st_size;
        } else if (S_ISDIR(st.st_mode)) {
            if (depth >= 128) { s->partial = 1; continue; }
            int child = directory(dirfd(dir), name, req->dev, st.st_ino);
            if (child < 0) { s->partial = 1; continue; }
            bytes = measure(child, req, s, depth+1);
        } else continue;
        if (UINT64_MAX-total < bytes) { s->partial = 1; continue; }
        total += bytes;
        if (!depth) {
            Child item = { .bytes = bytes, .status = 1 };
            size_t n = strlen(name);
            if (n >= sizeof item.name) { s->partial = 1; continue; }
            memcpy(item.name, name, n+1);
            if (!send_child(req->generation, &item)) break;
        }
    }
    closedir(dir);
    return total;
}
static void *work(void *unused) {
    (void)unused;
    for (;;) {
        pthread_mutex_lock(&lock);
        while (!pending.path[0] && !stopping) pthread_cond_wait(&changed, &lock);
        if (stopping) { pthread_mutex_unlock(&lock); return NULL; }
        Request req = pending;
        pending.path[0] = 0;
        pthread_mutex_unlock(&lock);
        int fd = root(&req);
        Seen seen = {0};
        if (fd >= 0) measure(fd, &req, &seen, 0);
        free(seen.ids);
        Child end = { .status = fd < 0 ? -1 : seen.partial ? 3 : 2 };
        send_child(req.generation, &end);
    }
}
int32_t field_request(const uint8_t *path, size_t len, uint64_t dev, uint64_t ino) {
    pthread_mutex_lock(&lock);
    pending.generation = ++generation;
    pending.path[0] = 0;
    count = head = 0;
    int ok = 0;
    if (len > 1 && len < sizeof pending.path && path[0] == '/' && !memchr(path, 0, len)) {
        if (!running) running = !pthread_create(&thread, NULL, work, NULL);
        if (running) {
            memcpy(pending.path, path, len);
            pending.path[len] = 0;
            pending.dev = dev;
            pending.ino = ino;
            ok = 1;
        }
    }
    pthread_cond_signal(&changed);
    pthread_mutex_unlock(&lock);
    return ok;
}
int32_t field_next(uint8_t *name, size_t cap, uint64_t *info, size_t n) {
    pthread_mutex_lock(&lock);
    if (!count) { pthread_mutex_unlock(&lock); return 0; }
    Child c = queue[head];
    head = (head+1)%CAP;
    count--;
    pthread_cond_signal(&changed);
    pthread_mutex_unlock(&lock);
    size_t len = strlen(c.name);
    if (len > cap || n < 2) return -1;
    memcpy(name,c.name,len);
    info[0] = len;
    info[1] = c.bytes;
    return c.status;
}
void field_join(void) {
    if (!running) return;
    pthread_mutex_lock(&lock);
    generation++;
    stopping = 1;
    pthread_cond_signal(&changed);
    pthread_mutex_unlock(&lock);
    pthread_join(thread, NULL);
    running = stopping = 0;
    pending.path[0] = 0;
}
