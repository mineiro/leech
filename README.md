# leech

Finds build folders you can rebuild, shows how much space they take and how long ago they changed, and gives you the commands to delete them. It never deletes anything itself.

![leech draining build folders](docs/leech.gif)

## Build

Needs [Blood](https://github.com/anomalyco/blood) 0.0.23.

```sh
blood build -o leech
```

## Use

```sh
./leech ~/Code          # plain report
./leech --tui ~/Code    # interactive
./leech --xcode ~/Code  # also look in Xcode's DerivedData
```

| Key | Does |
|---|---|
| `↑` `↓` `j` `k` | move |
| `space` | latch or release a folder |
| `y` | confirm a `review` folder |
| `s` | sort by size or age |
| `r` | rescan, after deleting or building |
| `c` | copy the delete commands |
| `q` | quit and print the delete commands |

`./leech --help` lists every option. `--still` turns off the animation, and `--xcode` works with `--tui` too.

On a Mac, `leech` can also list simulator runtimes:

```sh
xcrun simctl runtime list -j | ./leech --sim -

xcrun simctl runtime list -j > runtimes.json
./leech --tui ~/Code --sim runtimes.json
```

## What it finds

| Folder | Next to | Risk |
|---|---|---|
| `target` | `Cargo.toml` | safe |
| `node_modules` | `package.json` | review |
| `.build` | `Package.swift` | review |
| `.next` | `package.json` | safe |
| `build` | `build.gradle` or `build.gradle.kts` | safe |
| `.venv`, `venv` | `pyproject.toml`, `uv.lock`, `Pipfile` or `requirements*.txt` | review |
| each folder in Xcode's `DerivedData` | | review |

`DerivedData` is only searched with `--xcode`, or when it is inside the folder you scan. Quit Xcode before deleting from it.

`safe` folders rebuild from sources cached on your machine. `review` ones may need the network or come back with different versions.

Sizes are file lengths. Hard links are counted once, but sparse files and APFS clones are overcounted, so deleting can free less than shown.

Age is the time since the newest file in the folder, or the folder itself, was modified. Simulator runtimes have no age.

## Code

| Path | Holds |
|---|---|
| `main.blood` | command line |
| `rules.blood` | which folders count, and their risk |
| `disk.blood` | the only file access, which cannot write or delete |
| `scan.blood` | the disk scan |
| `sim.blood` | simulator runtimes |
| `tui.blood` | terminal loop |
| `tui/` | state, layout, drawing and the leech |

```sh
blood test
blood check
blood lint
```
