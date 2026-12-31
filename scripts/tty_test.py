"""python3 scripts/tty_test.py ./leech — exercise a real PTY and a disposable build."""
import fcntl
import os
from pathlib import Path
import pty
import select
import signal
import struct
import subprocess
import sys
import termios
import time

from tty_home import environment, fresh


def modes(fd):
    state = termios.tcgetattr(fd)
    # macOS sets this transient flag when switching back to canonical input.
    state[3] &= ~getattr(termios, "PENDIN", 0)
    return state


def foreground():
    os.setpgrp()
    signal.signal(signal.SIGTTOU, signal.SIG_IGN)
    os.tcsetpgrp(0, os.getpgrp())
    signal.signal(signal.SIGTTOU, signal.SIG_DFL)
    signal.signal(signal.SIGHUP, signal.SIG_DFL)


def until(fd, mark):
    data = b""
    end = time.monotonic() + 20
    while mark not in data:
        if not select.select([fd], [], [], max(0, end - time.monotonic()))[0]:
            raise TimeoutError((mark, data[-300:]))
        data += os.read(fd, 65536)
    return data


def exercise(fd, child, action, target):
    data = until(fd, b"target")
    assert b"\x1b[?1049h" in data and b"LEECH" in data
    if action == "suspend":
        os.write(fd, b"\x1a")
        assert b"\x1b[?25h" in until(fd, b"\x1b[?1049l")
        end = time.monotonic() + 20
        while time.monotonic() < end:
            pid, status = os.waitpid(child.pid, os.WUNTRACED | os.WNOHANG)
            if pid:
                assert os.WIFSTOPPED(status)
                return
            time.sleep(.01)
        raise TimeoutError("Ctrl+Z did not stop")
    if action == "quit":
        os.write(fd, b"q")
        return
    os.write(fd, b" ")
    until(fd, b"Delete 1")
    time.sleep(.08)  # Outside the typeahead guard.
    os.write(fd, b"D")
    until(fd, b"Waiting to delete")
    assert target.read_bytes() == b"binary"
    if action == "undo":
        os.write(fd, b"u")
        until(fd, b"Delete 1")
        os.write(fd, b"q")
    elif action == "undo and quit at once":
        os.write(fd, b"uq")
    elif action == "cancel":
        os.write(fd, b"\x03")
    else:
        child.send_signal(action)


def check(binary, action):
    with fresh() as (home, identity):
        root = home / "Code"
        target = root / "target" / "app"
        target.parent.mkdir(parents=True)
        (root / "Cargo.toml").touch()
        (home / ".cargo/registry").mkdir(parents=True)
        target.write_bytes(b"binary")
        for path in (target, target.parent):
            os.utime(path, (1000000000, 1000000000))
        master, slave = pty.openpty()
        try:
            fcntl.ioctl(slave, termios.TIOCSWINSZ, struct.pack("HHHH", 36, 120, 0, 0))
            cooked = modes(slave)
            if action == "suspend":
                fcntl.ioctl(slave, termios.TIOCSCTTY, 0)
            child = subprocess.Popen([binary, "--tui", "--cells", "--still"],
                                     stdin=slave, stdout=slave, stderr=slave,
                                     cwd=root, env=environment(home, identity),
                                     preexec_fn=foreground if action == "suspend" else None)
            try:
                exercise(master, child, action, target)
                if action == "suspend":
                    assert modes(slave) == cooked
                    child.send_signal(signal.SIGCONT)
                    data = until(master, b"target")
                    assert b"LEECH" in data and b"\x1b[?1049h" in data
                    os.write(master, b"q")
                # What it says after leaving can arrive in the same read.
                last = until(master, b"Cancelled the pending deletion" if action == "cancel" else b"\x1b[?1049l")
                assert b"\x1b[?25h" in last and b"\x1b[?1049l" in last
                child.wait(timeout=20)
                assert modes(slave) == cooked
                assert target.read_bytes() == b"binary" and not list(home.rglob("deletions.log"))
            except TimeoutError as slow:
                slow.add_note(f"while checking {action}, with the exit status {child.poll()}")
                raise
            finally:
                child.kill()
                child.wait()
        finally:
            os.close(master)
            os.close(slave)


if __name__ == "__main__":
    if not __debug__:
        sys.exit("Run the PTY checks with Python assertions enabled.")
    binary = Path(sys.argv[1]).resolve(strict=True)
    # Give the test its own controlling terminal for job control, even in CI.
    if len(sys.argv) == 3 and sys.argv[2] == "suspend":
        signal.signal(signal.SIGHUP, signal.SIG_IGN)
        check(binary, "suspend")
        sys.exit()
    subprocess.run([sys.executable, "-B", __file__, binary, "suspend"],
                   start_new_session=True, check=True)
    for case in ("quit", "undo", "undo and quit at once", "cancel", signal.SIGTERM, signal.SIGINT, signal.SIGHUP):
        check(binary, case)
    print("ok: PTY restoration, suspension, grace, Undo and cancellation")
