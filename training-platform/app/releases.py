"""Latest beta downloads from GitHub releases (helalrules7/tibyan).

The newest release is often a prerelease, so /releases/latest/download
doesn't work; we ask the API (unauthenticated) and cache the answer."""
from __future__ import annotations

import fnmatch
import json
import threading
import time
import urllib.request

API_URL = "https://api.github.com/repos/helalrules7/tibyan/releases?per_page=5"
RELEASES_PAGE = "https://github.com/helalrules7/tibyan/releases"
CACHE_TTL = 600  # seconds
FAIL_TTL = 60  # retry a failed fetch after a minute, not on every request
# Each platform: glob patterns in order of preference within one release.
# Releases ship per-ABI APKs (flutter build apk --split-per-abi); /download/android
# gives arm64-v8a (nearly every phone), falling back to a universal APK for
# releases that have no split. The other ABIs keep their own links.
PATTERNS = {
    "android": ("*arm64-v8a*.apk", "*universal*.apk"),
    "android-armeabi-v7a": ("*armeabi-v7a*.apk",),
    "android-x86_64": ("*x86_64*.apk",),
    "android-universal": ("*universal*.apk",),
    "macos": ("*macos*.zip",),
    "windows": ("*windows*.zip",),
    "linux": ("*linux-x64*.tar.gz", "*linux.tar.gz"),
    "linux-appimage": ("*x86_64.appimage",),
    "linux-deb": ("*amd64.deb",),
    "linux-arm64": ("*linux-arm64*.tar.gz",),
    "linux-arm64-appimage": ("*aarch64.appimage",),
    "linux-arm64-deb": ("*arm64.deb",),
}

# The Windows installer (Tibyan-Windows-Setup-v*.exe) is built on our server by
# scripts/build-win-remote.sh and published next to this feed, not on GitHub.
# When the feed is reachable /download/windows serves the installer; the zip on
# the GitHub release stays available as /download/windows-zip and as fallback.
WIN_FEED_URL = "https://tibyan.ahmedhelal.dev/win/latest.json"
WIN_HOST = "https://tibyan.ahmedhelal.dev/win/"

_now = time.monotonic  # patched in tests
_lock = threading.Lock()
_cache: dict = {"at": 0.0, "ttl": 0, "data": {}}


def _fetch(url: str = API_URL) -> list:
    req = urllib.request.Request(
        url,
        headers={"Accept": "application/vnd.github+json", "User-Agent": "altibyan.app"},
    )
    with urllib.request.urlopen(req, timeout=4) as resp:
        return json.load(resp)


def _fetch_win() -> dict:
    req = urllib.request.Request(WIN_FEED_URL, headers={"User-Agent": "altibyan.app"})
    with urllib.request.urlopen(req, timeout=4) as resp:
        return json.load(resp)


def _win_setup() -> dict | None:
    """{url, name, size, version} of the published installer, or None."""
    try:
        feed = _fetch_win()
        url = str(feed.get("url") or "")
        if not url.startswith(WIN_HOST) or not url.endswith(".exe"):
            return None
        return {
            "url": url,
            "name": url.rsplit("/", 1)[-1],
            "size": int(feed.get("size") or 0),
            "version": str(feed.get("version") or ""),
        }
    except Exception:
        return None


def _pick(releases: list) -> dict:
    """platform -> {url, name, size, version} from the newest release
    (prereleases included, drafts skipped) that has a matching asset."""
    found: dict = {}
    for rel in releases:
        if not isinstance(rel, dict) or rel.get("draft"):
            continue
        assets = rel.get("assets") or []
        for platform, patterns in PATTERNS.items():
            if platform in found:
                continue
            for pattern in patterns:
                hit = next(
                    (
                        a
                        for a in assets
                        if fnmatch.fnmatch((a.get("name") or "").lower(), pattern)
                        and (a.get("browser_download_url") or "").startswith("https://github.com/")
                    ),
                    None,
                )
                if hit:
                    found[platform] = {
                        "url": hit["browser_download_url"],
                        "name": hit.get("name") or "",
                        "size": int(hit.get("size") or 0),
                        "version": (rel.get("tag_name") or "").lstrip("v"),
                    }
                    break
    return found


def downloads() -> dict:
    now = _now()
    with _lock:
        if _cache["at"] and now - _cache["at"] < _cache["ttl"]:
            return _cache["data"]
    try:
        data = _pick(_fetch())
        ttl = CACHE_TTL
        if "windows" in data:
            data["windows-zip"] = data["windows"]
        setup = _win_setup()
        if setup:
            data["windows"] = setup
    except Exception:  # network/API/JSON failure: fall back, keep old data
        with _lock:
            data = _cache["data"]
        ttl = FAIL_TTL
    with _lock:
        _cache.update(at=now, ttl=ttl, data=data)
    return data


def download_url(platform: str) -> str:
    item = downloads().get(platform)
    return item["url"] if item else RELEASES_PAGE


def human_size(size: int, ar: bool) -> str:
    if size <= 0:
        return ""
    mb = size / 1_000_000
    return f"{mb:.0f} {'ميجابايت' if ar else 'MB'}"


def reset() -> None:
    with _lock:
        _cache.update(at=0.0, ttl=0, data={})
