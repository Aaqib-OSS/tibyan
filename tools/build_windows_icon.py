"""Builds the Windows app icon from the iOS icon (the approved paper
calligraphy, full bleed): the paper as a Windows 11 tile, with smaller
rounded corners than the Mac's, a thin edge so it reads on light
wallpapers, and a soft shadow, inside a transparent margin.

    python3 tools/build_windows_icon.py

Writes:
  windows/runner/resources/app_icon_windows_1024.png  the MSIX logo
      (pubspec msix_config logo_path, with trim_logo: false so the msix
      tool keeps the margin instead of cropping to the paper)
  windows/runner/resources/app_icon.ico  the exe, Setup.exe and its
      shortcuts (16 to 256 px)
"""
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parent.parent
SOURCE = ROOT / 'ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-1024x1024@1x.png'
OUT = ROOT / 'windows/runner/resources'

N = 1024
TILE = 0.86  # the paper's share of the canvas
RADIUS = 0.115  # corner radius, of the tile
EDGE = 3  # px at 1024, the thin darker edge around the paper


def rounded_mask(size: int) -> Image.Image:
    big = Image.new('L', (size * 4, size * 4), 0)
    ImageDraw.Draw(big).rounded_rectangle(
        (0, 0, size * 4 - 1, size * 4 - 1),
        radius=int(size * 4 * RADIUS), fill=255)
    return big.resize((size, size), Image.LANCZOS)


def build() -> Image.Image:
    paper = Image.open(SOURCE).convert('RGBA').resize((N, N), Image.LANCZOS)
    t = int(N * TILE)
    mask = rounded_mask(t)
    at = ((N - t) // 2, (N - t) // 2 - int(N * 0.012))

    out = Image.new('RGBA', (N, N), (0, 0, 0, 0))
    shadow_mask = Image.new('L', (N, N), 0)
    shadow_mask.paste(mask, (at[0], at[1] + int(N * 0.02)))
    shadow = Image.new('RGBA', (N, N), (0, 0, 0, 0))
    shadow.putalpha(shadow_mask.point(lambda v: int(v * 0.32)))
    out = Image.alpha_composite(
        out, shadow.filter(ImageFilter.GaussianBlur(N * 0.022)))

    edge = Image.new('RGBA', (t, t), (120, 100, 70, 255))
    edge.putalpha(mask)
    out.alpha_composite(edge, at)

    inner = t - 2 * EDGE
    face = paper.resize((inner, inner), Image.LANCZOS)
    face.putalpha(mask.resize((inner, inner), Image.LANCZOS))
    out.alpha_composite(face, (at[0] + EDGE, at[1] + EDGE))
    return out


def main() -> None:
    icon = build()
    icon.save(OUT / 'app_icon_windows_1024.png', optimize=True)
    sizes = [16, 20, 24, 32, 40, 48, 64, 96, 128, 256]
    icon.save(OUT / 'app_icon.ico', sizes=[(s, s) for s in sizes])
    print(f'wrote {OUT / "app_icon_windows_1024.png"} and app_icon.ico')


if __name__ == '__main__':
    main()
