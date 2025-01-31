DESC=".NET SDK (LTS) and the Azure Artifacts credential provider"
CATEGORY="Languages"

DOTNET_INSTALLER="$HOME/.local/bin/dotnet-install"
DOTNET="$HOME/.dotnet/dotnet"
DOTNET_RELEASES_URL="https://builds.dotnet.microsoft.com/dotnet/release-metadata/releases-index.json"

setup() {
  step "dotnet-install script" --unless test -x "$DOTNET_INSTALLER" -- download_dotnet_installer
  step "Azure Artifacts credential provider" --unless test -d "$HOME/.nuget/plugins/netcore/CredentialProvider.Microsoft" -- \
    sh -c 'curl -fsSL https://aka.ms/install-artifacts-credprovider.sh | bash'
  step ".NET SDK (LTS)" --unless test -x "$HOME/.dotnet/dotnet" -- "$DOTNET_INSTALLER" --channel LTS
}

download_dotnet_installer() {
  mkdir -p "${DOTNET_INSTALLER:h}" &&
    curl -fsSL https://dot.net/v1/dotnet-install.sh -o "$DOTNET_INSTALLER" &&
    chmod +x "$DOTNET_INSTALLER"
}

# mac update: latest SDK of the newest supported LTS and STS channels, then global tools.
update() {
  [[ -x "$DOTNET" ]] || return 0
  export DOTNET_ROOT="$HOME/.dotnet" DOTNET_NOLOGO=true DOTNET_CLI_TELEMETRY_OPTOUT=true DOTNET_SKIP_FIRST_TIME_EXPERIENCE=true
  local releases type channel sdk id current latest
  releases="$(curl -fsSL "$DOTNET_RELEASES_URL")" || {
    _step_report failed "fetch .NET releases"
    return 0
  }
  for type in lts sts; do
    read -r channel sdk <<<"$(dotnet_latest_channel "$type" <<<"$releases")"
    [[ "$sdk" == [0-9]* ]] || continue
    step ".NET $channel ${(U)type} · SDK $sdk" --unless dotnet_sdk_installed "$sdk" -- dotnet_install_sdk "$sdk"
  done
  for id current latest in ${=$(dotnet_outdated_tools)}; do
    step ".NET tool $id $current → $latest" -- "$DOTNET" tool update -g "$id"
  done
}

# Prints "channel latest-sdk" for the newest channel of a release type (lts|sts) still supported.
dotnet_latest_channel() {
  jq -r --arg type "$1" '
    [."releases-index"[] | select(."release-type" == $type and (."support-phase" == "active" or ."support-phase" == "maintenance"))]
    | max_by(."channel-version" | split(".") | map(tonumber)) // empty
    | "\(."channel-version") \(."latest-sdk")"'
}

dotnet_sdk_installed() {
  "$DOTNET" --list-sdks | grep -q "^$1 "
}

# Refreshes dotnet-install first: older copies may not know the newest channels.
dotnet_install_sdk() {
  download_dotnet_installer && "$DOTNET_INSTALLER" --version "$1"
}

# Prints "id installed latest" for every global tool with a newer stable version on NuGet.
dotnet_outdated_tools() {
  local id version latest
  "$DOTNET" tool list -g | tail -n +3 | while read -r id version _; do
    latest="$(curl -fsSL "https://api.nuget.org/v3-flatcontainer/${(L)id}/index.json" 2>/dev/null |
      jq -r '[.versions[] | select(contains("-") | not)] | last // empty')"
    [[ -n "$latest" && "$latest" != "$version" ]] && print -r -- "$id $version $latest"
  done
}
