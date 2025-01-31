DESC="Wallpapers copied to ~/Pictures/Wallpapers"
CATEGORY="System"

WALLPAPERS_TARGET_DIR="$HOME/Pictures/Wallpapers"

setup() {
  step "Wallpapers" --unless wallpapers_in_sync -- rsync -a --delete "$TOOL_DIR/assets/" "$WALLPAPERS_TARGET_DIR/"
  step "Wallpaper script permissions" --unless test -x "$TOOL_DIR/scripts/set-wallpaper.sh" -- chmod +x "$TOOL_DIR/scripts/set-wallpaper.sh"
}

wallpapers_in_sync() {
  [[ -d "$WALLPAPERS_TARGET_DIR" && -z "$(rsync -ani --delete "$TOOL_DIR/assets/" "$WALLPAPERS_TARGET_DIR/")" ]]
}
