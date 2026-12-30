#!/usr/bin/env bash
# Run as the desktop user. Publish only complete reports for one generation.
set -euo pipefail
umask 077
target=$(readlink -e /run/current-system)
state=${XDG_STATE_HOME:-$HOME/.local/state}/security-reports
mkdir -p "$state"
work=$(mktemp -d "$state/.work.XXXXXXXX")
trap 'rm -rf -- "$work"' EXIT
cd "$work"
case "$1" in
vulnix)
  status=0
  vulnix --closure --json "$target" >vulnix.json || status=$?
  # vulnix returns 2 for findings and for runtime errors. Require valid output.
  case "$status" in
  0 | 2) ;;
  *) exit "$status" ;;
  esac
  count=$(jq -es 'select(length == 1) | .[0] | select(type == "array") | length' vulnix.json)
  if ((status == 2 && count == 0)); then exit 2; fi
  mv vulnix.json "$state/"
  echo "$target: $count packages with possible vulnerabilities"
  ;;
sbomnix)
  sbomnix "$target" --exclude-meta --exclude-cpe-matching
  jq -e '.bomFormat == "CycloneDX"' sbom.cdx.json >/dev/null
  jq -e '.spdxVersion | startswith("SPDX-")' sbom.spdx.json >/dev/null
  tar -czf sbom.tar.gz sbom.cdx.json sbom.spdx.json sbom.csv
  mv sbom.tar.gz "$state/"
  echo "Saved inventory for $target"
  ;;
*) exit 64 ;;
esac
