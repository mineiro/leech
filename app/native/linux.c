// What Leech asks of the system on Linux. There is no Touch ID or Finder here: confirming
// is a hold, and the Trash is the freedesktop.org one, which leech writes itself.
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/statvfs.h>
#include <unistd.h>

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

int32_t leech_gui_auth_begin(const uint8_t *reason, size_t len) { (void)reason; (void)len; return 0; }
int32_t leech_gui_auth_poll(void) { return 0; }
void leech_gui_auth_cancel(void) {}
int32_t leech_gui_open_trash(void) { return 0; }
int32_t leech_gui_reveal(const uint8_t *path, size_t len) { (void)path; (void)len; return 0; }
int32_t leech_gui_reduce_motion(void) { return 0; }
int64_t leech_gui_choose_folder(uint8_t *out, size_t cap) { (void)out; (void)cap; return -1; }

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

// The disk `path` is on, by statvfs: no name here (the window says "Disk"), and its size and
// the space a normal user may still write, in megabytes.
static int leech_statvfs(const uint8_t *path, size_t len, struct statvfs *st) {
    char buf[4096];
    if (len >= sizeof buf) return -1;
    memcpy(buf, path, len);
    buf[len] = 0;
    return statvfs(buf, st);
}

int64_t leech_gui_disk_name(const uint8_t *path, size_t len, uint8_t *out, size_t cap) { (void)path; (void)len; (void)out; (void)cap; return -1; }

int64_t leech_gui_disk_total_mb(const uint8_t *path, size_t len) {
    struct statvfs st;
    if (leech_statvfs(path, len, &st) != 0) return -1;
    return (int64_t)((unsigned long long)st.f_blocks * st.f_frsize / 1000000ULL);
}

int64_t leech_gui_disk_free_mb(const uint8_t *path, size_t len) {
    struct statvfs st;
    if (leech_statvfs(path, len, &st) != 0) return -1;
    return (int64_t)((unsigned long long)st.f_bavail * st.f_frsize / 1000000ULL);
}
