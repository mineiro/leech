#!/usr/bin/env bash
# Tests that a folder counts as used by a program that runs from it, works in it, has a file of
# it open or loaded, or was given something in it, and not by one that does none of these.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
t=$(cd "$(mktemp -d)" && pwd -P)
trap 'rm -rf "$t"' EXIT
cat > "$t/ask.c" <<'C'
#include "using.c"
int main(int argc, char **argv) {
    uint8_t name[64];
    int n = argc == 2 ? leech_program_using((uint8_t *)argv[1], strlen(argv[1]), name, sizeof name) : -1;
    if (n > 0) printf("%.*s", n, name);
    return n < 0;
}
C
# Waits, after opening or loading a file if told to.
cat > "$t/idle.c" <<'C'
#include <fcntl.h>
#include <stdio.h>
#include <string.h>
#include <sys/mman.h>
#include <unistd.h>
#ifndef O_EVTONLY
#define O_EVTONLY O_RDONLY
#endif
int main(int argc, char **argv) {
    char file[4096];
    if (argc > 1 && strcmp(argv[1], "-")) {
        if (!fgets(file, sizeof file, stdin)) return 1;
        file[strcspn(file, "\n")] = 0;
        int fd = open(file, strcmp(argv[1], "watch") ? O_RDONLY : O_EVTONLY);
        if (fd < 0) return 1;
        if (!strcmp(argv[1], "load") && (mmap(0, 1, PROT_READ, MAP_PRIVATE, fd, 0) == MAP_FAILED || close(fd))) return 1;
    }
    puts("ready");
    fflush(stdout);
    sleep(60);
    return 0;
}
C
"${CC:-cc}" -std=gnu11 -Wall -Wextra -I "$here" -o "$t/ask" "$t/ask.c"
"${CC:-cc}" -std=gnu11 -Wall -Wextra -o "$t/idle" "$t/idle.c"
mkdir -p "$t/w/app/target/debug" "$t/w/app/target2" "$t/w/app/src"
ln -s "$t/w" "$t/link"
cp "$t/idle" "$t/w/app/target/debug/tool"
echo 1 > "$t/w/app/target/file"
echo 1 > "$t/w/app/target2/file"

# expect WHO WHAT DIR FILE COMMAND...: starts COMMAND in DIR, giving it FILE to read.
expect() {
    local who=$1 what=$2 dir=$3 file=$4 pid got
    shift 4
    rm -f "$t/said"
    (cd "$dir" && exec "$@" <<< "$file" > "$t/said") &
    pid=$!
    for _ in $(seq 200); do [ -s "$t/said" ] && break; sleep 0.02; done
    got=$("$t/ask" "${ASK:-$t/w/app/target}") || got="no answer"
    kill "$pid" && wait "$pid" 2>/dev/null || true
    [ -s "$t/said" ] && [ "$got" = "$who" ] || { echo "$what: expected '$who', got '$got'" >&2; exit 1; }
}
w=$t/w/app
[ -z "$("$t/ask" "$w/target")" ]
expect "" "one that only works beside it" "$w" "" "$t/idle"
expect "" "one that uses a folder with a longer name" "$w/target2" "$w/target2/file" "$t/idle" open target2/file
expect "" "one that only mentions its name" "$w/src" "" "$t/idle" - target/file
expect tool "one that runs from it" / "" "$w/target/debug/tool"
expect idle "one that works in it" "$w/target/debug" "" "$t/idle"
expect idle "one with a file open" / "$w/target/file" "$t/idle" open
expect idle "one that loaded a file" "$w/src" "$w/target/file" "$t/idle" load
expect idle "one in the folder above that loaded a file" "$t/w" "$w/target/file" "$t/idle" load
expect idle "one given a full path" / "" "$t/idle" - "$w/target/file"
expect idle "one given a full path in an option" / "" "$t/idle" - "--dir=$w/target"
expect idle "one given a path from where it is" "$w" "" "$t/idle" - ./target/file
expect "" "one on another folder's path" / "" "$t/idle" - "$w/target2/file"
ASK=$t/link/app/target expect idle "a folder found through a link" "$w/target" "" "$t/idle"
ASK=$t/link/app/target expect idle "a folder found and given through a link" / "" "$t/idle" - "$t/link/app/target/file"
if [ "$(uname)" = Darwin ]; then
    expect "" "one that only watches" / "$w/target/file" "$t/idle" watch
fi
if "$t/ask" "$w/missing"; then exit 1; fi
echo "ok: using"
