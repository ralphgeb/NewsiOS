// Arabic Instagram Reels for Scout: 1080 x 1920, 30 fps, about 15 seconds each.
// Each frame is drawn as a web page (Cairo font, the app's own screenshots), photographed
// with Playwright and encoded with ffmpeg.
//   node tools/reels/reels.js [shots folder] [output folder] [reel number|all] [--stills]
const { chromium } = require('playwright');
const { spawn } = require('child_process');
const fs = require('fs');
const path = require('path');

const HERE = __dirname;
const APP = path.resolve(HERE, '..', '..');
const SHOTS = path.resolve(process.argv[2] || path.join(APP, 'tools/appstore/shots-ar'));
const OUT = path.resolve(process.argv[3] || path.join(APP, 'build/reels'));
const ONLY = process.argv[4] || 'all';
const STILLS = process.argv.includes('--stills');
const FPS = 30;
const FONTS = path.join(APP, 'Shared/Fonts');
const ICON = path.join(APP, 'Sources/Assets.xcassets/AppIcon.appiconset/icon-1024.png');
const shot = n => 'file://' + path.join(SHOTS, n + '.png');

const OUTLETS = ['رويترز', 'بلومبرغ', 'بي بي سي', 'فايننشال تايمز', 'وول ستريت جورنال', 'سي إن بي سي', 'ذا فيرج', 'الغارديان'];
const END = { head: 'جرّب 3 أيام مجانًا', sub: 'أخبار العالم بالعربية، كل صباح', cta: 'حمّله الآن من App Store' };

// Each reel: captions over time, the phone's screens over time, and one extra layer
const REELS = [
  { name: '01-global-news', len: 15,
    captions: [[0, 3.4, 'أخبار العالم<br>مترجمة لك', 'من أكبر المصادر العالمية، بالعربية'],
               [3.4, 7.6, 'أهم أخبار اليوم<br>في مكان واحد', 'ملخّص جاهز لك كل صباح'],
               [7.6, 11.6, 'كل خبر<br>في دقيقتين', 'النقاط المهمة فقط، بلغة واضحة']],
    screens: [[3.4, 'today-light'], [7.6, 'story-light']], extra: 'outlets' },
  { name: '02-listen', len: 15,
    captions: [[0, 3.2, 'زحمة الطريق؟', 'اسمع أخبار العالم بدل ما تقرأها'],
               [3.2, 7.8, 'ملخصات صوتية<br>بصوت سعودي', 'اضغط تشغيل، ودع Scout يقرأ لك'],
               [7.8, 11.6, 'أربعة ملخصات<br>كل صباح', 'التقنية والمال والعالم والموضة']],
    screens: [[3.2, 'briefings-light'], [7.8, 'finance-light']], extra: 'listen' },
  { name: '03-markets', len: 15,
    captions: [[0, 3.2, 'وش صار في<br>الأسواق اليوم؟', 'أخبار الأسهم العالمية، بالعربية'],
               [3.2, 7.6, 'أسهمك<br>في الأخبار', 'من بلومبرغ ورويترز وسي إن بي سي'],
               [7.6, 11.6, 'تحليل كل سهم<br>في ثوانٍ', 'ماذا حدث، ولماذا يهمّك']],
    screens: [[3.2, 'stocks-light'], [7.6, 'stock-light']], extra: 'markets' },
];

function page(reel) {
  const faces = ['SemiBold:600', 'Bold:700', 'ExtraBold:800', 'Black:900'].map(s => {
    const [n, w] = s.split(':');
    return `@font-face{font-family:Cairo;font-weight:${w};src:url('file://${FONTS}/Cairo-${n}.ttf')}`;
  }).join('');
  const shots = [...new Set(reel.screens.map(s => s[1]))];
  return `<!doctype html><html dir="rtl" lang="ar"><head><meta charset="utf-8"><style>${faces}
*{margin:0;padding:0;box-sizing:border-box}
html,body{width:1080px;height:1920px;overflow:hidden}
body{font-family:Cairo,sans-serif;color:#fff;background:linear-gradient(165deg,#17606f 0%,#0d3a47 55%,#082731 100%);position:relative}
.glow{position:absolute;width:1100px;height:1100px;border-radius:50%;left:-10px;top:900px;background:radial-gradient(circle,rgba(79,195,232,.28),rgba(79,195,232,0) 65%)}
.glow2{position:absolute;width:900px;height:900px;border-radius:50%;right:-420px;top:-260px;background:radial-gradient(circle,rgba(226,85,85,.30),rgba(226,85,85,0) 65%)}
.cap{position:absolute;left:70px;right:70px;top:250px;text-align:center}
.cap h1{font-weight:900;font-size:112px;line-height:1.22;letter-spacing:0}
.cap p{font-weight:700;font-size:46px;margin-top:26px;color:rgba(255,255,255,.86)}
.cap h1 em{font-style:normal;color:#FF6B6B}
.phone{position:absolute;left:225px;top:820px;width:630px;border-radius:96px;background:#0c0c0e;padding:15px;
  box-shadow:0 0 0 3px rgba(255,255,255,.16),0 50px 110px rgba(0,0,0,.55)}
.screen{position:relative;width:600px;height:1304px;border-radius:82px;overflow:hidden;background:#fff}
.screen img{position:absolute;inset:0;width:100%;height:100%;object-fit:cover;transform-origin:50% 0}
.chips{position:absolute;left:60px;right:60px;top:820px;display:flex;flex-wrap:wrap;justify-content:center;gap:22px}
.chips span{font-weight:800;font-size:44px;padding:14px 34px;border-radius:999px;background:rgba(255,255,255,.12);border:2px solid rgba(255,255,255,.22)}
.into{position:absolute;left:0;right:0;top:1340px;display:flex;flex-direction:column;align-items:center;gap:10px}
.into svg{width:70px;height:70px}
.into b{font-weight:900;font-size:70px;padding:8px 70px;border-radius:999px;background:#E25555;box-shadow:0 18px 50px rgba(226,85,85,.5)}
.np{position:absolute;left:110px;right:110px;top:1540px;height:170px;border-radius:44px;background:rgba(8,39,49,.94);
  border:2px solid rgba(255,255,255,.14);box-shadow:0 30px 70px rgba(0,0,0,.5);display:flex;align-items:center;gap:30px;padding:0 34px}
.np .play{flex:none;width:104px;height:104px;border-radius:50%;background:#E25555;display:grid;place-items:center}
.np .t b{display:block;font-weight:900;font-size:42px;line-height:1.3}.np .t span{font-weight:700;font-size:32px;color:rgba(255,255,255,.7)}
.np .wave{margin-inline-start:auto;display:flex;align-items:center;gap:7px;height:90px}
.wave i{display:block;width:9px;border-radius:5px;background:#fff}
.bigwave{position:absolute;left:0;right:0;top:900px;display:flex;justify-content:center;align-items:center;gap:14px;height:420px}
.bigwave i{display:block;width:20px;border-radius:10px;background:linear-gradient(#fff,#9fe3f5)}
.topics{position:absolute;left:40px;right:40px;top:1560px;display:flex;justify-content:center;gap:18px}
.topics span{font-weight:900;font-size:44px;padding:16px 34px;border-radius:999px;background:#fff;color:#0d3a47;box-shadow:0 18px 40px rgba(0,0,0,.35)}
.tick{position:absolute;left:90px;right:90px;top:1560px;display:flex;flex-direction:column;gap:18px}
.tick div{display:flex;align-items:center;justify-content:space-between;padding:22px 36px;border-radius:34px;background:rgba(8,39,49,.94);
  border:2px solid rgba(255,255,255,.14);font-weight:800;font-size:44px;box-shadow:0 24px 50px rgba(0,0,0,.45)}
.tick small{font-family:-apple-system,Arial,sans-serif;font-size:30px;font-weight:700;color:rgba(255,255,255,.6);margin-inline-start:10px}.tick .new{font-size:32px;font-weight:900;padding:6px 22px;border-radius:999px;background:#E25555}
.end{position:absolute;inset:0;display:flex;flex-direction:column;align-items:center;justify-content:center;text-align:center;padding-bottom:120px}
.end img{width:250px;height:250px;border-radius:56px;box-shadow:0 30px 80px rgba(0,0,0,.5),0 0 0 3px rgba(255,255,255,.18)}
.end .nm{font-family:-apple-system,'Helvetica Neue',Arial,sans-serif;font-weight:800;font-size:76px;margin-top:34px;letter-spacing:-1px}
.end .sb{font-weight:700;font-size:46px;color:rgba(255,255,255,.82);margin-top:2px}
.end h2{font-weight:900;font-size:118px;line-height:1.2;margin-top:70px}
.end .cta{margin-top:56px;font-weight:900;font-size:54px;padding:26px 66px;border-radius:999px;background:#E25555;box-shadow:0 22px 60px rgba(226,85,85,.55)}
.end .fine{margin-top:34px;font-weight:600;font-size:34px;color:rgba(255,255,255,.62)}
</style></head><body>
<div class="glow"></div><div class="glow2"></div>
${reel.captions.map((c, i) => `<div class="cap" id="cap${i}"><h1>${c[2]}</h1><p>${c[3]}</p></div>`).join('')}
<div class="phone" id="phone"><div class="screen">${shots.map(s => `<img id="s-${s}" src="${shot(s)}">`).join('')}</div></div>
${reel.extra === 'outlets' ? `<div class="chips" id="chips">${OUTLETS.map(o => `<span>${o}</span>`).join('')}</div>
<div class="into" id="into"><svg viewBox="0 0 24 24" fill="none" stroke="#fff" stroke-width="2.6" stroke-linecap="round" stroke-linejoin="round"><path d="M12 4v16M5 13l7 7 7-7"/></svg><b>بالعربية</b></div>` : ''}
${reel.extra === 'listen' ? `<div class="bigwave" id="bigwave">${'<i></i>'.repeat(26)}</div>
<div class="np" id="np"><div class="play"><svg width="44" height="44" viewBox="0 0 24 24" fill="#fff"><rect x="6" y="4" width="4" height="16" rx="1.5"/><rect x="14" y="4" width="4" height="16" rx="1.5"/></svg></div>
<div class="t"><b>ملخص العالم</b><span>يُقرأ لك الآن</span></div><div class="wave">${'<i></i>'.repeat(12)}</div></div>
<div class="topics" id="topics"><span>التقنية</span><span>المال</span><span>العالم</span><span>الموضة</span></div>` : ''}
${reel.extra === 'markets' ? `<div class="tick" id="tick"><div><span>إنفيديا <small>NVDA</small></span><span class="new">خبر جديد</span></div><div><span>أبل <small>AAPL</small></span><span class="new">خبر جديد</span></div><div><span>تسلا <small>TSLA</small></span><span class="new">خبر جديد</span></div></div>` : ''}
<div class="end" id="end"><img src="file://${ICON}"><div class="nm">Scout</div><div class="sb">${END.sub}</div>
<h2>${END.head}</h2><div class="cta">${END.cta}</div><div class="fine">ثم اشتراك شهري، ألغِ متى شئت</div></div>
<script>
const R = ${JSON.stringify({ captions: reel.captions, screens: reel.screens, len: reel.len })};
const cl = x => Math.max(0, Math.min(1, x));
const p = (t, a, b) => cl((t - a) / (b - a));
const eo = x => 1 - Math.pow(1 - cl(x), 3);
const eio = x => { x = cl(x); return x < .5 ? 4 * x * x * x : 1 - Math.pow(-2 * x + 2, 3) / 2; };
const $ = id => document.getElementById(id);
const set = (el, o, tf) => { if (!el) return; el.style.opacity = o; el.style.transform = tf || ''; };
const ENDAT = R.len - 3.4;
window.at = t => {
  // captions: rise in, fade out
  R.captions.forEach((c, i) => {
    const inn = eo(p(t, c[0], c[0] + .5)), out = 1 - eio(p(t, c[1] - .35, c[1]));
    set($('cap' + i), Math.min(inn, out), 'translateY(' + ((1 - inn) * 50 - (1 - out) * 30) + 'px)');
  });
  // the phone rises when its first screen is due, and drops away for the end card
  const first = R.screens[0][0];
  const up = eo(p(t, first - .2, first + .7)), down = eio(p(t, ENDAT - .4, ENDAT + .3));
  const lift = (1 - up) * 1150 + down * 1150;
  set($('phone'), t < first - .2 ? 0 : 1, 'translateY(' + lift + 'px) scale(' + (1 + .04 * Math.sin(Math.min(t, ENDAT) * .35)) + ')');
  R.screens.forEach((s, i) => {
    const img = $('s-' + s[1]);
    const next = R.screens[i + 1];
    const vis = i === 0 ? 1 : eio(p(t, s[0] - .25, s[0] + .25));
    const z = 1 + .06 * p(t, s[0], next ? next[0] : ENDAT);
    img.style.opacity = vis; img.style.transform = 'scale(' + z + ')';
  });
  // the extra layer of each reel
  const chips = $('chips');
  if (chips) {
    [...chips.children].forEach((c, i) => { const a = eo(p(t, .45 + i * .14, .75 + i * .14)); c.style.opacity = a * (1 - eio(p(t, 3.0, 3.4))); c.style.transform = 'scale(' + (.6 + .4 * a) + ')'; });
    const a = eo(p(t, 1.8, 2.3)) * (1 - eio(p(t, 3.0, 3.4)));
    set($('into'), a, 'translateY(' + (1 - a) * 40 + 'px)');
  }
  const bw = $('bigwave');
  if (bw) {
    const a = eo(p(t, .3, .9)) * (1 - eio(p(t, 2.8, 3.2)));
    bw.style.opacity = a;
    [...bw.children].forEach((b, i) => { b.style.height = (60 + 300 * Math.abs(Math.sin(t * 5.2 + i * .55) * Math.cos(t * 1.7 + i * .23))) + 'px'; });
    const n = eo(p(t, 4.2, 4.8)) * (1 - eio(p(t, 7.4, 7.8)));
    set($('np'), n, 'translateY(' + (1 - n) * 60 + 'px)');
    [...$('np').querySelector('.wave').children].forEach((b, i) => { b.style.height = (16 + 62 * Math.abs(Math.sin(t * 6.3 + i * .8))) + 'px'; });
    [...$('topics').children].forEach((c, i) => { const a = eo(p(t, 8.3 + i * .25, 8.7 + i * .25)) * (1 - eio(p(t, 11.2, 11.6))); c.style.opacity = a; c.style.transform = 'translateY(' + (1 - a) * 40 + 'px) scale(' + (.7 + .3 * a) + ')'; });
  }
  const tick = $('tick');
  if (tick) [...tick.children].forEach((c, i) => { const a = eo(p(t, 4.2 + i * .3, 4.7 + i * .3)) * (1 - eio(p(t, 7.2, 7.6))); c.style.opacity = a; c.style.transform = 'translateX(' + (1 - a) * 120 + 'px)'; });
  // end card
  [...$('end').children].forEach((c, i) => { const a = eo(p(t, ENDAT + .2 + i * .16, ENDAT + .7 + i * .16)); c.style.opacity = a; c.style.transform = 'translateY(' + (1 - a) * 50 + 'px)'; });
  const pulse = $('end').querySelector('.cta');
  if (t > ENDAT + 1.6) pulse.style.transform = 'scale(' + (1 + .035 * Math.sin((t - ENDAT) * 6)) + ')';
};
</script></body></html>`;
}

(async () => {
  fs.mkdirSync(path.join(OUT, '_html'), { recursive: true });
  const browser = await chromium.launch();
  const pg = await browser.newPage({ viewport: { width: 1080, height: 1920 } });
  for (const [i, reel] of REELS.entries()) {
    if (ONLY !== 'all' && String(i + 1) !== ONLY) continue;
    const file = path.join(OUT, '_html', reel.name + '.html');
    fs.writeFileSync(file, page(reel));
    await pg.goto('file://' + file);
    await pg.evaluate(() => document.fonts.ready);
    await pg.waitForTimeout(300);
    if (STILLS) {
      for (const t of [1.6, 5.5, 9.6, 13.6]) {
        await pg.evaluate(t => window.at(t), t);
        await pg.screenshot({ path: path.join(OUT, `${reel.name}-${t}.jpg`), type: 'jpeg', quality: 80 });
      }
      console.log(reel.name, 'stills');
      continue;
    }
    const mp4 = path.join(OUT, reel.name + '.mp4');
    const ff = spawn('ffmpeg', ['-y', '-loglevel', 'error', '-f', 'image2pipe', '-framerate', String(FPS), '-c:v', 'mjpeg', '-i', '-',
      '-f', 'lavfi', '-i', 'anullsrc=r=44100:cl=stereo', '-shortest',
      '-c:v', 'libx264', '-preset', 'slow', '-crf', '18', '-pix_fmt', 'yuv420p', '-profile:v', 'high', '-movflags', '+faststart',
      '-c:a', 'aac', '-b:a', '128k', mp4], { stdio: ['pipe', 'inherit', 'inherit'] });
    for (let f = 0; f < reel.len * FPS; f++) {
      await pg.evaluate(t => window.at(t), f / FPS);
      const buf = await pg.screenshot({ type: 'jpeg', quality: 94 });
      if (!ff.stdin.write(buf)) await new Promise(r => ff.stdin.once('drain', r));
    }
    ff.stdin.end();
    await new Promise(r => ff.on('close', r));
    console.log(mp4);
  }
  await browser.close();
})();
