"""Makes a made-up ~/Code under HOME (the first argument) for the README's pictures of the
app: a few projects with build folders of believable sizes and ages. The folders' files are
sparse, so they report their size without taking the space."""
import os
import sys
import time

home = sys.argv[1]
code = os.path.join(home, "Code")
now = time.time()
day = 86400.0
MB = 1 << 20

# project: (files beside the build folders, [(build folder, MB, days since it changed)])
projects = {
    "atlas": (["Cargo.toml"], [("target", 3480, 12)]),
    "storefront": (["package.json"], [("node_modules", 1130, 3), (".next", 412, 3)]),
    "pocket": (["Package.swift"], [(".build", 590, 27)]),
    "telemetry": (["build.gradle.kts"], [("build", 864, 41), (".gradle", 208, 41)]),
    "notebook": (["pyproject.toml"], [(".venv", 638, 64)]),
    "field-notes": (["package.json", "astro.config.mjs"], [("node_modules", 377, 90), (".astro", 14, 90)]),
    "kiln": (["mix.exs"], [("_build", 296, 120)]),
}

# What the Rust, Gradle and Elixir builds rebuild from. Without it leech says to look first.
for downloads in [".cargo/registry/cache/index", ".cargo/registry/src/index", ".gradle/caches/modules-2", "Code/kiln/deps/jason"]:
    d = os.path.join(home, downloads)
    os.makedirs(d, exist_ok=True)
    open(os.path.join(d, "one"), "w").close()

for name, (beside, builds) in projects.items():
    root = os.path.join(code, name)
    os.makedirs(root, exist_ok=True)
    for f in beside:
        with open(os.path.join(root, f), "w") as out:
            out.write("{}\n" if f.endswith(".json") else "\n")
    for folder, mb, days in builds:
        d = os.path.join(root, folder)
        os.makedirs(d, exist_ok=True)
        # A few files, so sizes add up as they would.
        parts = 4
        for k in range(parts):
            p = os.path.join(d, f"part{k}.bin")
            with open(p, "wb") as out:
                out.truncate(mb * MB // parts)
            t = now - days * day - k * 3600
            os.utime(p, (t, t))
        t = now - days * day
        os.utime(d, (t, t))
