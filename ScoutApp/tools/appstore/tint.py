"""Make bolder copies of the theme screenshots for the Make It Yours page.
Only the app's background colour changes; cards, photos and text are left alone."""
import os
import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
SHOTS = os.path.join(HERE, "shots-ar" if os.environ.get("SCOUT_LANG") == "ar" else "shots")
# name: (the theme's light background, the stronger colour it becomes)
TINTS = {
    "look-ocean": ((0xF4, 0xF7, 0xFA), (0x9E, 0xDC, 0xF0)),
    "look-forest": ((0xF5, 0xF7, 0xF3), (0xA9, 0xE2, 0x9C)),
}

for name, (bg, to) in TINTS.items():
    im = np.asarray(Image.open(os.path.join(SHOTS, name + ".png")).convert("RGB")).astype(np.float32)
    bg, to = np.array(bg, np.float32), np.array(to, np.float32)
    dist = np.abs(im - bg).max(axis=2)
    w = np.clip(1 - dist / 10, 0, 1)[..., None]  # soft edge so text anti-aliasing stays clean
    out = im + w * (to - bg)
    Image.fromarray(out.clip(0, 255).astype(np.uint8)).save(os.path.join(SHOTS, name + "-bold.png"))
    print(name, f"{(w > 0.5).mean():.0%} of pixels recoloured")
