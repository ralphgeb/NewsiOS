#!/usr/bin/env python3
"""The App Store product page header for Scout: 3840 x 1646 (21:9) PNG, no transparency.

  python3 tools/appstore/header.py OUT.png [en|ar]

Apple crops the header differently on each device, so the icon and words sit inside Apple's art safe
area (1646 x 661 at x 1097, y 493); the phones with real app screens fill the sides, which may be
cut off. Uses the simulator screenshots in tools/appstore/shots (or shots-ar) and Google Chrome.
"""
import os
import subprocess
import sys

OUT = os.path.abspath(sys.argv[1])
LANG = sys.argv[2] if len(sys.argv) > 2 else "en"
os.environ["SCOUT_LANG"] = LANG
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import make  # noqa: E402  (reads SCOUT_LANG when imported)

W, H = 3840, 1646
SAFE = (1097, 493, 1646, 661)   # x, y, width, height
AR = LANG == "ar"
WORDS = {
    "en": ("Your News, Simplified", "The day’s biggest stories, summarised in two minutes"),
    "ar": ("أخبار الغرب بالعربية", "أهم أخبار اليوم، مترجمة وملخصة في دقيقتين"),
}[LANG]
# (screenshot, left, top, width, tilt): two phones each side, clear of the safe area
PHONES = [("today-dark", 70, 250, 500, -9), ("briefings-light", 560, 170, 500, -3),
          ("stock-light", 2780, 170, 500, 3), ("story-dark", 3270, 250, 500, 9)]


def html():
    a, b = make.TONES[0]
    font = "'Cairo', sans-serif" if AR else "'Inter', -apple-system, sans-serif"
    faces = "".join(f"@font-face {{ font-family: 'Cairo'; font-weight: {w}; src: url('file://{os.path.abspath(os.path.join(make.HERE, '..', '..', 'Shared', 'Fonts', 'Cairo-' + n + '.ttf'))}'); }}"
                    for w, n in [(600, "SemiBold"), (800, "ExtraBold")])
    phones = "".join(f'<div class="ph" style="left:{x}px;top:{y}px;transform:rotate({r}deg)">{make.phone(make.shot_img(s), w)}</div>'
                     for s, x, y, w, r in PHONES)
    x, y, sw, sh = SAFE
    return f'''<!doctype html><html{' dir="rtl" lang="ar"' if AR else ''}><head><meta charset="utf-8">
<link href="https://fonts.googleapis.com/css2?family=Inter:opsz,wght@14..32,500..900&display=block" rel="stylesheet">
<style>
  {faces}
  * {{ box-sizing: border-box; margin: 0; }}
  html, body {{ width: {W}px; height: {H}px; overflow: hidden; }}
  body {{ position: relative; color: #fff; font-family: {font};
         background: radial-gradient(1500px 900px at 50% 45%, #1C6E80 0%, transparent 70%), linear-gradient(180deg, {a}, {b}); }}
  .glow-l, .glow-r {{ position: absolute; top: 200px; width: 1100px; height: 1300px; border-radius: 50%; filter: blur(120px); }}
  .glow-l {{ left: -150px; background: rgba(79,195,232,.28); }}
  .glow-r {{ right: -150px; background: rgba(226,85,85,.22); }}
  .ph {{ position: absolute; transform-origin: 50% 0; }}
  .phone {{ background: linear-gradient(145deg, #8E959E, #3A3F46 40%, #6F767F 70%, #2C3036); box-shadow: 0 60px 120px rgba(0,0,0,.55), 0 0 0 3px rgba(255,255,255,.08); }}
  .bezel {{ background: #000; }}
  .screen {{ position: relative; overflow: hidden; aspect-ratio: 1206 / 2622; background: #000; }}
  .screen .shot {{ display: block; width: 100%; }}
  .island {{ position: absolute; left: 50%; transform: translateX(-50%); background: #000; border-radius: 999px; z-index: 5; }}
  .safe {{ position: absolute; left: {x}px; top: {y}px; width: {sw}px; height: {sh}px;
          display: flex; flex-direction: column; align-items: center; justify-content: center; text-align: center; }}
  .mark {{ width: 170px; height: 170px; border-radius: 40px; box-shadow: 0 26px 60px rgba(0,0,0,.45), 0 0 0 3px rgba(255,255,255,.14); }}
  h1 {{ margin-top: 34px; font-size: {150 if AR else 140}px; font-weight: 800; line-height: {1.2 if AR else 1.0};
       letter-spacing: {0 if AR else -5}px; white-space: nowrap; }}
  .sub {{ margin-top: {14 if AR else 28}px; font-size: 54px; font-weight: {600 if AR else 500}; opacity: .85; white-space: nowrap;
         letter-spacing: {0 if AR else -1}px; }}
</style></head><body>
<div class="glow-l"></div><div class="glow-r"></div>
{phones}
<div class="safe"><img class="mark" src="file://{make.LOGO}"><h1>{WORDS[0]}</h1><div class="sub">{WORDS[1]}</div></div>
</body></html>'''


page = OUT + ".html"
open(page, "w").write(html())
chrome = "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
subprocess.run([chrome, "--headless=new", "--disable-gpu", "--hide-scrollbars", "--force-device-scale-factor=1",
                f"--window-size={W},{H}", "--virtual-time-budget=8000", "--allow-file-access-from-files",
                f"--screenshot={OUT}", "file://" + page], check=True, capture_output=True)
# Apple takes no transparency: through JPEG and back to PNG drops the alpha channel
subprocess.run(["sips", "-s", "format", "jpeg", "-s", "formatOptions", "100", OUT, "--out", OUT + ".jpg"], check=True, capture_output=True)
subprocess.run(["sips", "-s", "format", "png", OUT + ".jpg", "--out", OUT], check=True, capture_output=True)
os.remove(OUT + ".jpg")
os.remove(page)
print(OUT)
