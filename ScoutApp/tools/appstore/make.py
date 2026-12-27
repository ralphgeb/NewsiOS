#!/usr/bin/env python3
"""App Store screenshots for Scout: 6 pages for the 6.9" (1320 x 2868), 6.5" (1284 x 2778) and
6.3" (1206 x 2622) iPhone sizes. A headline on Scout's teal, over a phone showing a real screen.

  python3 tools/appstore/make.py OUT_DIR [sizes]

The app screens come from tools/appstore/shots: iPhone 17 Pro simulator screenshots
(1206 x 2622, 9:41, everything unlocked) made by the "Scout – App Store screenshots" workflow.
The Audio Widgets page draws the widgets themselves, with today's briefings.
Writes OUT_DIR/<size>/01.png … 06.png. Renders with Playwright (node), or Google Chrome on a Mac.

SCOUT_LANG=ar makes the Arabic pages (right to left, from tools/appstore/shots-ar, the workflow's
Arabic run); its first page says what Scout is for Arabic readers: Western news, in Arabic.
"""
import html, json, os, shutil, subprocess, sys, urllib.request

HERE = os.path.dirname(os.path.abspath(__file__))
AR = os.environ.get("SCOUT_LANG") == "ar"
SHOTS = os.environ.get("SCOUT_SHOTS") or os.path.join(HERE, "shots-ar" if AR else "shots")
SIZES = {"6.9": (1320, 2868), "6.5": (1284, 2778), "6.3": (1206, 2622)}
ACCENT = "#E25555"
DATA = "https://raw.githubusercontent.com/ralphgeb/ScoutAI/main/data/briefing.json"

PAGES = [
    {"intro": True, "shot": "briefings-dark", "head": "Your News,<br>Simplified", "sub": "", "tone": 1},
    {"shot": "today-dark", "head": "Your News, Sorted", "sub": "Top stories, weather and your commute", "tone": 0},
    {"shot": "briefings-light", "head": "Mornings & Evenings", "sub": "The stories that matter to start and end your day", "tone": 1},
    {"shot": "fashion-dark", "head": "News Picked for You", "sub": "AI summaries of the topics you follow", "tone": 2},
    {"shot": "stock-light", "head": "Stocks in the News", "sub": "See what's moving, and why", "tone": 1},
    {"looks": ["look-ocean-bold", "look-blush", "look-forest-bold"], "head": "Make It Yours", "sub": "Colours, themes and app icons to match your style", "tone": 2},
    {"widgets": True, "head": "Audio Widgets", "sub": "No time to open the app?<br>Listen straight from your Home Screen", "tone": 0},
    {"shot": "story-light", "head": "Every Story in Two Minutes", "sub": "The key points, and a link to the original", "tone": 2},
]
PAGES_AR = [
    {"intro": True, "outlets": True, "shot": "briefings-dark", "head": "أخبار الغرب<br>بالعربية", "sub": "", "tone": 1},
    {"shot": "today-dark", "head": "أخبارك، مرتّبة", "sub": "أهم الأخبار والطقس وأسهمك في صفحة واحدة", "tone": 0},
    {"shot": "briefings-light", "head": "ملخص كل صباح", "sub": "جاهز بحلول السابعة صباحًا بتوقيت السعودية", "tone": 1},
    {"shot": "finance-dark", "head": "أخبار مختارة لك", "sub": "ملخصات بالذكاء الاصطناعي للمواضيع التي تتابعها", "tone": 2},
    {"shot": "stock-light", "head": "الأسهم في الأخبار", "sub": "اعرف ما الذي يتحرك، ولماذا", "tone": 1},
    {"looks": ["look-ocean-bold", "look-blush", "look-forest-bold"], "head": "اجعله على ذوقك", "sub": "ألوان ومظاهر وأيقونات تناسب أسلوبك", "tone": 2},
    {"widgets": True, "head": "أدوات صوتية", "sub": "لا وقت لفتح التطبيق؟<br>استمع مباشرة من الشاشة الرئيسية", "tone": 0},
    {"shot": "story-light", "head": "كل خبر في دقيقتين", "sub": "النقاط الرئيسية، مع رابط للمصدر الأصلي", "tone": 2},
]
if AR:
    PAGES = PAGES_AR
# the Western outlets Scout reads, on the Arabic first page
OUTLETS = ["رويترز", "بي بي سي", "بلومبرغ", "فايننشال تايمز", "ذا فيرج", "فوغ", "سي إن بي سي", "الغارديان"]
# Scout's teal, a little different on each page so the row reads as a set
TONES = [("#145565", "#0B2F3B"), ("#126070", "#0A3340"), ("#17505F", "#0C2A36")]


def phone(inner, width):
    """An iPhone `width` px wide: titanium edge, black bezel, the screen and the Dynamic Island."""
    bezel = round(width * .024)
    radius = round(width * .16)
    k = (width - 2 * round(width * .008) - 2 * bezel) / 1206   # screenshot pixels to page pixels
    # the island exactly where the iPhone 17 Pro's is in a screenshot (x 416-789, y 42-151), a hair larger
    return f'''<div class="phone" style="width:{width}px;border-radius:{radius}px;padding:{round(width * .008)}px">
  <div class="bezel" style="border-radius:{radius - 6}px;padding:{bezel}px">
    <div class="screen" style="border-radius:{radius - 6 - bezel}px">{inner}
      <div class="island" style="width:{round(378 * k)}px;height:{round(114 * k)}px;top:{round(40 * k)}px"></div>
    </div></div></div>'''


def shot_img(name):
    if name.endswith("-bold") and not os.path.exists(os.path.join(SHOTS, name + ".png")):
        name = name[:-5]
    return f'<img class="shot" src="file://{os.path.join(SHOTS, name + ".png")}">'


def briefing_lines():
    """Today's section briefings, for the widgets (falls back to sample lines offline)."""
    try:
        b = json.load(urllib.request.urlopen(DATA, timeout=20))
        s = b.get("sections", {})
        ed = (b.get("editions") or [{}])[0]
        if AR:   # the Arabic copies the news server writes next to the English
            def ar(o, k):
                m = {x.replace("_", "").lower(): v for x, v in ((o.get("ar") or {}).items())}
                return m.get(k.replace("_", "").lower()) or o.get(k, "")
            s = {k: {**v, "title": ar(v, "title"), "summary": ar(v, "summary")} for k, v in s.items()}
            ed = {**ed, "title": ar(ed, "title")}
        return {
            "lead": ed.get("title") or s.get("Tech", {}).get("title", ""),
            "Finance": s.get("Finance", {}).get("title", ""),
            "World": s.get("World", {}).get("title", ""),
            "WorldText": (s.get("World", {}).get("summary", "") or "").split("\n")[0],
            "heads": [(sec, s.get(sec, {}).get("title", "")) for sec in ("Tech", "Fashion", "Finance") if s.get(sec)],
        }
    except Exception:
        return {"lead": "Markets rally as rate cut hopes build", "Finance": "Rate cut hopes lift stocks",
                "World": "Leaders meet as talks resume", "WorldText": "Talks resumed today as leaders met to discuss the next steps.",
                "heads": [("Tech", "A new chip race begins"), ("Fashion", "Paris shows close the season"), ("Finance", "Banks lift forecasts")]}


def widgets_screen():
    lines = briefing_lines()
    t = {k: html.escape(v) for k, v in lines.items() if isinstance(v, str)}
    W = WORDS_AR if AR else WORDS
    heads = "".join(f'<div class="hl"><span>{html.escape(W.get(sec, sec))}</span>{html.escape(h)}</div>' for sec, h in lines.get("heads", [])[:3])
    play = '<div class="play"><svg viewBox="0 0 24 24" width="40" height="40"><path d="M8 5v14l11-7z" fill="#fff"/></svg></div>'
    dots = '<div class="dots"><i></i><i class="on"></i><i></i><i></i></div>'
    return f'''<div class="home">
  <div class="status"><span>9:41</span><span class="ic"><b></b><b></b><b></b><b></b><em></em></span></div>
  <div class="wgrid">
    <div class="w small"><div class="lbl"><span class="dot"></span>{W["TOP STORY · 6:00"]}</div><div class="big">{t["lead"]}</div></div>
    <div class="w small"><div class="lbl">🎧 {W["LISTEN"]}</div><div class="sec">{W["Finance"]}</div><div class="line">{t["Finance"]}</div>{play}{dots}</div>
    <div class="w wide"><div class="left"><div class="lbl">🎧 {W["LISTEN"]}</div><div class="sec">{W["World"]}</div>{play}</div>
      <div class="right"><div class="wt">{t["World"]}</div><div class="wb">{t["WorldText"]}</div></div>{dots}</div>
    <div class="w wide heads"><div class="lbl"><span class="dot"></span>{W["HEADLINES"]}</div>{heads}</div>
  </div>
</div>'''


WORDS = {"TOP STORY · 6:00": "TOP STORY · 6:00", "LISTEN": "LISTEN", "HEADLINES": "HEADLINES", "Finance": "Finance", "World": "World"}
WORDS_AR = {"TOP STORY · 6:00": "الخبر الأبرز · 7:00", "LISTEN": "استمع", "HEADLINES": "العناوين", "Finance": "المال", "World": "العالم",
            "Tech": "التقنية", "Fashion": "الموضة"}


LOGO = os.path.abspath(os.path.join(HERE, "..", "..", "..", "scout-logo.svg"))
FEATURES = [
    ("Summarised briefings", "Tech, Finance, World and Fashion, every morning",
     '<path d="M4 6h16M4 12h16M4 18h10"/>'),
    ("2-minute reads", "The key points of every story, fast",
     '<circle cx="12" cy="12" r="9"/><path d="M12 7v5l3.5 2"/>'),
    ("Audiobook-style news", "Every briefing read aloud, like a podcast",
     '<path d="M4 15v-3a8 8 0 0 1 16 0v3"/><rect x="3" y="14" width="4.5" height="7" rx="2"/><rect x="16.5" y="14" width="4.5" height="7" rx="2"/>'),
]


FEATURES_AR = [
    ("من أكبر المصادر الغربية", "أكثر من 180 موقعًا من أمريكا وبريطانيا وأوروبا",
     '<circle cx="12" cy="12" r="9"/><path d="M3 12h18M12 3a14 14 0 0 1 0 18M12 3a14 14 0 0 0 0 18"/>'),
    ("مترجمة وملخصة لك", "النقاط الرئيسية لكل خبر، بالعربية، في دقيقتين",
     '<path d="M4 6h16M4 12h16M4 18h10"/>'),
    ("استمع إلى ملخصك", "كل ملخص بصوت طبيعي، كالبودكاست",
     '<path d="M4 15v-3a8 8 0 0 1 16 0v3"/><rect x="3" y="14" width="4.5" height="7" rx="2"/><rect x="16.5" y="14" width="4.5" height="7" rx="2"/>'),
]
if AR:
    FEATURES = FEATURES_AR


ICONS = os.path.abspath(os.path.join(HERE, "..", "..", "Sources", "Assets.xcassets"))
ICON_ROW = ["AppIcon", "AppIcon-Ocean", "AppIcon-Sky", "AppIcon-Blush", "AppIcon-Forest", "AppIcon-Dusk", "AppIcon-Sand"]


SWATCHES = [("#4FC3E8", "محيط" if AR else "Ocean"), ("#E46C9A", "وردي" if AR else "Blush"), ("#6CCF7E", "غابة" if AR else "Forest")]


def looks_html(p):
    a, b, c = p["looks"]
    icons = "".join(f'<img src="file://{ICONS}/{n}.appiconset/icon-1024.png">' for n in ICON_ROW)
    return f'''<div class="col"><div class="words"><h1>{p["head"]}</h1><div class="sub">{p["sub"]}</div></div>
    <div class="icons">{icons}</div>
    <div class="fan">
      <div class="glow-l"></div><div class="glow-r"></div><div class="glow-m"></div>
      <div class="side left">{phone(shot_img(a), 780)}</div>
      <div class="side right">{phone(shot_img(c), 780)}</div>
      <div class="mid">{phone(shot_img(b), 880)}</div>
      <div class="swatches">{"".join(f'<span style="--c:{c}">{n}</span>' for c, n in SWATCHES)}</div></div></div>'''


def outlets_html():
    """Western outlets' names, flowing into Arabic: what Scout does for Arabic readers, at a glance."""
    chips = "".join(f'<span>{html.escape(o)}</span>' for o in OUTLETS)
    return f'''<div class="outlets"><div class="chips">{chips}</div>
    <div class="into"><svg viewBox="0 0 24 24" fill="none" stroke="#fff" stroke-width="2.4" stroke-linecap="round" stroke-linejoin="round"><path d="M12 4v16M5 13l7 7 7-7"/></svg>
    <b>بالعربية</b></div></div>'''


def intro_html(p):
    cards = "".join(f'''<div class="feat"><div class="ic"><svg viewBox="0 0 24 24" fill="none" stroke="#fff" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round">{svg}</svg></div>
      <div><div class="ft">{t}</div><div class="fs">{d}</div></div></div>''' for t, d, svg in FEATURES)
    return f'''<div class="intro">
    <img class="mark" src="file://{LOGO}">
    <h1 class="big">{p["head"]}</h1>
    {outlets_html() if p.get("outlets") else ""}
    <div class="feats">{cards}</div>
    <div class="peek"{' style="top:2010px"' if p.get("outlets") else ""}>{phone(shot_img(p["shot"]), 1060)}</div></div>'''


def page_html(i, size):
    W, H = SIZES[size]
    p = PAGES[i]
    D = 1320
    s = W / D
    a, b = TONES[p["tone"]]
    inner = widgets_screen() if p.get("widgets") else shot_img(p["shot"]) if p.get("shot") else ""
    content = intro_html(p) if p.get("intro") else looks_html(p) if p.get("looks") else f'''<div class="col"><div class="words"><h1>{p["head"]}</h1><div class="sub">{p["sub"]}</div></div>
    <div class="phonewrap">{phone(inner, 1110)}</div></div>'''
    font = "'Cairo', 'Inter', sans-serif" if AR else "'Inter', -apple-system, sans-serif"
    # Arabic: Cairo, the app's own headline face (Shared/Fonts), from the files in the repository
    fonts = os.path.join(HERE, "..", "..", "Shared", "Fonts")
    faces = "".join(f"@font-face {{ font-family: 'Cairo'; font-weight: {w}; src: url('file://{os.path.abspath(os.path.join(fonts, 'Cairo-' + n + '.ttf'))}'); }}"
                    for w, n in [(600, "SemiBold"), (700, "Bold"), (800, "ExtraBold"), (900, "Black")]) if AR else ""
    return f'''<!doctype html><html{' dir="rtl" lang="ar"' if AR else ''}><head><meta charset="utf-8">
<link href="https://fonts.googleapis.com/css2?family=Inter:opsz,wght@14..32,500..900&family=IBM+Plex+Sans+Arabic:wght@500;600;700&display=block" rel="stylesheet">
<style>
  {faces}
  * {{ box-sizing: border-box; margin: 0; }}
  html, body {{ width: {W}px; height: {H}px; overflow: hidden; }}
  body {{ background: linear-gradient(180deg, {a} 0%, {b} 100%); position: relative; color: #fff; font-family: {font}; }}
  .stage {{ position: absolute; left: 0; top: 0; width: {D}px; height: {H / s}px; transform: scale({s}); transform-origin: 0 0; }}
  .glow {{ position: absolute; inset: 0; background: radial-gradient(1100px 700px at 50% 0%, rgba(120,220,230,.22), transparent 70%),
           radial-gradient(900px 600px at 50% 100%, rgba(0,0,0,.35), transparent 70%); }}
  .col {{ position: absolute; inset: 0; padding-top: 118px; display: flex; flex-direction: column; align-items: center; }}
  h1 {{ font-weight: 850; font-size: {108 if len(p["head"]) > 20 else 118}px; letter-spacing: -3.5px; line-height: 1.02; text-align: center; padding: 0 60px; text-wrap: balance; }}
  .sub {{ font-weight: 500; font-size: 56px; letter-spacing: -0.8px; line-height: 1.22; text-align: center; opacity: .88; margin-top: 30px; padding: 0 90px; text-wrap: balance; }}
  .words {{ height: 335px; display: flex; flex-direction: column; align-items: center; }}
  .phonewrap {{ position: relative; }}
  /* the first page: what Scout is, before the features */
  .intro {{ position: absolute; inset: 0; display: flex; flex-direction: column; align-items: center; padding-top: 150px; }}
  .intro .mark {{ width: 200px; height: 200px; border-radius: 46px; box-shadow: 0 30px 70px rgba(0,0,0,.45), 0 0 0 3px rgba(255,255,255,.14); }}
  .intro h1.big {{ font-size: 150px; letter-spacing: -6px; line-height: .98; margin-top: 60px; }}
  .feats {{ margin-top: 80px; width: 1120px; display: flex; flex-direction: column; gap: 30px; }}
  .feat {{ display: flex; align-items: center; gap: 40px; padding: 38px 44px; border-radius: 48px;
           background: rgba(255,255,255,.09); border: 2px solid rgba(255,255,255,.14); box-shadow: 0 20px 50px rgba(0,0,0,.18); }}
  .feat .ic {{ flex: none; width: 128px; height: 128px; border-radius: 36px; background: {ACCENT}; display: grid; place-items: center;
              box-shadow: 0 14px 30px rgba(226,85,85,.45); }}
  .feat .ic svg {{ width: 70px; height: 70px; }}
  .ft {{ font-size: 66px; font-weight: 850; letter-spacing: -2px; line-height: 1.05; }}
  .fs {{ font-size: 40px; font-weight: 500; opacity: .78; margin-top: 8px; letter-spacing: -.4px; }}
  .icons {{ display: flex; gap: 26px; margin-top: -20px; }}
  .icons img {{ width: 132px; height: 132px; border-radius: 30px; box-shadow: 0 14px 30px rgba(0,0,0,.35), 0 0 0 2px rgba(255,255,255,.12); }}
  .fan {{ position: relative; width: 1320px; height: 2000px; margin-top: 70px; }}
  .fan .mid {{ position: absolute; left: 220px; top: 0; z-index: 2; }}
  .fan .side {{ position: absolute; top: 260px; z-index: 1; }}
  .fan .left {{ left: -330px; transform: rotate(-10deg); transform-origin: 100% 0; }}
  .fan .right {{ right: -330px; transform: rotate(10deg); transform-origin: 0 0; }}
  /* the side looks, punched up: richer colour, and each phone sits in its own coloured light */
  .fan .left .phone {{ box-shadow: 0 0 0 6px #4FC3E8, 0 40px 120px rgba(79,195,232,.6); }}
  .fan .right .phone {{ box-shadow: 0 0 0 6px #6CCF7E, 0 40px 120px rgba(108,207,126,.6); }}
  .fan .mid .phone {{ box-shadow: 0 0 0 6px #E46C9A, 0 60px 140px rgba(0,0,0,.5); }}
  .glow-l, .glow-r, .glow-m {{ position: absolute; border-radius: 50%; filter: blur(70px); z-index: 0; }}
  .glow-l {{ left: -260px; top: 300px; width: 700px; height: 1500px; background: rgba(79,195,232,.6); }}
  .glow-r {{ right: -260px; top: 300px; width: 700px; height: 1500px; background: rgba(108,207,126,.55); }}
  .glow-m {{ left: 360px; top: 200px; width: 600px; height: 1300px; background: rgba(228,108,154,.45); }}
  .swatches {{ position: absolute; left: 0; right: 0; top: 1990px; display: flex; justify-content: center; gap: 30px; z-index: 3; }}
  .swatches span {{ display: inline-flex; align-items: center; gap: 16px; padding: 16px 30px; border-radius: 999px; background: rgba(255,255,255,.12);
                   border: 2px solid rgba(255,255,255,.2); font-size: 40px; font-weight: 750; }}
  .swatches span::before {{ content: ""; width: 34px; height: 34px; border-radius: 50%; background: var(--c); box-shadow: 0 0 20px var(--c); }}
  /* Arabic: no tight tracking (it breaks joined letters), a little more line height */
  {"h1, .sub, .ft, .fs, .sec, .big, .hl, .wt, .wb, .lbl, .swatches span { letter-spacing: 0 !important; } h1 { font-weight: 800; line-height: 1.22 !important; } .sub { font-weight: 600; line-height: 1.45 !important; } .ft { font-weight: 800; } .fs { font-weight: 600; } .wb, .line { line-height: 1.5 !important; } .big, .wt { line-height: 1.35 !important; } .intro h1.big { font-size: 140px; line-height: 1.1 !important; margin-top: 36px; } .intro { padding-top: 120px !important; } .feats { margin-top: 44px; gap: 24px; } .ft { font-size: 58px; } .hl span { margin-right: 0; margin-left: 14px; }" if AR else ""}
  .outlets {{ margin-top: 46px; width: 1180px; display: flex; flex-direction: column; align-items: center; gap: 22px; }}
  .chips {{ display: flex; flex-wrap: wrap; justify-content: center; gap: 16px; }}
  .chips span {{ font-size: 40px; font-weight: 700; padding: 12px 28px; border-radius: 999px;
                 background: rgba(255,255,255,.1); border: 2px solid rgba(255,255,255,.18); color: rgba(255,255,255,.92); }}
  .into {{ display: flex; flex-direction: column; align-items: center; gap: 6px; }}
  .into svg {{ width: 64px; height: 64px; opacity: .8; }}
  .into b {{ font-size: 64px; font-weight: 700; padding: 10px 56px; border-radius: 999px; background: {ACCENT}; box-shadow: 0 16px 40px rgba(226,85,85,.45); }}
  .peek {{ position: absolute; left: 50%; top: 1640px; transform: translateX(-50%); }}
  .phone {{ background: linear-gradient(145deg, #8E959E, #3A3F46 40%, #6F767F 70%, #2C3036); box-shadow: 0 80px 140px rgba(0,0,0,.5), 0 20px 40px rgba(0,0,0,.3); }}
  .bezel {{ background: #000; }}
  .screen {{ position: relative; overflow: hidden; aspect-ratio: 1206 / 2622; background: #000; }}
  .screen .shot {{ display: block; width: 100%; }}
  .island {{ position: absolute; left: 50%; transform: translateX(-50%); background: #000; border-radius: 999px; z-index: 5; }}
  /* the Home Screen with Scout's widgets */
  .home {{ position: absolute; inset: 0; background: radial-gradient(120% 70% at 20% 10%, #4B6A8A, transparent 60%),
           radial-gradient(120% 80% at 90% 90%, #2D3F5E, transparent 60%), linear-gradient(160deg, #3E5470, #1B2638); }}
  .home .status {{ position: absolute; top: 34px; left: 0; right: 0; height: 60px; display: flex; justify-content: space-between; padding: 0 86px 0 96px; font-weight: 650; font-size: 46px; }}
  .home .ic {{ display: flex; align-items: center; gap: 6px; }}
  .home .ic b {{ width: 8px; background: #fff; border-radius: 2px; display: inline-block; }}
  .home .ic b:nth-child(1) {{ height: 12px }} .home .ic b:nth-child(2) {{ height: 18px }} .home .ic b:nth-child(3) {{ height: 24px }} .home .ic b:nth-child(4) {{ height: 30px }}
  .home .ic em {{ width: 66px; height: 32px; border-radius: 9px; background: #fff; margin-left: 18px; display: inline-block; }}
  .wgrid {{ position: absolute; top: 170px; left: 56px; right: 56px; display: grid; grid-template-columns: 1fr 1fr; gap: 56px 52px; }}
  .w {{ background: rgba(28,30,36,.92); border-radius: 64px; padding: 44px 44px; position: relative; box-shadow: 0 20px 50px rgba(0,0,0,.35); height: 420px; }}
  .w.wide {{ grid-column: 1 / 3; display: grid; grid-template-columns: 1fr 1.7fr; gap: 30px; }}
  .lbl {{ font-size: 28px; font-weight: 700; letter-spacing: 3px; color: rgba(255,255,255,.62); display: flex; align-items: center; gap: 12px; }}
  .lbl .dot {{ width: 16px; height: 16px; border-radius: 50%; background: {ACCENT}; }}
  .big {{ font-size: 46px; font-weight: 800; line-height: 1.14; margin-top: 22px; display: -webkit-box; -webkit-line-clamp: 5; -webkit-box-orient: vertical; overflow: hidden; }}
  .sec {{ font-size: 58px; font-weight: 850; margin-top: 14px; }}
  .line {{ font-size: 34px; color: rgba(255,255,255,.65); margin-top: 8px; line-height: 1.2; display: -webkit-box; -webkit-line-clamp: 2; -webkit-box-orient: vertical; overflow: hidden; }}
  .play {{ position: absolute; left: 44px; bottom: 40px; width: 110px; height: 110px; border-radius: 50%; background: {ACCENT}; display: flex; align-items: center; justify-content: center; box-shadow: 0 10px 24px rgba(226,85,85,.4); }}
  .dots {{ position: absolute; right: 40px; top: 50%; transform: translateY(-50%); display: flex; flex-direction: column; gap: 12px; }}
  .dots i {{ width: 12px; height: 12px; border-radius: 50%; background: rgba(255,255,255,.3); display: block; }}
  .dots i.on {{ background: {ACCENT}; }}
  .wide .right {{ padding-right: 40px; }}
  .wt {{ font-size: 40px; font-weight: 800; line-height: 1.15; display: -webkit-box; -webkit-line-clamp: 2; -webkit-box-orient: vertical; overflow: hidden; }}
  .wb {{ font-size: 32px; color: rgba(255,255,255,.62); line-height: 1.3; margin-top: 14px; display: -webkit-box; -webkit-line-clamp: 5; -webkit-box-orient: vertical; overflow: hidden; }}
  .w.heads {{ display: block; height: auto; padding-bottom: 30px; }}
  .hl {{ font-size: 36px; font-weight: 700; line-height: 1.22; padding: 22px 0; border-bottom: 2px solid rgba(255,255,255,.1);
         display: -webkit-box; -webkit-line-clamp: 2; -webkit-box-orient: vertical; overflow: hidden; }}
  .hl:last-child {{ border-bottom: 0; }}
  .hl span {{ color: {ACCENT}; font-size: 26px; font-weight: 800; letter-spacing: 2px; text-transform: uppercase; margin-right: 14px; }}
  .dock {{ position: absolute; left: 40px; right: 40px; bottom: 40px; height: 230px; border-radius: 80px; background: rgba(255,255,255,.18); backdrop-filter: blur(20px);
           display: flex; justify-content: space-around; align-items: center; padding: 0 30px; }}
  .dock i {{ width: 168px; height: 168px; border-radius: 42px; background: rgba(255,255,255,.28); display: block; }}
</style></head><body><div class="stage">
  <div class="glow"></div>
  {content}
</div></body></html>'''


def main():
    out = sys.argv[1]
    # one set: the 6.3" iPhone size (1206 x 2622), the one the App Store listing takes
    sizes = sys.argv[2].split(",") if len(sys.argv) > 2 else ["6.3"]
    jobs = []
    for size in sizes:
        W, H = SIZES[size]
        d = os.path.join(out, size)
        os.makedirs(d, exist_ok=True)
        for i in range(len(PAGES)):
            page = os.path.join(out, "_html", f"{size}_{i + 1:02d}.html")
            os.makedirs(os.path.dirname(page), exist_ok=True)
            with open(page, "w") as f:
                f.write(page_html(i, size))
            jobs.append({"html": "file://" + os.path.abspath(page), "png": os.path.join(d, f"{i + 1:02d}.png"), "w": W, "h": H})
    with open(os.path.join(out, "_jobs.json"), "w") as f:
        json.dump(jobs, f)
    if shutil.which("node"):
        subprocess.run(["node", os.path.join(HERE, "shoot.js"), os.path.join(out, "_jobs.json")], check=True)
        return
    # no Node (a Mac without it): Google Chrome's own headless screenshots
    chrome = "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
    for j in jobs:
        subprocess.run([chrome, "--headless=new", "--disable-gpu", "--hide-scrollbars", "--force-device-scale-factor=1",
                        f"--window-size={j['w']},{j['h']}", "--virtual-time-budget=8000", "--allow-file-access-from-files",
                        f"--screenshot={os.path.abspath(j['png'])}", j["html"]], check=True, capture_output=True)
        print(j["png"])


if __name__ == "__main__":
    main()
