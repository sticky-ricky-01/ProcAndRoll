#!/bin/sh
# Copy after each edit. KoLmafia resolves symlinks outside relay/ as external.
# Unlike a normal git install, also put the offline suite under scripts/tests/.
set -eu

root=${1:-"$HOME/KoLmafia"}
if [ ! -d "$root/settings" ]; then
	echo "Expected a KoLmafia root with a settings/ directory: $root" >&2
	exit 1
fi

repo=$(cd "$(dirname "$0")/.." && pwd)
mkdir -p "$root/relay" "$root/scripts/tests"
cp "$repo"/relay/*.ash "$repo"/relay/*.js "$root/relay/"
cp "$repo"/scripts/*.ash "$root/scripts/"
cp "$repo"/tests/*.test.ash "$root/scripts/tests/"
echo "Installed relay files, scripts and tests into $root"
