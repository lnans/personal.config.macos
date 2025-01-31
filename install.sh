#!/bin/zsh
# Bootstraps a fresh Mac (Xcode command line tools, Homebrew, gum), then runs `mac install`.
# Arguments are passed through, e.g. ./install.sh --all --yes

set -e

REPO_DIR="${0:A:h}"

if ! xcode-select -p >/dev/null 2>&1; then
	xcode-select --install
	print "Finish the Xcode command line tools installation, then run this script again."
	exit 1
fi

if [[ ! -x /opt/homebrew/bin/brew ]]; then
	NONINTERACTIVE=1 /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
fi
eval "$(/opt/homebrew/bin/brew shellenv)"

export HOMEBREW_NO_AUTO_UPDATE=1 HOMEBREW_NO_ENV_HINTS=1 HOMEBREW_NO_ASK=1
brew list gum >/dev/null 2>&1 || brew install gum

exec "$REPO_DIR/mac" install "$@"
