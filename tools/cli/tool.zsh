DESC="Everyday command line tools (bat, eza, fzf, ripgrep, jq…)"
CATEGORY="Terminal"

setup() {
  step "fzf shell integration" --unless test -f "$HOME/.fzf.zsh" -- \
    "$(brew --prefix)/opt/fzf/install" --all --no-update-rc --no-bash --no-fish --no-nushell
}
