DESC="List view everywhere, folders on top, all file extensions shown, ~/git in sidebar"
CATEGORY="System"

SIDEBAR_FAVORITES=(~/git)

setup() {
  step "Default view: list" --unless finder_default_is FXPreferredViewStyle Nlsv -- \
    finder_set FXPreferredViewStyle -string Nlsv
  step "Folders on top when sorting" --unless finder_default_is _FXSortFoldersFirst 1 -- \
    finder_set _FXSortFoldersFirst -bool true
  step "Folders on top on Desktop" --unless finder_default_is _FXSortFoldersFirstOnDesktop 1 -- \
    finder_set _FXSortFoldersFirstOnDesktop -bool true
  step "Show all filename extensions" --unless global_default_is AppleShowAllExtensions 1 -- \
    finder_set_global AppleShowAllExtensions -bool true

  local folder
  for folder in $SIDEBAR_FAVORITES; do
    step "Sidebar favorite: ${folder/#$HOME/~}" --unless sidebar_favorite has "$folder" -- \
      sidebar_favorite_add "$folder"
  done
}

sidebar_favorite() {
  swift "$TOOL_DIR/scripts/sidebar-favorite.swift" "$@"
}

sidebar_favorite_add() {
  mkdir -p -- "$1" && sidebar_favorite add "$1"
}

finder_default_is() {
  [[ "$(defaults read com.apple.finder "$1" 2>/dev/null)" == "$2" ]]
}

global_default_is() {
  [[ "$(defaults read -g "$1" 2>/dev/null)" == "$2" ]]
}

# Finder only reads its preferences at launch, so restart it after each change.
finder_set() {
  defaults write com.apple.finder "$@" || return
  killall Finder 2>/dev/null
  return 0
}

finder_set_global() {
  defaults write -g "$@" || return
  killall Finder 2>/dev/null
  return 0
}
