#!/bin/zsh

INSTALL_BASE_DIR=$(git rev-parse --show-toplevel)
WALLPAPER_SCRIPT="$INSTALL_BASE_DIR/tools/wallpapers/scripts/set-wallpaper.sh"
CRON_ENTRY="* * * * * $WALLPAPER_SCRIPT >/dev/null 2>&1"

{
  crontab -l 2>/dev/null | grep -Fv "$WALLPAPER_SCRIPT" || true
  printf '%s\n' "$CRON_ENTRY"
} | crontab -