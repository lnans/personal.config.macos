DESC="Colima, Docker CLI, Buildx, lazydocker"
CATEGORY="Dev"

prepare() {
  step "Docker config directories" --unless docker_dirs_exist -- create_docker_dirs
}

setup() {
  step "Docker config (colima context)" --unless grep -q '"currentContext": "colima"' "$HOME/.docker/config.json" -- \
    cp "$TOOL_DIR/config/config.json" "$HOME/.docker/config.json"
}

docker_dirs_exist() {
  [[ -d "$HOME/.docker/certs.d" && -d "$HOME/.docker/cli-plugins" ]]
}

# Docker Desktop leaves cli-plugins as a dangling symlink, replace it by a real directory.
create_docker_dirs() {
  mkdir -p "$HOME/.docker/certs.d"
  [[ -L "$HOME/.docker/cli-plugins" && ! -d "$HOME/.docker/cli-plugins" ]] && rm "$HOME/.docker/cli-plugins"
  mkdir -p "$HOME/.docker/cli-plugins"
}
