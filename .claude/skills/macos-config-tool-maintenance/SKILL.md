---
name: macos-config-tool-maintenance
description: "Use when adding, updating, removing, or validating tools in a macOS reinstall configuration repo. Handles Homebrew formulae, Homebrew casks, npm global packages, dotnet tools, VS Code/Cursor settings, shell bin scripts, manual downloads, the mac CLI and lib/ engine, declarative per-tool folders under tools/<tool>/ (tool.zsh, Brewfile, links, bin/), linked configuration, and idempotent reinstall workflows."
argument-hint: "Tool name or change to apply"
user-invocable: true
---

# macOS Config Tool Maintenance

Use this skill to maintain a personal macOS reinstall repository that installs tools, links configuration, and prepares a machine after a clean setup.

## Outcome

Produce a small, reviewable repo change that adds, updates, removes, or validates a tool while preserving the reinstall contract: the repo should be safe to run repeatedly, easy to inspect later, and clear about where each tool is installed or configured.

## Start Here

1. Identify the requested tool change and the source of truth for that tool.
2. Inspect the nearest existing script or config before editing.
3. Make the smallest change that keeps the repository structure consistent.
4. Run the cheapest non-install validation command that can disconfirm the change.
5. Summarize what changed, how it was validated, and any manual follow-up.

## Target Repo Map

- `install.sh`: bootstrap only (Xcode CLT, Homebrew, gum), then `exec ./mac install`.
- `mac`: the CLI (`install`, `status`, `list`, `cleanup`, `add`, `doctor`). Tools are discovered automatically; never register a tool anywhere else.
- `lib/`: shared engine (`ui.zsh`, `tools.zsh`, `steps.zsh`, `commands.zsh`). Change it only for behavior every tool needs.
- `tools/<tool>/tool.zsh`: `DESC`, `CATEGORY`, `DEPENDS=(...)`, optional `prepare()` (before packages) and `setup()` (after) hooks. Keep the top level side-effect free: it is sourced to read metadata.
- `tools/<tool>/Brewfile`: `tap`, `brew`, `cask` and `vscode` entries, one per line, with a trailing `# Label` shown in the picker.
- `tools/<tool>/links`: `source -> target` lines; source relative to the tool folder (or absolute), target may start with `~`.
- `tools/<tool>/config/`: files referenced by `links`.
- `tools/<tool>/bin/`: commands, auto-linked into `~/.local/bin`.

## Classification

- Homebrew formula, cask, tap or VS Code extension: a line in the owning tool's `Brewfile`. A new app gets its own `tools/<app>/` with `tool.zsh` + `Brewfile` (`mac add <app>` scaffolds it).
- Configuration file: put it in `tools/<tool>/config/` and add a `links` line.
- Helper command: drop it in `tools/<tool>/bin/`.
- Anything else (vendor installer, npm global, dotnet tool, defaults write): a `step` in `setup()`:
  `step "<label>" --unless <check command...> -- <command...>`. Put multi-command logic in small functions in `tool.zsh`; the check must be read-only.
- Ordering between tools: declare `DEPENDS=(other-tool)`, never rely on alphabetical order.
- Removing a tool or package: delete it from the repo; `mac cleanup` uninstalls what is no longer declared.

## Procedure

1. Search for the tool name and related command names with `rg`.
2. Read the owning `tools/<tool>/` folder and a similar tool for idiom.
3. Prefer declarative files (`Brewfile`, `links`, `bin/`) over hooks; use hooks only when no file format fits.
4. Keep each package declared by exactly one tool.
5. Keep names consistent with the executable or app users know.
6. Update README only when setup assumptions or manual steps change.
7. Validate.

## Validation

Never run install or setup scripts from this repository while implementing, updating, or validating a tool. This includes `install.sh` and `mac install` without `--dry-run`. Validate by inspection, parsing, and metadata checks only.

Prefer validation in this order:

1. Run `./mac doctor` (add `--online` to check package names with `brew info`). `./mac status` and `./mac install --dry-run <tool>` only evaluate read-only checks and are safe.
2. Use `brew info <formula-or-cask>`, `npm view <package>`, or similar metadata commands when validating availability without installing.
3. Use `command -v <existing-command>` only to inspect already-installed local commands, never to trigger installation.
4. Use `git diff --check` to catch whitespace errors.
5. Use `git diff` as a final review when no executable check is safe.

Do not run destructive setup commands, install commands, setup commands, or reinstall the machine environment, even if they look idempotent. If runtime validation would require executing an install script, stop at static validation and explain that policy in the final response.

## Decision Points

Ask a question only when the answer changes the repository design:

- Should this be installed for every fresh macOS setup, or is it optional/manual?
- Is this a CLI, GUI app, runtime, editor config, or helper script?
- Should the repo manage just installation, or also configuration and defaults?
- Does the tool require credentials, licenses, GUI approval, or a manual login?
- Is this its own tool folder, or part of an existing tool family folder?
- Does this tool depend on another one (DEPENDS)?

If the answer is obvious from nearby repo patterns, proceed without asking.

## Quality Criteria

A completed change should satisfy these checks:

- The tool has one clear source of truth in the repo.
- The install path is consistent with adjacent tools.
- Re-running safety has been checked by code inspection, not by executing the install script.
- The validation command is documented in the final response.
- Manual steps are called out only when automation is not practical.
- No unrelated formatting or reorganization is included.

## Final Response

When finished, report:

- What tool behavior changed.
- Which file or files were updated.
- What validation ran and whether it passed.
- Any remaining manual step or decision.
