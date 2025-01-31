# Idempotent steps and the tool runner.
#
# MAC_MODE is "plan" (only evaluate checks) or "install" (run what is missing).
# Every step appends "tool<TAB>result<TAB>label" to MAC_RESULTS, where result is
# ok (already done), pending (would run), done or failed.

MAC_MODE="plan"
typeset -gA INSTALLED MAC_EXCLUDED MAC_SKIPPED

# Runs one idempotent step:
#   step <label> [--unless <check command...>] -- <command...>
# When the check succeeds the step is already done and the command is not run.
# Steps listed in MAC_SKIPPED ("tool:label", unticked in a picker) are ignored.
step() {
  local label="$1"; shift
  (( ${+MAC_SKIPPED[$TOOL:$label]} )) && return 0
  local -a check
  if [[ "$1" == --unless ]]; then
    shift
    while (( $# )) && [[ "$1" != -- ]]; do check+=("$1"); shift; done
  fi
  [[ "$1" == -- ]] && shift

  if (( $#check )) && "${check[@]}" >/dev/null 2>&1 </dev/null; then
    _step_report ok "$label"
    return 0
  fi

  if [[ "$MAC_MODE" == plan ]]; then
    _step_report pending "$label"
    return 0
  fi

  setopt localoptions localtraps
  local output pid exit_code
  output="$(mktemp)"
  ( "$@" ) >"$output" 2>&1 </dev/null &
  pid=$!
  trap "kill $pid 2>/dev/null; exit 130" INT TERM
  gum spin --spinner minidot --title "$label" -- zsh -c "while kill -0 $pid 2>/dev/null; do sleep 0.1; done"
  wait $pid
  exit_code=$?

  {
    print -r -- "[$(date '+%F %T')] $TOOL › $label (exit $exit_code)"
    cat "$output"
    print
  } >>"$MAC_LOG"

  if (( exit_code == 0 )); then
    _step_report done "$label"
  else
    _step_report failed "$label"
    tail -n 5 "$output" | sed 's/^/      /' | gum style --foreground $UI_MUTED
  fi
  rm -f "$output"
  return $exit_code
}

# Runs a command (shell functions included) in the background behind a spinner.
spin_call() {
  local title="$1" pid; shift
  ( "$@" ) >/dev/null 2>&1 </dev/null &
  pid=$!
  gum spin --spinner minidot --title "$title" -- zsh -c "while kill -0 $pid 2>/dev/null; do sleep 0.1; done"
  wait $pid
}

_step_report() {
  local result="$1" label="$2"
  print -r -- "$TOOL"$'\t'"$result"$'\t'"$label" >>"$MAC_RESULTS"
  [[ -n "$MAC_QUIET" ]] && return
  case "$result" in
    ok)      gum style --foreground $UI_MUTED -- "  · $label" ;;
    pending) gum style --foreground $UI_ACCENT -- "  + $label" ;;
    done)    gum style --foreground $UI_OK -- "  ✓ $label" ;;
    failed)  gum style --foreground $UI_ERR -- "  ✗ $label" ;;
  esac
}

# --- packages ---------------------------------------------------------------

# Caches what Homebrew already has so checks don't call brew once per package.
installed_refresh() {
  INSTALLED=()
  local name
  for name in ${(f)"$(brew list --formula -1 2>/dev/null)"}; do INSTALLED[brew:$name]=1; done
  for name in ${(f)"$(brew list --cask -1 2>/dev/null)"}; do INSTALLED[cask:$name]=1; done
  for name in ${(f)"$(brew tap 2>/dev/null)"}; do INSTALLED[tap:$name]=1; done
}

# VS Code extensions are loaded lazily: the code CLI may only appear mid-run.
_installed_vscode_refresh() {
  local name
  (( ${+commands[code]} )) || return
  for name in ${(f)"$(code --list-extensions 2>/dev/null)"}; do INSTALLED[vscode:${(L)name}]=1; done
  INSTALLED[vscode:]=1
}

package_installed() {
  local type="$1" name="$2"
  case "$type" in
    brew|cask) (( ${+INSTALLED[$type:${name:t}]} )) ;;
    tap)       (( ${+INSTALLED[tap:$name]} )) ;;
    vscode)
      (( ${+INSTALLED[vscode:]} )) || _installed_vscode_refresh
      (( ${+INSTALLED[vscode:${(L)name}]} )) ;;
  esac
}

brewfile_install() {
  print -r -- "$1" | brew bundle --file=-
}

# --- links ------------------------------------------------------------------

is_linked() {
  [[ -L "$2" && "$(readlink -- "$2")" == "$1" ]]
}

# Symlinks target to source, moving an existing real file aside first.
link_file() {
  local src="$1" dst="$2"
  mkdir -p -- "${dst:h}"
  if [[ -e "$dst" && ! -L "$dst" ]]; then
    mv -- "$dst" "$dst.backup.$(date +%Y%m%d%H%M%S)"
  fi
  ln -sfn -- "$src" "$dst"
}

is_bin_linked() {
  [[ -x "$1" ]] && is_linked "$1" "$2"
}

link_bin() {
  chmod +x "$1" && link_file "$1" "$2"
}

# --- runner -----------------------------------------------------------------

# Installs (or plans) one tool: prepare hook, packages, links, bin commands, setup hook.
# Runs in a subshell so tool definitions never leak into each other.
tool_run() {
  local tool="$1" type name label line src dst
  (
    tool_load "$tool"
    [[ -z "$MAC_QUIET" ]] && ui_title "$tool · $DESC"

    (( ${+functions[prepare]} )) && prepare

    for type name label line in ${(f)"$(tool_packages "$tool" | tr '\t' '\n')"}; do
      (( ${+MAC_EXCLUDED[$tool/$name]} )) && continue
      step "$label" --unless package_installed "$type" "$name" -- brewfile_install "$line"
    done

    for src dst in ${(f)"$(tool_links "$tool" | tr '\t' '\n')"}; do
      step "link ${dst/#$HOME/~}" --unless is_linked "$src" "$dst" -- link_file "$src" "$dst"
    done

    for src in ${(f)"$(tool_bins "$tool")"}; do
      step "command ${src:t}" --unless is_bin_linked "$src" "$BIN_TARGET_DIR/${src:t}" -- link_bin "$src" "$BIN_TARGET_DIR/${src:t}"
    done

    (( ${+functions[setup]} )) && setup
    return 0
  )
}

# Updates (or plans the update of) one tool through its update() hook.
tool_update() {
  (
    tool_load "$1"
    (( ${+functions[update]} )) || return 0
    [[ -z "$MAC_QUIET" ]] && ui_title "$1 · update"
    update
    return 0
  )
}

# --- homebrew updates -------------------------------------------------------

# Writes "type<TAB>name<TAB>installed<TAB>latest" for every outdated, unpinned
# formula and cask into the MAC_BREW_OUTDATED file. Auto-updating casks are included,
# casks with "version :latest" are not (they would always look outdated).
brew_outdated_refresh() {
  brew outdated --json=v2 --greedy-auto-updates 2>/dev/null | jq -r '
    (.formulae[] | select(.pinned | not) | ["formula", .name, (.installed_versions | last), .current_version]),
    (.casks[] | ["cask", .name, (.installed_versions | last | sub(",.*"; "")), (.current_version | sub(",.*"; ""))])
    | @tsv' >"$MAC_BREW_OUTDATED"
}

# The update hook of the built-in "homebrew" target.
brew_update_run() {
  local TOOL=homebrew type name from to
  [[ -z "$MAC_QUIET" ]] && ui_title "homebrew · update"
  while IFS=$'\t' read -r type name from to; do
    step "$(brew_update_label "$name" "$from" "$to")" -- brew upgrade "--$type" "$name"
  done <"$MAC_BREW_OUTDATED"
}

brew_update_label() {
  print -r -- "$1 $2 → $3"
}

# Succeeds when at least one outdated cask is still selected for update.
brew_casks_selected() {
  local type name from to
  while IFS=$'\t' read -r type name from to; do
    [[ "$type" == cask ]] || continue
    (( ${+MAC_SKIPPED[homebrew:$(brew_update_label "$name" "$from" "$to")]} )) || return 0
  done <"$MAC_BREW_OUTDATED"
  return 1
}
