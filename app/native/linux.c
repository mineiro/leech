// What Leech asks of the system on Linux.
#include <errno.h>
#include <spawn.h>
#include <sys/wait.h>
#include <fcntl.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/statvfs.h>
#include <unistd.h>

extern char **environ;

void leech_gui_wake_change(void) {}
void leech_gui_install_quit(void) {}
int32_t leech_gui_explicit_quit(void) { return 0; }

// share/leech beside the program's bin folder, or -1 if the program can't be found.
int64_t leech_gui_resources(uint8_t *out, size_t cap) {
    char exe[4096];
    ssize_t n = readlink("/proc/self/exe", exe, sizeof exe - 1);
    if (n <= 0) return -1;
    exe[n] = 0;
    char *slash = strrchr(exe, '/');
    if (slash == NULL) return -1;
    *slash = 0;
    slash = strrchr(exe, '/');
    if (slash == NULL) return -1;
    *slash = 0;
    const char *tail = "/share/leech";
    size_t base = strlen(exe), more = strlen(tail);
    if (base + more > cap) return -1;
    memcpy(out, exe, base);
    memcpy(out + base, tail, more);
    return (int64_t)(base + more);
}

int32_t leech_gui_reduce_motion(void) { return 0; }
// No menu bar: the window draws About Leech itself.
void leech_gui_add_about(void) {}
int32_t leech_gui_dock(int32_t resting, int32_t dark) { return -1; }

// Give the desktop a folder or the project's URL as a single argument.
static int desktop_open(char *path) {
    char *const argv[] = { "sh", "-c", "xdg-open \"$1\" >/dev/null 2>&1 &", "sh", path, NULL };
    pid_t pid;
    if (posix_spawn(&pid, "/bin/sh", NULL, NULL, argv, environ)) return 0;
    int status;
    while (waitpid(pid, &status, 0) < 0) if (errno != EINTR) return 0;
    return WIFEXITED(status) && WEXITSTATUS(status) == 0;
}

void leech_gui_open_site(void) { desktop_open("https://github.com/mineiro/leech"); }

int32_t leech_gui_reveal(const uint8_t *path, size_t len) {
    char dir[4096];
    if (!len || len >= sizeof dir || path[0] != '/' || memchr(path, 0, len)) return 0;
    memcpy(dir, path, len);
    dir[len] = 0;
    char *slash = strrchr(dir, '/');
    if (slash == dir) slash++;
    *slash = 0;
    return desktop_open(dir);
}

// The folder picker: the desktop's own, through zenity (GNOME and most others) or kdialog
// (KDE), whichever is installed. Their command lines are fixed here; nothing from the
// person or the disk goes into them.
static const char *picker(void) {
    static const char *const tries[][2] = {
        { "zenity", "zenity --file-selection --directory --title='Choose a folder to clean' 2>/dev/null" },
        { "kdialog", "kdialog --getexistingdirectory ~ --title 'Choose a folder to clean' 2>/dev/null" },
    };
    const char *path = getenv("PATH");
    if (path == NULL) return NULL;
    for (size_t t = 0; t < sizeof tries / sizeof tries[0]; t++) {
        const char *at = path;
        while (*at) {
            const char *end = strchr(at, ':');
            size_t n = end ? (size_t)(end - at) : strlen(at);
            char full[4096];
            if (n > 0 && n + strlen(tries[t][0]) + 2 < sizeof full) {
                memcpy(full, at, n);
                full[n] = '/';
                strcpy(full + n + 1, tries[t][0]);
                if (access(full, X_OK) == 0) return tries[t][1];
            }
            if (!end) break;
            at = end + 1;
        }
    }
    return NULL;
}

int32_t leech_gui_can_choose(void) { return picker() != NULL; }

// The picker runs beside the window, which keeps drawing and answering the compositor
// (a window that stops answering is called "not responding"): begin starts it, and each
// frame, poll reads what it has said so far.
static FILE *chooser;
static char said[4096];
static size_t said_n;

// 1 if the picker is up, 0 if there is none.
int32_t leech_gui_choose_begin(void) {
    if (chooser != NULL) return 1;
    const char *cmd = picker();
    if (cmd == NULL) return 0;
    chooser = popen(cmd, "r");
    if (chooser == NULL) return 0;
    int fd = fileno(chooser);
    fcntl(fd, F_SETFL, fcntl(fd, F_GETFL) | O_NONBLOCK);
    said_n = 0;
    return 1;
}

// -2 while the picker is up; then the chosen folder's path, or -1 if none was chosen.
int64_t leech_gui_choose_poll(uint8_t *out, size_t cap) {
    if (chooser == NULL) return -1;
    int fd = fileno(chooser);
    while (said_n < sizeof said) {
        ssize_t r = read(fd, said + said_n, sizeof said - said_n);
        if (r > 0) { said_n += (size_t)r; continue; }
        if (r < 0 && errno == EINTR) continue;
        if (r < 0 && (errno == EAGAIN || errno == EWOULDBLOCK)) return -2;
        break;
    }
    // It has finished, or said more than any path: wait for it to go.
    int status = pclose(chooser);
    chooser = NULL;
    // Only the last newline is the picker's. A folder's name can hold others.
    size_t n = said_n;
    if (n == sizeof said) return -1;
    if (n > 0 && said[n - 1] == '\n') n--;
    if (status != 0 || n == 0 || said[0] != '/' || n > cap) return -1;
    memcpy(out, said, n);
    return (int64_t)n;
}

// 1 when the desktop prefers dark, 0 when it prefers light, -1 when it doesn't say. GTK_THEME
// names a dark variant with ":dark"; else GNOME's setting, which other desktops and the
// freedesktop.org portal mirror, decides.
int32_t leech_gui_dark(void) {
    const char *gtk = getenv("GTK_THEME");
    if (gtk != NULL && strstr(gtk, ":dark") != NULL) return 1;
    FILE *p = popen("gsettings get org.gnome.desktop.interface color-scheme 2>/dev/null", "r");
    if (p == NULL) return -1;
    char line[64] = {0};
    char *got = fgets(line, sizeof line, p);
    pclose(p);
    if (got == NULL) return -1;
    if (strstr(line, "prefer-dark") != NULL) return 1;
    if (strstr(line, "prefer-light") != NULL || strstr(line, "default") != NULL) return 0;
    return -1;
}

// The space a normal user may still write, in megabytes.
int64_t leech_gui_disk_free_mb(const uint8_t *path, size_t len) {
    struct statvfs st;
    char buf[4096];
    if (len >= sizeof buf) return -1;
    memcpy(buf, path, len);
    buf[len] = 0;
    if (statvfs(buf, &st) != 0) return -1;
    return (int64_t)((unsigned long long)st.f_bavail * st.f_frsize / 1000000ULL);
}
