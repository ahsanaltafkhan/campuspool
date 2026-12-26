"""Draws the CampusPool icon (a map pin with a car) and writes every Android
size, the notification icon, the in-app logo and the Play Store icon.
Run: python tools/make_icons.py   (needs Pillow)"""
import math
import os

from PIL import Image, ImageDraw

os.chdir(os.path.join(os.path.dirname(os.path.abspath(__file__)), '..'))
RES = 'android/app/src/main/res/'
S = 1728  # 108dp adaptive canvas x16
L = Image.LANCZOS


def pin():
    m = Image.new('L', (S, S), 0)
    d = ImageDraw.Draw(m)
    cx, cy, r = S / 2, S * .445, S * .182
    d.ellipse([cx - r, cy - r, cx + r, cy + r], fill=255)
    tip = cy + r * 1.6
    ang = math.acos(r / (tip - cy))
    x, y = r * math.sin(ang), r * math.cos(ang)
    d.polygon([(cx - x, cy + y), (cx + x, cy + y), (cx, tip)], fill=255)
    u = r / 10

    def box(a, b, c, e, q):
        d.rounded_rectangle([cx + a * u, cy + b * u, cx + c * u, cy + e * u], radius=q * u, fill=0)

    d.polygon([(cx - 3.6 * u, cy - 4.6 * u), (cx + 3.6 * u, cy - 4.6 * u),
               (cx + 5 * u, cy - .4 * u), (cx - 5 * u, cy - .4 * u)], fill=0)
    box(-3.9, -5.1, 3.9, -2, 1.1)
    box(-5.9, -1, 5.9, 3.6, 1.5)
    box(-5.3, 2.6, -3, 5.2, .7)
    box(3, 2.6, 5.3, 5.2, .7)
    d.polygon([(cx - 2.9 * u, cy - 3.7 * u), (cx + 2.9 * u, cy - 3.7 * u),
               (cx + 3.7 * u, cy - .9 * u), (cx - 3.7 * u, cy - .9 * u)], fill=255)
    for s in (-1, 1):
        d.ellipse([cx + s * 4 * u - .95 * u, cy + .35 * u, cx + s * 4 * u + .95 * u, cy + 2.25 * u], fill=255)
    return m


def crop(im, f):
    return im.crop([int(S * f)] * 2 + [int(S * (1 - f))] * 2)


mask = pin()
full = Image.composite(Image.new('RGB', (S, S), (0, 98, 238)), Image.new('RGB', (S, S), (52, 170, 250)),
                       Image.linear_gradient('L').resize((S, S)))
full.paste((255, 255, 255), mask=mask)
fg = Image.new('RGBA', (S, S), (255, 255, 255, 0))
fg.putalpha(mask)
square = crop(full, .19)
for path in ('assets/icon/mark.png', 'tools/store/play_icon_512.png'):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    square.resize((512, 512), L).save(path, optimize=True)
for name, k in dict(mdpi=1, hdpi=1.5, xhdpi=2, xxhdpi=3, xxxhdpi=4).items():
    n = int(48 * k)
    corner = Image.new('L', (n * 4, n * 4), 0)
    ImageDraw.Draw(corner).rounded_rectangle([0, 0, n * 4 - 1, n * 4 - 1], radius=n * .9, fill=255)
    legacy = square.resize((n, n), L).convert('RGBA')
    legacy.putalpha(corner.resize((n, n), L))
    legacy.save(f'{RES}mipmap-{name}/ic_launcher.png', optimize=True)
    fg.resize((int(108 * k),) * 2, L).save(f'{RES}mipmap-{name}/ic_launcher_foreground.png', optimize=True)
    os.makedirs(f'{RES}drawable-{name}', exist_ok=True)
    crop(fg, .25).resize((int(24 * k),) * 2, L).save(f'{RES}drawable-{name}/ic_stat_campuspool.png', optimize=True)
