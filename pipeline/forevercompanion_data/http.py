"""Polite cached HTTP. One request at a time per host, named UA, ETag revalidation."""

from __future__ import annotations

import json
import time
import urllib.error
import urllib.request
from pathlib import Path

from . import USER_AGENT

CACHE = Path(__file__).resolve().parent.parent / ".cache"


def _meta_path(dest: Path) -> Path:
    return dest.with_suffix(dest.suffix + ".meta.json")


def fetch(url: str, name: str, *, offline: bool = False) -> Path:
    """Download `url` to the cache as `name`; return the local path.

    With `offline=True`, use the cached copy or fail. Otherwise revalidate with ETag:
    a 304 leaves the cached bytes in place.
    """
    CACHE.mkdir(parents=True, exist_ok=True)
    dest = CACHE / name
    meta_file = _meta_path(dest)
    meta = json.loads(meta_file.read_text()) if meta_file.exists() else {}

    if offline:
        if not dest.exists():
            raise FileNotFoundError(f"offline build but {dest} is not cached")
        return dest

    req = urllib.request.Request(url, headers={"User-Agent": USER_AGENT})
    if dest.exists() and meta.get("etag"):
        req.add_header("If-None-Match", meta["etag"])

    try:
        with urllib.request.urlopen(req, timeout=120) as resp:
            body = resp.read()
            etag = resp.headers.get("ETag", "")
    except urllib.error.HTTPError as exc:
        if exc.code == 304 and dest.exists():
            return dest
        if exc.code == 429:
            wait = int(exc.headers.get("Retry-After", "30"))
            time.sleep(wait)
            return fetch(url, name)
        raise

    dest.write_bytes(body)
    meta_file.write_text(
        json.dumps({"url": url, "etag": etag, "retrieved": time.strftime("%Y-%m-%d")})
    )
    return dest


def retrieved(name: str) -> str:
    meta_file = _meta_path(CACHE / name)
    if meta_file.exists():
        return json.loads(meta_file.read_text()).get("retrieved", "")
    return ""
