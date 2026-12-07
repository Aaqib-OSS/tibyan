"""Source credits: admin pages (/admin/credits) and the public, read-only
API the app reads (/api/credits, /api/credits/logos/<file>). The API
carries no user data and needs no login."""
from __future__ import annotations

import hashlib
import json
from email.utils import format_datetime
from datetime import timezone

from fastapi import APIRouter, Depends, File, Form, HTTPException, Request, UploadFile
from fastapi.responses import FileResponse, Response
from sqlalchemy.orm import Session
from starlette.responses import RedirectResponse

from .. import credits
from ..deps import get_db
from ..models import CreditSource
from ..web import check_csrf, msg, render
from .admin import require_admin

router = APIRouter()
FIELDS = [f"{lang}_{f}" for lang in credits.LANGS for f in credits.TEXT_FIELDS]


# ---------- public API ---------------------------------------------------
@router.get("/api/credits")
def credits_json(request: Request, db: Session = Depends(get_db)):
    data, newest = credits.to_json(db)
    body = json.dumps(data, ensure_ascii=False, separators=(",", ":")).encode("utf-8")
    etag = f'"{hashlib.sha256(body).hexdigest()[:32]}"'
    headers = {
        "ETag": etag,
        "Cache-Control": "public, max-age=300",
        "Access-Control-Allow-Origin": "*",
    }
    if newest is not None:
        headers["Last-Modified"] = format_datetime(newest.replace(tzinfo=timezone.utc), usegmt=True)
    if etag in request.headers.get("if-none-match", ""):
        return Response(status_code=304, headers=headers)
    return Response(body, media_type="application/json; charset=utf-8", headers=headers)


@router.get("/api/credits/logos/{name}")
def credit_logo(name: str):
    if not credits.LOGO_RE.match(name):
        raise HTTPException(status_code=404)
    path = credits.logos_dir() / name
    if not path.is_file():
        raise HTTPException(status_code=404)
    media = {"png": "image/png", "jpg": "image/jpeg", "webp": "image/webp"}[name.rsplit(".", 1)[1]]
    # Names carry a content hash, so a file never changes under its name.
    return FileResponse(path, media_type=media, headers={
        "Cache-Control": "public, max-age=604800",
        "X-Content-Type-Options": "nosniff",
    })


# ---------- admin --------------------------------------------------------
def _back(path: str = "/admin/credits") -> RedirectResponse:
    return RedirectResponse(path, status_code=303)


def _page(request, db, row, form, errors, is_new, status=200):
    resp = render(
        request, "admin_credit_edit.html", admin_section="credits",
        row=row, form=form, errors=[msg(request, e) for e in errors], is_new=is_new,
        logo_url=f"/api/credits/logos/{row.logo}" if row is not None and row.logo else None,
        flash=request.session.pop("flash", None), max_kb=credits.MAX_LOGO_BYTES // 1024,
    )
    resp.status_code = status
    return resp


def _form_of(row: CreditSource) -> dict[str, str]:
    form = {f: getattr(row, f) for f in FIELDS}
    form["url"] = row.url or ""
    form["edition_version"] = row.edition_version or ""
    form["key"] = row.key
    return form


async def _read_form(request: Request) -> dict[str, str]:
    data = await request.form()
    return {k: str(data.get(k, "")) for k in [*FIELDS, "url", "edition_version", "key", "csrf"]}


def _apply(row: CreditSource, form: dict[str, str]) -> None:
    credits.set_texts(row, {f: form[f].strip() for f in FIELDS})
    row.url = form["url"].strip() or None
    row.edition_version = form["edition_version"].strip() or None


@router.get("/admin/credits")
def credits_list(request: Request, db: Session = Depends(get_db)):
    blocked = require_admin(request, db)
    if blocked is not None:
        return blocked
    rows = db.query(CreditSource).order_by(CreditSource.key).all()
    return render(
        request, "admin_credits.html", admin_section="credits", rows=rows,
        version=credits.get_version(db), flash=request.session.pop("flash", None),
        api_url=f"{credits.settings.credits_public_url.rstrip('/')}/api/credits",
    )


@router.get("/admin/credits/new")
def credit_new(request: Request, db: Session = Depends(get_db)):
    blocked = require_admin(request, db)
    if blocked is not None:
        return blocked
    return _page(request, db, None, {}, [], True)


@router.post("/admin/credits/new")
async def credit_create(request: Request, db: Session = Depends(get_db)):
    blocked = require_admin(request, db)
    if blocked is not None:
        return blocked
    form = await _read_form(request)
    check_csrf(request, form["csrf"])
    form["key"] = form["key"].strip()
    errors = credits.validate(form)
    if not credits.KEY_RE.match(form["key"]):
        errors.insert(0, "credits_err_key")
    elif db.query(CreditSource).filter(CreditSource.key == form["key"]).count():
        errors.insert(0, "credits_err_key_taken")
    if errors:
        return _page(request, db, None, form, errors, True, status=400)
    row = CreditSource(key=form["key"])
    _apply(row, form)
    db.add(row)
    credits.bump_version(db)
    db.commit()
    request.session["flash"] = msg(request, "credits_saved")
    return _back(f"/admin/credits/{row.key}")


@router.get("/admin/credits/{key}")
def credit_edit(key: str, request: Request, db: Session = Depends(get_db)):
    blocked = require_admin(request, db)
    if blocked is not None:
        return blocked
    row = db.query(CreditSource).filter(CreditSource.key == key).first()
    if row is None:
        raise HTTPException(status_code=404)
    return _page(request, db, row, _form_of(row), [], False)


@router.post("/admin/credits/{key}")
async def credit_save(key: str, request: Request, db: Session = Depends(get_db)):
    blocked = require_admin(request, db)
    if blocked is not None:
        return blocked
    form = await _read_form(request)
    check_csrf(request, form["csrf"])
    row = db.query(CreditSource).filter(CreditSource.key == key).first()
    if row is None:
        raise HTTPException(status_code=404)
    errors = credits.validate(form)
    if errors:
        form["key"] = row.key
        return _page(request, db, row, form, errors, False, status=400)
    _apply(row, form)
    credits.bump_version(db)
    db.commit()
    request.session["flash"] = msg(request, "credits_saved")
    return _back(f"/admin/credits/{row.key}")


@router.post("/admin/credits/{key}/logo")
async def credit_logo_upload(
    key: str, request: Request, db: Session = Depends(get_db),
    logo: UploadFile = File(...), csrf: str = Form(""),
):
    blocked = require_admin(request, db)
    if blocked is not None:
        return blocked
    check_csrf(request, csrf)
    row = db.query(CreditSource).filter(CreditSource.key == key).first()
    if row is None:
        raise HTTPException(status_code=404)
    data = await logo.read(credits.MAX_LOGO_BYTES + 1)
    try:
        name = credits.save_logo(row, data)
    except ValueError as exc:
        return _page(request, db, row, _form_of(row), [str(exc)], False, status=400)
    old = row.logo
    row.logo = name
    credits.bump_version(db)
    db.commit()
    if old != name:
        credits.drop_logo_file(db, old)
    request.session["flash"] = msg(request, "credits_logo_saved")
    return _back(f"/admin/credits/{row.key}")


@router.post("/admin/credits/{key}/logo/delete")
def credit_logo_delete(
    key: str, request: Request, db: Session = Depends(get_db), csrf: str = Form(""),
):
    blocked = require_admin(request, db)
    if blocked is not None:
        return blocked
    check_csrf(request, csrf)
    row = db.query(CreditSource).filter(CreditSource.key == key).first()
    if row is None:
        raise HTTPException(status_code=404)
    if row.logo:
        old = row.logo
        row.logo = None
        credits.bump_version(db)
        db.commit()
        credits.drop_logo_file(db, old)
        request.session["flash"] = msg(request, "credits_logo_removed")
    return _back(f"/admin/credits/{row.key}")
