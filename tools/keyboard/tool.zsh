DESC="Fastest key repeat, shortest delay before repeat (applies after logging out)"
CATEGORY="System"

# Fastest values offered in System Settings › Keyboard (in 15 ms units).
KEY_REPEAT=2
INITIAL_KEY_REPEAT=15

setup() {
  step "Key repeat rate: fastest" --unless global_default_is KeyRepeat $KEY_REPEAT -- \
    defaults write -g KeyRepeat -int $KEY_REPEAT
  step "Delay until repeat: shortest" --unless global_default_is InitialKeyRepeat $INITIAL_KEY_REPEAT -- \
    defaults write -g InitialKeyRepeat -int $INITIAL_KEY_REPEAT
}

global_default_is() {
  [[ "$(defaults read -g "$1" 2>/dev/null)" == "$2" ]]
}
