# arcanumruna/tap

Homebrew formulae and a Scoop manifest for the Arcanum command-line tools, installed from the public
release assets of this repository.

| Tool | What it is | Platforms |
|---|---|---|
| `arcanum` | Platform CLI for Arcanum: auth, projects, config and services | macOS, Linux, Windows (Scoop) |
| `rune` | Command-line client for Rune: QL console, schemas, catalog and security | macOS, Linux |

## Install (macOS and Linux)

```sh
brew install arcanumruna/tap/arcanum
brew install arcanumruna/tap/rune
```

Upgrade and uninstall:

```sh
brew update && brew upgrade arcanumruna/tap/arcanum arcanumruna/tap/rune
brew uninstall arcanumruna/tap/arcanum arcanumruna/tap/rune
```

homebrew-core has an unrelated `rune` formula: always use the full name `arcanumruna/tap/rune`, and uninstall
the core one first if you have it (both install a `rune` binary).

Requirements:

- macOS 13.3 or later.
- Linux: glibc 2.35 (Ubuntu 22.04, Debian 12) or newer; `rune` also needs `libuuid1` (present on standard
  installs; `apt install libuuid1` on minimal images).

## Install (Windows)

Not yet tested on Windows.

```powershell
scoop bucket add arcanum https://github.com/arcanumruna/homebrew-tap
scoop install arcanum/arcanum
```

Windows and `rune`: use WSL2 (Ubuntu 22.04 or later) and the Linux install inside it.

## Manual download

Every release (`arcanum-v<version>`, `rune-v<version>`) lists its archives
(`<tool>-<version>-<os>-<arch>.tar.gz`, `.zip` on Windows) and a `SHA256SUMS` file under
[Releases](https://github.com/arcanumruna/homebrew-tap/releases). Download the archive and `SHA256SUMS` into one directory and verify:

```sh
shasum -a 256 -c --ignore-missing SHA256SUMS
```

## Maintainers

`scripts/publish.sh publish <arcanum|rune> <version> <dist-dir>` turns a directory of release archives plus
`SHA256SUMS` into a GitHub Release of this repository and regenerates the formula (and the Scoop manifest),
then commits and pushes them. `scripts/publish.sh rerender <arcanum|rune> <version> <dist-dir>` regenerates
the files of an already published release without touching it. A published release is never overwritten.
`scripts/test-publish.sh` runs the tests (no network).

CI publishing: the CLI release pipelines (Woodpecker) clone this repository and run
`scripts/ci-publish.sh <arcanum|rune> <version> <dist-dir>` with the release token (Woodpecker global secret `release_token`, contents write on this repo) in `GH_TOKEN`. It installs a pinned
`gh` if missing, takes the commit identity from the token's user, authenticates git through environment only (the header is scoped to github.com), and
calls `publish.sh publish` with `PUBLISH_TRAILER` empty (no commit trailer). `PUBLISH_TRAILER` unset keeps the
default trailer; any other value is written as the trailer line.

If another release pushes to `main` between the check and the push (the arcanum and rune pipelines may run at the
same time), `publish.sh` replays its one commit on top of the new `main` and pushes once more, but only if the managed
files still render exactly as intended. Otherwise it leaves the release as a draft and a rerun resumes it.

Releases named `rune-cli-vX.Y.Z` are drafts made by the rune CLI release process to stage the macOS archive; they are
not published by `publish.sh` (which uses `rune-vX.Y.Z`) and are deleted by the pipeline after a successful publish.
