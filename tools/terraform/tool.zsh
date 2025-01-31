DESC="Terraform from the HashiCorp tap"
CATEGORY="Dev"

prepare() {
  step "tap hashicorp/tap" --unless package_installed tap hashicorp/tap -- brew tap hashicorp/tap
  step "trust hashicorp/tap/terraform" --unless terraform_trusted -- brew trust hashicorp/tap/terraform
}

terraform_trusted() {
  brew trust --json v1 | grep -q '"hashicorp/tap/terraform"'
}
