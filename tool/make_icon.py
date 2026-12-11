"""Desenha o ícone do KiwiKut+ (fatia de kiwi com um +) para Android e iPhone."""
import json
import math
import os
import sys

from PIL import Image, ImageDraw

root = sys.argv[1] if len(sys.argv) > 1 else '.'
S = 1024
img = Image.new('RGB', (S, S))
d = ImageDraw.Draw(img)
top, bot = (255, 230, 0), (255, 186, 0)
for y in range(S):
    t = y / (S - 1)
    d.line([(0, y), (S, y)], fill=tuple(int(top[i] + (bot[i] - top[i]) * t) for i in range(3)))

cx, cy, R = S * 0.47, S * 0.5, S * 0.33
d.ellipse([cx - R, cy - R, cx + R, cy + R], fill=(16, 21, 20))
r2 = R * 0.86
d.ellipse([cx - r2, cy - r2, cx + r2, cy + r2], fill=(140, 200, 60))
r3 = R * 0.3
d.ellipse([cx - r3, cy - r3, cx + r3, cy + r3], fill=(246, 250, 225))
for k in range(14):
    a = 2 * math.pi * k / 14
    x, y = cx + R * 0.45 * math.cos(a), cy + R * 0.45 * math.sin(a)
    w, h = S * 0.022, S * 0.04
    seed = Image.new('RGBA', (int(w * 4), int(h * 4)), (0, 0, 0, 0))
    ImageDraw.Draw(seed).ellipse([w * 1.5, h * 1.5, w * 2.5, h * 2.5], fill=(16, 21, 20, 255))
    seed = seed.rotate(-math.degrees(a) + 90, resample=Image.BICUBIC)
    img.paste(seed, (int(x - seed.width / 2), int(y - seed.height / 2)), seed)

bx, by, br = S * 0.76, S * 0.76, S * 0.15
d.ellipse([bx - br, by - br, bx + br, by + br], fill=(16, 21, 20))
t, L = br * 0.22, br * 0.6
d.rounded_rectangle([bx - L, by - t, bx + L, by + t], radius=t, fill=(255, 220, 0))
d.rounded_rectangle([bx - t, by - L, bx + t, by + L], radius=t, fill=(255, 220, 0))

# iPhone: tamanhos tirados do Contents.json.
ios = os.path.join(root, 'ios/Runner/Assets.xcassets/AppIcon.appiconset')
with open(os.path.join(ios, 'Contents.json')) as f:
    for im in json.load(f)['images']:
        name = im.get('filename')
        if not name:
            continue
        px = round(float(im['size'].split('x')[0]) * int(im['scale'].rstrip('x')))
        img.resize((px, px), Image.LANCZOS).save(os.path.join(ios, name))

launch = os.path.join(root, 'ios/Runner/Assets.xcassets/LaunchImage.imageset')
for n in ('LaunchImage.png', 'LaunchImage@2x.png', 'LaunchImage@3x.png'):
    Image.new('RGBA', (1, 1), (0, 0, 0, 0)).save(os.path.join(launch, n))

# Android: ícone com cantos arredondados.
mask = Image.new('L', (S, S), 0)
ImageDraw.Draw(mask).rounded_rectangle([0, 0, S, S], radius=int(S * 0.22), fill=255)
rgba = img.convert('RGBA')
rgba.putalpha(mask)
for dens, px in [('mdpi', 48), ('hdpi', 72), ('xhdpi', 96), ('xxhdpi', 144), ('xxxhdpi', 192)]:
    folder = os.path.join(root, f'android/app/src/main/res/mipmap-{dens}')
    os.makedirs(folder, exist_ok=True)
    rgba.resize((px, px), Image.LANCZOS).save(os.path.join(folder, 'ic_launcher.png'))

os.makedirs(os.path.join(root, 'assets'), exist_ok=True)
img.resize((512, 512), Image.LANCZOS).save(os.path.join(root, 'assets/icon.png'))
print('Ícones prontos.')
