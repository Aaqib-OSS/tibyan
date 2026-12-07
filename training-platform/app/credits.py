"""Source credits for the app, edited in /admin/credits and served by
/api/credits in the assets/config/credits.json schema:
{"version": N, "sources": {key: {ar, en, url?, edition_version?, logo?}}}.

The version is one global counter (platform_settings["credits_version"])
that goes up on every save, so the app knows a newer file is out."""
from __future__ import annotations

import hashlib
import json
import re
import shutil
import tempfile
from datetime import datetime
from pathlib import Path
from urllib.parse import urlsplit

from sqlalchemy import Integer, String, cast, update
from sqlalchemy.orm import Session

from .config import settings
from .models import CreditSource, PlatformSetting

SEED_DIR = Path(__file__).resolve().parent / "credit_seed"
VERSION_KEY = "credits_version"
LANGS = ("ar", "en")
TEXT_FIELDS = ("title", "publisher", "license", "credit")
KEY_RE = re.compile(r"^(?!new$)[a-z0-9][a-z0-9_-]{0,63}$")
# Matches the app's check (CreditsFile.isLogoUrl): lowercase, no path parts.
LOGO_RE = re.compile(r"^[a-z0-9][a-z0-9._-]{0,120}\.(png|webp|jpg)$")
MAX_LOGO_BYTES = 300 * 1024

# The logo of «جمعية خدمة المحتوى الإسلامي باللغات», used with their
# permission on the QuranEnc sources.
SEED_LOGOS = {
    "quranenc": "islamiccontent.png",
    "quranenc-arabic-moyassar": "islamiccontent.png",
    "quranenc-arabic-mokhtasar": "islamiccontent.png",
    "quranenc-english-saheeh": "islamiccontent.png",
    "quranenc-english-mokhtasar": "islamiccontent.png",
    "quranenc-english-rwwad-audio": "islamiccontent.png",
}


def logos_dir() -> Path:
    return Path(settings.media_dir).resolve() / "credits" / "logos"


def logo_url(name: str) -> str:
    return f"{settings.credits_public_url.rstrip('/')}/api/credits/logos/{name}"


def get_version(db: Session) -> int:
    row = db.get(PlatformSetting, VERSION_KEY)
    try:
        return int(row.value) if row else 0
    except ValueError:
        return 0


def bump_version(db: Session) -> None:
    """Raise the global version by one (the caller commits)."""
    db.execute(
        update(PlatformSetting)
        .where(PlatformSetting.key == VERSION_KEY)
        .values(value=cast(cast(PlatformSetting.value, Integer) + 1, String(32)))
    )


def seed(db: Session) -> bool:
    """First start only: load credit_seed/credits.json and its logos.
    Does nothing once a version exists. Returns whether it seeded."""
    if db.get(PlatformSetting, VERSION_KEY) is not None:
        return False
    data = json.loads((SEED_DIR / "credits.json").read_text(encoding="utf-8"))
    existing = {k for (k,) in db.query(CreditSource.key).all()}
    for key, entry in data["sources"].items():
        if key in existing:
            continue
        row = CreditSource(key=key)
        set_texts(row, {
            f"{lang}_{f}": entry[lang][f] for lang in LANGS for f in TEXT_FIELDS
        })
        row.url = entry.get("url") or None
        row.edition_version = entry.get("edition_version") or None
        row.logo = SEED_LOGOS.get(key)
        db.add(row)
    for name in set(SEED_LOGOS.values()):
        target = logos_dir() / name
        if not target.exists():
            target.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(SEED_DIR / "logos" / name, target)
    # The served file must never be older than the one bundled in the app.
    db.add(PlatformSetting(key=VERSION_KEY, value=str(int(data["version"]) + 1)))
    db.commit()
    return True


def seed_safely(session_factory) -> None:
    """Start-up seeding that tolerates a second worker seeding at once."""
    with session_factory() as db:
        try:
            seed(db)
        except Exception:
            db.rollback()
            if db.get(PlatformSetting, VERSION_KEY) is None:
                raise


def set_texts(row: CreditSource, values: dict[str, str]) -> None:
    for lang in LANGS:
        for f in TEXT_FIELDS:
            setattr(row, f"{lang}_{f}", values[f"{lang}_{f}"])


def validate(form: dict[str, str]) -> list[str]:
    """Error keys for an edit form (empty list = valid). A blank line is
    refused: the app rejects a whole file with one blank credit."""
    errors = []
    if any(not form.get(f"{lang}_{f}", "").strip() for lang in LANGS for f in TEXT_FIELDS):
        errors.append("credits_err_blank")
    url = form.get("url", "").strip()
    if url:
        try:
            parsed = urlsplit(url)
            if (parsed.scheme != "https" or not parsed.hostname
                    or parsed.username is not None or len(url) > 512
                    or any(ch.isspace() for ch in url)):
                errors.append("credits_err_url")
        except ValueError:
            errors.append("credits_err_url")
    if len(form.get("edition_version", "").strip()) > 64:
        errors.append("credits_err_version")
    return errors


def sniff_image(data: bytes) -> str | None:
    """The extension for PNG / JPEG / WebP bytes, else None."""
    if data[:8] == b"\x89PNG\r\n\x1a\n":
        return "png"
    if data[:3] == b"\xff\xd8\xff":
        return "jpg"
    if len(data) > 12 and data[:4] == b"RIFF" and data[8:12] == b"WEBP":
        return "webp"
    return None


def save_logo(row: CreditSource, data: bytes) -> str:
    """Store [data] under a generated name (key + content hash), so the
    name is safe and a new image gets a new URL. Raises ValueError with an
    error key when the file is refused."""
    if not data:
        raise ValueError("credits_err_logo_empty")
    if len(data) > MAX_LOGO_BYTES:
        raise ValueError("credits_err_logo_size")
    ext = sniff_image(data)
    if ext is None:
        raise ValueError("credits_err_logo_type")
    name = f"{row.key.replace('_', '-')}-{hashlib.sha256(data).hexdigest()[:12]}.{ext}"
    target = logos_dir() / name
    target.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.NamedTemporaryFile(dir=target.parent, delete=False) as handle:
        tmp = Path(handle.name)
        try:
            handle.write(data)
            handle.flush()
            tmp.replace(target)
        finally:
            tmp.unlink(missing_ok=True)
    return name


def drop_logo_file(db: Session, name: str | None) -> None:
    """Delete a logo file no source uses any more (seed logos are shared)."""
    if not name or not LOGO_RE.match(name):
        return
    if db.query(CreditSource).filter(CreditSource.logo == name).count():
        return
    (logos_dir() / name).unlink(missing_ok=True)


def to_json(db: Session) -> tuple[dict, datetime | None]:
    """The credits file and the newest change time."""
    sources = {}
    newest = None
    for row in db.query(CreditSource).order_by(CreditSource.key).all():
        entry: dict = {
            lang: {f: getattr(row, f"{lang}_{f}") for f in TEXT_FIELDS} for lang in LANGS
        }
        if row.url:
            entry["url"] = row.url
        if row.edition_version:
            entry["edition_version"] = row.edition_version
        if row.logo:
            entry["logo"] = logo_url(row.logo)
        sources[row.key] = entry
        if row.updated_at and (newest is None or row.updated_at > newest):
            newest = row.updated_at
    return {"version": get_version(db), "sources": sources}, newest
