#!/usr/bin/env bash
# Build an installable ForeverCompanion ZIP, stamped with the commit it came from.
#
# The TOC in the tree carries "unknown" as its commit, which is the honest answer for a working
# copy. This script writes the real one into the copy it packages, so /fc debug and /fc export
# inside the game name the exact tree a screenshot came from (review finding RC1-P2). The tree
# itself is never modified.
set -euo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd)
cd "$ROOT"

LABEL=${1:-internal}
COMMIT=$(git rev-parse --short=12 HEAD)
DIRTY=""
if ! git diff --quiet HEAD -- addon tools pipeline; then DIRTY="-dirty"; fi
VERSION=$(sed -n 's/^## Version: //p' addon/ForeverCompanion/ForeverCompanion.toc)

OUT="$ROOT/dist"
STAGE=$(mktemp -d)
trap 'rm -rf "$STAGE"' EXIT
mkdir -p "$OUT"

cp -R addon/ForeverCompanion "$STAGE/ForeverCompanion"
TOC="$STAGE/ForeverCompanion/ForeverCompanion.toc"
# BSD and GNU sed disagree about -i, so write through a temporary file instead.
sed -e "s/^## X-Build-Commit: .*/## X-Build-Commit: ${COMMIT}${DIRTY}/" \
    -e "s/^## X-Build-Label: .*/## X-Build-Label: ${LABEL}/" \
    "$TOC" > "$TOC.new" && mv "$TOC.new" "$TOC"

ZIP="$OUT/ForeverCompanion-${VERSION}-${LABEL}.zip"
rm -f "$ZIP"
(cd "$STAGE" && zip -qr "$ZIP" ForeverCompanion)

echo "version:  $VERSION"
echo "commit:   ${COMMIT}${DIRTY}"
echo "label:    $LABEL"
echo "zip:      $ZIP"
echo "sha256:   $(shasum -a 256 "$ZIP" | cut -d' ' -f1)"
echo "bytes:    $(wc -c < "$ZIP" | tr -d ' ')"
