SAVEHIST=32768 # This is zsh's equivalent of HISTFILESIZE

# Add One Dark theme to mac os terminal
export CLICOLOR=1
export LSCOLORS=ExFxBxDxCxegedabagacad

setopt NO_NOMATCH         # do not match empty patterns
setopt HIST_IGNORE_SPACE  # ignore commands that start with space
setopt HIST_IGNORE_DUPS   # ignore duplicates
setopt APPEND_HISTORY     # append to history file
setopt SHARE_HISTORY      # share history between sessions
setopt EXTENDED_HISTORY   # add timestamps to history
setopt COMPLETE_ALIASES   # expand aliases
setopt HIST_REDUCE_BLANKS # remove superfluous blanks
unsetopt CORRECT          # auto-correct commands
unsetopt CORRECT_ALL      # auto-correct all arguments
ENABLE_CORRECTION="false"

# Autocompletion settings
# Load completion system
autoload -Uz compinit && compinit

# Case insensitive completion
zstyle ':completion:*' matcher-list 'm:{a-zA-Z}={A-Za-z}'

# Menu completion (equivalent to your bind settings)
zstyle ':completion:*' menu select
bindkey '^[[Z' reverse-menu-complete # Shift-Tab for reverse menu completion

# Aliases
alias vim="nvim"
alias ..="cd .."
alias ...='cd ../..'
alias ....='cd ../../..'

alias ll='eza -lag --group-directories-first --icons'
alias ls='eza'

alias rmall='rm -rf .[^.]* *'

alias gs='git status --short'
alias gl='git log --all --format="%C(yellow)%h%Creset %C(cyan)%ad%Creset%C(green)%d%Creset %s" --date=format:"%Y-%m-%d %H:%M" --color=always | \
  fzf --ansi \
      --preview "git show --color=always {1}" \
      --bind "enter:execute(git show --color=always {1} | less -R)"'
alias gb='git branch -a'
alias gclean='git branch | grep -v "main\|develop\|master" | xargs git branch -D'
alias gf='git fetch --all -p'
alias gm='git commit -m'
alias gam='git commit --amend --no-edit'
alias gp='git push'
alias gad='git add .'

alias bat='bat --pager=never'
alias more='bat -p --pager=never'

alias pn="pnpm"

alias config='code ~/git/perso/personal.config.macos'

alias bu='mac update'

# Interactive git checkout local branche
gbs() {
  local branches branch
  branches=$(git branch --format='%(refname:short)')
  branch=$(echo "$branches" | fzf --prompt="Checkout branch: " --height=40% --border)
  if [[ -n "$branch" ]]; then
    git checkout "$branch"
  else
    echo "No branch selected."
  fi
}

ip() {
  # Fetch the public IP address
  public_ip=$(curl -s https://api.ipify.org)
  if [[ -z "$public_ip" ]]; then
    echo "Unable to fetch public IP. Please check your internet connection or try again later."
    return 1
  fi

  # Fetch geolocation info (country, city, region, postal, org) using wget
  geo_info=$(wget -qO- "https://ipapi.co/${public_ip}/json/")
  country=$(echo "$geo_info" | jq -r '.country_name // empty')
  city=$(echo "$geo_info" | jq -r '.city // empty')
  region=$(echo "$geo_info" | jq -r '.region // empty')
  postal=$(echo "$geo_info" | jq -r '.postal // empty')
  org=$(echo "$geo_info" | jq -r '.org // empty')

  # Output in a prettified format
  echo "Public IP   : ${public_ip}"
  echo "Country     : ${country}"
  echo "City        : ${city}"
  echo "Region      : ${region}"
  echo "Postal Code : ${postal}"
  echo "Org         : ${org}"
}

guid_from_string() {
  local input hash variant_source variant third_rest fourth_rest guid

  if [[ -z "$*" ]]; then
    echo "Usage: guid_from_string <string>"
    return 1
  fi

  input="$*"

  if command -v md5 >/dev/null 2>&1; then
    hash=$(printf '%s' "$input" | md5 -q)
  elif command -v md5sum >/dev/null 2>&1; then
    hash=$(printf '%s' "$input" | md5sum | awk '{print $1}')
  elif command -v shasum >/dev/null 2>&1; then
    hash=$(printf '%s' "$input" | shasum -a 256 | awk '{print $1}' | cut -c1-32)
  else
    echo "Error: no supported hash command found (md5, md5sum, or shasum)."
    return 1
  fi

  hash=${hash:l}
  third_rest=${hash[14,16]}
  variant_source=${hash[17]}
  fourth_rest=${hash[18,20]}
  variant=$(( (16#${variant_source} & 3) + 8 ))

  printf -v guid '%s-%s-3%s-%x%s-%s' \
    "${hash[1,8]}" "${hash[9,12]}" "$third_rest" "$variant" "$fourth_rest" "${hash[21,32]}"

  echo "$guid"
}
alias cop="copilot --yolo --session-id=$(guid_from_string $(pwd))"

colima-clean() {
  gum style \
    --foreground 141 --border-foreground 141 --border double \
    --align center --width 50 --margin "1 0" \
    "  Docker & Colima — Full Clean  "

  if ! colima status 2>&1 | grep -q "is running"; then
    gum style --foreground 214 --bold "⚠ Colima is not running. Please start it first with: colima start"
    return 1
  fi

  gum confirm "This will destroy ALL containers, images, volumes and Colima instances. Continue?" || return 0

  _gum_step() {
    local label="$1"; shift
    gum spin --spinner dot --title "$label" -- "$@"
    gum style --foreground 82 "  ✓ $label"
  }

  _gum_step "Stopping running containers"      sh -c 'docker ps -q | xargs -r docker stop'
  _gum_step "Removing all containers"          sh -c 'docker ps -aq | xargs -r docker rm -f'
  _gum_step "Removing all images"              sh -c 'docker images -q | xargs -r docker rmi -f'
  _gum_step "Removing all volumes"             sh -c 'docker volume ls -q | xargs -r docker volume rm'
  _gum_step "Removing custom networks"         sh -c 'docker network ls --filter type=custom -q | xargs -r docker network rm'
  _gum_step "Pruning Docker system"            docker system prune -af --volumes
  _gum_step "Stopping Colima"                  sh -c 'colima stop --all 2>/dev/null || true'
  _gum_step "Deleting Colima instances"        sh -c '
    colima list -j 2>/dev/null | jq -r ".[].name // empty" | while read -r p; do
      colima delete --force "$p" 2>/dev/null || true
    done
    colima delete --force 2>/dev/null || true
  '
  _gum_step "Removing Colima data directory"   rm -rf "$HOME/.colima"

  echo ""
  gum style --foreground 82 --bold "All done! Docker and Colima have been fully cleaned."
}

export JAVA_HOME="/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home"
export ANDROID_HOME="$HOME/Library/Android/sdk"
export DOTNET_ROOT="$HOME/.dotnet"
export BUN_INSTALL="$HOME/.bun"

export PATH="$ANDROID_HOME/cmdline-tools/latest/bin:$PATH"
export PATH="$ANDROID_HOME/emulator:$PATH"
export PATH="$ANDROID_HOME/platform-tools:$PATH"
export PATH="/opt/homebrew/opt/openjdk@17/bin:$PATH"
export PATH="$HOME/.local/bin:$PATH"
export PATH="$PATH:$HOME/.lmstudio/bin"
export PATH="$PATH:$DOTNET_ROOT"
export PATH="$PATH:$DOTNET_ROOT/tools"
export PATH="$PATH:/Users/nanslaupretre/.lmstudio/bin"
export PATH="$BUN_INSTALL/bin:$PATH"

[ -f ~/.fzf.zsh ] && source ~/.fzf.zsh
[ -s "$HOME/.bun/_bun" ] && source "$HOME/.bun/_bun"

eval "$(starship init zsh)"
