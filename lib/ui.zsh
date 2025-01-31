# Terminal output helpers, all rendered with gum.

UI_ACCENT=141
UI_OK=82
UI_WARN=214
UI_ERR=196
UI_MUTED=244

ui_banner() {
  gum style --border rounded --border-foreground $UI_ACCENT --foreground $UI_ACCENT \
    --bold --padding "0 2" --margin "1 0" -- "$@"
}

ui_title() {
  gum style --foreground $UI_ACCENT --bold --margin "1 0 0 0" -- "$1"
}

ui_muted() { gum style --foreground $UI_MUTED -- "$*" }
ui_ok()    { gum style --foreground $UI_OK -- "$*" }
ui_warn()  { gum style --foreground $UI_WARN -- "$*" }
ui_error() { gum style --foreground $UI_ERR -- "$*" >&2 }

ui_die() {
  ui_error "✗ $*"
  exit 1
}

# Prints a size given in KB as a human readable string (negative sizes allowed).
ui_size() {
  awk -v kb="$1" 'BEGIN {
    sign = kb < 0 ? "-" : ""; size = (kb < 0 ? -kb : kb) * 1024
    split("B KB MB GB TB", units, " "); unit = 1
    while (size >= 1024 && unit < 5) { size /= 1024; unit++ }
    printf (unit == 1 ? "%s%d %s" : "%s%.2f %s"), sign, size, units[unit]
  }'
}

disk_free_kb() {
  df -k / | awk 'NR == 2 { print $4 }'
}
