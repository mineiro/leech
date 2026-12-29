"""Check terminal cleanup with real signals: python3 scripts/tty_test.py ./leech.
Use an empty scan and --still, so only a full repaint can pass the resume check."""
import fcntl
import os
import pty
import select
import signal
import struct
import subprocess
import sys
import tempfile
import termios
import time


def until(fd, mark):
    data = b""
    end = time.monotonic() + 5
    while mark not in data:
        assert select.select([fd], [], [], max(0, end - time.monotonic()))[0], mark
        data += os.read(fd, 65536)
    return data


def frame(fd):
    data = until(fd, b"\x1b[?2026l")
    assert b"\x1b[?1049h" in data and b"\x1b[2J" in data and b"LEECH" in data


def check(root, sig):
    master, slave = pty.openpty()
    try:
        fcntl.ioctl(slave, termios.TIOCSWINSZ, struct.pack("HHHH", 24, 80, 0, 0))
        cooked = termios.tcgetattr(slave)
        p = subprocess.Popen([sys.argv[1], "--tui", "--still", root],
                             env={"HOME": os.environ["HOME"], "XDG_CONFIG_HOME": root},
                             stdin=slave, stdout=slave, stderr=slave)
        try:
            frame(master)
            if sig:
                p.send_signal(sig)
            else:
                os.write(master, b"\x1a")
                end = time.monotonic() + 5
                while True:
                    pid, status = os.waitpid(p.pid, os.WUNTRACED | os.WNOHANG)
                    if pid:
                        assert os.WIFSTOPPED(status)
                        break
                    assert time.monotonic() < end, "Ctrl+Z did not stop"
                    time.sleep(.01)
            assert b"\x1b[?25h" in until(master, b"\x1b[?1049l")
            if not sig:
                assert termios.tcgetattr(slave) == cooked
                p.send_signal(signal.SIGCONT)
                frame(master)
                os.write(master, b"q")
            p.wait(timeout=5)
            assert termios.tcgetattr(slave) == cooked
        finally:
            p.kill()
            p.wait()
    finally:
        os.close(master)
        os.close(slave)


with tempfile.TemporaryDirectory() as root:
    for sig in (signal.SIGTERM, signal.SIGINT, signal.SIGHUP, None):
        check(root, sig)
