"""Films the README's pictures of leech --tui, docs/terminal-dark.gif and terminal-light.gif:
python3 design/readme/terminal.py build/macos-arm64/leech

Runs the program in a real, hidden kitty, on the made-up ~/Code of demo.py. It really deletes
there. Needs kitty and ffmpeg."""
import os
from pathlib import Path
import shlex
import subprocess
import sys
import tempfile
import threading
import time

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
sys.path.insert(0, str(ROOT / "scripts"))
from tty_home import environment, fresh  # noqa: E402

LOOKS = {"dark": ("#141414", "#e8e6e3"), "light": ("#faf9f7", "#1f1a17")}
# What is typed, and how long it is shown for.
SCENES = [("", 1.6), (" ", 0.9), ("\x1b[C", 0.35), (" ", 0.9), ("1", 1.3), ("\t", 1.5), ("\t", 2.4),
          ("\t", 0.9), ("D", 10.2)]


def film(binary, look, tmp):
    back, fore = LOOKS[look]
    frames = tmp / look
    frames.mkdir()
    socket = f"unix:{tmp}/{look[0]}"
    with fresh() as (home, identity):
        subprocess.run([sys.executable, "-I", HERE / "demo.py", home], check=True)
        env = environment(home, identity) | {"COLORTERM": "truecolor"}
        env.pop("TERM")
        run = ["env", "-i", *(f"{k}={v}" for k, v in env.items())]
        kitty = subprocess.Popen(
            ["kitty", "--config", "NONE", "--start-as=hidden", "--listen-on", socket,
             *(x for o in ("allow_remote_control=yes", "remember_window_size=no", "initial_window_width=104c",
                           "initial_window_height=30c", "font_size=9", "window_padding_width=5",
                           "confirm_os_window_close=0", "macos_quit_when_last_window_closed=yes",
                           "shell_integration=disabled", f"background={back}", f"foreground={fore}")
               for x in ("-o", o)),
             "sh", "-c", f"exec {shlex.join(run)} TERM=\"$TERM\" {shlex.quote(str(binary))} --tui"],
            cwd=home / "Code", env={"HOME": str(tmp), "PATH": os.environ["PATH"], "LANG": "en_US.UTF-8"},
            stderr=subprocess.DEVNULL)

        def ask(*args):
            return subprocess.run(["kitten", "@", "--to", socket, *args], capture_output=True, text=True, timeout=10)

        try:
            for _ in range(100):
                if "all keys" in ask("get-text").stdout:
                    break
                time.sleep(0.1)
            else:
                raise TimeoutError("leech didn't start")
            time.sleep(0.5)
            taken, done = [], threading.Event()

            def shoot():
                while not done.is_set():
                    path = frames / f"{len(taken):04}.png"
                    at = time.monotonic()
                    if ask("screenshot", str(path)).returncode == 0:
                        taken.append((at, path))

            camera = threading.Thread(target=shoot)
            camera.start()
            for keys, wait in SCENES:
                end = time.monotonic() + wait
                if keys:
                    ask("send-text", keys)
                time.sleep(max(0, end - time.monotonic()))
            done.set()
            camera.join()
            left = [p.name for p in (home / "Code").glob("*/*") if p.is_dir()]
        finally:
            ask("send-text", "\x03")
            kitty.terminate()
            kitty.wait(10)
    assert "target" not in left and ".build" in left, left
    listing = "ffconcat version 1.0\n"
    for (at, path), (after, _) in zip(taken, taken[1:] + [(taken[-1][0] + 1.5, None)]):
        listing += f"file {path}\nduration {after - at:.4f}\n"
    (tmp / f"{look}.txt").write_text(listing)
    out = ROOT / "docs" / f"terminal-{look}.gif"
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-f", "concat", "-safe", "0", "-i", tmp / f"{look}.txt", "-filter_complex",
                    "fps=20,split[a][b];[a]palettegen=max_colors=96:stats_mode=full[p];"
                    "[b][p]paletteuse=dither=none:diff_mode=rectangle", out], check=True)
    print(f"{out.relative_to(ROOT)}: {len(taken)} pictures, {out.stat().st_size // 1000} KB")


if __name__ == "__main__":
    with tempfile.TemporaryDirectory() as t:
        for name in sys.argv[2:] or LOOKS:
            film(Path(sys.argv[1]).resolve(strict=True), name, Path(t).resolve())
