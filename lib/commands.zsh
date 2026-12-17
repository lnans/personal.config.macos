# mac subcommands.

cmd_help() {
  ui_banner "mac · macOS setup"
  cat <<'EOF'
Usage: mac <command> [options]

Commands:
  install [tools...]   Pick tools, review the plan, install what is missing (default)
      -a, --all          Select every tool, no picker
      -y, --yes          Don't ask for confirmation
      -n, --dry-run      Show the plan and stop
  update [targets...]  Update Homebrew packages and runtimes (Node LTS, .NET LTS + STS…)
      -y, --yes          Update everything, no picker or confirmation
      -n, --dry-run      Show what is outdated and stop
  status               Show which tools are fully installed and what is missing
  list                 List every tool with its category and dependencies
  cleanup              Find packages and commands no tool declares, offer to remove them
  dock                 Set the Dock apps (replacing the current ones), icon size, auto-hide,
                       minimize effect and suggested apps
      -n, --dry-run      Show the changes and stop
  add [tool]           Scaffold a new tools/<tool>/ folder
  doctor [--online]    Validate the repo (syntax, Brewfiles, links, dependencies)
  help                 Show this help

Logs are written to ~/Library/Logs/mac-setup/.
EOF
}

_new_log() {
  mkdir -p "$MAC_LOG_DIR"
  MAC_LOG="$MAC_LOG_DIR/$(date +%Y%m%d-%H%M%S)-$1.log"
  : >"$MAC_LOG"
}

# Evaluates every check of the given tools without running anything.
_plan() {
  MAC_RESULTS="$(mktemp)"
  spin_call "Checking what is already installed" _plan_run "$@"
}

_plan_run() {
  local tool
  MAC_MODE=plan MAC_QUIET=1
  installed_refresh
  for tool in "$@"; do
    tool_run "$tool"
  done
}

_results() {
  awk -F'\t' -v tool="$1" -v result="$2" '$1 == tool && $2 == result { print $3 }' "$MAC_RESULTS"
}

_count() {
  awk -F'\t' -v tool="$1" -v result="$2" '$1 == tool && $2 == result { n++ } END { print n + 0 }' "$MAC_RESULTS"
}

# _print_plan <verb> <tools...>, verb being "install" or "update".
_print_plan() {
  local verb="$1" tool label total=0
  shift
  local -a pending
  for tool in "$@"; do
    pending=(${(f)"$(_results "$tool" pending)"})
    if (( $#pending == 0 )); then
      ui_muted "  ✓ $tool  up to date"
      continue
    fi
    (( total += $#pending ))
    gum style --foreground $UI_ACCENT --bold -- "  $tool  $(_count "$tool" ok) up to date · $#pending to $verb"
    for label in ${pending[1,8]}; do
      ui_muted "      + $label"
    done
    (( $#pending > 8 )) && ui_muted "      … and $(( $#pending - 8 )) more"
  done
  PLAN_TOTAL=$total
}

_pick_tools() {
  local tool
  local -a options
  for tool in $(tools_by_category); do
    options+=("$(printf '%-10s %-15s %s' "${TOOL_CATEGORY[$tool]}" "$tool" "${TOOL_DESC[$tool]}")|$tool")
  done
  gum choose --no-limit --selected='*' --label-delimiter='|' --height=$(( $#options + 2 )) \
    --header "Tools to install (space toggles, enter confirms)" -- "${options[@]}"
}

# Lets the user drop individual packages from tools, stored in MAC_EXCLUDED.
_customize_packages() {
  local tool type name label line
  local -a candidates options kept
  for tool in "$@"; do
    (( $(tool_packages "$tool" | wc -l) > 1 )) && candidates+=("$tool")
  done
  (( $#candidates )) || return 0
  gum confirm --default=false "Customize packages inside some tools?" || return 0

  for tool in $(gum choose --no-limit --header "Tools to customize" -- "${candidates[@]}"); do
    options=()
    for type name label line in ${(f)"$(tool_packages "$tool" | tr '\t' '\n')"}; do
      options+=("$label ($type)|$name")
    done
    kept=(${(f)"$(gum choose --no-limit --selected='*' --label-delimiter='|' --height=$(( $#options + 2 )) \
      --header "$tool: packages to install" -- "${options[@]}")"}) || exit 130
    for name in ${options#*|}; do
      (( ${kept[(Ie)$name]} )) || MAC_EXCLUDED[$tool/$name]=1
    done
  done
}

_start_sudo_keepalive() {
  sudo -v || ui_die "sudo is required to install casks"
  ( while kill -0 $$ 2>/dev/null; do sudo -n -v; sleep 60; done ) 2>/dev/null &
  SUDO_KEEPALIVE_PID=$!
}

cmd_install() {
  local all=0 yes=0 dry_run=0 tool
  local -a selected resolved
  while (( $# )); do
    case "$1" in
      -a|--all) all=1 ;;
      -y|--yes) yes=1 ;;
      -n|--dry-run) dry_run=1 ;;
      -*) ui_die "unknown option $1" ;;
      *) selected+=("$1") ;;
    esac
    shift
  done

  ui_banner "mac · install"
  tools_load_meta

  for tool in $selected; do
    tool_exists "$tool" || ui_die "unknown tool '$tool' (see: mac list)"
  done
  if (( ! $#selected )); then
    if (( all )); then
      selected=($(tools_by_category))
    else
      selected=(${(f)"$(_pick_tools)"}) || exit 130
    fi
  fi
  (( $#selected )) || { ui_muted "Nothing selected."; return 0 }

  resolved=($(tools_resolve $selected))
  for tool in ${resolved:|selected}; do
    ui_warn "+ $tool (required by a selected tool)"
  done

  (( all || yes )) || _customize_packages $resolved

  _plan $resolved
  ui_title "Plan"
  _print_plan install $resolved
  print

  if (( PLAN_TOTAL == 0 )); then
    ui_ok "✓ Everything is already installed."
    return 0
  fi
  (( dry_run )) && { ui_muted "Dry run: nothing was changed."; return 0 }
  (( yes )) || gum confirm "Install $PLAN_TOTAL items?" || return 0

  _start_sudo_keepalive
  _new_log install
  local disk_before="$(disk_free_kb)"
  MAC_MODE=install
  MAC_RESULTS="$(mktemp)"
  installed_refresh
  for tool in $resolved; do
    tool_run "$tool"
    installed_refresh
  done

  _print_install_summary Installed $resolved
  ui_muted "Disk used: $(ui_size $(( disk_before - $(disk_free_kb) )))  ·  Log: ${MAC_LOG/#$HOME/~}"
  [[ -z "$(_results_any failed)" ]]
}

_results_any() {
  awk -F'\t' -v result="$1" '$2 == result { print $1 ": " $3 }' "$MAC_RESULTS"
}

# _print_install_summary <done column title> <tools...>
_print_install_summary() {
  local done_title="$1" tool
  shift
  ui_title "Summary"
  for tool in "$@"; do
    print -r -- "$tool"$'\t'"$(_count "$tool" done)"$'\t'"$(_count "$tool" ok)"$'\t'"$(_count "$tool" failed)"
  done | gum table --print --separator=$'\t' --columns "Tool,$done_title,Already there,Failed"

  local failed="$(_results_any failed)"
  if [[ -n "$failed" ]]; then
    ui_error "Failed steps:"
    print -r -- "$failed" | sed 's/^/  ✗ /' | gum style --foreground $UI_ERR
  fi
}

cmd_update() {
  local yes=0 dry_run=0 target
  local -a targets available
  while (( $# )); do
    case "$1" in
      -y|--yes) yes=1 ;;
      -n|--dry-run) dry_run=1 ;;
      -*) ui_die "unknown option $1" ;;
      *) targets+=("$1") ;;
    esac
    shift
  done

  ui_banner "mac · update"
  tools_load_meta
  available=(homebrew $(tools_resolve $(tools_with_update)))
  for target in $targets; do
    (( ${available[(Ie)$target]} )) || ui_die "nothing to update for '$target' (choose from: ${available[*]})"
  done
  (( $#targets )) || targets=($available)
  # Keep dependency order whatever order the targets were given in.
  targets=(${available:*targets})

  if (( ${targets[(Ie)homebrew]} )); then
    gum spin --spinner minidot --title "Updating Homebrew" -- brew update >/dev/null 2>&1 \
      || ui_warn "! brew update failed, using the package list Homebrew already has"
  fi
  MAC_RESULTS="$(mktemp)" MAC_BREW_OUTDATED="$(mktemp)"
  spin_call "Looking for updates" _update_plan_run $targets

  ui_title "Updates"
  _print_plan update $targets
  print
  if (( PLAN_TOTAL == 0 )); then
    ui_ok "✓ Everything is up to date."
    return 0
  fi
  (( dry_run )) && { ui_muted "Dry run: nothing was changed."; return 0 }
  if (( ! yes )); then
    _pick_updates || exit 130
    (( PLAN_TOTAL )) || { ui_muted "Nothing selected."; return 0 }
    gum confirm "Apply $PLAN_TOTAL updates?" || return 0
  fi

  # Some casks run a pkg installer that needs sudo.
  (( ${targets[(Ie)homebrew]} )) && brew_casks_selected && _start_sudo_keepalive

  _new_log update
  local disk_before="$(disk_free_kb)"
  MAC_MODE=install
  MAC_RESULTS="$(mktemp)"
  for target in $targets; do
    if [[ "$target" == homebrew ]]; then
      brew_update_run
      if (( $(_count homebrew done) )); then
        TOOL=homebrew step "remove old versions and cache" -- brew cleanup
        TOOL=homebrew step "remove unused dependencies" -- brew autoremove
      fi
    else
      tool_update "$target"
    fi
  done

  _print_install_summary Updated $targets
  ui_muted "Disk freed: $(ui_size $(( $(disk_free_kb) - disk_before )))  ·  Log: ${MAC_LOG/#$HOME/~}"
  [[ -z "$(_results_any failed)" ]]
}

_update_plan_run() {
  local target
  MAC_MODE=plan MAC_QUIET=1
  for target in "$@"; do
    if [[ "$target" == homebrew ]]; then
      brew_outdated_refresh
      brew_update_run
    else
      tool_update "$target"
    fi
  done
}

# One picker with every pending update, all ticked. Unticked ones go to MAC_SKIPPED.
_pick_updates() {
  local tool label entry
  local -a options kept
  for tool label in ${(f)"$(awk -F'\t' '$2 == "pending" { print $1; print $3 }' "$MAC_RESULTS")"}; do
    options+=("$(printf '%-10s %s' "$tool" "$label")|$tool:$label")
  done
  kept=(${(f)"$(gum choose --no-limit --selected='*' --label-delimiter='|' \
    --height=$(( $#options > 20 ? 22 : $#options + 2 )) \
    --header "Updates to apply (space toggles, enter confirms)" -- "${options[@]}")"}) || return 1
  for entry in ${options#*|}; do
    (( ${kept[(Ie)$entry]} )) || MAC_SKIPPED[$entry]=1
  done
  PLAN_TOTAL=$#kept
}

cmd_status() {
  local tool missing
  local -a pending
  tools_load_meta
  installed_refresh
  local -a tools=($(tools_by_category))
  _plan $tools
  for tool in $tools; do
    pending=(${(f)"$(_results "$tool" pending)"})
    if (( $#pending )); then
      missing="${(j:, :)pending[1,3]}"
      (( $#pending > 3 )) && missing+=", …"
      print -r -- "$tool"$'\t'"${TOOL_CATEGORY[$tool]}"$'\t'"$#pending missing"$'\t'"$missing"
    else
      print -r -- "$tool"$'\t'"${TOOL_CATEGORY[$tool]}"$'\t'"✓ installed"$'\t'
    fi
  done | gum table --print --separator=$'\t' --columns "Tool,Category,State,Missing"
}

cmd_list() {
  local tool
  tools_load_meta
  for tool in $(tools_by_category); do
    print -r -- "$tool"$'\t'"${TOOL_CATEGORY[$tool]}"$'\t'"$(tool_packages "$tool" | wc -l | tr -d ' ')"$'\t'"${TOOL_DEPENDS[$tool]:--}"$'\t'"${TOOL_DESC[$tool]}"
  done | gum table --print --separator=$'\t' --columns "Tool,Category,Packages,Depends,Description"
}

cmd_cleanup() {
  ui_banner "mac · cleanup"
  local tool type name label line src dst target
  typeset -A declared
  for tool in $(tool_names); do
    for type name label line in ${(f)"$(tool_packages "$tool" | tr '\t' '\n')"}; do
      declared[$type:${(L)name}]=1
      declared[$type:${(L)name:t}]=1
      [[ "$name" == */*/* ]] && declared[tap:${name:h}]=1
    done
    for src dst in ${(f)"$(tool_links "$tool" | tr '\t' '\n')"}; do declared[link:$dst]=1; done
    for src in ${(f)"$(tool_bins "$tool")"}; do declared[link:$BIN_TARGET_DIR/${src:t}]=1; done
  done

  _declare_vscode_dependencies

  local -a options
  local brew_lists
  brew_lists="$(gum spin --spinner minidot --title "Looking for undeclared packages" --show-output -- zsh -c '
    brew leaves --installed-on-request 2>/dev/null | sed "s/^/brew /"
    brew list --cask -1 2>/dev/null | sed "s/^/cask /"
    brew tap 2>/dev/null | sed "s/^/tap /"
    command -v code >/dev/null && code --list-extensions 2>/dev/null | sed "s/^/vscode /"
  ')"
  for type name in ${=brew_lists}; do
    [[ "$type" == tap && "$name" == homebrew/* ]] && continue
    (( ${+declared[$type:${(L)name}]} )) && continue
    options+=("$(printf '%-7s %s' "$type" "$name")|$type $name")
  done
  for dst in "$BIN_TARGET_DIR"/*(N@); do
    target="$(readlink -- "$dst")"
    [[ "$target" == "$MAC_ROOT"/* ]] || continue
    (( ${+declared[link:$dst]} )) && continue
    options+=("$(printf '%-7s %s' link "${dst/#$HOME/~}")|link $dst")
  done

  if (( ! $#options )); then
    ui_ok "✓ Everything installed is declared by a tool."
    return 0
  fi

  ui_muted "Installed but not declared in any tools/*/Brewfile:"
  local -a chosen
  chosen=(${(f)"$(gum choose --no-limit --label-delimiter='|' --height=20 \
    --header "Select what to uninstall (space toggles, enter confirms)" -- "${options[@]}")"}) || exit 130
  (( $#chosen )) || { ui_muted "Nothing selected."; return 0 }
  gum confirm "Uninstall ${#chosen} items?" || return 0

  _start_sudo_keepalive
  _new_log cleanup
  MAC_MODE=install TOOL=cleanup
  MAC_RESULTS="$(mktemp)"
  local removed_formula=0 entry
  # Taps go last: Homebrew refuses to untap while something from it is installed.
  for entry in ${chosen:#tap *} ${(M)chosen:#tap *}; do
    type="${entry%% *}" name="${entry#* }"
    case "$type" in
      brew)   step "uninstall $name" -- brew uninstall --formula "$name" && removed_formula=1 ;;
      cask)   step "uninstall $name" -- brew uninstall --cask "$name" ;;
      vscode) step "uninstall extension $name" -- code --uninstall-extension "$name" ;;
      tap)    step "untap $name" -- brew untap "$name" ;;
      link)   step "remove ${name/#$HOME/~}" -- rm -f -- "$name" ;;
    esac
  done
  (( removed_formula )) && step "remove orphaned dependencies" -- brew autoremove
  ui_muted "Log: ${MAC_LOG/#$HOME/~}"
}

# Marks the extensions that declared VS Code extensions depend on (or bundle as a pack) as declared.
_declare_vscode_dependencies() {
  local -a queue=(${${(k)declared[(I)vscode:*]}#vscode:})
  local id manifest dep
  while (( $#queue )); do
    id="${queue[1]}"; shift queue
    for manifest in "$HOME"/.vscode/extensions/${id}-[0-9]*/package.json(N); do
      for dep in ${(f)"$(jq -r '(.extensionDependencies // []) + (.extensionPack // []) | .[]' "$manifest" 2>/dev/null)"}; do
        (( ${+declared[vscode:${(L)dep}]} )) && continue
        declared[vscode:${(L)dep}]=1
        queue+=("${(L)dep}")
      done
    done
  done
}

# Prints "tool<TAB>path" for every installed app a tool's casks put in /Applications.
_dock_candidates() {
  local tool type name label line tokens token app
  typeset -A cask_tool
  for tool in $(tools_by_category); do
    for type name label line in ${(f)"$(tool_packages "$tool" | tr '\t' '\n')"}; do
      [[ "$type" == cask ]] && cask_tool[${name:t}]="$tool"
    done
  done
  (( $#cask_tool )) || return 0
  # The app artifact, or for pkg installers the .app their uninstall deletes.
  # A renamed cask comes back under its new token: its old ones are kept to find the tool.
  brew info --cask --json=v2 ${(k)cask_tool} 2>/dev/null | jq -r '.casks[]
    | ([.token] + (.old_tokens // []) | join(" ")) as $t
    | ([.artifacts[] | select(has("app")) | .app[] | if type == "string" then . else .target end]
       + [.artifacts[] | select(has("uninstall")) | .uninstall[] | .delete? // empty
          | if type == "string" then [.] else . end | .[] | select(test("^/Applications/[^/]+\\.app$"))])
    | .[] | [$t, .] | @tsv' |
  while IFS=$'\t' read -r tokens app; do
    tool=
    for token in ${=tokens}; do
      tool="${cask_tool[$token]}"
      [[ -n "$tool" ]] && break
    done
    [[ -n "$tool" ]] || continue
    [[ "$app" == /* ]] || app="/Applications/${app:t}"
    [[ -d "$app" ]] && print -r -- "$tool"$'\t'"$app"
  done | awk -F'\t' -v order="${(j: :)${(f)"$(tools_by_category)"}}" '
    BEGIN { n = split(order, tools, " "); for (i = 1; i <= n; i++) rank[tools[i]] = i }
    !seen[$2]++ { print rank[$1] "\t" $0 }' | sort -n | cut -f2-
}

_dock_candidates_to() {
  _dock_candidates >"$1"
}

_bundle_id() {
  /usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$1/Contents/Info.plist" 2>/dev/null
}

# Dock preferences managed by mac dock: their defaults type, and the macOS value when unset.
DOCK_SETTINGS=(tilesize autohide mineffect show-recents)
typeset -gA DOCK_TYPE=(tilesize int autohide bool mineffect string show-recents bool)
typeset -gA DOCK_DEFAULT=(tilesize 48 autohide false mineffect genie show-recents true)

# Prints a Dock preference, or its macOS default when it was never set.
_dock_read() {
  local key="$1" value
  value="$(defaults read com.apple.dock "$key" 2>/dev/null)" || { print -r -- "${DOCK_DEFAULT[$key]}"; return }
  if [[ "${DOCK_TYPE[$key]}" == bool ]]; then
    [[ "$value" == (1|true|YES) ]] && print true || print false
  else
    print -r -- "$value"
  fi
}

_dock_is() {
  [[ "$(_dock_read "$1")" == "$2" ]]
}

_dock_write() {
  defaults write com.apple.dock "$1" "-${DOCK_TYPE[$1]}" "$2"
}

# _dock_choose <header> <current> <option...>: picks one option, the current one first selected.
_dock_choose() {
  local header="$1" current="$2"
  shift 2
  gum choose --header "$header" --selected="$current" -- "$@"
}

# _dock_choose_bool <header> <key>: on/off picker for a boolean preference, prints true or false.
_dock_choose_bool() {
  local current=off value
  _dock_is "$2" true && current=on
  value="$(_dock_choose "$1" "$current" on off)" || return 1
  [[ "$value" == on ]] && print true || print false
}

# Asks for the new Dock settings, fills DOCK_NEW[key]=value.
_dock_pick_settings() {
  local -a sizes=(32 40 48 56 64 80 96 128) what=("$@")
  local current

  if (( ${what[(Ie)Size]} )); then
    current="$(_dock_read tilesize)"
    if (( ! ${sizes[(Ie)$current]} )); then
      sizes+=("$current")
      sizes=(${(on)sizes})
    fi
    DOCK_NEW[tilesize]="$(_dock_choose "Icon size in pixels (now $current)" "$current" $sizes)" || exit 130
  fi
  if (( ${what[(Ie)Auto-hide]} )); then
    DOCK_NEW[autohide]="$(_dock_choose_bool "Automatically hide and show the Dock" autohide)" || exit 130
  fi
  if (( ${what[(Ie)Minimize effect]} )); then
    current="$(_dock_read mineffect)"
    DOCK_NEW[mineffect]="$(_dock_choose "Minimize windows using" "$current" genie scale)" || exit 130
  fi
  if (( ${what[(Ie)Suggested apps]} )); then
    DOCK_NEW[show-recents]="$(_dock_choose_bool "Show suggested and recent apps in the Dock" show-recents)" || exit 130
  fi
}

# Asks which apps to keep, fills DOCK_APPS (paths, in Dock order).
_dock_pick_apps() {
  local tool app id label
  local candidates_file="$(mktemp)" candidates
  spin_call "Looking for installed apps" _dock_candidates_to "$candidates_file"
  candidates="$(<"$candidates_file")"
  rm -f "$candidates_file"
  [[ -n "$candidates" ]] || ui_die "no app installed by this repo was found in /Applications"

  # Apps already in the Dock come first, in Dock order, then the others by category.
  local -a in_dock others options
  while IFS=$'\t' read -r tool app; do
    [[ -n "$tool" && "$app" == /*.app ]] || continue
    id="$(_bundle_id "$app")"
    label="$(printf '%-16s %s' "$tool" "${${app:t}%.app}")|$app"
    if [[ -n "$id" ]] && (( ${DOCK_CURRENT_IDS[(Ie)$id]} )); then
      in_dock[${DOCK_CURRENT_IDS[(Ie)$id]}]="$label"
    else
      others+=("$label")
    fi
  done <<<"$candidates"
  in_dock=(${in_dock:#})
  options=($in_dock $others)

  local preselect='*'
  (( $#in_dock )) && preselect="${(j:,:)${in_dock%%|*}}"
  typeset -ga DOCK_APPS
  DOCK_APPS=(${(f)"$(gum choose --no-limit --selected="$preselect" --label-delimiter='|' \
    --height=$(( $#options > 20 ? 22 : $#options + 2 )) \
    --header "Apps to keep in the Dock, in this order (space toggles, enter confirms)" -- "${options[@]}")"}) || exit 130
}

cmd_dock() {
  local dry_run=0 key app id label url section plist changes=0
  while (( $# )); do
    case "$1" in
      -n|--dry-run) dry_run=1 ;;
      *) ui_die "unknown option $1" ;;
    esac
    shift
  done

  ui_banner "mac · dock"
  local -a what
  what=(${(f)"$(gum choose --no-limit --selected='*' \
    --header "What to change (space toggles, enter confirms)" -- \
    Apps Size Auto-hide "Minimize effect" "Suggested apps")"}) || exit 130
  (( $#what )) || { ui_muted "Nothing selected."; return 0 }

  # Current Dock apps: "label<TAB>url<TAB>section<TAB>plist<TAB>bundle id".
  typeset -ga DOCK_CURRENT_IDS=() DOCK_CURRENT_LABELS=() DOCK_APPS=()
  if (( ${what[(Ie)Apps]} )); then
    (( ${+commands[dockutil]} )) || ui_die "dockutil is missing: run mac install cli"
    tools_load_meta
    while IFS=$'\t' read -r label url section plist id; do
      [[ "$section" == persistentApps ]] || continue
      DOCK_CURRENT_LABELS+=("$label") DOCK_CURRENT_IDS+=("$id")
    done < <(dockutil --list 2>/dev/null)
    _dock_pick_apps
    (( $#DOCK_APPS )) || ui_warn "! No app selected, the Dock apps stay as they are."
  fi
  typeset -gA DOCK_NEW=()
  _dock_pick_settings $what

  ui_title "New Dock"
  if (( $#DOCK_APPS )); then
    ui_muted "  Apps (replacing ${(j:, :)DOCK_CURRENT_LABELS:-nothing}):"
    for app in $DOCK_APPS; do ui_muted "      + ${${app:t}%.app}"; done
    (( changes += $#DOCK_APPS ))
  fi
  for key in $DOCK_SETTINGS; do
    (( ${+DOCK_NEW[$key]} )) || continue
    if _dock_is "$key" "${DOCK_NEW[$key]}"; then
      ui_muted "  $key: ${DOCK_NEW[$key]} (unchanged)"
    else
      gum style --foreground $UI_ACCENT -- "  $key: $(_dock_read "$key") → ${DOCK_NEW[$key]}"
      (( changes++ ))
    fi
  done
  print
  (( changes )) || { ui_ok "✓ Nothing to change."; return 0 }
  (( dry_run )) && { ui_muted "Dry run: nothing was changed."; return 0 }
  gum confirm "Apply these changes to the Dock?" || return 0

  _new_log dock
  MAC_MODE=install TOOL=dock
  MAC_RESULTS="$(mktemp)"
  local i
  if (( $#DOCK_APPS )); then
    for (( i = 1; i <= $#DOCK_CURRENT_LABELS; i++ )); do
      id="${DOCK_CURRENT_IDS[$i]}" label="${DOCK_CURRENT_LABELS[$i]}"
      step "remove $label" -- dockutil --remove "${id:-$label}" --no-restart
    done
    for app in $DOCK_APPS; do
      step "add ${${app:t}%.app}" -- dockutil --add "$app" --section apps --no-restart
    done
  fi
  for key in $DOCK_SETTINGS; do
    (( ${+DOCK_NEW[$key]} )) || continue
    step "$key: ${DOCK_NEW[$key]}" --unless _dock_is "$key" "${DOCK_NEW[$key]}" -- \
      _dock_write "$key" "${DOCK_NEW[$key]}"
  done
  step "restart the Dock" -- killall Dock
  ui_muted "Log: ${MAC_LOG/#$HOME/~}"
  [[ -z "$(_results_any failed)" ]]
}

cmd_add() {
  local name="$1" desc category formulae casks package
  local -a categories depends
  tools_load_meta

  [[ -n "$name" ]] || name="$(gum input --placeholder "Tool name (folder name, e.g. obsidian)")" || exit 130
  [[ "$name" == [a-z0-9][a-z0-9-]# ]] || ui_die "tool names use lowercase letters, digits and dashes"
  [[ -e "$TOOLS_DIR/$name" ]] && ui_die "tools/$name already exists"

  desc="$(gum input --placeholder "Short description")" || exit 130
  categories=(${(ou)TOOL_CATEGORY})
  category="$(gum choose --header "Category" -- $categories "New category…")" || exit 130
  [[ "$category" == "New category…" ]] && { category="$(gum input --placeholder "Category name")" || exit 130 }
  formulae="$(gum input --placeholder "Homebrew formulae, space separated (optional)")" || exit 130
  casks="$(gum input --placeholder "Homebrew casks, space separated (optional)")" || exit 130
  depends=(${(f)"$(gum choose --no-limit --header "Depends on (optional, enter to skip)" -- $(tool_names))"})

  for package in ${=formulae}; do
    gum spin --title "Checking formula $package" -- brew info --formula "$package" >/dev/null 2>&1 \
      || ui_die "no Homebrew formula named '$package'"
  done
  for package in ${=casks}; do
    gum spin --title "Checking cask $package" -- brew info --cask "$package" >/dev/null 2>&1 \
      || ui_die "no Homebrew cask named '$package'"
  done

  mkdir -p "$TOOLS_DIR/$name"
  sed -e "s|@DESC@|$desc|" -e "s|@CATEGORY@|$category|" -e "s|@DEPENDS@|${depends[*]}|" \
    "$MAC_ROOT/templates/tool.zsh" >"$TOOLS_DIR/$name/tool.zsh"
  if [[ -n "$formulae$casks" ]]; then
    {
      for package in ${=formulae}; do print -r -- "brew \"$package\""; done
      for package in ${=casks}; do print -r -- "cask \"$package\""; done
    } >"$TOOLS_DIR/$name/Brewfile"
  fi

  ui_ok "✓ Created tools/$name"
  ui_muted "  tool.zsh   metadata and optional prepare/setup hooks"
  [[ -f "$TOOLS_DIR/$name/Brewfile" ]] && ui_muted "  Brewfile   packages"
  ui_muted "  Add config/ + a links file to link configuration, or bin/ for commands."
  ui_muted "  Then run: mac doctor && mac install $name"
}

cmd_doctor() {
  local online=0 tool file line type name label src dst
  [[ "$1" == --online ]] && online=1
  local -a problems
  typeset -A owner
  tools_load_meta

  for file in "$MAC_ROOT/mac" "$MAC_ROOT/install.sh" "$MAC_ROOT"/lib/*.zsh "$TOOLS_DIR"/*/tool.zsh; do
    zsh -n "$file" 2>/dev/null || problems+=("syntax error in ${file#$MAC_ROOT/}")
  done

  for tool in $(tool_names); do
    for name in ${(z)TOOL_DEPENDS[$tool]}; do
      tool_exists "$name" || problems+=("$tool depends on unknown tool '$name'")
    done

    if [[ -f "$TOOLS_DIR/$tool/Brewfile" ]]; then
      while IFS= read -r line || [[ -n "$line" ]]; do
        [[ -z "${line//[[:space:]]/}" || "$line" == [[:space:]]#\#* ]] && continue
        [[ "$line" =~ $BREWFILE_ENTRY ]] || problems+=("$tool/Brewfile: unsupported line: $line")
      done <"$TOOLS_DIR/$tool/Brewfile"
    fi

    for type name label line in ${(f)"$(tool_packages "$tool" | tr '\t' '\n')"}; do
      if [[ -n "${owner[$type:$name]}" ]]; then
        problems+=("$type \"$name\" is declared by both ${owner[$type:$name]} and $tool")
      fi
      owner[$type:$name]="$tool"
      if (( online )) && [[ "$type" == (brew|cask) ]]; then
        gum spin --title "Checking $type $name" -- brew info "--${${type/brew/formula}}" "$name" >/dev/null 2>&1 \
          || problems+=("$tool: Homebrew has no $type named '$name'")
      fi
    done

    if [[ -f "$TOOLS_DIR/$tool/links" ]]; then
      grep -vE '^[[:space:]]*(#|$)' "$TOOLS_DIR/$tool/links" | grep -vq ' -> ' \
        && problems+=("$tool/links: every line must be 'source -> target'")
    fi
    for src dst in ${(f)"$(tool_links "$tool" | tr '\t' '\n')"}; do
      [[ "$src" == "$MAC_ROOT"/* && ! -e "$src" ]] && problems+=("$tool/links: missing source ${src#$MAC_ROOT/}")
    done
  done

  if (( $#problems )); then
    print -rl -- $problems | sed 's/^/✗ /' | gum style --foreground $UI_ERR
    return 1
  fi
  ui_ok "✓ $(tool_names | wc -l | tr -d ' ') tools, no problems found."
}
