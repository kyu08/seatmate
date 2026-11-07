#!/usr/bin/env bash
# Clones the picker plugins used by tests/run.sh into .test-plugins/ (or $SEATMATE_TEST_PLUGINS).
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DEST="${SEATMATE_TEST_PLUGINS:-$ROOT/.test-plugins}"
mkdir -p "$DEST"

clone() {
	local repo=$1 name=${1#*/}
	if [ -d "$DEST/$name" ]; then
		echo "exists: $name"
		return
	fi
	git clone --depth 1 --quiet "https://github.com/$repo" "$DEST/$name"
	echo "cloned: $name"
}

clone nvim-lua/plenary.nvim
clone nvim-telescope/telescope.nvim
clone ibhagwan/fzf-lua
clone folke/snacks.nvim
