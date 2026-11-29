#!/usr/bin/env python3
"""Real Wear OS store screenshots from a Wear emulator (round, 454x454).

Needs the debug wear APK installed (`cd android && ./gradlew :wear:assembleDebug`),
whose data `run-as` can write: the phone's `/tibyan/state` item is seeded into the
watch's `state` preferences as the phone would send it, with the app's own staged
dhikr (assets/tasbih/adhkar.json, verbatim) and the surah names from content.db.
Content is masked to the round display (black outside).
Output: docs/brand/store/screenshots/wear_os/{ar,en}/<WxH>/NN_<slug>.png
"""
import json, os, sqlite3, subprocess, tempfile, time
from datetime import date
from xml.sax.saxutils import escape
from PIL import Image, ImageDraw
from common import STORE

ADB = os.path.expanduser('~/Library/Android/sdk/platform-tools/adb')
PKG = 'app.tibyan.tibyan'
ACT = f'{PKG}/app.tibyan.tibyan.wear.TasbihActivity'
TILE = f'{PKG}/app.tibyan.tibyan.wear.WirdTileService'
REPO = os.path.abspath(os.path.join(STORE, '..', '..', '..'))
OUT = os.path.join(STORE, 'screenshots', 'wear_os')
SIZES = [454, 384]
# The phone screenshots' khatma: Al-Kahf, pages 293 to 302, 48% done.
SURAH, FROM, TO, PROGRESS, COUNT = 18, 293, 302, 48, 20


def adb(*a, check=True):
    return subprocess.run([ADB, *a], check=check, capture_output=True).stdout


def state(lang):
    """The phone's item for [lang]: today's portion and the post-prayer tasbih."""
    db = sqlite3.connect(os.path.join(REPO, 'assets', 'db', 'content.db'))
    ar, en = db.execute('select name_ar, name_en from surah where id = ?', (SURAH,)).fetchone()
    items = json.load(open(os.path.join(REPO, 'assets', 'tasbih', 'adhkar.json')))['items']
    d = next(e for e in items if [s['count'] for s in e.get('stages', [])] == [33, 33, 33, 1])
    k = date.today().isoformat()
    return {
        f'portion_{k}': f'{FROM}', f'ref_{k}': f'{SURAH}:1', f'surah_{k}': ar if lang == 'ar' else en,
        f'from_{k}': f'{FROM}', f'to_{k}': f'{TO}', 'progress': f'{PROGRESS}',
        'tasbih_dhikr': d['text'], 'tasbih_target': '0',
        'tasbih_stages': ','.join(str(s['count']) for s in d['stages']),
        'tasbih_stage_texts': '\n'.join(d['text'][s['start']:s['end']].strip() for s in d['stages']),
    }


def seed(lang):
    xml = "<?xml version='1.0' encoding='utf-8' standalone='yes' ?>\n<map>\n" + ''.join(
        f'    <string name="{k}">{escape(v).replace(chr(10), "&#10;")}</string>\n'
        for k, v in state(lang).items()) + '</map>\n'
    with tempfile.NamedTemporaryFile('w', suffix='.xml', delete=False) as f:
        f.write(xml)
    adb('push', f.name, '/data/local/tmp/state.xml')
    os.remove(f.name)
    adb('shell', 'am', 'force-stop', PKG)
    adb('shell', f"run-as {PKG} sh -c 'mkdir -p shared_prefs && "
        "cp /data/local/tmp/state.xml shared_prefs/state.xml && rm -f shared_prefs/counts.xml'")


def shot(path):
    with tempfile.NamedTemporaryFile(suffix='.png', delete=False) as f:
        f.write(adb('exec-out', 'screencap', '-p'))
    im = Image.open(f.name).convert('RGB')
    os.remove(f.name)
    n = im.width
    m = Image.new('L', (n * 4, n * 4), 0)
    ImageDraw.Draw(m).ellipse((0, 0, n * 4 - 1, n * 4 - 1), fill=255)
    m = m.resize((n, n), Image.LANCZOS)
    out = Image.new('RGB', im.size, 'black')
    out.paste(im, (0, 0), m)
    for s in SIZES:
        p = path.replace('{S}', f'{s}x{s}')
        os.makedirs(os.path.dirname(p), exist_ok=True)
        (out if s == n else out.resize((s, s), Image.LANCZOS)).save(p)
        print(p)


def main():
    adb('shell', 'settings', 'put', 'system', 'screen_off_timeout', '1800000')
    for lang in ('ar', 'en'):
        adb('shell', 'cmd', 'locale', 'set-app-locales', PKG, '--locales', lang)
        seed(lang)
        at = os.path.join(OUT, lang, '{S}')
        adb('shell', 'am', 'start', '-W', '-n', ACT)
        time.sleep(4)
        shot(os.path.join(at, '01_wird.png'))
        adb('shell', 'input', 'swipe', '227', '400', '227', '60', '120')
        time.sleep(2)
        for _ in range(COUNT):
            adb('shell', 'input', 'tap', '227', '227')
            time.sleep(0.3)
        time.sleep(1.5)
        shot(os.path.join(at, '02_misbaha.png'))
        adb('shell', 'input', 'keyevent', 'KEYCODE_HOME')
        time.sleep(1)
        # A fresh tile, drawn from the data just seeded.
        for op in ('remove-tile', 'add-tile'):
            adb('shell', 'am', 'broadcast', '-a', 'com.google.android.wearable.app.DEBUG_SURFACE',
                '--es', 'operation', op, '--ecn', 'component', TILE)
            time.sleep(1)
        adb('shell', 'am', 'broadcast', '-a', 'com.google.android.wearable.app.DEBUG_SYSUI',
            '--es', 'operation', 'show-tile', '--ei', 'index', '0')
        time.sleep(4)
        shot(os.path.join(at, '03_tile.png'))
        adb('shell', 'input', 'keyevent', 'KEYCODE_HOME')


if __name__ == '__main__':
    main()
