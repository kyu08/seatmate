#!/usr/bin/env bash
# Clones the picker plugins used by tests/run.sh into .test-plugins/ (or $SEATMATE_TEST_PLUGINS).
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DEST="${SEATMATE_TEST_PLUGINS:-$ROOT/.test-plugins}"
mkdir -p "$DEST"

# clone <owner/repo> [ref]
clone() {
	local repo=$1 ref=${2:-} name=${1#*/}
	if [ -d "$DEST/$name" ]; then
		echo "exists: $name"
		return
	fi
	git -c advice.detachedHead=false clone --depth 1 --quiet ${ref:+--branch "$ref"} "https://github.com/$repo" "$DEST/$name"
	echo "cloned: $name${ref:+ ($ref)}"
}

clone nvim-lua/plenary.nvim
# telescope's default branch requires nvim 0.11; 0.1.8 still supports the 0.10 we test against
clone nvim-telescope/telescope.nvim 0.1.8
clone ibhagwan/fzf-lua
clone folke/snacks.nvim
