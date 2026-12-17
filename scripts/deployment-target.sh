minimum_macos=26.0
host_target="arm64-apple-macos$minimum_macos"

verify_deployment_target() {
  local version
  version=$(xcrun vtool -show-build "$1" | awk '$1 == "minos" { print $2 }')
  [[ "$version" = "$minimum_macos" ]] || {
    echo "Expected macOS $minimum_macos in $1, found $version." >&2
    return 1
  }
}
