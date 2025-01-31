# personal.config.macos

My macOS setup: every tool I install after resetting a Mac, with its configuration.

## Fresh Mac

```sh
git clone https://github.com/lnans/personal.config.macos.git ~/git/perso/personal.config.macos
cd ~/git/perso/personal.config.macos
./install.sh
```

`install.sh` installs the Xcode command line tools, Homebrew and gum, then runs `mac install`:
a picker lists every tool (all checked), you can untick tools or individual packages, review
the plan, and confirm. After the first run `mac` is linked into `~/.local/bin`.

## The `mac` command

| Command                   | What it does                                                                                                                                                                                                                     |
| ------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `mac install [tools...]`  | Picker → plan → install what is missing. `--all` skips the picker, `--yes` skips prompts, `--dry-run` stops after the plan                                                                                                       |
| `mac update [targets...]` | Updates outdated Homebrew formulae and casks, then runs each tool's `update()` hook (Node LTS + npm/yarn, .NET LTS + STS SDKs and global tools). One picker lists every update; `--yes` applies all, `--dry-run` only lists them |
| `mac status`              | Table of every tool: fully installed or what is missing                                                                                                                                                                          |
| `mac list`                | Tools with category, package count and dependencies                                                                                                                                                                              |
| `mac cleanup`             | Lists Homebrew formulae, casks, taps, VS Code extensions and `~/.local/bin` links that no tool declares, and uninstalls the ones you select                                                                                      |
| `mac dock [--dry-run]`   | Pick what to change, then: the Dock apps (installed casks of this repo, current ones first; replaces every app in the Dock in the listed order), icon size, auto-hide, minimize effect (genie/scale), suggested and recent apps. Each prompt starts on the current value |
| `mac add [tool]`          | Scaffolds `tools/<tool>/` (asks for description, category, formulae, casks)                                                                                                                                                      |
| `mac doctor [--online]`   | Validates the repo: syntax, Brewfiles, links, dependencies, duplicates (`--online` checks names with `brew info`)                                                                                                                |

Everything is idempotent: running `mac install` again only does what is missing.
Logs go to `~/Library/Logs/mac-setup/`.

## Layout

```
install.sh            bootstrap (CLT, Homebrew, gum) → mac install
mac                   the CLI
lib/                  engine: ui, tool discovery, steps, commands
templates/tool.zsh    used by mac add
tools/<tool>/
  tool.zsh            DESC, CATEGORY, DEPENDS + optional prepare()/setup()/update() hooks
  Brewfile            tap / brew / cask / vscode entries ("# comment" = label in the UI)
  links               "config/file -> ~/target" symlinks (existing files are backed up)
  config/             files referenced by links
  bin/                commands, each linked into ~/.local/bin
```

## Common changes

- **Add a tool:** `mac add <tool>`, or create `tools/<tool>/tool.zsh` and a `Brewfile`.
- **Add a package to a tool:** add a line to its `Brewfile`, e.g. `cask "obsidian"  # Obsidian`.
- **Remove a tool or package:** delete it from the repo, then run `mac cleanup` to uninstall it.
- **Link a config file:** put it in `tools/<tool>/config/` and add `config/<file> -> ~/<target>` to `links`.
- **Anything else:** add a `step` in the tool's `setup()` hook:

  ```zsh
  setup() {
    step "Node LTS" --unless with_nvm node_lts_installed -- with_nvm nvm install --lts
  }
  ```

  The `--unless` check decides whether the step is already done, so keep it side-effect free.

- **Keep something up to date:** add an `update()` hook with the same `step` calls; `mac update`
  runs it after Homebrew. The check should answer "already on the latest version?".

Run `mac doctor` after editing.

## Testing in a macOS VM (tart)

Before relying on a change for a real reset, run the whole setup on a throwaway macOS VM
with [tart](https://tart.run). `mac doctor`, `mac status` and `mac install --dry-run` are
safe on the host; a real install should only run in the VM.

### One-time: a clean base VM

```sh
brew install cirruslabs/cli/tart

# Vanilla images are a fresh macOS: no Homebrew, no Xcode tools. User/password: admin/admin.
# Pick the newest macOS from https://github.com/cirruslabs/macos-image-templates
tart clone ghcr.io/cirruslabs/macos-tahoe-vanilla:latest mac-clean

# A full install (Android Studio, Rider, VS Code…) needs more than the default disk.
tart set mac-clean --cpu 4 --memory 8192 --disk-size 120
```

`--disk-size` only grows the virtual disk; macOS inside still sees its original ~45 GB
partition. Grow it once, in the base VM, from recovery mode
([tart FAQ](https://tart.run/faq/#disk-resizing)):

1. `tart run mac-clean --recovery`, choose **Options**, then open **Utilities › Terminal**.
2. Check the identifiers with `diskutil list physical`: the system container is usually
   `disk0s2`, the recovery container `disk0s3`, followed by the new free space.
3. Remove the recovery partition (it sits between the system and the free space), repair the
   partition table, and grow the system container into all the free space:

   ```sh
   diskutil eraseVolume free free disk0s3
   yes | diskutil repairDisk disk0
   diskutil apfs resizeContainer disk0s2 0
   ```

4. Shut down, boot normally once (`tart run mac-clean`) and check that
   **About This Mac › Storage** shows ~120 GB, then shut down again.

Apart from this one-time resize, never run anything in `mac-clean`: it is the "freshly reset
Mac" you clone from. Clones made before the resize keep the small partition, so delete them.

### Each test run

```sh
# 1. Clone the base (copy-on-write, takes seconds and almost no disk)
tart clone mac-clean mac-test

# 2. Boot it with this repo shared read-only (mounted at /Volumes/My Shared Files/config)
tart run mac-test --dir="config:${PWD}:ro" &   # braces matter: in zsh $PWD:r strips ".macos"

# 3. SSH in once it has booted (password: admin). -t keeps gum interactive.
ssh -t admin@$(tart ip mac-test --wait 120)
```

Inside the VM, copy the repo to its real location (config files are symlinked to that path,
and the share is read-only), then run the bootstrap like on a new Mac:

```sh
mkdir -p ~/git/perso
cp -R "/Volumes/My Shared Files/config/git/perso/personal.config.macos" ~/git/perso/personal.config.macos
cd ~/git/perso/personal.config.macos
./install.sh
```

This tests your working copy, uncommitted changes included. To test what is really on
GitHub, `git clone` it inside the VM instead.

On a vanilla image `install.sh` first opens the Xcode command line tools dialog: accept it in
the VM window, wait for it to finish, then run `./install.sh` again. The sudo password is `admin`.

### What to check

| Check                           | Expected                                                                   |
| ------------------------------- | -------------------------------------------------------------------------- |
| End of `./install.sh`           | Summary table with no failures (otherwise see `~/Library/Logs/mac-setup/`) |
| `mac status`                    | Every tool `✓ installed`                                                   |
| `mac install --all --yes` again | `Everything is already installed` (proves idempotency)                     |
| `mac cleanup`                   | `Everything installed is declared by a tool`                               |
| New zsh session (`exec zsh -l`) | Prompt, aliases and PATH work; `mac` resolves from `~/.local/bin`          |

To test a single tool, run `mac install <tool>` in a fresh clone instead of the full install.
Its dependencies are installed too, which also checks that `DEPENDS` is complete.

### Tear down

```sh
tart stop mac-test
tart delete mac-test
```

Start the next run from step 1. Every test begins from the same untouched `mac-clean`.
