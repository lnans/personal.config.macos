#!/bin/bash

WALLPAPER_PATH="$HOME/Pictures/Wallpapers/sunset.jpg"

osascript <<EOF
tell application "System Events"
    set theDesktops to every desktop
    repeat with aDesktop in theDesktops
        set picture of aDesktop to "$WALLPAPER_PATH"
    end repeat
end tell
EOF