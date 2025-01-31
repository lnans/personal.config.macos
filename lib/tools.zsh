# Tool discovery and the tools/<tool>/ file formats.
#
#   tool.zsh  metadata (DESC, CATEGORY, DEPENDS) and optional prepare/setup/update hooks
#   Brewfile  tap/brew/cask/vscode entries, a trailing "# comment" becomes the label
#   links     "source -> target" lines, source relative to the tool folder
#   bin/      every file is linked into ~/.local/bin

TOOLS_DIR="$MAC_ROOT/tools"
BIN_TARGET_DIR="$HOME/.local/bin"
BREWFILE_ENTRY='^[[:space:]]*(tap|brew|cask|vscode)[[:space:]]+"([^"]+)"[^#]*(#[[:space:]]*(.*))?$'

typeset -gA TOOL_DESC TOOL_CATEGORY TOOL_DEPENDS

tool_names() {
  local file
  for file in "$TOOLS_DIR"/*/tool.zsh(N); do
    print -r -- "${file:h:t}"
  done
}

tool_exists() {
  [[ -f "$TOOLS_DIR/$1/tool.zsh" ]]
}

# Sources a tool definition into the current shell. Callers run this in a subshell.
tool_load() {
  TOOL="$1"
  TOOL_DIR="$TOOLS_DIR/$1"
  DESC="" CATEGORY="Other"
  DEPENDS=()
  unfunction prepare setup update 2>/dev/null
  source "$TOOL_DIR/tool.zsh"
}

# Fills TOOL_DESC, TOOL_CATEGORY and TOOL_DEPENDS for every tool.
tools_load_meta() {
  local tool meta
  for tool in $(tool_names); do
    meta="$(tool_load "$tool" && print -r -- "$CATEGORY"$'\t'"$DESC"$'\t'"${DEPENDS[*]}")"
    TOOL_CATEGORY[$tool]="${meta%%$'\t'*}"
    meta="${meta#*$'\t'}"
    TOOL_DESC[$tool]="${meta%%$'\t'*}"
    TOOL_DEPENDS[$tool]="${meta#*$'\t'}"
  done
}

# Prints tools sorted by category, then name.
tools_by_category() {
  local tool
  for tool in ${(k)TOOL_CATEGORY}; do
    print -r -- "${TOOL_CATEGORY[$tool]}"$'\t'"$tool"
  done | sort | cut -f2
}

# Prints the tools whose tool.zsh defines an update() hook.
tools_with_update() {
  local tool
  for tool in $(tool_names); do
    grep -qE '^update\(\)' "$TOOLS_DIR/$tool/tool.zsh" && print -r -- "$tool"
  done
}

# Prints the given tools plus their dependencies, dependencies first.
tools_resolve() {
  typeset -gA _resolve_seen=()
  typeset -ga _resolve_order=()
  local tool
  for tool in "$@"; do
    _tools_visit "$tool"
  done
  print -rl -- $_resolve_order
}

_tools_visit() {
  local dep
  (( ${+_resolve_seen[$1]} )) && return
  _resolve_seen[$1]=1
  for dep in ${(z)TOOL_DEPENDS[$1]}; do
    _tools_visit "$dep"
  done
  _resolve_order+=("$1")
}

# Prints "type<TAB>name<TAB>label<TAB>line" for every entry of a tool's Brewfile.
tool_packages() {
  local file="$TOOLS_DIR/$1/Brewfile" line label
  [[ -f "$file" ]] || return 0
  while IFS= read -r line || [[ -n "$line" ]]; do
    [[ "$line" =~ $BREWFILE_ENTRY ]] || continue
    label="${match[4]:-${match[2]}}"
    print -r -- "${match[1]}"$'\t'"${match[2]}"$'\t'"${label%%[[:space:]]#}"$'\t'"${line%%[[:space:]]#\#*}"
  done < "$file"
}

# Prints "source<TAB>target" for every line of a tool's links file, both absolute.
tool_links() {
  local file="$TOOLS_DIR/$1/links" line src dst
  [[ -f "$file" ]] || return 0
  while IFS= read -r line || [[ -n "$line" ]]; do
    [[ -z "${line//[[:space:]]/}" || "$line" == [[:space:]]#\#* ]] && continue
    src="${${${line%% -> *}##[[:space:]]#}%%[[:space:]]#}"
    dst="${${${line#* -> }##[[:space:]]#}%%[[:space:]]#}"
    [[ "$src" == /* ]] || src="${${:-$TOOLS_DIR/$1/$src}:a}"
    print -r -- "$src"$'\t'"${dst/#\~/$HOME}"
  done < "$file"
}

# Prints the helper commands a tool ships in its bin/ folder.
tool_bins() {
  print -rl -- "$TOOLS_DIR/$1"/bin/*(N.)
}
