// What Leech asks of the system on Linux. There is no Touch ID or Finder here: confirming
// is a hold, and the Trash is the freedesktop.org one, which leech writes itself.
#include <stdint.h>
#include <string.h>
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
