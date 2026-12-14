#!/usr/bin/env python3
"""Create a crisp 1280x720 YouTube thumbnail combining the rendered 3D Three.js assembly & Nano Banana art."""

import subprocess
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont

PROMO_DIR = Path(__file__).resolve().parent
OUT_DIR = PROMO_DIR / "out"
VIDEO_PATH = OUT_DIR / "charter_v1_0_presentation.mp4"
THUMB_PATH = OUT_DIR / "thumbnail_charter_v1_0.jpg"
RAW_FRAME = OUT_DIR / "thumb_raw_frame.jpg"

FONT_BOLD = "/data/user/0/com.agy/files/usr/share/fonts/TTF/DejaVuSans-Bold.ttf"
if not Path(FONT_BOLD).exists():
    FONT_BOLD = "/system/fonts/Roboto-Regular.ttf"


def main() -> None:
    # Extract frame at 01:40 where the complete 3D A-frame house + golden ring sit cleanly on the right
    subprocess.run(
        ["ffmpeg", "-y", "-ss", "00:01:40.0", "-i", str(VIDEO_PATH), "-frames:v", "1", str(RAW_FRAME)],
        check=True,
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
    )

    with Image.open(RAW_FRAME) as src:
        W, H = src.size
        # Tightly crop pure 3D citadel + Nano Banana background without any HUD pills or bottom stepper
        hero = src.crop((int(W * 0.49), int(H * 0.16), int(W * 0.97), int(H * 0.84))).resize((768, 720), Image.Resampling.LANCZOS)

    canvas = Image.new("RGBA", (1280, 720), (7, 11, 20, 255))
    canvas.paste(hero.convert("RGBA"), (512, 0))

    # Smooth dark editorial gradient from left onto hero
    grad = Image.new("RGBA", (1280, 720), (0, 0, 0, 0))
    gd = ImageDraw.Draw(grad)
    for x in range(860):
        if x <= 480:
            alpha = 250
        else:
            t = (x - 480) / (860 - 480)
            alpha = int(250 * (1 - t) ** 1.6)
        gd.line([(x, 0), (x, 720)], fill=(7, 11, 20, alpha))
    canvas.alpha_composite(grad)

    draw = ImageDraw.Draw(canvas)
    f_pill = ImageFont.truetype(FONT_BOLD, 28)
    f_title = ImageFont.truetype(FONT_BOLD, 74)
    f_sub = ImageFont.truetype(FONT_BOLD, 34)
    f_badge = ImageFont.truetype(FONT_BOLD, 30)

    # Top glowing badge
    draw.rounded_rectangle((54, 52, 560, 112), radius=30, fill=(14, 116, 144, 215), outline=(34, 211, 238, 255), width=3)
    draw.text((80, 66), "LEAN 4.36.0 · 0 ТУПИКОВ", font=f_pill, fill=(248, 250, 252, 255))

    # Giant high-CTR title on left
    draw.text((54, 152), "ОБЩЕСТВО", font=f_title, fill=(248, 250, 252, 255))
    draw.text((54, 238), "БЕЗ ЦАРЯ", font=f_title, fill=(245, 199, 95, 255))
    draw.text((54, 336), "Хартия v1.0 как дом", font=f_sub, fill=(103, 232, 249, 255))
    draw.text((54, 384), "на математическом каркасе", font=f_sub, fill=(203, 213, 225, 255))

    # Two clean bottom metric pills
    draw.rounded_rectangle((54, 490, 315, 560), radius=18, fill=(6, 78, 59, 220), outline=(16, 185, 129, 255), width=3)
    draw.text((82, 508), "8 ЗАЩИТ", font=f_badge, fill=(110, 231, 183, 255))

    draw.rounded_rectangle((335, 490, 650, 560), radius=18, fill=(120, 53, 15, 220), outline=(245, 199, 95, 255), width=3)
    draw.text((362, 508), "12 ПЕРВЫХ", font=f_badge, fill=(253, 230, 138, 255))

    draw.text((54, 608), "Three.js · Nano Banana · NoKing", font=f_pill, fill=(148, 163, 184, 255))

    canvas.convert("RGB").save(THUMB_PATH, quality=94)
    print(f"Saved thumbnail: {THUMB_PATH} ({THUMB_PATH.stat().st_size} bytes)")


if __name__ == "__main__":
    main()
