#!/usr/bin/env bash
# Every offline check, in the order that fails fastest.
set -euo pipefail
cd "$(dirname "$0")/.."

PY=${PY:-.venv/bin/python}
[ -x "$PY" ] || PY=python3

echo "== addon static check"
"$PY" tools/check_addon.py

echo "== lua syntax"
if command -v luajit >/dev/null; then
  find addon -name '*.lua' -print0 | xargs -0 -n1 luajit -bl >/dev/null
  echo "all Lua files parse"
else
  echo "skipped: luajit not installed"
fi

echo "== pipeline tests"
(cd pipeline && "../$PY" -m pytest ../tests -q)

echo "== data validation"
(cd pipeline && "../$PY" -m forevercompanion_data.cli --offline verify)

echo "== addon engine tests"
if command -v luajit >/dev/null; then
  luajit tests/lua/run.lua .
else
  echo "skipped: luajit not installed"
fi
