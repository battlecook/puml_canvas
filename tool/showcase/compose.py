#!/usr/bin/env python3
"""Put pictures of puml_canvas and PlantUML side by side for README.md.

  compose.py OURS_DIR OFFICIAL_DIR OUT_DIR

Called by make.sh. Nothing but the frame is added to the pictures.
"""
import glob, os, sys
from PIL import Image, ImageDraw, ImageFont

ours, official, out = sys.argv[1:4]
font = ImageFont.truetype(os.environ.get(
    "SHOWCASE_FONT", "/System/Library/Fonts/Supplemental/Arial Bold.ttf"), 26)
PAD, HEAD = 32, 60

for path in sorted(glob.glob(os.path.join(ours, "*.png"))):
    name = os.path.basename(path)
    pair = [Image.open(p).convert("RGB")
            for p in (path, os.path.join(official, name))]
    side = max(max(i.width for i in pair), 330) + 2 * PAD
    height = max(i.height for i in pair) + 2 * PAD + HEAD
    sheet = Image.new("RGB", (2 * side, height), "white")
    draw = ImageDraw.Draw(sheet)
    draw.rectangle((0, 0, 2 * side, HEAD), fill="#EEF1F5")
    for k, (image, label) in enumerate(
            zip(pair, ("puml_canvas (Dart)", "PlantUML (Java)"))):
        draw.text((side * k + side / 2, HEAD / 2), label, "#333", font, "mm")
        sheet.paste(image, (side * k + (side - image.width) // 2, HEAD + PAD))
    draw.line((side, 0, side, height), fill="#C9D0D9", width=2)
    draw.rectangle((0, 0, 2 * side - 1, height - 1), outline="#C9D0D9", width=2)
    sheet.quantize(128, dither=Image.Dither.NONE).save(
        os.path.join(out, name), optimize=True)
