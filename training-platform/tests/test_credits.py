"""Source credits: seed, public API schema + caching, admin pages (admin
only), and logo upload validation."""
from __future__ import annotations

import json
from pathlib import Path

from app import credits
from app.models import CreditSource, PlatformSetting
from app.routes import credits as credits_routes
from test_admin_training import PlatformCase
from test_platform_workflow import csrf_from

REPO_JSON = Path(__file__).resolve().parents[2] / "assets" / "config" / "credits.json"
PNG = b"\x89PNG\r\n\x1a\n" + b"\0" * 64
WEBP = b"RIFF\0\0\0\0WEBPVP8 " + b"\0" * 32


class CreditsCase(PlatformCase):
    def setUp(self):
        super().setUp()
        self.app.include_router(credits_routes.router)
        with self.Session() as db:
            self.assertTrue(credits.seed(db))
        self.user("adm@example.test", is_admin=True)
        self.user("vol@example.test")

    def admin(self):
        c = self.client("adm@example.test")
        return c, csrf_from(c.get("/admin/credits/new"))

    def form(self, row: CreditSource, **changes):
        data = {f: getattr(row, f) for f in credits_routes.FIELDS}
        data.update(url=row.url or "", edition_version=row.edition_version or "")
        data.update(changes)
        return data

    def row(self, key):
        with self.Session() as db:
            return db.query(CreditSource).filter_by(key=key).one()

    # ---------- seed ------------------------------------------------------
    def test_seed_copy_matches_the_app_asset(self):
        if REPO_JSON.exists():
            self.assertEqual(
                json.loads(REPO_JSON.read_text()),
                json.loads((credits.SEED_DIR / "credits.json").read_text()),
            )

    def test_seed_is_idempotent_and_loads_logos(self):
        with self.Session() as db:
            n = db.query(CreditSource).count()
            v = credits.get_version(db)
            self.assertFalse(credits.seed(db))
            self.assertEqual(db.query(CreditSource).count(), n)
            self.assertEqual(credits.get_version(db), v)
        seed = json.loads((credits.SEED_DIR / "credits.json").read_text())
        self.assertEqual(n, len(seed["sources"]))
        self.assertGreater(v, seed["version"])
        self.assertEqual(self.row("quranenc").logo, "islamiccontent.png")
        self.assertEqual(self.row("quranenc-english-saheeh").logo, "islamiccontent.png")
        self.assertIsNone(self.row("tanzil-uthmani").logo)
        self.assertTrue((self.media / "credits" / "logos" / "islamiccontent.png").is_file())

    # ---------- API -------------------------------------------------------
    def test_api_follows_the_credits_schema(self):
        c = self.client()
        r = c.get("/api/credits")
        self.assertEqual(r.status_code, 200)
        data = r.json()
        self.assertEqual(set(data), {"version", "sources"})
        self.assertIsInstance(data["version"], int)
        seed = json.loads((credits.SEED_DIR / "credits.json").read_text())["sources"]
        for key, entry in data["sources"].items():
            for lang in ("ar", "en"):
                self.assertEqual(entry[lang], seed[key][lang])
            self.assertLessEqual(set(entry), {"ar", "en", "url", "edition_version", "logo"})
        self.assertEqual(
            data["sources"]["quranenc"]["logo"],
            "https://altibyan.app/api/credits/logos/islamiccontent.png",
        )
        self.assertNotIn("logo", data["sources"]["tanzil-uthmani"])
        self.assertIn("Last-Modified", r.headers)
        again = c.get("/api/credits", headers={"If-None-Match": r.headers["ETag"]})
        self.assertEqual(again.status_code, 304)

    def test_logo_endpoint(self):
        c = self.client()
        r = c.get("/api/credits/logos/islamiccontent.png")
        self.assertEqual(r.status_code, 200)
        self.assertEqual(r.headers["content-type"], "image/png")
        self.assertEqual(c.get("/api/credits/logos/nope.png").status_code, 404)
        self.assertEqual(c.get("/api/credits/logos/..%2Fx.png").status_code, 404)
        self.assertEqual(c.get("/api/credits/logos/a.svg").status_code, 404)

    # ---------- admin -----------------------------------------------------
    def test_admin_pages_need_an_admin(self):
        anon, vol = self.client(), self.client("vol@example.test")
        for path in ("/admin/credits", "/admin/credits/new", "/admin/credits/quranenc"):
            self.assertEqual(anon.get(path, follow_redirects=False).headers["location"], "/login")
            self.assertEqual(vol.get(path, follow_redirects=False).headers["location"], "/dashboard")
        before = self.row("quranenc").ar_credit
        r = vol.post("/admin/credits/quranenc", data={"ar_credit": "x"}, follow_redirects=False)
        self.assertEqual(r.status_code, 303)
        self.assertEqual(self.row("quranenc").ar_credit, before)
        c, _ = self.admin()
        self.assertEqual(c.get("/admin/credits").status_code, 200)
        self.assertEqual(c.get("/admin/credits/quranenc").status_code, 200)

    def test_edit_bumps_the_version_and_reaches_the_api(self):
        c, csrf = self.admin()
        v = c.get("/api/credits").json()["version"]
        data = self.form(self.row("quranenc"), csrf=csrf, ar_title="اسم جديد",
                         ar_credit="سطر جديد", edition_version="1.2",
                         url="https://quranenc.com/ar/browse")
        r = c.post("/admin/credits/quranenc", data=data, follow_redirects=False)
        self.assertEqual(r.status_code, 303)
        api = c.get("/api/credits").json()
        self.assertEqual(api["version"], v + 1)
        self.assertEqual(api["sources"]["quranenc"]["ar"]["title"], "اسم جديد")
        self.assertEqual(api["sources"]["quranenc"]["ar"]["credit"], "سطر جديد")
        self.assertEqual(api["sources"]["quranenc"]["edition_version"], "1.2")
        self.assertEqual(api["sources"]["quranenc"]["url"], "https://quranenc.com/ar/browse")

    def test_blank_or_bad_fields_are_refused(self):
        c, csrf = self.admin()
        row = self.row("quranenc")
        for bad in ({"en_title": "  "}, {"url": "http://x.test"}, {"url": "https://"}):
            r = c.post("/admin/credits/quranenc", data=self.form(row, csrf=csrf, **bad))
            self.assertEqual(r.status_code, 400)
        self.assertEqual(self.row("quranenc").en_title, row.en_title)
        r = c.post("/admin/credits/quranenc", data=self.form(row, csrf="wrong"))
        self.assertEqual(r.status_code, 400)

    def test_add_a_source(self):
        c, csrf = self.admin()
        base = self.form(self.row("quranenc"), csrf=csrf)
        r = c.post("/admin/credits/new", data={**base, "key": "new-src"}, follow_redirects=False)
        self.assertEqual(r.headers["location"], "/admin/credits/new-src")
        self.assertIn("new-src", c.get("/api/credits").json()["sources"])
        for key in ("new-src", "Bad Key", "new", "../x"):
            self.assertEqual(c.post("/admin/credits/new", data={**base, "key": key}).status_code, 400)

    def test_logo_upload_validation(self):
        c, csrf = self.admin()
        url = "/admin/credits/tanzil-uthmani/logo"
        cases = [
            (b"", "x.png"),
            (b"<svg xmlns='http://www.w3.org/2000/svg'/>", "x.png"),
            (PNG + b"\0" * credits.MAX_LOGO_BYTES, "big.png"),
        ]
        for body, name in cases:
            r = c.post(url, data={"csrf": csrf}, files={"logo": (name, body, "image/png")})
            self.assertEqual(r.status_code, 400, name)
        self.assertIsNone(self.row("tanzil-uthmani").logo)
        v = c.get("/api/credits").json()["version"]
        r = c.post(url, data={"csrf": csrf},
                   files={"logo": ("../../evil name.PNG", WEBP, "image/png")}, follow_redirects=False)
        self.assertEqual(r.status_code, 303)
        name = self.row("tanzil-uthmani").logo
        self.assertRegex(name, r"^tanzil-uthmani-[0-9a-f]{12}\.webp$")
        self.assertTrue((credits.logos_dir() / name).is_file())
        api = c.get("/api/credits").json()
        self.assertEqual(api["version"], v + 1)
        self.assertTrue(api["sources"]["tanzil-uthmani"]["logo"].endswith("/api/credits/logos/" + name))
        self.assertEqual(c.get(f"/api/credits/logos/{name}").headers["content-type"], "image/webp")
        # Remove: the file goes, the shared seed logo stays.
        r = c.post("/admin/credits/tanzil-uthmani/logo/delete", data={"csrf": csrf}, follow_redirects=False)
        self.assertEqual(r.status_code, 303)
        self.assertIsNone(self.row("tanzil-uthmani").logo)
        self.assertFalse((credits.logos_dir() / name).exists())
        c.post("/admin/credits/quranenc/logo/delete", data={"csrf": csrf})
        self.assertTrue((credits.logos_dir() / "islamiccontent.png").exists())
        with self.Session() as db:
            self.assertEqual(credits.get_version(db), v + 3)
            self.assertIsNotNone(db.get(PlatformSetting, credits.VERSION_KEY))
