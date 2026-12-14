"""Release notes for altibyan.app/changelog.

The notes are copies of docs/release-notes/v*.md (Arabic first, then
English after a `---` line). Only a small Markdown subset is used there:
`## ` titles, `- ` bullets, **bold**, `code` and [links](url). The
per-release download lines are left out: /download lists the current
ways to get the app.
"""
from __future__ import annotations

import re
import time
from threading import Lock
from functools import lru_cache
from html import escape
from pathlib import Path

from markupsafe import Markup

from . import releases as github

NOTES_DIR = Path(__file__).parent / "release_notes"

# Phrases the site doesn't carry: a riwaya the site doesn't list, and a
# feature that was removed from the app.
_DROP = (
    ("، وAndroid Auto", ""),
    (", plus Android Auto", ""),
    ("أربع روايات جديدة (ورش وقالون والدوري وشعبة)", "روايات جديدة (ورش وقالون والدوري)"),
    ("four new riwayat (Warsh, Qalun, al-Duri, Shu'bah)", "new riwayat (Warsh, Qalun and al-Duri)"),
)
_SKIP_LINE = re.compile(r"^\*\*(التحميل|Downloads):\*\*")


def _inline(text: str) -> str:
    pattern = re.compile(r"\*\*(.+?)\*\*|`([^`]+)`|\[([^\]]+)\]\((https?://[^)\s]+)\)")
    result, end = [], 0
    for match in pattern.finditer(text):
        result.append(escape(text[end:match.start()]))
        bold, code, label, href = match.groups()
        if bold is not None:
            result.append(f"<strong>{escape(bold)}</strong>")
        elif code is not None:
            result.append(f'<code dir="ltr">{escape(code)}</code>')
        else:
            result.append(f'<a href="{escape(href)}" rel="noopener">{escape(label)}</a>')
        end = match.end()
    result.append(escape(text[end:]))
    return "".join(result)


def _render(block: str) -> tuple[str, Markup]:
    for old, new in _DROP:
        block = block.replace(old, new)
    title, html, in_list = "", [], False
    for raw in block.strip().splitlines():
        line = raw.strip()
        if line.startswith("## ") and not title:
            title = line[3:].strip()
            continue
        if line.startswith("- "):
            if not in_list:
                html.append("<ul>")
                in_list = True
            html.append(f"<li>{_inline(line[2:])}</li>")
            continue
        if in_list:
            html.append("</ul>")
            in_list = False
        if not line or _SKIP_LINE.match(line):
            continue
        if line.startswith("### "):
            html.append(f"<h3>{_inline(line[4:])}</h3>")
        else:
            html.append(f"<p>{_inline(line)}</p>")
    if in_list:
        html.append("</ul>")
    return title, Markup("\n".join(html))


def _entry(version, text, published=""):
    parts = re.split(r"^---\s*$", text, maxsplit=1, flags=re.M)
    ar = _render(parts[0])
    en = _render(parts[1]) if len(parts) > 1 else ar
    return {
        "version": version,
        "ar": ar,
        "en": en,
        "published": published,
        "url": f"{github.RELEASES_PAGE}/tag/v{version}",
    }


@lru_cache(maxsize=1)
def _bundled():
    return {
        p.stem[1:]: _entry(p.stem[1:], p.read_text(encoding="utf-8"))
        for p in NOTES_DIR.glob("v*.md")
    }


_lock = Lock()
_refresh_at = 0.0
_remote = {}


def releases() -> list[dict]:
    """Use public GitHub notes when present, keeping bundled and cached notes."""
    global _refresh_at, _remote
    with _lock:
        now = time.monotonic()
        if now >= _refresh_at:
            try:
                found = {}
                for item in github._fetch(github.API_URL.replace("per_page=5", "per_page=30")):
                    tag = item.get("tag_name", "")
                    body = item.get("body") or ""
                    if (not re.fullmatch(r"v[0-9]+(?:\.[0-9]+)+", tag)
                            or item.get("draft") or item.get("prerelease") or not body.strip()):
                        continue
                    date = (item.get("published_at") or "")[:10]
                    found[tag[1:]] = _entry(tag[1:], body, date)
                _remote = found
                ttl = github.CACHE_TTL
            except (OSError, ValueError, TypeError, AttributeError):
                ttl = github.FAIL_TTL
            _refresh_at = time.monotonic() + ttl
        entries = {**_bundled(), **_remote}
    return sorted(entries.values(), key=lambda r: tuple(map(int, r["version"].split("."))), reverse=True)
