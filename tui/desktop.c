#define _GNU_SOURCE
#include <errno.h>
#include <fcntl.h>
#include <limits.h>
#include <signal.h>
#include <spawn.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <sys/wait.h>
#include <unistd.h>
#ifdef __APPLE__
#include <CoreFoundation/CoreFoundation.h>
#endif

// Clears the flag that a parent's own handlers leave on a signal, which macOS keeps when a
// program is started. pkg/terminal takes it for a handler in use, and wouldn't put the terminal
// back when that signal comes.
void field_plain_signals(void) {
    const int all[] = {SIGHUP, SIGINT, SIGQUIT, SIGTERM, SIGTSTP};
    for (size_t i = 0; i < sizeof all / sizeof *all; i++) {
        struct sigaction a;
        if (sigaction(all[i], NULL, &a) || a.sa_handler != SIG_DFL || !(a.sa_flags & SA_SIGINFO)) continue;
        a.sa_flags = 0;
        sigaction(all[i], &a, NULL);
    }
}

// Parse the preference file directly. Subscribing to CFPreferences leaves
// a dispatch worker running after the terminal has settled.
int32_t field_reduced(void) {
#ifdef __APPLE__
    const char *home = getenv("HOME");
    char path[PATH_MAX];
    if (!home || *home != '/' ||
        snprintf(path, sizeof path, "%s/Library/Preferences/com.apple.universalaccess.plist",
                 home) >= (int)sizeof path) return 0;
    int fd = open(path, O_RDONLY | O_CLOEXEC | O_NOFOLLOW | O_NONBLOCK);
    if (fd < 0) return 0;
    struct stat st;
    int reduced = 0;
    if (!fstat(fd, &st) && S_ISREG(st.st_mode) && st.st_size > 0 && st.st_size <= 4194304) {
        UInt8 *buf = malloc(st.st_size);
        if (buf && read(fd, buf, st.st_size) == st.st_size) {
            CFDataRef data = CFDataCreate(NULL, buf, st.st_size);
            CFPropertyListRef prefs = data ? CFPropertyListCreateWithData(NULL, data, 0, NULL, NULL) : NULL;
            if (prefs && CFGetTypeID(prefs) == CFDictionaryGetTypeID())
                reduced = CFDictionaryGetValue(prefs, CFSTR("reduceMotion")) == kCFBooleanTrue;
            if (prefs) CFRelease(prefs);
            if (data) CFRelease(data);
        }
        free(buf);
    }
    close(fd);
    return reduced;
#else
    return 0;
#endif
}

// Shows a folder in Finder, or in the file manager on Linux. The path is one argument of a
// fixed command, which gets no access to the terminal.
extern char **environ;
int32_t leech_reveal(const uint8_t *path, size_t n) {
    if (!n || n >= PATH_MAX || path[0] != '/' || memchr(path, 0, n)) return 0;
    char file[PATH_MAX];
    memcpy(file, path, n);
    file[n] = 0;
#ifdef __APPLE__
    char *argv[] = {"/usr/bin/open", "-g", "-R", file, NULL};
#else
    if (!getenv("DISPLAY") && !getenv("WAYLAND_DISPLAY")) return 0;
    // The folder that holds it, as the window does. Some file managers keep xdg-open waiting
    // until they are closed, so the shell leaves it running, in a session of its own that
    // outlives this terminal.
    char *slash = strrchr(file, '/');
    slash[slash == file] = 0;
    char *argv[] = {"/bin/sh", "-c", "command -v xdg-open >/dev/null || exit 1; xdg-open \"$1\" &", "sh", file, NULL};
#endif
    posix_spawn_file_actions_t actions;
    if (posix_spawn_file_actions_init(&actions)) return 0;
    posix_spawnattr_t how;
    if (posix_spawnattr_init(&how)) {
        posix_spawn_file_actions_destroy(&actions);
        return 0;
    }
    pid_t pid;
    int error = posix_spawnattr_setflags(&how, POSIX_SPAWN_SETSID)
             || posix_spawn_file_actions_addopen(&actions, 0, "/dev/null", O_RDONLY, 0)
             || posix_spawn_file_actions_addopen(&actions, 1, "/dev/null", O_WRONLY, 0)
             || posix_spawn_file_actions_adddup2(&actions, 1, 2)
             || posix_spawn(&pid, argv[0], &actions, &how, argv, environ);
    posix_spawnattr_destroy(&how);
    posix_spawn_file_actions_destroy(&actions);
    if (error) return 0;
    int status;
    while (waitpid(pid, &status, 0) < 0) if (errno != EINTR) return 0;
    return WIFEXITED(status) && WEXITSTATUS(status) == 0;
}
