#!/bin/bash
# Builds build/Plop.zip, the file to attach to a GitHub release.
set -euo pipefail
cd "$(dirname "$0")/.."

./scripts/build.sh --universal
rm -f build/Plop.zip
ditto -c -k --keepParent build/Plop.app build/Plop.zip
echo "Packaged build/Plop.zip"
