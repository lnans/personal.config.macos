DESC="nvm, Node LTS as default, latest npm and yarn"
CATEGORY="Languages"

export NVM_DIR="$HOME/.nvm"

setup() {
  step "Node LTS" --unless with_nvm node_lts_installed -- with_nvm nvm install --lts
  step "Node LTS as default" --unless with_nvm node_lts_is_default -- with_nvm nvm alias default 'lts/*'
  step "npm latest" --unless with_lts npm_is_latest -- with_lts npm install -g npm@latest
  step "yarn" --unless with_lts npm list -g yarn --depth=0 -- with_lts npm install -g yarn
}

# mac update: newest Node LTS (global packages carried over), then latest npm and yarn.
update() {
  [[ -s /opt/homebrew/opt/nvm/nvm.sh ]] || return 0
  local lts npm_latest yarn_latest
  lts="$(with_nvm nvm version-remote --lts 2>/dev/null)"
  if [[ "$lts" == v* ]]; then
    step "Node LTS $lts" --unless with_nvm node_installed "$lts" -- \
      with_nvm nvm install --lts --reinstall-packages-from=default
    step "Node LTS as default" --unless with_nvm node_lts_is_default -- with_nvm nvm alias default 'lts/*'
  fi
  npm_latest="$(with_lts npm view npm version 2>/dev/null)"
  yarn_latest="$(with_lts npm view yarn version 2>/dev/null)"
  [[ -n "$npm_latest" ]] && step "npm $npm_latest" --unless with_lts global_npm_package_is npm "$npm_latest" -- \
    with_lts npm install -g npm@latest
  [[ -n "$yarn_latest" ]] && step "yarn $yarn_latest" --unless with_lts global_npm_package_is yarn "$yarn_latest" -- \
    with_lts npm install -g yarn@latest
}

with_nvm() {
  source /opt/homebrew/opt/nvm/nvm.sh && "$@"
}

with_lts() {
  with_nvm nvm use --lts >/dev/null && "$@"
}

node_lts_installed() {
  [[ "$(nvm version 'lts/*')" == v* ]]
}

node_lts_is_default() {
  [[ "$(nvm version default)" == "$(nvm version 'lts/*')" ]]
}

npm_is_latest() {
  [[ "$(npm --version)" == "$(npm view npm version)" ]]
}

node_installed() {
  [[ "$(nvm version "$1")" == "$1" ]]
}

# global_npm_package_is <name> <version>
global_npm_package_is() {
  [[ "$(npm list -g "$1" --depth=0 --json 2>/dev/null | jq -r --arg p "$1" '.dependencies[$p].version // empty')" == "$2" ]]
}
