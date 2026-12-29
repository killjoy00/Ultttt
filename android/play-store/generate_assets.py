#!/usr/bin/env python3
"""Deterministic Play graphics following tools/generate-app-icon.swift palette/layout.

The icon and banner are listing artwork. Screenshots are captures of the running Android app
(capture_screenshots.py) under a short headline, at Google's recommended 1080x1920. Pass the
capture folder to compose them. Uses only Pillow.
"""
import json
import sys
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont, ImageStat

OUT = Path(__file__).parent / "generated"
OUT.mkdir(parents=True, exist_ok=True)
BG = (11, 18, 29)
FRAME = (27, 44, 64)
TEAL = (110, 223, 216)
CORAL = (255, 174, 134)

def line(d, points, fill, w):
    d.line(points, fill=fill, width=w, joint="curve")

def draw_icon(side=1024):
    img = Image.new("RGB", (side, side), BG)
    d = ImageDraw.Draw(img)
    d.rounded_rectangle((61, 61, 963, 963), radius=150, fill=(19, 36, 52))
    d.rounded_rectangle((118, 118, 906, 906), radius=78, fill=FRAME, outline=(67, 93, 110), width=8)
    gap, inset = 17, 29
    tile = (788 - inset * 2 - gap * 2) // 3
    bounds = {}
    for index in range(9):
        x = 118 + inset + (index % 3) * (tile + gap)
        y = 118 + inset + (index // 3) * (tile + gap)
        bounds[index] = (x, y, x + tile, y + tile)
        d.rounded_rectangle(bounds[index], radius=29, fill=(44, 89, 96) if index == 4 else (41, 57, 73),
                            outline=TEAL if index == 4 else (66, 83, 99), width=7 if index == 4 else 3)
        for split in (1, 2):
            off = split * tile / 3
            line(d, ((x + off, y + 16), (x + off, y + tile - 16)), (77, 98, 111), 4)
            line(d, ((x + 16, y + off), (x + tile - 16, y + off)), (77, 98, 111), 4)
    for index, symbol, length in ((4, "X", 145), (2, "O", 122), (0, "X", 85), (8, "O", 85)):
        x0, y0, x1, y1 = bounds[index]
        cx, cy = (x0 + x1) / 2, (y0 + y1) / 2
        r = length / 2
        color = TEAL if symbol == "X" else CORAL
        thick = max(7, int(length * 0.19))
        if symbol == "X":
            line(d, ((cx-r, cy-r), (cx+r, cy+r)), color, thick)
            line(d, ((cx+r, cy-r), (cx-r, cy+r)), color, thick)
        else:
            d.ellipse((cx-r, cy-r, cx+r, cy+r), outline=color, width=thick)
    return img

icon = draw_icon()
icon.resize((512,512), Image.Resampling.LANCZOS).save(OUT / "play-icon-512.png", optimize=True)
icon.save(OUT / "play-icon-source-1024.png", optimize=True)

FONTS = ("/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf",
         "/usr/share/fonts/truetype/liberation/LiberationSans-Bold.ttf")
WHITE = (245, 249, 249)


def font(size):
    for path in FONTS:
        if Path(path).exists():
            return ImageFont.truetype(path, size)
    raise SystemExit("No bold font found")


def rounded(size, radius):
    mask = Image.new("L", (size[0] * 2, size[1] * 2), 0)
    ImageDraw.Draw(mask).rounded_rectangle((0, 0, size[0] * 2 - 1, size[1] * 2 - 1), radius=radius * 2, fill=255)
    return mask.resize(size, Image.Resampling.LANCZOS)


def background(width, height):
    image = Image.new("RGB", (width, height))
    draw = ImageDraw.Draw(image)
    for y in range(height):
        t = y / (height - 1)
        draw.line((0, y, width, y), fill=(round(20 - 9 * t), round(58 - 38 * t), round(74 - 42 * t)))
    return image


def feature_graphic():
    """1024x500, no alpha. The board is the icon's own board without the icon's outer edge."""
    image = background(1024, 500)
    board = icon.crop((118, 118, 907, 907)).resize((408, 408), Image.Resampling.LANCZOS)
    image.paste(board, (566, 46), rounded(board.size, 40))
    draw = ImageDraw.Draw(image)
    draw.text((56, 92), "ULTIMATE", font=font(48), fill=TEAL)
    draw.text((54, 154), "Tic Tac Toe", font=font(76), fill=WHITE)
    draw.line(((58, 268), (500, 268)), fill=(74, 118, 128), width=3)
    draw.text((56, 296), "Nine boards.", font=font(38), fill=CORAL)
    draw.text((56, 348), "One big win.", font=font(38), fill=CORAL)
    return image


def store_picture(capture, title):
    """Headline in the top fifth, then the untouched capture, running off the bottom edge."""
    if capture.size != (1080, 2400):
        raise SystemExit(f"Unexpected capture size {capture.size}")
    if ImageStat.Stat(capture.convert("L").resize((80, 160))).stddev[0] < 8:
        raise SystemExit("Blank capture")
    image = background(1080, 1920)
    draw = ImageDraw.Draw(image)
    for row, text in enumerate(title.split("\n")):
        draw.text((540, 56 + row * 104), text, font=font(82), fill=TEAL if row else WHITE, anchor="mt")
    width, top = 924, 300
    app = capture.convert("RGB").resize((width, round(2400 * width / 1080)), Image.Resampling.LANCZOS)
    x = (1080 - width) // 2
    draw.rounded_rectangle((x - 9, top - 9, x + width + 8, 2400), radius=57, fill=(74, 118, 128))
    image.paste(app, (x, top), rounded(app.size, 48))
    return image


feature_graphic().save(OUT / "feature-graphic-1024x500.png", optimize=True)
if len(sys.argv) > 1:
    seen = set()
    for index, item in enumerate(json.loads(Path(__file__).with_name("listing_pictures.json").read_text()), 1):
        with Image.open(Path(sys.argv[1], item["scene"] + ".png")) as capture:
            raw = capture.convert("RGB")
        if raw.tobytes() in seen:
            raise SystemExit("Two captures are identical: " + item["scene"])
        seen.add(raw.tobytes())
        store_picture(raw, item["title"]).save(OUT / f"play-{index:02d}-{item['scene']}.png", optimize=True)
print("Generated", sorted(p.name for p in OUT.glob("*.png")))
