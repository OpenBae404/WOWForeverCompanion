import subprocess
import shutil

import pytest

from forevercompanion_data import emit_lua
from forevercompanion_data.schema import Provenance

BUILD = "1.60.1.71139"
PROV = Provenance(
    source="gblaku-kb",
    source_url="https://gblaku.github.io/wow-forever-kb/",
    retrieved="2026-12-01",
    client_build=BUILD,
    phase="pre-raid",
    confidence="HIGH_CONFIDENCE",
    licence="unlicensed-upstream",
).as_dict()


def test_nil_and_false_keys_are_omitted():
    out = emit_lua._val({"a": 1, "b": None, "c": False, "d": "", "e": "x"})
    assert out == '{a=1,e="x"}'


def test_strings_are_escaped():
    assert emit_lua._val('say "hi"\nthere\\') == '"say \\"hi\\"\\nthere\\\\"'


def test_floats_are_stable():
    assert emit_lua._val(37.29) == "37.29"
    assert emit_lua._val(3.5) == "3.5"
    assert emit_lua._val(2.0) == "2"


def test_provenance_is_deduplicated():
    table = emit_lua.ProvTable()
    assert table.ref(dict(PROV)) == 1
    assert table.ref(dict(PROV)) == 1
    assert table.ref({**PROV, "confidence": "CLASSIC_DERIVED"}) == 2
    assert len(table.rows) == 2


def test_emit_is_deterministic_and_parses(tmp_path, monkeypatch):
    monkeypatch.setattr(emit_lua, "ADDON_DATA", tmp_path)
    forever = {7717: {"id": 7717, "name": "Ravager", "invType": 17, "prov": dict(PROV)}}
    classic = {}
    srcs = {7717: [{"kind": "drop", "sourceID": 3, "name": "Herod", "zone": "SM",
                    "minLevel": 40, "maxLevel": 40, "extra": None, "chance": 25.0,
                    "prov": dict(PROV)}]}
    prof = {"Druid": {"weapons": ["Staff"], "armor": {"Leather": 1}}}
    phases = [{"id": "pre-raid", "name": "Launch", "opens": "2026-11-04"}]

    profiles = {"druid-restoration-dungeon": {
        "role": "restoration", "label": "Resto", "classID": 11, "scope": "dungeon",
        "method": "stat-ordering", "minLevel": 20, "maxLevel": 35,
        "weights": {"healing": 1.0}, "quoted": "Healing Power.", "unmapped": {},
        "notes": ["n"], "caveat": "provisional", "prov": dict(PROV)}}
    gaps = [{"id": "g", "role": "all", "minLevel": 36, "maxLevel": 54, "reason": "nothing"}]
    scales = {20: {"healing": 10.0}}
    args = (forever, classic, srcs, prof, phases, BUILD, {"counts": {}}, profiles, gaps,
            scales)

    emit_lua.emit(*args)
    first = {
        f.name: f.read_text()
        for f in sorted(tmp_path.glob("*.lua"))
        if f.name != "Manifest.lua"   # holds a generation timestamp
    }

    emit_lua.emit(*args)
    for name, text in first.items():
        assert (tmp_path / name).read_text() == text, f"{name} is not byte-stable"

    luajit = shutil.which("luajit")
    if not luajit:
        pytest.skip("no luajit available for the Lua syntax gate")
    for f in sorted(tmp_path.glob("*.lua")):
        subprocess.run([luajit, "-bl", str(f)], check=True, capture_output=True)
