#!/usr/bin/env bash
# Tests the way around disks that can't refuse to replace, which no disk here needs: it must
# move a folder to a free name, and stop at anything that is already there.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
t=$(mktemp -d)
trap 'rm -rf "$t"' EXIT
cat > "$t/test.c" <<'C'
#include "exact.c"
#include <assert.h>
#include <stdlib.h>

static void put(const char *path) {
    FILE *f = fopen(path, "w");
    assert(f && fputs("1", f) >= 0 && !fclose(f));
}
static int there(const char *path) { return !access(path, F_OK); }

int main(int argc, char **argv) {
    assert(argc == 2 && !chdir(argv[1]));
    assert(!mkdir("a", 0700) && !mkdir("a/target", 0700) && !mkdir("b", 0700));
    put("a/target/f");
    int a = open("a", O_RDONLY | O_DIRECTORY), b = open("b", O_RDONLY | O_DIRECTORY);
    assert(a >= 0 && b >= 0);
    assert(!mkdir("b/full", 0700) && !mkdir("b/empty", 0700) && !symlink("full", "b/link"));
    put("b/full/f");
    put("b/file");
    const char *taken[] = {"full", "empty", "file", "link"};
    for (int i = 0; i < 4; i++) assert(move_over_empty(a, "target", b, taken[i]));
    assert(there("a/target/f") && there("b/full/f") && there("b/file") && there("b/empty") && there("b/link"));
    // What doesn't move leaves no empty folder behind.
    assert(move_over_empty(a, "missing", b, "new") && !there("b/new"));
    assert(!move_over_empty(a, "target", b, "new"));
    assert(there("b/new/f") && !there("a/target"));
    return 0;
}
C
"${CC:-cc}" -std=c11 -Wall -Wextra -I "$here" -o "$t/test" "$t/test.c"
mkdir "$t/work"
"$t/test" "$t/work"
echo "ok: exact"
