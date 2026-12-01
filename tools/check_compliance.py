#!/usr/bin/env python3
"""Automated Blizzard-compliance checks over the addon folder.

These are mechanical checks against BLIZZARD_COMPLIANCE.md's rules. They cannot prove
compliance — only a human reading the policy and the code can — but they fail the build on
the specific things this addon must never contain.

Exit 0 = every check passed. Exit 1 = at least one violation.
"""

from __future__ import annotations

import re
import shutil
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
ADDON = ROOT / "addon" / "ForeverCompanion"

# Globals an addon must not reach for. Each entry: (name, why it is forbidden here).
FORBIDDEN_GLOBALS = {
    # Arbitrary code execution / obfuscation
    "loadstring": "arbitrary code execution; also the usual vehicle for obfuscated payloads",
    "load": "arbitrary code execution",
    "loadfile": "loads code from disk at runtime",
    "dofile": "loads code from disk at runtime",
    "RunScript": "executes a string as code",
    "setfenv": "environment manipulation",
    "getfenv": "environment manipulation",
    # Secure/protected action machinery. A reference addon has no business here, and misuse
    # is exactly what the protected-action rules exist to stop.
    "WrapScript": "secure snippet machinery; not needed by a reference addon",
    "RunAttribute": "secure snippet machinery",
    "SecureCmdOptionParse": "secure command machinery",
    "ClickTargetTradeButton": "automates a protected action",
    "AcceptTrade": "automates trading",
    "InitiateTrade": "automates trading",
    "UseContainerItem": "automates item use",
    "PickupContainerItem": "automates inventory manipulation",
    "DeleteCursorItem": "destroys the player's items",
    "LootSlot": "automates looting",
    "ConfirmLootSlot": "automates looting",
    "RepopMe": "automates a gameplay decision",
    "AcceptResurrect": "automates a gameplay decision",
    "CastSpellByName": "automates combat",
    "CastSpellByID": "automates combat",
    "UseAction": "automates combat",
    "UseItemByName": "automates item use",
    "TargetUnit": "automates targeting",
    "TargetNearestEnemy": "automates targeting",
    "AttackTarget": "automates combat",
    "MoveForwardStart": "automates movement",
    "TurnLeftStart": "automates movement",
    "JumpOrAscendStart": "automates movement",
    "FollowUnit": "automates movement",
    "AcceptQuest": "automates questing",
    "CompleteQuest": "automates questing",
    "SelectGossipOption": "automates NPC interaction",
    "BuyMerchantItem": "automates vending",
    "SellCursorItem": "automates vending",
    "PlaceAuctionBid": "automates the auction house",
    "PostAuction": "automates the auction house",
    "DoTradeSkill": "automates crafting",
    "CraftItem": "automates crafting",
    "SendMail": "automates mail",
    "RandomRoll": "automates a social action",
    # Anything resembling an external channel
    "socket": "no network access from an addon",
    "io": "no file access from an addon",
    "os": "no operating-system access from an addon",
    "require": "no module loading from an addon",
    "package": "no module loading from an addon",
    "debug": "debug library access",
    "collectgarbage": "not needed; perturbs the client's memory management",
}

# Patterns that must not appear in source text.
FORBIDDEN_PATTERNS = [
    # URLs may appear only as inert credit and provenance strings, from sources we document.
    # WoW's Lua has no network API, so a URL cannot be fetched from here — but an unexpected
    # one is still a signal worth failing on.
    (r"\bhttps?://(?!\S*(?:foreverdb\.net|everloot\.app|gblaku\.github\.io|github\.com"
     r"|gnu\.org|worldofwarcraft\.blizzard\.com|foreverbase\.org|eternadex\.com|conquestcapped\.com|youtube\.com))",
     "an unexpected URL in addon source"),
    (r"\b(?:api[_-]?key|bearer|authorization)\s*[=:]", "a credential in addon source"),
    (r"issecretvalue\s*\)\s*(?:==|~=)\s*(?:false|nil)",
     "a comparison that looks like an attempt to work around secrecy"),
    (r"\bC_Secrets\s*\.\s*(?!Should|Get)", "an unexpected C_Secrets call"),
    (r"COMBAT_LOG_EVENT", "the combat log is restricted on Forever; do not register for it"),
    (r"\\x[0-9a-fA-F]{2}\\x[0-9a-fA-F]{2}", "escaped byte sequences suggesting obfuscation"),
]

# Files that make the addon more than "conventional addon files installed to Interface/AddOns".
FORBIDDEN_EXTENSIONS = {
    ".exe", ".dll", ".so", ".dylib", ".bat", ".cmd", ".ps1", ".sh", ".vbs", ".jar",
    ".py", ".js", ".bin",
}
ALLOWED_EXTENSIONS = {".lua", ".xml", ".toc", ".tga", ".blp", ".png", ".ogg", ".mp3", ".ttf",
                      ".md", ".txt"}


def bytecode_globals(path: Path) -> tuple[set[str], set[str]]:
    listing = subprocess.run(["luajit", "-bl", str(path)],
                             capture_output=True, text=True, check=True).stdout
    written, read = set(), set()
    for match in re.finditer(r"\b(GSET|GGET)\b.*?;\s*\"([^\"]+)\"", listing):
        (written if match.group(1) == "GSET" else read).add(match.group(2))
    return written, read


def main() -> int:
    errors: list[str] = []
    have_luajit = shutil.which("luajit") is not None
    if not have_luajit:
        errors.append("luajit is required for the compliance scan but was not found")

    files = sorted(p for p in ADDON.rglob("*") if p.is_file())
    if not files:
        print(f"FAIL no addon files under {ADDON}")
        return 1

    for path in files:
        rel = path.relative_to(ADDON)
        suffix = path.suffix.lower()
        if suffix in FORBIDDEN_EXTENSIONS:
            errors.append(f"{rel}: a {suffix} file must not ship inside the addon folder")
        elif suffix not in ALLOWED_EXTENSIONS:
            errors.append(f"{rel}: unexpected file type {suffix or '(none)'} in the addon")

        if suffix != ".lua":
            continue

        source = path.read_text(encoding="utf-8")
        for pattern, why in FORBIDDEN_PATTERNS:
            for match in re.finditer(pattern, source):
                line = source[: match.start()].count("\n") + 1
                errors.append(f"{rel}:{line}: {why} ({match.group(0)[:48]!r})")

        if have_luajit and not str(rel).startswith("Data"):
            _, read = bytecode_globals(path)
            for name in sorted(read & set(FORBIDDEN_GLOBALS)):
                errors.append(f"{rel}: uses {name} — {FORBIDDEN_GLOBALS[name]}")

    # The restriction gate must fail closed: with no way to ask, it must answer "restricted".
    gate = (ADDON / "Core" / "Restrictions.lua").read_text(encoding="utf-8")
    if "FAIL CLOSED" not in gate:
        errors.append("Core/Restrictions.lua: the fail-closed contract is not documented")
    if not re.search(r"if not R\.CanDetectRestrictions\(\) then\s*\n\s*return true", gate):
        errors.append("Core/Restrictions.lua: AnyActive does not fail closed")
    if not re.search(r"if not R\.CanDetectSecrets\(\) then return true end", gate):
        errors.append("Core/Restrictions.lua: IsSecret does not fail closed")

    # Every module that reads character state must go through the gate.
    for name in ("Scanner.lua", "Role.lua"):
        source = (ADDON / "Modules" / name).read_text(encoding="utf-8")
        if "ns.Restrictions" not in source:
            errors.append(f"Modules/{name}: reads character state without the restriction gate")

    for error in errors:
        print(f"FAIL {error}")
    if errors:
        print(f"\n{len(errors)} compliance problem(s)")
        return 1
    print(f"compliance check: ok ({len(files)} addon files scanned)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
