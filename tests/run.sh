#!/usr/bin/env sh
set -eu

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
NVIM_BIN=${NVIM_BIN:-nvim}
TEST_HOME=$(mktemp -d "${TMPDIR:-/tmp}/nvim-ipynb-tests.XXXXXX")

trap 'rm -rf "$TEST_HOME"' EXIT HUP INT TERM

export NOTEBOOK_TEST_ROOT=$ROOT
export XDG_CONFIG_HOME=$TEST_HOME/config
export XDG_DATA_HOME=$TEST_HOME/data
export XDG_STATE_HOME=$TEST_HOME/state
export XDG_CACHE_HOME=$TEST_HOME/cache

"$NVIM_BIN" \
  --headless \
  --noplugin \
  -i NONE \
  -u "$ROOT/tests/minimal_init.lua" \
  -l "$ROOT/tests/run.lua"

if find "$ROOT/tests" -type f -name '*_test.py' -print -quit | grep -q .; then
  "${PYTHON_BIN:-python3}" \
    -m unittest discover \
    -s "$ROOT/tests" \
    -p '*_test.py'
fi
