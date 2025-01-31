DESC="@DESC@"
CATEGORY="@CATEGORY@"
DEPENDS=(@DEPENDS@)

# Optional hooks. Brewfile packages, links and bin/ commands are handled for you;
# use step for anything else:
#   step "<label>" --unless <check command...> -- <command...>
#
# prepare() {   # runs before Brewfile packages
# }
#
# setup() {     # runs after packages, links and bin/ commands
# }
#
# update() {    # run by mac update, after Homebrew upgrades
# }
