#!/usr/bin/env python3
"""Static checks on the addon folder, in the spirit of the Forever platform rules.

- the TOC declares Interface 16001
- every .lua file on disk is listed in the TOC, and every listed file exists (case-sensitive)
- SavedVariables are prefixed with the addon name
- files are UTF-8 without a BOM and use LF endings
- no file creates a global other than the allowed ones
- no dead Classic global is called anywhere
"""

from __future__ import annotations

import re
import shutil
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
ADDON = ROOT / "addon" / "ForeverCompanion"
NAME = "ForeverCompanion"
REQUIRED_INTERFACE = "16001"

DEAD_GLOBALS = [
    "GetItemInfo", "GetItemCount", "GetContainerItemInfo", "GetSpellInfo", "GetSpellCooldown",
    "UnitAura", "UnitBuff", "UnitDebuff", "GetTalentInfo", "GetNumTalentTabs",
    "GetNumSkillLines", "GetQuestLogTitle", "IsAddOnLoaded", "GetAddOnMetadata",
    "SendAddonMessage", "CombatLogGetCurrentEventInfo", "GetMouseFocus", "EasyMenu",
    "InterfaceOptions_AddCategory", "GetSpecialization",
]
ALLOWED_GLOBALS = re.compile(r"^(?:" + NAME + r"\w*|SLASH_\w+|BINDING_\w+)$")


def globals_touched(path: Path) -> tuple[set[str], set[str]]:
    """Globals this file writes and reads, from LuaJIT's bytecode listing.

    A regex cannot tell a global store from a table field or a local reassignment; the
    compiler can. GSET is a global store, GGET a global load.
    """
    listing = subprocess.run(
        ["luajit", "-bl", str(path)], capture_output=True, text=True, check=True
    ).stdout
    written, read = set(), set()
    for match in re.finditer(r"\b(GSET|GGET)\b.*?;\s*\"([^\"]+)\"", listing):
        (written if match.group(1) == "GSET" else read).add(match.group(2))
    return written, read


def main() -> int:
    errors: list[str] = []
    have_luajit = shutil.which("luajit") is not None
    if not have_luajit:
        print("note: luajit not found, skipping the global and dead-API checks")
    toc = ADDON / f"{NAME}.toc"
    if not toc.exists():
        print(f"FAIL no TOC at {toc}")
        return 1

    raw = toc.read_bytes()
    if raw.startswith(b"\xef\xbb\xbf"):
        errors.append("TOC starts with a BOM")
    text = raw.decode("utf-8")

    interfaces = re.findall(r"^##\s*Interface:\s*(.+)$", text, re.M)
    if not interfaces:
        errors.append("TOC declares no Interface")
    elif interfaces[0].split(",")[0].strip() != REQUIRED_INTERFACE:
        errors.append(f"TOC Interface must start with {REQUIRED_INTERFACE}, got {interfaces[0]}")

    for directive in ("SavedVariables", "SavedVariablesPerCharacter"):
        for line in re.findall(rf"^##\s*{directive}:\s*(.+)$", text, re.M):
            for var in (v.strip() for v in line.split(",")):
                if not var.startswith(NAME):
                    errors.append(f"{directive} {var!r} is not prefixed with {NAME}")

    listed = [
        line.strip().replace("\\", "/")
        for line in text.splitlines()
        if line.strip() and not line.strip().startswith("#")
    ]
    for rel in listed:
        if not (ADDON / rel).exists():
            errors.append(f"TOC lists {rel} which does not exist")

    on_disk = {
        str(p.relative_to(ADDON)).replace("\\", "/")
        for p in ADDON.rglob("*.lua")
    }
    for rel in sorted(on_disk - set(listed)):
        errors.append(f"{rel} is on disk but not listed in the TOC")

    for rel in sorted(on_disk):
        path = ADDON / rel
        raw = path.read_bytes()
        if raw.startswith(b"\xef\xbb\xbf"):
            errors.append(f"{rel} starts with a BOM")
        if b"\r\n" in raw:
            errors.append(f"{rel} uses CRLF line endings")
        source = raw.decode("utf-8")
        if rel.startswith("Data/"):
            continue  # generated tables
        if not source.startswith("local ADDON, ns = ..."):
            errors.append(f"{rel} does not start with `local ADDON, ns = ...`")
        if not have_luajit:
            continue
        written, read = globals_touched(path)
        for name in sorted(written):
            if not ALLOWED_GLOBALS.match(name):
                errors.append(f"{rel} assigns the global {name}")
        for name in sorted(read & set(DEAD_GLOBALS)):
            errors.append(f"{rel} uses the dead Classic global {name}")

    for error in errors:
        print(f"FAIL {error}")
    if errors:
        print(f"\n{len(errors)} problem(s)")
        return 1
    print(f"addon check: ok ({len(on_disk)} Lua files, Interface {REQUIRED_INTERFACE})")
    return 0


if __name__ == "__main__":
    sys.exit(main())
