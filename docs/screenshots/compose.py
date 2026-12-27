#!/usr/bin/env python3
"""Frames raw screenshots (from scripts/screenshots.sh) for the README."""
import sys
from pathlib import Path
from PIL import Image, ImageDraw, ImageFilter

RAW, OUT = Path(sys.argv[1]), Path(sys.argv[2])
TOP, BOTTOM = (16, 18, 38), (58, 38, 102)      # backdrop gradient


def backdrop(w, h):
    img = Image.new("RGB", (w, h))
    px = img.load()
    for y in range(h):
        for x in range(w):
            t = (x / w * 0.35 + y / h * 0.65)
            px[x, y] = tuple(int(TOP[i] + (BOTTOM[i] - TOP[i]) * t) for i in range(3))
    # soft glow behind the card
    glow = Image.new("L", (w, h), 0)
    ImageDraw.Draw(glow).ellipse((w * 0.15, h * 0.1, w * 0.85, h * 0.95), fill=70)
    glow = glow.filter(ImageFilter.GaussianBlur(w // 10))
    return Image.composite(Image.new("RGB", (w, h), (120, 90, 200)), img, glow)


def rounded(img, r):
    mask = Image.new("L", img.size, 0)
    ImageDraw.Draw(mask).rounded_rectangle((0, 0, img.width - 1, img.height - 1), r, fill=255)
    out = img.convert("RGBA")
    out.putalpha(mask)
    return out


def frame(card, pad=110, radius=28):
    card = rounded(card, radius)
    w, h = card.width + pad * 2, card.height + pad * 2
    bg = backdrop(w, h).convert("RGBA")
    shadow = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    ImageDraw.Draw(shadow).rounded_rectangle((pad, pad + 24, pad + card.width, pad + card.height + 24), radius, fill=(0, 0, 0, 150))
    shadow = shadow.filter(ImageFilter.GaussianBlur(36))
    bg.alpha_composite(shadow)
    bg.alpha_composite(card, (pad, pad))
    return bg.convert("RGB")


def crop_window(path):
    """Crops the plasmawindowed window out of the virtual screen, drops the
    title bar and pads the content like a Plasma popup."""
    img = Image.open(path).convert("RGB")
    bbox = img.point(lambda v: 255 if v > 6 else 0).convert("L").getbbox()
    win = img.crop(bbox)
    bgc = win.getpixel((win.width // 2, win.height - 3))

    def row_is_bg(y):
        return all(sum(abs(a - b) for a, b in zip(win.getpixel((x, y)), bgc)) < 10
                   for x in range(6, win.width - 6, 7))

    # Title bar = a border line, then a block of text/button rows (>= 5 rows
    # tall). The widget content starts at the next non-background row.
    rows = [not row_is_bg(y) for y in range(win.height // 5)]
    y, run, title_end = 0, 0, None
    for y, busy in enumerate(rows):
        run = run + 1 if busy else 0
        if busy and run >= 5:
            title_end = y
        if title_end is not None and not busy:
            break
    start = y
    while start < len(rows) and not rows[start]:
        start += 1
    content = win.crop((1, max(start - 10, 0), win.width - 1, win.height - 1))
    pad = max(16, content.width // 60)
    out = Image.new("RGB", (content.width + pad * 2, content.height + pad * 2), bgc)
    out.paste(content, (pad, pad))
    return out


def save(img, name, width=None):
    if width and img.width > width:
        img = img.resize((width, round(img.height * width / img.width)), Image.LANCZOS)
    img.save(OUT / name, optimize=True)
    print("wrote", OUT / name, img.size)


raw_widget = RAW / "widget-full.png"
if raw_widget.exists():
    popup = crop_window(raw_widget)
    save(popup, "widget-popup.png", 1800)
    save(frame(popup, pad=160, radius=30), "hero.png", 2000)

for name in ("location-report", "location-picker"):
    p = RAW / f"{name}.png"
    if p.exists():
        save(frame(Image.open(p).convert("RGB")), f"{name}.png", 1600)

states = [RAW / f"state-{n}.png" for n in ("locating", "error", "empty")]
if all(p.exists() for p in states):
    cards = [rounded(Image.open(p).convert("RGB"), 24) for p in states]
    gap, pad = 48, 90
    w = sum(c.width for c in cards) + gap * (len(cards) - 1) + pad * 2
    h = max(c.height for c in cards) + pad * 2
    canvas = backdrop(w, h).convert("RGBA")
    x = pad
    for c in cards:
        sh = Image.new("RGBA", canvas.size, (0, 0, 0, 0))
        ImageDraw.Draw(sh).rounded_rectangle((x, pad + 20, x + c.width, pad + 20 + c.height), 24, fill=(0, 0, 0, 150))
        canvas.alpha_composite(sh.filter(ImageFilter.GaussianBlur(30)))
        canvas.alpha_composite(c, (x, pad))
        x += c.width + gap
    save(canvas.convert("RGB"), "states.png", 2000)

s = RAW / "settings.png"
if s.exists():
    save(frame(Image.open(s).convert("RGB")), "settings.png", 1400)
