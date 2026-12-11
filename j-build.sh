#!/bin/bash
# MTMR-J local build: Release, signed with the local Apple Development identity (stable signature keeps
# macOS permissions across rebuilds). Usage: ./j-build.sh
# Needs a .j-local file (not committed) with:  XCODE=/path/to/Xcode.app  TEAM=<team id>
set -euo pipefail
cd "$(dirname "$0")"
[ -f .j-local ] || { echo "missing .j-local (XCODE=..., TEAM=...)"; exit 1; }
source .j-local
export DEVELOPER_DIR="$XCODE/Contents/Developer"
# upstream's build phase bumps CFBundleVersion in Info.plist on every build; keep the file as committed
# (no noise in our diffs, no conflicts with upstream's own release bumps)
trap 'git checkout -q -- MTMR/Info.plist' EXIT
DD="${DERIVED:-$HOME/Library/Developer/Xcode/DerivedData/MTMR-J}"
xcodebuild -scheme MTMR -configuration Release -derivedDataPath "$DD" -quiet \
  CODE_SIGN_STYLE=Manual CODE_SIGN_IDENTITY="Apple Development" DEVELOPMENT_TEAM="$TEAM" \
  OTHER_CODE_SIGN_FLAGS="--timestamp=none" build
echo "$DD/Build/Products/Release/MTMR.app"
