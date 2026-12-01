#!/usr/bin/env bash
# Every offline check, in the order that fails fastest.
set -euo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd)
cd "$ROOT"

# Resolve the interpreter to an absolute path: parts of this script run from subdirectories,
# so a relative one ("python3", ".venv/bin/python") breaks there.
if [ -n "${PY:-}" ]; then
  PY=$(command -v "$PY" || echo "$PY")
elif [ -x "$ROOT/.venv/bin/python" ]; then
  PY="$ROOT/.venv/bin/python"
else
  PY=$(command -v python3)
fi
case "$PY" in /*) ;; *) PY="$ROOT/$PY" ;; esac
[ -x "$PY" ] || { echo "no usable python at $PY"; exit 1; }
echo "python: $PY"

echo "== blizzard compliance check"
"$PY" tools/check_compliance.py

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
(cd pipeline && "$PY" -m pytest "$ROOT/tests" -q)

echo "== data validation"
# Prefer the cache so the check is reproducible; a fresh clone (CI) has none, so fetch.
if [ -d pipeline/.cache ]; then
  (cd pipeline && "$PY" -m forevercompanion_data.cli --offline verify)
else
  echo "no local cache, fetching from the source"
  (cd pipeline && "$PY" -m forevercompanion_data.cli verify)
fi

echo "== addon engine tests"
if command -v luajit >/dev/null; then
  luajit tests/lua/run.lua "$ROOT"
else
  echo "skipped: luajit not installed"
fi
