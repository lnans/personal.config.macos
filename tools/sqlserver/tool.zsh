DESC="sqlpackage plus sqlserver and bacpac commands"
CATEGORY="Databases"
DEPENDS=(docker dotnet)

DOTNET="$HOME/.dotnet/dotnet"

setup() {
  export DOTNET_ROOT="$HOME/.dotnet" DOTNET_NOLOGO=true DOTNET_CLI_TELEMETRY_OPTOUT=true DOTNET_SKIP_FIRST_TIME_EXPERIENCE=true
  step "sqlpackage" --unless sqlpackage_installed -- "$DOTNET" tool install -g microsoft.sqlpackage
}

sqlpackage_installed() {
  "$DOTNET" tool list -g | grep -q '^microsoft.sqlpackage '
}
