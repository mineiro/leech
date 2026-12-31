<p align="center">
  <img src="assets/icons/portraits/latch-light-awake.png" width="128" height="128" alt="Latch, a frowning pink leech clipped to a blue folder">
</p>

<h1 align="center">leech</h1>

<p align="center">
  Finds the build folders you can rebuild, and gives you the space back.<br>
  An app for macOS and Linux, and a command line.
</p>

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/app-dark.png">
  <img src="docs/app-light.png" alt="Leech's window: build folders listed by project on the left, with four ticked. On the right, The change: two deleted for good, two moved to the Trash, and the command that brings each one back">
</picture>

leech looks through your projects for build folders and dependencies that can be made again, such as `target`, `node_modules` and `.build`, and shows how much space each takes and how long ago it changed. You tick what goes and see how each one comes back. It's deleted, or moved to the Trash when it would need a download to come back, and you can undo either. It never touches a folder with files git tracks, one that syncs to other devices, or one you've protected.

The app does it in a window, and `leech --tui` does the same in the terminal. On its own, the command prints the commands to delete them, or with `--delete` deletes them itself, after asking.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/terminal-dark.gif">
  <img src="docs/terminal-light.gif" alt="leech in the terminal: every build folder is a block as big as the space it takes, and red ones drain away while a countdown runs">
</picture>

## Install

leech runs on macOS 15 or later, on Apple silicon and Intel, and on Linux, on x86-64 and arm64.

### The app

On a Mac, with [Homebrew](https://brew.sh):

```sh
brew install --cask mineiro/tap/leech-app
```

Or download `Leech-VERSION.dmg` from the [latest release](https://github.com/mineiro/leech/releases/latest) and drag Leech to Applications. It's signed with a Developer ID and notarized by Apple, so it opens without a warning.

On Linux, download `leech-app-linux-x86_64.tar.gz` or `leech-app-linux-arm64.tar.gz` from the [latest release](https://github.com/mineiro/leech/releases/latest) and unpack it into `~/.local` (or `/usr/local`). It brings `bin/leech-app`, its pictures, a desktop entry and icons:

```sh
gh release download -R mineiro/leech -p 'leech-app-linux-x86_64.tar.gz' -O - | tar -xz -C ~/.local
```

It needs glibc 2.39 or later (Ubuntu 24.04, Debian 13, Fedora 40 and newer), a Vulkan driver, and the usual desktop libraries: Wayland or X11, xkbcommon, FreeType, HarfBuzz and Fontconfig. It draws with [wgpu-native](https://github.com/gfx-rs/wgpu-native), linked in.

With [Nix](https://nixos.org), on a Mac or Linux:

```sh
nix profile install github:mineiro/leech#leech-app
```

Through the overlay below it's `pkgs.leech-app`. On NixOS it needs `hardware.graphics.enable`, as any Vulkan program does.

To build it yourself, `app/app.sh` makes `build/Leech.app` on a Mac (`--universal` for Intel too), and `app/linux.sh` makes the Linux archive in `build/`.

### The command

With [Homebrew](https://brew.sh):

```sh
brew install mineiro/tap/leech
```

With [Nix](https://nixos.org):

```sh
nix profile install github:mineiro/leech
```

On NixOS or with home-manager, add it to your flake's inputs:

```nix
inputs.leech.url = "github:mineiro/leech";
inputs.leech.inputs.nixpkgs.follows = "nixpkgs";
```

Then add `leech.overlays.default` to `nixpkgs.overlays`, and `pkgs.leech` to your packages.

Or download the archive for your system from the [latest release](https://github.com/mineiro/leech/releases/latest): `macos-arm64`, `macos-x86_64`, `linux-x86_64` or `linux-arm64`. The Linux ones are static, so they run on any distribution. With the [GitHub CLI](https://cli.github.com), on an Apple silicon Mac:

```sh
mkdir -p ~/.local/bin
gh release download -R mineiro/leech -p 'leech-macos-arm64.tar.gz' -O - | tar -xz -C ~/.local/bin leech
```

`~/.local/bin` has to be on your `PATH`.

Or build it with [Blood](https://github.com/anomalyco/blood) 0.0.25:

```sh
blood pkg fetch
blood build -o ~/.local/bin/leech
```

## The app

On the left are your build folders, by project. Tick the ones to let go of, or start from what Leech offers: what your computer rebuilds on its own, and what downloads again. Folders that may hold your work are marked **Needs a look**, and nothing ticks them but you.

On the right is **The change**, written like a diff: what is deleted for good, what goes to the Trash, and the command that brings each one back.

One press lets go, and Leech doesn't ask if you're sure. Instead you can take it back:

- What goes to the Trash moves at once. **Undo** or **Put back** returns it to where it was.
- What is deleted for good waits 8 seconds first. **Undo** keeps it all. After that, **Stop** keeps what hasn't been deleted yet.
- Closing the window keeps what is still waiting. Quitting with `⌘Q` (`Ctrl+Q` on Linux) finishes first, and Undo cancels that too.

**History** shows every clean-up. What went to the Trash since you opened Leech can be put back from there; anything older, from the Trash itself. **Left alone** lists what Leech found and won't offer: folders git tracks, folders that sync to other devices, and those you protected with **Never offer this**.

The first time, it offers a usual place for code that you have, such as `~/Code`, or lets you pick a folder. On Linux the picker is zenity or kdialog, whichever is installed. After that it opens the folder you chose last, kept in `~/Library/Application Support/Leech` on a Mac and `~/.config/leech` on Linux. A folder given on the command line is scanned that once.

It's light or dark as the system is, and follows it when it changes: on Linux, as GNOME's colour scheme or `GTK_THEME` says, else dark. `--light`, `--dark` or `LEECH_THEME=light` choose one.

Everything works from the keyboard. `⌘K` (`Ctrl+K`) finds any action or folder, and `?` shows all the keys. About Leech is in the app menu, or in Commands on Linux.

### Choose an icon

![Leech icons, left to right: Latch, Stopper, Bulb, Gauge and Classic](docs/icons.png)

Choose a character and a finish in **About Leech**. Leech starts with Latch and **Automatic**, which follows the desktop while Leech is open. Pick **Light**, **Dark**, **Blood · Cherry** or **Rose** to keep one finish. Your character rests while a successful cleanup result is on screen.

- **Mac:** Use **Leech → About Leech** or **Leech → Dock Icon**. Leech remembers both choices for the running Dock icon and sidebar. Finder keeps Latch.
- **Linux:** Choose **About Leech** in Commands. Leech saves the character and finish in your personal `io.github.mineiro.leech.desktop` entry under `$XDG_DATA_HOME/applications` (usually `~/.local/share/applications`). The launcher stays awake. Your desktop may take a moment to refresh.

## The command

```sh
leech ~/Code          # plain report
leech --tui ~/Code    # interactive
leech --xcode ~/Code  # also look in Xcode's DerivedData
leech --caches ~/Code # also list package caches
leech --delete ~/Code # delete what it finds, after asking
```

### In the terminal

`leech --tui` has everything the window has. Each folder is a block as big as the space it takes: red ones are deleted for good, hollow ones go to the Trash. In kitty and Ghostty it draws them in full resolution, over SSH too. In tmux and other terminals it uses characters. The mouse works too.

| Key | Does |
|---|---|
| arrows, `j` `k`, `g` `G` | move, first, last |
| `space` | tick a folder, or untick it |
| `t` | tick its whole project |
| `v` | mark a range, then `space` ticks it |
| `a` | tick everything shown, except what needs a look |
| `1` `2` `3` | add what your computer rebuilds, add what downloads again, show what needs a look |
| `tab` | by size, by age, or as a list with The change |
| `enter` | look inside a folder; `f` shows it in the Finder |
| `x` `X` | leave out one folder, or all that need a look |
| `D` | let go of what's ticked |
| `u` `U` | undo a clean-up or a tick, redo a tick |
| `S` | stop |
| `H` `L` `C` | History, Left alone, back to Clean up |
| `p` `P` | put back one folder, or all of them |
| `n` | never offer this folder, or offer it again |
| `/` | search |
| `s` `[` `]` | sort, and go through the filters |
| `c` | copy the delete commands |
| `o` `r` | scan another folder, or the same one again |
| `:` `?` | all commands, all keys |
| `q` | quit |

Letting go works as in the window: the Trash at once, 8 seconds before anything is deleted for good. If you quit in those seconds, the rest of them count down in the shell, where `ctrl-c` keeps the folders. `ctrl-c`, a closed terminal or a lost connection deletes nothing that was waiting. What is still ticked when you quit is printed as commands.

Search looks in names and paths, and takes `safe`, `review`, `ticked`, an age such as `>30d` and a size such as `<1gb`. `!` leaves a word out: `/safe !dist`, `enter`, `a` ticks every safe folder except `dist`.

`--still` turns off the animation, `--light` and `--dark` are for terminals that don't say which they are, and `--cells` draws with characters only. `--xcode` and `--caches` work here too.

### Delete

`leech --delete` shows what it would delete, grouped by where each folder goes, and asks before deleting anything.

- Folders that rebuild from what is on your machine, and haven't changed in the last day, are deleted for good.
- Folders that would need a download to come back, or changed in the last day, go to the Trash. That frees nothing until you empty it.
- Package caches are deleted for good, and `dist`, `zig-out`, `.build`, `DerivedData` and Terraform's folders go to the Trash. Both ask a second time: type the number of folders.
- Fifty folders or more ask a second time too, whatever they are.

`--permanent` deletes for good what would go to the Trash, and always asks twice. A folder on another disk from the Trash can only be deleted for good. `--yes` asks nothing and deletes only the first kind, listing what it left alone. Without a terminal and without `--yes`, nothing is deleted. `leech --help` lists every option.

### What it checks

This holds for the window, the terminal and `--delete`. When a package cache goes, the folders that rebuild from it need a download, so they go to the Trash. Just before deleting each folder, `leech` checks it again: it must be the same folder it found, still look like the same build folder, and still not be protected, synced or tracked by git. No program of yours may be using it either: a server running from `node_modules`, a shell inside the folder or a file open in it keeps it where it is, and `leech` names the program. Only rust-analyzer doesn't count, since it builds what it needs again. A folder that is deleted for good must also not have changed since the scan, unless it is a package cache: nothing in it may have come, gone or changed. A repo cloned into it with files newer than its index counts as having work in it. Folders that fail are left alone and listed. What is already in the Trash is never offered. Folders are deleted through directory handles, never following links. Each one is first moved aside under a hidden name, so whatever replaces it meanwhile isn't touched.

Every deletion is written to `~/Library/Logs/leech/deletions.log` on a Mac, or `$XDG_STATE_HOME/leech/deletions.log` on Linux, before and after. If the log can't be written, nothing is deleted. On Linux the Trash is the freedesktop.org one in `$XDG_DATA_HOME/Trash`, which file managers can restore from.

### Protect folders

List folders you never want offered in `~/.config/leech/protected`, one per line:

```
# signed releases
~/Code/pog/dist
~/Code/client-work
```

This also covers everything inside them, and any folder that contains one. Start each path with `/` or `~/`; `*` is not supported. `leech` won't scan if it can't read the list, and warns about paths that don't exist. In the window or the terminal, scan again after editing it. Simulator runtimes can't be protected.

### Simulator runtimes

On a Mac, `leech` can also list simulator runtimes:

```sh
xcrun simctl runtime list -j | leech --sim -

xcrun simctl runtime list -j > runtimes.json
leech --tui ~/Code --sim runtimes.json
```

## What it finds

| Folder | Next to | Risk |
|---|---|---|
| `target` | `Cargo.toml` or `pom.xml` | safe |
| `node_modules` | `package.json` | review |
| `.build` | `Package.swift` | review |
| `.next` | `package.json` | safe |
| `.nuxt`, `.output` | `nuxt.config.*` | safe |
| `.svelte-kit` | `svelte.config.*` | safe |
| `.astro` | `astro.config.*` | safe |
| `.angular` | `angular.json` | safe |
| `.parcel-cache` | `package.json` | safe |
| `dist` | `package.json` with a `build` script, in a git repo | review |
| `cache` in `.turbo` | `turbo.json` | safe |
| `build`, `.gradle` | `build.gradle`, `build.gradle.kts`, or for `.gradle` also `settings.gradle(.kts)` | safe |
| `Pods` | `Podfile` | review |
| `.dart_tool` | `pubspec.yaml` | safe |
| `obj` | `*.csproj`, `*.fsproj` or `*.vbproj` | safe |
| `bin` | `*.csproj`, `*.fsproj` or `*.vbproj` | review |
| `.venv`, `venv` | `pyproject.toml`, `uv.lock`, `Pipfile` or `requirements*.txt` | review |
| `.tox`, `.nox` | `tox.ini`, `noxfile.py` | review |
| `vendor` | `composer.json` and `composer.lock` | review |
| `.zig-cache`, `zig-cache` | `build.zig` | safe |
| `zig-out` | `build.zig` | review |
| `build` in `.lake` | `lakefile.lean` or `lakefile.toml` | safe |
| `dist-newstyle` | `cabal.project` or `*.cabal` | safe |
| `.stack-work` | `stack.yaml` | safe |
| `_build` | `mix.exs` | safe |
| `Library` | Unity's `Assets` and `ProjectSettings` | review |
| `DerivedData` | `*.xcodeproj` or `*.xcworkspace` | review |
| any folder with Cargo's or SwiftPM's `CACHEDIR.TAG` in it | | review |
| `providers` and `modules` in `.terraform` | `*.tf` or `*.tofu` | review |
| each folder in Xcode's `DerivedData` | | review |
| package caches | | review |

Folders holding files that git tracks, or a git repo of their own, are left out and counted. So are folders in a repo whose index `leech` can't read. Package managers clone repos into `.build`, `DerivedData`, Terraform's `modules` and package caches, so a repo inside those doesn't count.

Folders that sync to other devices aren't searched, because deleting a build folder there deletes it on every device, and reading one can download files kept only online. These are iCloud Drive, `~/Library/CloudStorage` (Dropbox, Google Drive, OneDrive and others on recent macOS), Desktop and Documents when they're in iCloud, and the Dropbox, OneDrive, Google Drive, Box, MEGA, Nextcloud and pCloud folders in your home folder. `leech` lists each one it skipped.

The rest of `.terraform` is never listed, because it records which backend and workspace you use. The rest of `.turbo` can hold your remote cache settings.

Lean's dependencies each have a build of their own in `.lake/packages`, and those are listed too. Mathlib's is several gigabytes; `lake exe cache get` downloads it again faster than `lake build` makes it.

Cargo and SwiftPM tag their build folders with a `CACHEDIR.TAG` file, which finds them under other names, such as one set by `CARGO_TARGET_DIR` or `--scratch-path`. pytest, mypy, ruff, uv and ccache write that tag too, and are ignored.

`dist` and `zig-out` can hold packaged releases as well as build output, so look inside before deleting them. It isn't listed outside a git repo or under `vendor`, where it may have been downloaded that way.

Terraform providers that are only links into a shared cache aren't listed either, since deleting them frees nothing.

`DerivedData` is only searched with `--xcode`, or when it is inside the folder you scan. Quit Xcode before deleting from it.

`--caches` lists these if they exist:

- Cargo's `registry` and `git`, and Gradle's `caches`
- `~/.npm/_cacache` and `~/.npm/_npx`
- `~/.bun/install/cache` and `~/.yarn/berry/cache`
- each version in `~/Library/pnpm/store`, unless projects run straight from it
- `~/.cache/uv`, `~/Library/Caches/pip` and `~/Library/Caches/Homebrew`

Only `CARGO_HOME` and `GRADLE_USER_HOME` are followed. Other caches you have moved are not found.

`safe` folders rebuild from sources cached on your machine. `review` ones may need the network, come back with different versions, or hold files no build makes. A `safe` folder becomes `review` when:

- what it rebuilds from is missing: Cargo's, Gradle's, Maven's, NuGet's, Dart's, Cabal's or Stack's downloads, Mix's `deps`, or for JavaScript builds a `node_modules` in a folder above;
- it holds a packaged app or installer (`.apk`, `.aab`, `.ipa`, `.dmg`, `.pkg` or `.nupkg`), which may be a release;
- it holds the secret key of a Solana program (`*-keypair.json`), which can't be made again;
- you delete the package cache it rebuilds from in the same go.

.NET projects copy files of their own into `bin`, so it is always `review`. A folder found only by its `CACHEDIR.TAG` is too, since no manifest beside it says what it holds.

Sizes are file lengths. Hard links are counted once, but sparse files and APFS clones are overcounted, so deleting can free less than shown.

Age is the time since the newest file in the folder, or the folder itself, was modified. Finder's `.DS_Store` files don't count. Simulator runtimes have no age.

## Code

| Path | Holds |
|---|---|
| `main.blood` | command line |
| `rules.blood` | which folders count, and their risk |
| `caches.blood` | where package caches are |
| `disk.blood` | reading files, which cannot write or delete |
| `reap.blood` | the only file access that changes anything |
| `delete.blood` | how much to ask, checking again, the Trash and the log |
| `ask.blood` | `--delete` |
| `guard.blood` | the protected list |
| `sync.blood` | which folders sync to other devices |
| `git.blood` | which files git tracks |
| `scan.blood` | the disk scan |
| `ahead.blood` | reading folders on four threads |
| `sim.blood` | simulator runtimes |
| `exact.blood` | moving or removing one exact folder, through handles (`native/exact.c`) |
| `change/` | what the window and the terminal share: ticks, The change, undo, the 8 seconds, history |
| `tui/` | the terminal version |
| `app/` | the app, a package of its own: the window, About, and the system's Finder and folder picker (`app/native/`) |

## Develop

Checks run on your machine before anything reaches GitHub. Turn the hooks on once per clone; they need [mise](https://mise.jdx.dev):

```sh
mise install
git config core.hooksPath .githooks
```

| Script | Does |
|---|---|
| `scripts/check.sh` | checks, tests and lints the code; runs before each push |
| `scripts/tty_test.py` | tries the terminal version in a made-up home: undo, `ctrl-c`, and putting the terminal back: `tty_test.py ./leech` |
| `scripts/audit.sh` | looks for secrets and workflow mistakes; runs before each push |
| `scripts/package.sh` | builds a release archive in `build/`, such as `package.sh macos-arm64` |
| `scripts/release.sh` | releases a version, optionally with a name: `scripts/release.sh 0.2.0 "Meet Latch"` |
| `scripts/sign.sh` | signs `build/Leech.app` and has Apple notarize it; GitHub runs it |
| `scripts/try.sh` | tries a signed app the way a new Mac would; GitHub runs it |
| `scripts/publish.sh` | points the Nix flake, the Homebrew formula and the cask at the new release |
| `scripts/install-wgpu.sh` | installs wgpu-native, pinned by hash, for building the app on Linux |
| `scripts/linux-app.sh` | builds the app's archive on Linux, as a release does, and checks it |
| `app/app.sh` | builds `build/Leech.app` on a Mac |
| `app/linux.sh` | builds the app's archive on Linux |
| `app/native/picker_test.sh` | tests the Linux folder picker; `check.sh` runs it |
| `design/social/render.sh` | renders GitHub's social preview |
| `design/readme/render.sh` | renders the app's pictures above, from a made-up `~/Code` |

To release from a clean `main`, run `scripts/release.sh 0.2.0`. For a named release, run `scripts/release.sh 0.2.0 "Meet Latch"`. GitHub displays **v0.2.0 — Meet Latch**. The tag stays `v0.2.0` either way.

The script raises the version of the command and the app, checks and builds everything here, and pushes the tag. GitHub then builds the command for each system, and the app for both kinds of Mac and both kinds of Linux machine. A job that runs none of the built code signs the Mac app and has Apple notarize it, and others try it on macOS 15, on Apple silicon and Intel, and on macOS 26. The release is published with attestations, and the script then points Homebrew and Nix at it. If it stops halfway, `scripts/publish.sh` finishes the job. GitHub also checks each push to `main` and each pull request on Linux; the audit runs only on your machine.

## Contribute

Issues are welcome: bugs, folders leech should find, and ideas. Pull requests aren't accepted, so describe the change in an issue instead. Report security problems privately, as [SECURITY.md](SECURITY.md) explains.

## License

[MIT](LICENSE). The command and the app also contain parts of Blood, under the licenses in [`licenses/blood`](licenses/blood), and the Linux app contains wgpu-native, under those in [`licenses/wgpu-native`](licenses/wgpu-native).
