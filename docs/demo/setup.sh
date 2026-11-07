#!/usr/bin/env bash
# Clones the plugins the README demo config (docs/demo/init.lua) needs on top of the test plugins:
# telescope and plenary from tests/setup.sh, plus kanagawa (colours), noice and nui (command line popup), and
# nvim-treesitter (Go highlighting). Kept separate from tests/setup.sh so CI only clones what the tests use.
#
# nvim ships no Go parser. If none is installed yet, this tries to build one with nvim-treesitter, which needs the
# tree-sitter CLI and a C compiler. That step is best-effort: without a parser the demo falls back to regex syntax
# highlighting and everything else works.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
DEST="${SEATMATE_TEST_PLUGINS:-$ROOT/.test-plugins}"

"$ROOT/tests/setup.sh"

for repo in rebelot/kanagawa.nvim folke/noice.nvim MunifTanjim/nui.nvim nvim-treesitter/nvim-treesitter; do
	name=${repo#*/}
	if [ -d "$DEST/$name" ]; then
		echo "exists: $name"
		continue
	fi
	git -c advice.detachedHead=false clone --depth 1 --quiet "https://github.com/$repo" "$DEST/$name"
	echo "cloned: $name"
done

# Go parser: reuse an installed one, otherwise build it with nvim-treesitter into its runtime/ dir, which
# docs/demo/init.lua puts on the runtimepath (the user's own nvim data dir is left alone)
# -u NONE (not --clean) so parsers in the user's own data dir count too
parser=$(nvim -u NONE --headless -c 'lua io.write(#vim.api.nvim_get_runtime_file("parser/go.so", false) > 0 and "yes" or "no")' -c q 2>&1)
if [ "$parser" = "yes" ]; then
	echo "exists: Go treesitter parser"
elif command -v tree-sitter >/dev/null 2>&1; then
	echo "building the Go treesitter parser (nvim-treesitter install)"
	nvim --clean --headless --cmd "set rtp^=$DEST/nvim-treesitter" \
		-c "lua require('nvim-treesitter').setup({ install_dir = '$DEST/nvim-treesitter/runtime' })" \
		-c "lua require('nvim-treesitter').install({ 'go' }):wait(300000)" -c q ||
		echo "warning: could not build the Go parser; the demo will use regex highlighting" >&2
else
	echo "warning: no Go treesitter parser and no tree-sitter CLI; the demo will use regex highlighting" >&2
fi
