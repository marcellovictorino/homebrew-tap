#!/bin/bash
set -euo pipefail

version=8.30.1
case "$(uname -s):$(uname -m)" in
  Linux:x86_64)
    platform=linux_x64
    digest=551f6fc83ea457d62a0d98237cbad105af8d557003051f41f3e7ca7b3f2470eb
    checksum_tool=sha256sum
    ;;
  Darwin:arm64)
    platform=darwin_arm64
    digest=b40ab0ae55c505963e365f271a8d3846efbc170aa17f2607f13df610a9aeb6a5
    checksum_tool=shasum
    ;;
  Darwin:x86_64)
    platform=darwin_x64
    digest=dfe101a4db2255fc85120ac7f3d25e4342c3c20cf749f2c20a18081af1952709
    checksum_tool=shasum
    ;;
  *)
    echo "error: unsupported Gitleaks runner platform" >&2
    exit 1
    ;;
esac

archive="gitleaks_${version}_${platform}.tar.gz"
cd "$RUNNER_TEMP"
curl --fail --location --silent --show-error \
  "https://github.com/gitleaks/gitleaks/releases/download/v${version}/${archive}" \
  --output "$archive"
if [[ "$checksum_tool" = sha256sum ]]; then
  printf '%s  %s\n' "$digest" "$archive" | sha256sum --check
else
  printf '%s  %s\n' "$digest" "$archive" | shasum -a 256 -c
fi
tar -xzf "$archive" -C "$RUNNER_TEMP" gitleaks
printf '%s\n' "$RUNNER_TEMP" >> "$GITHUB_PATH"
