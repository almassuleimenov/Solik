"""Рисует иконку приложения во всех размерах: ромб ранга над рейкой.

Запуск из корня проекта: python tool/ios/make_icon.py (нужен Pillow).
"""

import json
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter

FOLDER = Path("ios/Runner/Assets.xcassets/AppIcon.appiconset")
SIZE = 1024
INK, SYSTEM, WATER = "#EDEDED", "#BDE3FF", "#0066D6"
SLATE, AURA, VOID = "#191E29", "#6137FF", "#000000"


def rhombus(cx, cy, r):
    return [(cx, cy - r), (cx + r, cy), (cx, cy + r), (cx - r, cy)]


def draw():
    scale = 2
    s = SIZE * scale
    image = Image.new("RGB", (s, s), VOID)
    cx, cy, r = s // 2, int(s * 0.40), int(s * 0.24)

    glow = Image.new("RGB", (s, s), VOID)
    ImageDraw.Draw(glow).polygon(rhombus(cx, cy, int(r * 1.12)), fill=AURA)
    image = Image.blend(image, glow.filter(ImageFilter.GaussianBlur(s * 0.05)), 0.85)

    pen = ImageDraw.Draw(image)
    pen.polygon(rhombus(cx, cy, r), fill=SYSTEM)
    pen.polygon(rhombus(cx, cy, r - int(s * 0.024)), fill=SLATE)
    pen.polygon(rhombus(cx, cy, int(r * 0.36)), fill=INK)

    left, right = int(s * 0.17), int(s * 0.83)
    top, bottom = int(s * 0.765), int(s * 0.835)
    level = left + int((right - left) * 0.68)
    pen.rectangle((left, top, right, bottom), fill=SLATE)
    pen.rectangle((left, top, level, bottom), fill=WATER)
    pen.rectangle((level - int(s * 0.016), top, level, bottom), fill=SYSTEM)
    for i in range(9):
        x = left + (right - left) * i // 8
        height = 0.045 if i % 4 == 0 else 0.026
        w = int(s * 0.005)
        x = min(max(x, left + w), right - w)
        pen.rectangle((x - w, top - int(s * height), x + w, top - int(s * 0.012)), fill=SYSTEM)
    return image.resize((SIZE, SIZE), Image.LANCZOS)


def main():
    icon = draw()
    for entry in json.loads((FOLDER / "Contents.json").read_text())["images"]:
        side = round(float(entry["size"].split("x")[0]) * int(entry["scale"][0]))
        icon.resize((side, side), Image.LANCZOS).save(FOLDER / entry["filename"])


main()
