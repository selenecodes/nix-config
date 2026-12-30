#!/usr/bin/env bash
# Test without reaching the Nix daemon or downloading vulnerability feeds.
set -euo pipefail
root=$(mktemp -d)
trap 'rm -rf -- "$root"' EXIT
export XDG_STATE_HOME="$root"
reports=$root/security-reports
readlink() { echo /nix/store/test-system; }
vulnix() {
  [[ $* == '--closure --json /nix/store/test-system' ]] || return 3
  echo "$response"
  return 2
}
sbomnix() {
  [[ $1 == /nix/store/test-system ]] || return 1
  echo '{"bomFormat":"CycloneDX"}' >sbom.cdx.json
  echo '{"spdxVersion":"SPDX-2.3"}' >sbom.spdx.json
  echo package >sbom.csv
}
export -f readlink vulnix sbomnix
export response='[{"name":"test"}]'
bash scripts/closure-report.sh vulnix
for response in '' 'bad JSON' '[]' '{}'; do
  if bash scripts/closure-report.sh vulnix 2>/dev/null; then exit 1; fi
done
jq -e '.[0].name == "test"' "$reports/vulnix.json"
bash scripts/closure-report.sh sbomnix
tar -tzf "$reports/sbom.tar.gz" sbom.spdx.json sbom.cdx.json sbom.csv
[[ $(stat -c %a "$reports") == 700 ]]
