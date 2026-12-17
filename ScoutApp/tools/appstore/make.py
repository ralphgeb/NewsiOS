#!/usr/bin/env python3
"""App Store screenshots for Scout: 7 pages for the 6.9" (1320 x 2868), 6.5" (1284 x 2778) and
6.3" (1206 x 2622) iPhone sizes, in the same way as Kibi's (a headline over a framed real screen).

  python3 tools/appstore/make.py OUT_DIR

The app screens come from tools/appstore/shots: real iPhone 17 Pro simulator screenshots
(1206 x 2622, 9:41 status bar), made by the "Scout – App Store screenshots" workflow.
Writes OUT_DIR/<size>/01.png … 07.png. Needs Playwright (node) for rendering.
"""
import json, os, subprocess, sys

HERE = os.path.dirname(os.path.abspath(__file__))
SHOTS = os.environ.get("SCOUT_SHOTS") or os.path.join(HERE, "shots")
LOGO = os.path.abspath(os.path.join(HERE, "..", "..", "..", "scout-logo.svg"))
SIZES = {"6.9": (1320, 2868), "6.5": (1284, 2778), "6.3": (1206, 2622)}
INK = "#131B2C"
ACCENT = "#E25555"

# Each page: its layout, the screens it shows, its words and its colours.
PAGES = [
    {"kind": "hero", "shots": ["today-light"], "bg": "#F4ECE4", "glow": "#FBD9CF",
     "head": "Your news,\nsimplified", "sub": "The day's biggest stories, sorted for you every morning"},
    {"kind": "phone", "shots": ["briefings-light"], "bg": "#E4ECF7", "glow": "#CBDDF5",
     "head": "Briefings that get\nto the point", "sub": "Tech, Finance, World and Fashion, written fresh each day"},
    {"kind": "phone", "shots": ["story-light"], "bg": "#EAF1E6", "glow": "#D3E6C9",
     "head": "Every story\nin two minutes", "sub": "The key points, why it matters, and a link to the original"},
    {"kind": "phone", "shots": ["stocks-light"], "bg": "#F6EFDC", "glow": "#F2E1B3",
     "head": "Markets\nat a glance", "sub": "Your stocks, the movers and what's driving them"},
    {"kind": "fan", "shots": ["finance-light", "today-dark", "world-light"], "bg": "#ECE6F6", "glow": "#DCD0F3",
     "head": "Read it or\nlisten to it", "sub": "Every briefing read aloud, like your own news podcast"},
    {"kind": "phone", "shots": ["world-light"], "bg": "#E2F0EE", "glow": "#C6E6E1",
     "head": "The whole world,\none page", "sub": "The US, the UK, Europe and Asia: you choose what you follow"},
    {"kind": "phone", "shots": ["briefings-dark"], "bg": "#131B2C", "glow": "#25304A", "dark": True,
     "head": "Built for the\nlate night scroll", "sub": "Light or dark, your colours and your app icon"},
]


def phone(shot, width):
    """A phone `width` px wide: a slim dark frame around the real screen (its own 9:41 status bar)."""
    border = round(width * 0.03)
    return f'''<div class="phone" style="width:{width}px;border-width:{border}px;border-radius:{round(width * .155)}px">
  <div class="screen" style="border-radius:{round(width * .125)}px"><img src="file://{os.path.join(SHOTS, shot + ".png")}"></div></div>'''


def page_html(i, size):
    W, H = SIZES[size]
    p = PAGES[i]
    D = 1320                 # pages are drawn 1320 wide, then scaled to the size
    s = W / D
    dark = p.get("dark", False)
    fg = "#FFFFFF" if dark else INK
    head = p["head"].replace("\n", "<br>")
    logo = ""
    if p["kind"] == "hero":
        logo = f'<div class="logo"><img src="file://{LOGO}"><span>Scout</span></div>'
    if p["kind"] == "fan":
        a, b, c = p["shots"]
        body = f'''<div class="fan">
          <div class="side left">{phone(a, 700)}</div>
          <div class="side right">{phone(c, 700)}</div>
          <div class="mid">{phone(b, 860)}</div></div>'''
    else:
        body = f'<div class="phonewrap">{phone(p["shots"][0], 1000)}</div>'
    return f'''<!doctype html><html lang="en"><head><meta charset="utf-8">
<link href="https://fonts.googleapis.com/css2?family=Inter:opsz,wght@14..32,500..900&display=block" rel="stylesheet">
<style>
  * {{ box-sizing: border-box; margin: 0; }}
  html, body {{ width: {W}px; height: {H}px; overflow: hidden; }}
  body {{ background: {p["bg"]}; position: relative; color: {fg}; font-family: 'Inter', sans-serif; }}
  .stage {{ position: absolute; left: 0; top: 0; width: {D}px; height: {H / s}px; transform: scale({s}); transform-origin: 0 0; }}
  .glow {{ position: absolute; inset: 0; background:
      radial-gradient(900px 700px at 85% 8%, {p["glow"]}, transparent 70%),
      radial-gradient(800px 800px at 0% 60%, {p["glow"]}, transparent 70%); }}
  .col {{ position: absolute; left: 0; right: 0; top: 0; padding-top: {"110" if p["kind"] == "hero" else "200"}px; display: flex; flex-direction: column; align-items: center; }}
  .logo {{ display: flex; align-items: center; gap: 26px; margin-bottom: 56px; }}
  .logo img {{ width: 128px; height: 128px; border-radius: 30px; box-shadow: 0 18px 40px rgba(19,27,44,.25); }}
  .logo span {{ font-size: 92px; font-weight: 850; letter-spacing: -3px; color: {INK}; }}
  h1 {{ text-align: center; font-weight: 850; font-size: 122px; line-height: 1.02; letter-spacing: -4.5px; padding: 0 70px; }}
  h1 em {{ font-style: normal; color: {ACCENT}; }}
  .sub {{ text-align: center; font-weight: 550; font-size: 50px; line-height: 1.28; letter-spacing: -0.6px;
          opacity: {".78" if dark else ".7"}; margin-top: 34px; padding: 0 130px; }}
  .bar {{ width: 90px; height: 10px; border-radius: 5px; background: {ACCENT}; margin-top: 42px; }}
  .phonewrap {{ position: relative; margin-top: {"120" if p["kind"] == "hero" else "150"}px; }}
  .phone {{ position: relative; border-style: solid; border-color: #0B0F18; background: #0B0F18;
            box-shadow: 0 60px 120px rgba(19,27,44,{".55" if dark else ".28"}), 0 0 0 3px rgba(255,255,255,{".12" if dark else ".5"}); }}
  .screen {{ position: relative; overflow: hidden; }}
  .screen > img {{ display: block; width: 100%; }}
  .fan {{ position: relative; width: 1320px; height: 2000px; margin-top: 130px; }}
  .fan .mid {{ position: absolute; left: 230px; top: 40px; z-index: 2; }}
  .fan .side {{ position: absolute; top: 250px; z-index: 1; opacity: .96; }}
  .fan .left {{ left: -170px; transform: rotate(-8deg); }}
  .fan .right {{ right: -170px; transform: rotate(8deg); }}
</style></head><body><div class="stage">
  <div class="glow"></div>
  <div class="col">{logo}<h1>{head}</h1><div class="bar"></div><div class="sub">{p["sub"]}</div>{body}</div>
</div></body></html>'''


def main():
    out = sys.argv[1]
    sizes = sys.argv[2].split(",") if len(sys.argv) > 2 else list(SIZES)
    jobs = []
    for size in sizes:
        W, H = SIZES[size]
        d = os.path.join(out, size)
        os.makedirs(d, exist_ok=True)
        for i in range(len(PAGES)):
            html = os.path.join(out, "_html", f"{size}_{i + 1:02d}.html")
            os.makedirs(os.path.dirname(html), exist_ok=True)
            with open(html, "w") as f:
                f.write(page_html(i, size))
            jobs.append({"html": "file://" + os.path.abspath(html), "png": os.path.join(d, f"{i + 1:02d}.png"), "w": W, "h": H})
    with open(os.path.join(out, "_jobs.json"), "w") as f:
        json.dump(jobs, f)
    subprocess.run(["node", os.path.join(HERE, "shoot.js"), os.path.join(out, "_jobs.json")], check=True)


if __name__ == "__main__":
    main()
