#!/usr/bin/env bash
# Tests the Linux folder picker in linux.c against stand-ins for zenity and kdialog: what it
# accepts, what it refuses, and that the window's loop goes on while the picker is up. Plain
# POSIX, so it runs on a Mac too.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
t=$(mktemp -d)
trap 'rm -rf "$t"' EXIT
mkdir -p "$t/zen" "$t/kde" "$t/both" "$t/none" "$t/My \"odd\" folder"

cat > "$t/zen/zenity" <<'SH'
#!/bin/sh
case "$MODE" in
    cancel) exit 1 ;;
    relative) echo "relative/x" ;;
    slow) sleep 1; printf '%s\n' "$PICK" ;;
    bare) printf '%s' "$PICK" ;;
    *) printf '%s\n' "$PICK" ;;
esac
SH
cat > "$t/kde/kdialog" <<'SH'
#!/bin/sh
printf '%s\n' "$PICK"
SH
cp "$t/zen/zenity" "$t/kde/kdialog" "$t/both/"
chmod +x "$t"/*/zenity "$t"/*/kdialog

cat > "$t/t.c" <<C
#include "$here/linux.c"
#include <time.h>
// Prints how many frames went by while the picker was up, and what it gave.
int main(void) {
    int can = leech_gui_can_choose(), began = leech_gui_choose_begin();
    static uint8_t buf[4096];
    struct timespec frame = { 0, 16000000 };
    int frames = 0;
    int64_t n;
    while ((n = leech_gui_choose_poll(buf, sizeof buf - 1)) == -2) { frames++; nanosleep(&frame, NULL); }
    if (leech_gui_choose_poll(buf, sizeof buf) != -1) return 2;
    if (n >= 0) buf[n] = 0;
    printf("%d %d %d %s\n", can, began, frames, n >= 0 ? (const char *)buf : "-");
    return 0;
}
C
"${CC:-cc}" -w -o "$t/t" "$t/t.c"

failed=0
expect() {
    local name=$1 want=$2
    shift 2
    local got
    got=$(env "$@" "$t/t")
    # The frame count varies; only whether there were many matters.
    read -r can began frames path <<< "$got"
    local seen="$can $began $path"
    if [ "${want%% *}" = slow ]; then
        [ "$frames" -ge 20 ] || { echo "FAIL $name: only $frames frames while the picker was up"; failed=1; }
        want=${want#slow }
    fi
    if [ "$seen" = "$want" ]; then echo "ok   $name"; else echo "FAIL $name: got '$seen', want '$want'"; failed=1; fi
}
odd="$t/My \"odd\" folder"
p=/usr/bin:/bin
expect "zenity picks a folder" "1 1 $odd" PATH="$t/zen:$p" PICK="$odd"
expect "the loop goes on while it's up" "slow 1 1 /tmp" PATH="$t/zen:$p" MODE=slow PICK=/tmp
expect "cancelled" "1 1 -" PATH="$t/zen:$p" MODE=cancel
expect "a relative path is refused" "1 1 -" PATH="$t/zen:$p" MODE=relative
expect "an answer without a newline" "1 1 /tmp" PATH="$t/zen:$p" MODE=bare PICK=/tmp
expect "kdialog when there's no zenity" "1 1 /var" PATH="$t/kde:$p" PICK=/var
expect "zenity first when there are both" "1 1 /tmp" PATH="$t/both:$p" PICK=/tmp
expect "empty PATH entries are passed over" "1 1 /tmp" PATH="::$t/zen" PICK=/tmp
expect "no picker" "0 0 -" PATH="$t/none:$p"
expect "no PATH" "0 0 -" -u PATH
exit $failed
