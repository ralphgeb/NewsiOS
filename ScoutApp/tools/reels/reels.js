// Arabic Instagram Reels for Scout: 1080 x 1920, 30 fps, 15 seconds, on an original music bed
// (tools/reels/music.py: 120 bpm, bars of 2 s; the drop at 4 s, the end card at 12 s).
// The phone plays real screen recordings of the Arabic app (tools/reels/media/rec-*.mp4).
// Each frame is drawn as a web page, photographed with Playwright and encoded with ffmpeg.
//   node tools/reels/reels.js [output folder] [reel name|all] [--stills]
const { chromium } = require('playwright');
const { spawn, execFileSync } = require('child_process');
const fs = require('fs');
const path = require('path');

const APP = path.resolve(__dirname, '..', '..');
const MEDIA = path.join(__dirname, 'media');
const OUT = path.resolve(process.argv[2] || path.join(APP, 'build/reels'));
const ONLY = process.argv[3] || 'all';
const STILLS = process.argv.includes('--stills');
const FPS = 30, LEN = 15, DROP = 4.0, CUT = 8.0, ENDAT = 12.0;
const FONTS = path.join(APP, 'Shared/Fonts');
const ICON = path.join(APP, 'Sources/Assets.xcassets/AppIcon.appiconset/icon-1024.png');
const BADGE = path.join(MEDIA, 'badge-ar-black.png');

// Ten of the outlets Scout reads most, as plain type (not their logos): English, then Arabic
const OUTLETS = [
  ['Bloomberg', 'بلومبرغ', 'sans'], ['BBC', 'بي بي سي', 'sans'], ['Reuters', 'رويترز', 'sans'],
  ['Financial Times', 'فايننشال تايمز', 'serif'], ['The New York Times', 'نيويورك تايمز', 'serif'],
  ['The Wall Street Journal', 'وول ستريت جورنال', 'serif'], ['The Telegraph', 'التلغراف', 'serif'],
  ['The Guardian', 'الغارديان', 'serif'], ['CNN', 'سي إن إن', 'sans'], ['The Washington Post', 'واشنطن بوست', 'serif'],
];

const REELS = [
  { name: '01a-global-flip', open: 'flip',
    hook: 'أخبار العالم', pill: 'بالعربية',
    caps: [['أهم أخبار العالم', 'مُلخّصة لك كل صباح'], ['كل خبر في <em>دقيقتين</em>', 'النقاط المهمة فقط، بلغة واضحة']],
    clips: [[DROP, 'today', 0.0, 1.15]] },
  { name: '01b-global-names', open: 'names',
    hook: 'كل هذه الأخبار', pill: 'بالعربية',
    caps: [['أهم أخبار العالم', 'مُلخّصة لك كل صباح'], ['كل خبر في <em>دقيقتين</em>', 'النقاط المهمة فقط، بلغة واضحة']],
    clips: [[DROP, 'today', 0.0, 1.15]] },
  { name: '02-briefings', open: 'words', words: ['أخبارك', '<em>كما تحبها</em>'], sub: 'تقنية · مال · عالم · موضة',
    caps: [['أربعة ملخصات<br>كل صباح', 'اقرأها أو استمع إليها، بالعربية'], ['من <em>الأسواق</em> إلى الموضة', 'كل ما يهمّك، مرتّبًا لك']],
    clips: [[DROP, 'briefings', 0.3, 1.6]], extra: 'topics' },
  { name: '03-markets', open: 'words', words: ['الأسواق العالمية،', '<em>بوضوح</em>'], size: 132, sub: 'أخبار الأسهم، بالعربية',
    caps: [['أسهمك في الأخبار', 'من بلومبرغ ورويترز وفايننشال تايمز'], ['كل سهم <em>بوضوح</em>', 'ماذا حدث، ولماذا يهمّك']],
    clips: [[DROP, 'markets', 0.5, 1.0]] },
];

function frames(name) {
  const dir = path.join(OUT, '_frames', name);
  if (!fs.existsSync(path.join(dir, '0001.jpg'))) {
    fs.mkdirSync(dir, { recursive: true });
    execFileSync('ffmpeg', ['-v', 'error', '-i', path.join(MEDIA, 'rec-' + name + '.mp4'), '-q:v', '3', path.join(dir, '%04d.jpg')]);
  }
  return { dir, n: fs.readdirSync(dir).length };
}

function opening(r) {
  if (r.open === 'flip') return `<div id="hook" class="small"><div class="w">${r.hook}</div><div class="pill" id="pill">${r.pill}</div></div>
<div id="grid">${OUTLETS.map(o => `<div class="card"><div class="face en ${o[2]}">${o[0]}</div><div class="face ar">${o[1]}</div></div>`).join('')}</div>`;
  if (r.open === 'names') return `<div id="hook" class="small"><div class="w">${r.hook}</div><div class="pill" id="pill">${r.pill}</div></div>
<div id="names">${OUTLETS.map(o => `<div class="nm"><span class="en ${o[2]}">${o[0]}</span><span class="ar">${o[1]}</span></div>`).join('')}</div>`;
  return `<div id="hook">${r.words.map(w => `<div class="w"${r.size ? ` style="font-size:${r.size}px"` : ''}>${w}</div>`).join('')}<div id="hooksub">${r.sub}</div></div>
<div class="bigwave" id="bigwave">${'<i></i>'.repeat(28)}</div>`;
}

function page(r) {
  const faces = ['SemiBold:600', 'Bold:700', 'ExtraBold:800', 'Black:900'].map(s => {
    const [n, w] = s.split(':');
    return `@font-face{font-family:Cairo;font-weight:${w};src:url('file://${FONTS}/Cairo-${n}.ttf')}`;
  }).join('');
  const clipInfo = Object.fromEntries(r.clips.map(c => [c[1], frames(c[1])]));
  return `<!doctype html><html dir="rtl" lang="ar"><head><meta charset="utf-8"><style>${faces}
*{margin:0;padding:0;box-sizing:border-box}
html,body{width:1080px;height:1920px;overflow:hidden}
body{font-family:Cairo,sans-serif;color:#fff;background:#0a2f3a;position:relative}
#bg{position:absolute;inset:0;background:linear-gradient(165deg,#1a6a7a 0%,#0e3e4b 50%,#071f27 100%)}
.blob{position:absolute;border-radius:50%}
#b1{width:1100px;height:1100px;background:radial-gradient(circle,rgba(79,195,232,.38),rgba(79,195,232,0) 65%)}
#b2{width:950px;height:950px;background:radial-gradient(circle,rgba(226,85,85,.40),rgba(226,85,85,0) 65%)}
em{font-style:normal;color:#FF6B6B}
#hook{position:absolute;left:0;right:0;top:330px;display:flex;flex-direction:column;align-items:center;text-align:center}
#hook .w{font-weight:900;font-size:180px;line-height:1.28;text-shadow:0 20px 60px rgba(0,0,0,.35)}
#hook.small{top:250px}#hook.small .w{font-size:130px}
.pill{font-weight:900;font-size:120px;line-height:1.15;padding:0 56px 16px;border-radius:44px;background:#E25555;box-shadow:0 26px 80px rgba(226,85,85,.6);margin-top:18px;opacity:0}
#hooksub{font-weight:800;font-size:54px;color:rgba(255,255,255,.9);margin-top:36px}
#grid{position:absolute;left:70px;right:70px;top:760px;display:grid;grid-template-columns:1fr 1fr;gap:26px 26px;perspective:1600px}
.card{position:relative;height:150px;transform-style:preserve-3d}
.face{position:absolute;inset:0;display:grid;place-items:center;border-radius:30px;backface-visibility:hidden;padding:0 18px;text-align:center}
.face.en{direction:ltr;background:#fff;color:#111;font-size:44px;line-height:1.1;box-shadow:0 20px 50px rgba(0,0,0,.35)}
.face.ar{transform:rotateX(180deg);background:#E25555;color:#fff;font-weight:900;font-size:54px;box-shadow:0 20px 60px rgba(226,85,85,.45)}
.sans{font-family:Inter,'Liberation Sans',sans-serif;font-weight:900;letter-spacing:-.5px}
.serif{font-family:'Liberation Serif','DejaVu Serif',serif;font-weight:700}
#names{position:absolute;left:60px;right:60px;top:830px;display:flex;flex-wrap:wrap;justify-content:center;align-content:flex-start;gap:34px 56px;direction:ltr}
#names .nm{display:inline-grid;font-size:62px;color:#fff;white-space:nowrap;line-height:1.3;padding:0 4px}
#names .nm span{grid-area:1/1;text-align:center}
#names .nm .ar{font-family:Cairo,sans-serif;font-weight:900;font-size:64px;direction:rtl;opacity:0}
.cap{position:absolute;left:50px;right:50px;top:200px;text-align:center}
.cap h1{font-weight:900;font-size:110px;line-height:1.2;text-shadow:0 14px 40px rgba(0,0,0,.3)}
.cap p{font-weight:800;font-size:48px;margin-top:14px;color:rgba(255,255,255,.9)}
#phone{position:absolute;left:220px;top:640px;width:640px;border-radius:98px;background:#0c0c0e;padding:16px;
  box-shadow:0 0 0 3px #4a4d52,0 0 0 5px #1b1c1f,0 60px 140px rgba(0,0,0,.6)}
.screen{position:relative;width:608px;height:1322px;border-radius:84px;overflow:hidden;background:#fff}
.screen img{position:absolute;left:0;top:0;width:100%;height:auto}
/* drawn exactly over the island in the screen recordings (which shows the red recording dot) */
.island{position:absolute;top:20px;left:190px;width:218px;height:58px;border-radius:29px;background:#000;z-index:3}
#flash{position:absolute;inset:0;background:#fff;opacity:0;pointer-events:none}
.bigwave{position:absolute;left:0;right:0;top:1130px;display:flex;justify-content:center;align-items:center;gap:13px;height:440px}
.bigwave i{display:block;width:20px;border-radius:10px;background:linear-gradient(#fff,#9fe3f5)}
.topics{position:absolute;left:30px;right:30px;top:1640px;display:flex;justify-content:center;gap:16px}
.topics span{font-weight:900;font-size:48px;padding:16px 34px;border-radius:999px;background:#fff;color:#0d3a47;box-shadow:0 20px 44px rgba(0,0,0,.4)}
.topics span.on{background:#E25555;color:#fff}
.tick{position:absolute;left:80px;right:80px;top:1500px;display:flex;flex-direction:column;gap:18px}
.tick div{display:flex;align-items:center;justify-content:space-between;padding:22px 36px;border-radius:34px;background:rgba(7,31,39,.95);
  border:2px solid rgba(255,255,255,.16);font-weight:900;font-size:46px;box-shadow:0 24px 56px rgba(0,0,0,.5)}
.tick small{font-family:Inter,Arial,sans-serif;font-size:30px;font-weight:700;color:rgba(255,255,255,.6);margin-inline-start:12px}
.tick .new{font-size:32px;font-weight:900;padding:6px 22px;border-radius:999px;background:#E25555}
#end{position:absolute;inset:0;display:flex;flex-direction:column;align-items:center;justify-content:center;text-align:center;padding-bottom:120px}
#end .icon{width:250px;height:250px;border-radius:56px;box-shadow:0 30px 90px rgba(0,0,0,.55),0 0 0 3px rgba(255,255,255,.2)}
#end .nm{font-family:Inter,sans-serif;font-weight:800;font-size:80px;margin-top:28px;letter-spacing:-1px}
#end .sb{font-weight:800;font-size:48px;color:rgba(255,255,255,.88)}
#end h2{font-weight:900;font-size:150px;line-height:1.15;margin-top:56px;text-shadow:0 16px 50px rgba(0,0,0,.35)}
#end h2 em{color:#fff;background:#E25555;padding:0 34px 10px;border-radius:34px;display:inline-block;box-shadow:0 22px 60px rgba(226,85,85,.55)}
#end .badge{height:170px;margin-top:64px}
#end .fine{margin-top:26px;font-weight:700;font-size:34px;color:rgba(255,255,255,.68)}
</style></head><body>
<div id="bg"></div><div class="blob" id="b1"></div><div class="blob" id="b2"></div>
${opening(r)}
${r.caps.map((c, i) => `<div class="cap" id="cap${i}"><h1>${c[0]}</h1><p>${c[1]}</p></div>`).join('')}
<div id="phone"><div class="screen"><div class="island"></div>${r.clips.map((c, i) => `<img id="clip${i}">`).join('')}</div></div>
${r.extra === 'topics' ? `<div class="topics" id="topics"><span>التقنية</span><span>المال</span><span>العالم</span><span>الموضة</span></div>` : ''}
${r.extra === 'tick' ? `<div class="tick" id="tick"><div><span>إنفيديا <small>NVDA</small></span><span class="new">خبر جديد</span></div><div><span>غوغل <small>GOOGL</small></span><span class="new">خبر جديد</span></div><div><span>أبل <small>AAPL</small></span><span class="new">خبر جديد</span></div></div>` : ''}
<div id="end"><img class="icon" src="file://${ICON}"><div class="nm">Scout</div><div class="sb">أخبار العالم بالعربية، كل صباح</div>
<h2>جرّب <em>مجانًا</em></h2><img class="badge" src="file://${BADGE}"><div class="fine">3 أيام مجانًا، ثم اشتراك شهري. ألغِ متى شئت</div></div>
<div id="flash"></div>
<script>
const R = ${JSON.stringify({ open: r.open, clips: r.clips, clipInfo })};
const DROP = ${DROP}, CUT = ${CUT}, ENDAT = ${ENDAT};
const cl = x => Math.max(0, Math.min(1, x));
const p = (t, a, b) => cl((t - a) / (b - a));
const eo = x => 1 - Math.pow(1 - cl(x), 3);
const eio = x => { x = cl(x); return x < .5 ? 4 * x * x * x : 1 - Math.pow(-2 * x + 2, 3) / 2; };
const back = x => { x = cl(x); const c = 1.9; return 1 + (c + 1) * Math.pow(x - 1, 3) + c * Math.pow(x - 1, 2); };
const $ = id => document.getElementById(id);
const all = s => [...document.querySelectorAll(s)];
const loads = [];
window.at = t => {
  loads.length = 0;
  // the beat: a pulse every half second once the music drops
  const beat = t >= DROP && t < ENDAT + .5 ? Math.exp(-((t - DROP) % .5) / .12) : 0;
  $('b1').style.transform = 'translate(' + (-250 + 170 * Math.sin(t * .5)) + 'px,' + (950 + 130 * Math.cos(t * .4)) + 'px) scale(' + (1 + .08 * beat) + ')';
  $('b2').style.transform = 'translate(' + (480 + 150 * Math.cos(t * .45)) + 'px,' + (-260 + 170 * Math.sin(t * .6)) + 'px) scale(' + (1 + .08 * beat) + ')';
  $('b1').style.opacity = .8 + .2 * beat; $('b2').style.opacity = .8 + .2 * beat;
  const gone = eio(p(t, DROP - .4, DROP - .02));          // the opening clears for the phone
  // openings
  const hook = $('hook');
  if (R.open === 'flip' || R.open === 'names') {
    const w = hook.querySelector('.w'), a = back(p(t, .1, .5));
    w.style.opacity = cl(a * 2) * (1 - gone); w.style.transform = 'scale(' + (1.8 - .8 * a) + ') translateY(' + (-gone * 80) + 'px)';
    const pa = back(p(t, 2.85, 3.2));
    $('pill').style.opacity = cl(pa * 2) * (1 - gone); $('pill').style.transform = 'scale(' + (2.4 - 1.4 * pa) + ') rotate(' + (-6 * (1 - pa)) + 'deg) translateY(' + (-gone * 80) + 'px)';
  }
  if (R.open === 'flip') {
    all('.card').forEach((c, i) => {
      const a = back(p(t, .45 + i * .09, .8 + i * .09));
      const flip = eio(p(t, 1.9 + i * .08, 2.35 + i * .08));
      c.style.opacity = cl(a * 2) * (1 - gone);
      c.style.transform = 'translateY(' + ((1 - a) * 120 + gone * 60) + 'px) scale(' + (.7 + .3 * a - .2 * gone) + ') rotateX(' + (180 * flip) + 'deg)';
    });
  }
  if (R.open === 'names') {
    // in English one by one, then a quick flip of each into Arabic just before بالعربية lands
    all('#names .nm').forEach((n, i) => {
      const a = eo(p(t, .45 + i * .13, .85 + i * .13));
      // a quick swap with no squashed frames: English slides up and out, Arabic slides up into place
      const sw = eio(p(t, 2.2 + i * .05, 2.42 + i * .05));
      const pop = t > 2.85 ? .12 * Math.exp(-(t - 2.85) / .3) : 0;
      n.style.opacity = a * (1 - gone);
      n.style.transform = 'translateY(' + ((1 - a) * 40) + 'px) scale(' + (1 + pop) + ')';
      const en = n.querySelector('.en'), ar = n.querySelector('.ar');
      // English fades out in the first half, Arabic fades in in the second: never both, never cut
      const eo2 = cl(sw * 2), ai = cl(sw * 2 - 1);
      en.style.opacity = 1 - eo2; en.style.transform = 'scale(' + (1 - .15 * eo2) + ')';
      ar.style.opacity = ai; ar.style.transform = 'scale(' + (1.15 - .15 * ai) + ')';
    });
  }
  if (R.open === 'words') {
    const ws = all('#hook .w');
    ws.forEach((w, i) => { const a = back(p(t, .15 + i * .45, .5 + i * .45)); w.style.opacity = cl(a * 3) * (1 - gone); w.style.transform = 'scale(' + (2.2 - 1.2 * a) + ') translateY(' + (-gone * 80) + 'px)'; });
    const hs = eo(p(t, .3 + ws.length * .45, .7 + ws.length * .45));
    $('hooksub').style.opacity = hs * (1 - gone); $('hooksub').style.transform = 'translateY(' + ((1 - hs) * 40 - gone * 80) + 'px)';
    const bw = $('bigwave'), wa = eo(p(t, 1.6, 2.2)) * (1 - gone);
    bw.style.opacity = wa; bw.style.transform = 'scaleY(' + (.3 + .7 * wa) + ')';
    all('.bigwave i').forEach((b, i) => { b.style.height = (50 + 330 * Math.abs(Math.sin(t * 7.1 + i * .55) * Math.cos(t * 2.3 + i * .21))) + 'px'; });
  }
  // captions, on the bar lines
  [[DROP, CUT], [CUT, ENDAT]].forEach((s, i) => {
    const a = back(p(t, s[0] + .02, s[0] + .4)), out = 1 - eio(p(t, s[1] - .3, s[1] - .02));
    const el = $('cap' + i); el.style.opacity = cl(a * 2) * out; el.style.transform = 'scale(' + (1.4 - .4 * a + .015 * beat) + ')';
  });
  // the phone: flat and steady; rises on the drop, a small bounce on the cut, drops for the end card
  const up = back(p(t, DROP - .1, DROP + .55)), down = eio(p(t, ENDAT - .3, ENDAT + .25));
  const bounce = t >= CUT && t < CUT + .45 ? Math.sin(p(t, CUT, CUT + .45) * Math.PI) : 0;
  $('phone').style.opacity = t < DROP - .1 ? 0 : 1;
  $('phone').style.transform = 'translateY(' + ((1 - up) * 1300 + down * 1400) + 'px) scale(' + (1 + .035 * bounce) + ')';
  R.clips.forEach((c, i) => {
    const img = $('clip' + i), info = R.clipInfo[c[1]], next = R.clips[i + 1];
    const on = t >= c[0] - .02 && (!next || t < next[0]);
    img.style.opacity = on ? 1 : 0;
    if (!on) return;
    const f = Math.min(info.n, Math.max(1, Math.round(((Math.max(0, t - c[0])) * c[3] + c[2]) * 30) + 1));
    const src = 'file://' + info.dir + '/' + String(f).padStart(4, '0') + '.jpg';
    if (img.getAttribute('src') !== src) { img.setAttribute('src', src); loads.push(img.decode().catch(() => {})); }
  });
  let fl = 0; [DROP, ENDAT].forEach(c => { if (t >= c && t < c + .2) fl = .55 * (1 - p(t, c, c + .2)); });
  $('flash').style.opacity = fl;
  // extras
  if ($('topics')) all('.topics span').forEach((c, i) => {
    const a = back(p(t, 4.6 + i * .2, 5.0 + i * .2)) * (1 - eio(p(t, 7.6, 7.95)));
    c.style.opacity = cl(a * 2); c.style.transform = 'translateY(' + (1 - a) * 80 + 'px) scale(' + (.5 + .5 * a) + ')';
    c.classList.toggle('on', Math.floor((t - 4.6) / .75) % 4 === i);
  });
  if ($('tick')) all('.tick > div').forEach((c, i) => { const a = back(p(t, 4.7 + i * .25, 5.1 + i * .25)) * (1 - eio(p(t, 7.6, 7.95))); c.style.opacity = cl(a * 2); c.style.transform = 'translateX(' + (1 - a) * 220 + 'px)'; });
  // end card, landing on the beat
  [...$('end').children].forEach((c, i) => { const a = back(p(t, ENDAT + .1 + i * .13, ENDAT + .5 + i * .13)); c.style.opacity = cl(a * 2); c.style.transform = 'translateY(' + (1 - a) * 70 + 'px) scale(' + (.8 + .2 * a) + ')'; });
  return Promise.all(loads);
};
</script></body></html>`;
}

(async () => {
  fs.mkdirSync(path.join(OUT, '_html'), { recursive: true });
  const browser = await chromium.launch();
  const pg = await browser.newPage({ viewport: { width: 1080, height: 1920 } });
  for (const r of REELS) {
    if (ONLY !== 'all' && !r.name.startsWith(ONLY)) continue;
    const file = path.join(OUT, '_html', r.name + '.html');
    fs.writeFileSync(file, page(r));
    await pg.goto('file://' + file);
    await pg.evaluate(() => document.fonts.ready);
    await pg.waitForTimeout(300);
    if (STILLS) {
      for (const t of (process.env.TS || '1.2,2.4,3.4,5.6,9.6,13.6').split(',').map(Number)) {
        await pg.evaluate(t => window.at(t), t);
        await pg.screenshot({ path: path.join(OUT, `${r.name}-${t}.jpg`), type: 'jpeg', quality: 80 });
      }
      console.log(r.name, 'stills');
      continue;
    }
    const silent = path.join(OUT, '_html', r.name + '.mp4');
    const ff = spawn('ffmpeg', ['-y', '-loglevel', 'error', '-f', 'image2pipe', '-framerate', String(FPS), '-c:v', 'mjpeg', '-i', '-',
      '-c:v', 'libx264', '-preset', 'slow', '-crf', '18', '-pix_fmt', 'yuv420p', '-profile:v', 'high', silent], { stdio: ['pipe', 'inherit', 'inherit'] });
    for (let f = 0; f < LEN * FPS; f++) {
      await pg.evaluate(t => window.at(t), f / FPS);
      const buf = await pg.screenshot({ type: 'jpeg', quality: 94 });
      if (!ff.stdin.write(buf)) await new Promise(res => ff.stdin.once('drain', res));
    }
    ff.stdin.end();
    await new Promise(res => ff.on('close', res));
    const mp4 = path.join(OUT, r.name + '.mp4');
    execFileSync('ffmpeg', ['-y', '-v', 'error', '-i', silent, '-i', path.join(MEDIA, 'music.m4a'),
      '-map', '0:v', '-map', '1:a', '-t', String(LEN), '-c:v', 'copy', '-c:a', 'copy', '-movflags', '+faststart', mp4]);
    console.log(mp4);
  }
  await browser.close();
})();
