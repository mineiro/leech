"""Disposable homes for the PTY checks. Build a new environment at each launch."""
from collections import Counter
from contextlib import contextmanager
import os
from pathlib import Path
import secrets
import stat
import tempfile


@contextmanager
def fresh(parent=None):
    with tempfile.TemporaryDirectory(prefix=".leech-test-", dir=parent) as tmp:
        home = Path(tmp).resolve(strict=True)
        marker = home / ".leech-made-up"
        key = secrets.token_hex(24)
        marker.write_text(key, encoding="ascii")
        st = home.stat()
        yield home, (st.st_dev, st.st_ino, key)


def environment(home, identity):
    """Refuse a stale, redirected or unmarked fixture, even under python -O."""
    dev, ino, key = identity
    st = home.lstat()
    if (home != home.resolve(strict=True) or not home.name.startswith(".leech-test-")
            or (st.st_dev, st.st_ino) != (dev, ino) or st.st_uid != os.getuid()
            or not stat.S_ISDIR(st.st_mode) or st.st_mode & 0o077):
        raise ValueError("unsafe test home")
    marker = home / ".leech-made-up"
    if (not stat.S_ISREG(marker.lstat().st_mode) or marker.stat().st_nlink != 1
            or marker.read_text(encoding="ascii") != key):
        raise ValueError("wrong test home marker")
    code = home / "Code"
    if not stat.S_ISDIR(code.lstat().st_mode):
        raise ValueError("missing test root")
    # Some child-size trials deliberately link two files within Code. No
    # link may reach outside, or redirect a log, lock, store or Trash write.
    links = Counter()
    counts = {}

    def check(folder):
        with os.scandir(folder) as items:
            for item in items:
                st = item.stat(follow_symlinks=False)
                if st.st_dev != dev or st.st_uid != os.getuid():
                    raise ValueError("foreign test entry")
                if stat.S_ISDIR(st.st_mode):
                    check(item.path)
                elif stat.S_ISLNK(st.st_mode):
                    p = Path(item.path)
                    if code not in p.parents or code not in p.resolve(strict=True).parents:
                        raise ValueError("unsafe test link")
                elif not stat.S_ISREG(st.st_mode):
                    raise ValueError("unexpected test entry")
                elif st.st_nlink > 1:
                    links[st.st_ino] += 1
                    counts[st.st_ino] = st.st_nlink

    check(home)
    if links != counts:
        raise ValueError("hard link outside test home")
    env = dict(HOME=str(home), PWD=str(code), TERM="xterm-256color",
               PATH="/usr/bin:/bin", LANG="en_US.UTF-8")
    for name in ("XDG_CONFIG_HOME XDG_STATE_HOME XDG_DATA_HOME XDG_CACHE_HOME "
                 "XDG_RUNTIME_DIR CARGO_HOME GRADLE_USER_HOME NUGET_PACKAGES "
                 "PUB_CACHE CABAL_DIR STACK_ROOT").split():
        env[name] = ""
    return env
