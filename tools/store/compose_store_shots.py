#!/usr/bin/env python3
"""Composes the store screenshots: a template's background and device frame
(docs/brand/store/templates/<device>/<WxH>/), the Tibyan logo, a two-line
headline in Changa, and a real capture from integration_test/store_shots_test
clipped to the screen.

    python3 tools/store/compose_store_shots.py <template-dir> <raw-dir> <out-dir> --lang ar|en [--eight]

The output is JPEG (App Store Connect refuses images with alpha). A capture
is scaled to cover the screen and cropped from the top (or the bottom).
"""
import argparse
import json
import os
import subprocess
import tempfile

from PIL import Image, ImageChops, ImageDraw, ImageFilter

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), '../..'))
FONT = os.path.join(ROOT, 'assets/fonts/ofl/changa/Changa[wght].ttf')
LOGO = os.path.join(ROOT, 'docs/brand/store/src/logo_extracted.png')
CHROME = '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome'

# The order on the store pages. «img» is the capture's name (without the
# language prefix); a list tries each in turn (a device-specific capture
# first). «anchor» bottom keeps a screen's bottom bar when a shorter screen
# (Play's 16:9) crops the capture.
SHOTS = [
    {'id': '01', 'img': ['01-home'],
     'ar': ('رفيقك اليومي مع القرآن', 'مصحف وتفسير وتلاوة وحفظ ومواقيت صلاة في تطبيق واحد'),
     'en': ('Your daily Quran companion', 'Mushaf, tafsir, recitation, memorization and prayer times in one app')},
    {'id': '02', 'img': ['03-mushaf'],
     'ar': ('مصحف المدينة والشمرلي', 'طبعات حفص وروايات ورش وقالون والدوري وشعبة'),
     'en': ('Madina and Shamarly mushafs', 'Hafs prints and the riwayat of Warsh, Qalun, al-Duri and Shu’bah')},
    {'id': '03', 'img': ['04-listen'], 'anchor': 'bottom',
     'ar': ('استمع وتابع الآية والكلمة', 'تظليل متزامن مع التلاوة، وتنزيل للاستماع بلا إنترنت'),
     'en': ('Listen and follow along', 'Verses and words light up with the recitation, and downloads play offline')},
    {'id': '04', 'img': ['05-tafsir'],
     'ar': ('افهم ما تقرأ', 'الميسر والمختصر والجلالين وتفاسير أخرى، ومعاني الكلمات'),
     'en': ('Understand what you read', 'Al-Muyassar, al-Mukhtasar, al-Jalalayn and more, with word meanings')},
    {'id': '05', 'img': ['06-memorize'], 'anchor': 'bottom',
     'ar': ('احفظ وراجع', 'إخفاء الكلمات، ومراجعة متباعدة، وتسميع بصوتك على جهازك'),
     'en': ('Memorize and review', 'Hidden words, spaced review, and recitation checks on your device')},
    {'id': '06', 'img': ['07-prayer-times'],
     'ar': ('مواقيت الصلاة والأذان', 'ثلاثة عشر مؤذنًا تختار منهم لكل صلاة'),
     'en': ('Prayer times and the adhan', 'Thirteen muezzins to choose from for each prayer')},
    {'id': '07', 'img': ['08-adhan'],
     'ar': ('شاشة أذان هادئة', 'مشهد متحرك لكل صلاة مع الأذان كاملًا'),
     'en': ('A calm adhan screen', 'A moving scene for each prayer, with the full adhan')},
    {'id': '08', 'img': ['09-qibla-device', '09-qibla'],
     'ar': ('اتجاه القبلة', 'بوصلة ترشدك إلى القبلة أينما كنت'),
     'en': ('The qibla direction', 'A compass that points you to the qibla wherever you are')},
    {'id': '09', 'img': ['10-tasbih'],
     'ar': ('مسبحة ثلاثية الأبعاد', 'بخامات متعددة وصوت لكل خامة'),
     'en': ('A 3D misbaha', 'Several bead materials, each with its own sound')},
    {'id': '10', 'img': ['11-adhkar'],
     'ar': ('أذكار الصباح والمساء', 'بتذكير يومي، وسجل لصلواتك'),
     'en': ('Morning and evening adhkar', 'Daily reminders, and a log of your prayers')},
]


def render_headline(w, h, band, gold, white, lang, logo_h, room):
    """The headline as a transparent layer of the canvas size. [room] is the
    height between the logo and the device: the headline (gold line, then up
    to two white lines) stays inside it."""
    size = int(min(band['w'] * (0.085 if lang == 'ar' else 0.064), room / 2.75))
    sub = int(size * 0.5)
    top = band['y'] + logo_h + int(size * 0.18)
    rtl = lang == 'ar'
    html = f'''<!doctype html><html dir="{'rtl' if rtl else 'ltr'}" lang="{lang}"><head><meta charset="utf-8"><style>
@font-face {{ font-family: 'Changa'; src: url('file://{FONT}'); font-weight: 200 800; }}
* {{ margin:0; padding:0; box-sizing:border-box; }}
body {{ width:{w}px; height:{h}px; overflow:hidden; background:transparent; font-family:'Changa',sans-serif; -webkit-font-smoothing:antialiased; }}
.h {{ position:absolute; top:{top}px; left:{band['x']}px; width:{band['w']}px; text-align:center; }}
.g {{ color:#ECC87D; font-size:{size}px; font-weight:700; line-height:1.2; text-shadow:0 4px 14px rgba(0,0,0,.45); }}
.w {{ color:#FFFFFF; font-size:{sub}px; font-weight:600; line-height:1.35; margin-top:{int(sub*0.3)}px; opacity:.96; text-shadow:0 3px 10px rgba(0,0,0,.35); text-wrap:balance; }}
</style></head><body><div class="h"><div class="g">{gold}</div><div class="w">{white}</div></div></body></html>'''
    with tempfile.TemporaryDirectory() as d:
        src = os.path.join(d, 'h.html')
        png = os.path.join(d, 'h.png')
        with open(src, 'w', encoding='utf-8') as f:
            f.write(html)
        subprocess.run([
            CHROME, '--headless=new', '--disable-gpu', '--hide-scrollbars',
            '--allow-file-access-from-files', '--force-device-scale-factor=1',
            '--default-background-color=00000000', f'--window-size={w},{h}',
            '--virtual-time-budget=2000', f'--screenshot={png}', f'file://{src}',
        ], check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        return Image.open(png).convert('RGBA')


def fit(img, tw, th, anchor='top'):
    """Scales [img] to cover tw×th and crops from the top (or the bottom)."""
    r = max(tw / img.width, th / img.height)
    img = img.resize((round(img.width * r), round(img.height * r)), Image.Resampling.LANCZOS)
    left = (img.width - tw) // 2
    top = img.height - th if anchor == 'bottom' else 0
    return img.crop((left, top, left + tw, top + th))


# Stores that take at most eight (Google Play, AppGallery): two pairs share
# an image, two phones side by side.
EIGHT = [
    '01', '02', '03', '04', '05',
    {'pair': ('06', '07'),
     'ar': ('المواقيت والأذان', 'ثلاثة عشر مؤذنًا، وشاشة أذان بمشهد متحرك لكل صلاة'),
     'en': ('Prayer times and the adhan', 'Thirteen muezzins, and a moving scene for each adhan')},
    '08',
    # The adhkar are Arabic text in both languages: keep its start (right) clear.
    {'pair': ('10', '09'), 'back': 'right',
     'ar': ('الأذكار والمسبحة', 'أذكار الصباح والمساء بتذكير يومي، ومسبحة ثلاثية الأبعاد'),
     'en': ('Adhkar and misbaha', 'Morning and evening adhkar with daily reminders, and a 3D misbaha')},
]


# Desktop (Mac, Windows, Linux): no qibla (no compass there), and the
# interface looks instead.
DESKTOP = ['01', '02', '03', '04', '05', '06', '07', '09', '10', '11']
SHOTS.append(
    {'id': '11', 'img': ['15-home-layli'],
     'ar': ('واجهة على ذوقك', 'ثلاثة أشكال للواجهة، ووضع ليلي، وألوان متعددة'),
     'en': ('A look of your own', 'Three interface styles, a night mode and several colour themes')})


def window(shot_img, w, h, band):
    """A plain desktop window (rounded, with a shadow) holding the capture,
    for Windows and Linux, which have no device frame."""
    top = band['y'] + band['h'] + round(h * 0.03)
    wh = h - top - round(h * 0.04)
    ww = round(wh * shot_img.width / shot_img.height)
    x = (w - ww) // 2
    img = shot_img.resize((ww, wh), Image.Resampling.LANCZOS)
    r = round(ww * 0.008)
    m = Image.new('L', (ww, wh), 0)
    ImageDraw.Draw(m).rounded_rectangle((0, 0, ww - 1, wh - 1), r, fill=255)
    img.putalpha(m)
    out = Image.new('RGBA', (w, h), (0, 0, 0, 0))
    shadow = Image.new('RGBA', (ww, wh), (0, 0, 0, 0))
    shadow.putalpha(m.point(lambda v: v * 0.5))
    out.alpha_composite(shadow.filter(ImageFilter.GaussianBlur(40)), (x, top + 24))
    out.alpha_composite(img, (x, top))
    edge = Image.new('RGBA', (ww, wh), (0, 0, 0, 0))
    ImageDraw.Draw(edge).rounded_rectangle((0, 0, ww - 1, wh - 1), r, outline=(255, 255, 255, 60), width=2)
    out.alpha_composite(edge, (x, top))
    return out


def find(raw, lang, shot):
    for name in shot['img']:
        p = os.path.join(raw, f'{lang}-{name}.png')
        if os.path.exists(p):
            return p
    return None


def phone(path, shot, w, h, sc, mask, frame):
    """One device (the capture in the screen, then the frame), transparent."""
    screen = fit(Image.open(path).convert('RGBA'), sc['w'], sc['h'], shot.get('anchor', 'top'))
    layer = Image.new('RGBA', (w, h), (0, 0, 0, 0))
    layer.paste(screen, (sc['x'], sc['y']))
    layer.putalpha(ImageChops.multiply(layer.getchannel('A'), mask))
    layer.alpha_composite(frame)
    return layer


def pair(back, front, w, h, band, rtl):
    """Two devices: the first higher, at the reading start; the second lower,
    in front, over the first's trailing edge."""
    box = Image.alpha_composite(back, front).getchannel('A').getbbox()
    scale = 0.68
    pw, ph = round((box[2] - box[0]) * scale), round((box[3] - box[1]) * scale)
    def shrink(img):
        return img.crop(box).resize((pw, ph), Image.Resampling.LANCZOS)
    back, front = shrink(back), shrink(front)
    margin = round(w * 0.025)
    top = band['y'] + band['h'] + round(h * 0.03)
    bx, fx = (w - margin - pw, margin) if rtl else (margin, w - margin - pw)
    by, fy = top, top + round(h * 0.12)
    out = Image.new('RGBA', (w, h), (0, 0, 0, 0))
    out.alpha_composite(back, (bx, by))
    shadow = Image.new('RGBA', (pw, ph), (0, 0, 0, 0))
    shadow.putalpha(front.getchannel('A').point(lambda v: v * 0.55))
    shadow = shadow.filter(ImageFilter.GaussianBlur(28))
    out.alpha_composite(shadow, (fx + (14 if rtl else -14), fy + 18))
    out.alpha_composite(front, (fx, fy))
    return out


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('template')
    ap.add_argument('raw')
    ap.add_argument('out')
    ap.add_argument('--lang', default='ar')
    ap.add_argument('--desktop', action='store_true',
                    help='the desktop set (Mac, Windows, Linux)')
    ap.add_argument('--window', action='store_true',
                    help='a plain window instead of the template frame (Windows, Linux)')
    ap.add_argument('--eight', action='store_true',
                    help='eight images, two of them pairs (Play, AppGallery)')
    a = ap.parse_args()

    spec = json.load(open(os.path.join(a.template, 'screen.json')))
    w, h = spec['canvas']['w'], spec['canvas']['h']
    sc = spec['screen']
    band = spec['headline_band']
    layers = os.path.join(a.template, 'layers')
    bg = Image.open(os.path.join(layers, 'background.png')).convert('RGBA')
    frame = Image.open(os.path.join(layers, 'frame.png')).convert('RGBA')
    mask = Image.open(os.path.join(layers, 'screen_mask.png')).convert('RGBA').getchannel('A')

    logo = Image.open(LOGO).convert('RGBA')
    logo_h = int(band['h'] * 0.36)
    logo = logo.resize((round(logo.width * logo_h / logo.height), logo_h), Image.Resampling.LANCZOS)

    by_id = {x['id']: x for x in SHOTS}
    plan = EIGHT if a.eight else DESKTOP if a.desktop else [x['id'] for x in SHOTS[:10]]
    os.makedirs(a.out, exist_ok=True)
    for n, item in enumerate(plan, 1):
        ids = item['pair'] if isinstance(item, dict) else (item,)
        shots = [by_id[i] for i in ids]
        paths = [find(a.raw, a.lang, x) for x in shots]
        if None in paths:
            print('missing capture for', ids)
            continue
        devices = [phone(p, x, w, h, sc, mask, frame) for p, x in zip(paths, shots)]
        gold, white = (item if isinstance(item, dict) else shots[0])[a.lang]
        out = bg.copy()
        if a.window:
            out.alpha_composite(window(Image.open(paths[0]).convert('RGBA'), w, h, band))
        elif len(devices) == 1:
            out.alpha_composite(devices[0])
        else:
            out.alpha_composite(pair(devices[0], devices[1], w, h, band,
                                    item.get('back') == 'right' or a.lang == 'ar'))
        out.alpha_composite(logo, ((w - logo.width) // 2, band['y']))
        room = sc['y'] - band['y'] - logo_h - round(h * 0.02)
        out.alpha_composite(render_headline(w, h, band, gold, white, a.lang, logo_h, room))
        dest = os.path.join(a.out, f'{n:02d}.jpg')
        out.convert('RGB').save(dest, quality=93)
        print('wrote', dest)


if __name__ == '__main__':
    main()
