// Arabic Instagram Reels for Scout: 1080 x 1920, 30 fps, 15 seconds, with the Saudi-voice briefing.
// The phone plays real recordings of the Arabic app scrolling (the "Scout – Instagram reel clips"
// workflow records them, with the voice files and Apple's Arabic App Store badge). Each frame is
// drawn as a web page, photographed with Playwright and encoded with ffmpeg.
//   node tools/reels/reels.js <clips folder> <output folder> [reel number|all] [--stills]
const { chromium } = require('playwright');
const { spawn, execFileSync } = require('child_process');
const fs = require('fs');
const path = require('path');

const APP = path.resolve(__dirname, '..', '..');
const CLIPS = path.resolve(process.argv[2]);
const OUT = path.resolve(process.argv[3] || path.join(APP, 'build/reels'));
const ONLY = process.argv[4] || 'all';
const STILLS = process.argv.includes('--stills');
const FPS = 30, LEN = 15;
const FONTS = path.join(APP, 'Shared/Fonts');
const ICON = path.join(APP, 'Sources/Assets.xcassets/AppIcon.appiconset/icon-1024.png');
const BADGE = ['badge-ar-black.svg', 'badge-ar-white.svg'].map(b => path.join(CLIPS, b)).find(f => fs.existsSync(f) && fs.readFileSync(f, 'utf8').includes('<svg'));
const OUTLETS = ['رويترز', 'بلومبرغ', 'بي بي سي', 'فايننشال تايمز', 'وول ستريت جورنال', 'سي إن بي سي', 'ذا فيرج', 'الغارديان'];

// Beats: hook words (before the phone), captions over the phone, the phone's clips [start, clip, offset in the clip]
const REELS = [
  { name: '01-global-news', voice: 'ar-World', voiceAt: 0.4,
    hook: ['أخبار', 'العالم', '<em>بالعربية</em>'], hookSub: 'من أكبر المصادر العالمية',
    extra: 'outlets',
    caps: [[3.3, 7.4, 'أهم أخبار اليوم', 'في مكان واحد، كل صباح'], [7.4, 11.4, 'كل خبر في <em>دقيقتين</em>', 'النقاط المهمة فقط، بلغة واضحة']],
    clips: [[3.3, 'today', 2.2], [7.4, 'story', 3.0]] },
  { name: '02-listen', voice: 'ar-Tech', voiceAt: 0.6,
    hook: ['زحمة', 'الطريق؟'], hookSub: 'اسمع أخبار العالم بدل ما تقرأها',
    extra: 'listen',
    caps: [[3.3, 7.4, 'بصوت <em>سعودي</em>', 'اضغط تشغيل، ودع Scout يقرأ لك'], [7.4, 11.4, 'أربعة ملخصات', 'كل صباح، جاهزة قبل دوامك']],
    clips: [[3.3, 'world', 0.8], [7.4, 'finance', 0.4]] },
  { name: '03-markets', voice: 'ar-Finance', voiceAt: 0.4,
    hook: ['وش', 'صار في', '<em>السوق؟</em>'], hookSub: 'أخبار الأسهم العالمية، بالعربية',
    extra: 'markets',
    caps: [[3.3, 7.4, 'أسهمك في الأخبار', 'من بلومبرغ ورويترز وسي إن بي سي'], [7.4, 11.4, 'كل سهم <em>بوضوح</em>', 'ماذا حدث، ولماذا يهمّك']],
    clips: [[3.3, 'stocks', 3.4], [7.4, 'stock', 1.0]] },
];

function frames(name) {
  const dir = path.join(OUT, '_frames', name);
  if (!fs.existsSync(path.join(dir, '0001.jpg'))) {
    fs.mkdirSync(dir, { recursive: true });
    execFileSync('ffmpeg', ['-v', 'error', '-i', path.join(CLIPS, name + '.mp4'), '-vf', 'fps=30,scale=600:-2', '-q:v', '3', path.join(dir, '%04d.jpg')]);
  }
  return { dir, n: fs.readdirSync(dir).length };
}

function page(reel) {
  const faces = ['SemiBold:600', 'Bold:700', 'ExtraBold:800', 'Black:900'].map(s => {
    const [n, w] = s.split(':');
    return `@font-face{font-family:Cairo;font-weight:${w};src:url('file://${FONTS}/Cairo-${n}.ttf')}`;
  }).join('');
  const clipInfo = Object.fromEntries(reel.clips.map(c => [c[1], frames(c[1])]));
  return `<!doctype html><html dir="rtl" lang="ar"><head><meta charset="utf-8"><style>${faces}
*{margin:0;padding:0;box-sizing:border-box}
html,body{width:1080px;height:1920px;overflow:hidden}
body{font-family:Cairo,sans-serif;color:#fff;background:#0a2f3a;position:relative}
#bg{position:absolute;inset:-200px;background:linear-gradient(165deg,#1a6a7a 0%,#0e3e4b 50%,#071f27 100%)}
.blob{position:absolute;border-radius:50%;filter:blur(10px)}
#b1{width:1000px;height:1000px;background:radial-gradient(circle,rgba(79,195,232,.35),rgba(79,195,232,0) 65%)}
#b2{width:900px;height:900px;background:radial-gradient(circle,rgba(226,85,85,.38),rgba(226,85,85,0) 65%)}
em{font-style:normal;color:#FF6B6B}
#hook{position:absolute;left:0;right:0;top:330px;display:flex;flex-direction:column;align-items:center}
#hook .w{font-weight:900;font-size:190px;line-height:1.08;text-shadow:0 20px 60px rgba(0,0,0,.35)}
#hook .w em{display:inline-block;color:#fff;background:#E25555;padding:0 50px 14px;border-radius:40px;box-shadow:0 24px 70px rgba(226,85,85,.55);font-size:150px;margin-top:20px}
#hooksub{font-weight:800;font-size:52px;color:rgba(255,255,255,.9);margin-top:40px}
.cap{position:absolute;left:50px;right:50px;top:220px;text-align:center}
.cap h1{font-weight:900;font-size:108px;line-height:1.2;text-shadow:0 14px 40px rgba(0,0,0,.3)}
.cap p{font-weight:800;font-size:46px;margin-top:16px;color:rgba(255,255,255,.88)}
#stage{position:absolute;left:0;right:0;top:640px;height:1400px;perspective:2200px}
#phone{position:absolute;left:220px;top:0;width:640px;border-radius:98px;background:linear-gradient(145deg,#3a3d42,#0c0c0e 30%,#0c0c0e 70%,#2b2e33);padding:16px;
  box-shadow:0 0 0 2px rgba(255,255,255,.22),0 60px 140px rgba(0,0,0,.6);transform-style:preserve-3d}
.screen{position:relative;width:608px;height:1322px;border-radius:84px;overflow:hidden;background:#fff}
.screen img{position:absolute;left:0;top:0;width:100%;height:auto}
.island{position:absolute;top:30px;left:50%;width:190px;height:56px;margin-left:-95px;border-radius:30px;background:#000;z-index:3}
#flash{position:absolute;inset:0;background:#fff;opacity:0;pointer-events:none}
.chips{position:absolute;left:40px;right:40px;top:1080px;height:500px}
.chips span{position:absolute;font-weight:900;font-size:48px;padding:14px 36px;border-radius:999px;background:rgba(255,255,255,.14);border:2px solid rgba(255,255,255,.3);white-space:nowrap;backdrop-filter:blur(6px)}
.bigwave{position:absolute;left:0;right:0;top:1120px;display:flex;justify-content:center;align-items:center;gap:13px;height:440px}
.bigwave i{display:block;width:20px;border-radius:10px;background:linear-gradient(#fff,#9fe3f5)}
.np{position:absolute;left:100px;right:100px;top:1560px;height:176px;border-radius:46px;background:rgba(7,31,39,.94);
  border:2px solid rgba(255,255,255,.16);box-shadow:0 30px 80px rgba(0,0,0,.55);display:flex;align-items:center;gap:30px;padding:0 34px}
.np .play{flex:none;width:108px;height:108px;border-radius:50%;background:#E25555;display:grid;place-items:center;box-shadow:0 0 0 0 rgba(226,85,85,.6)}
.np .t b{display:block;font-weight:900;font-size:44px;line-height:1.3}.np .t span{font-weight:700;font-size:32px;color:rgba(255,255,255,.7)}
.np .wave{margin-inline-start:auto;display:flex;align-items:center;gap:7px;height:90px}
.np .wave i{display:block;width:9px;border-radius:5px;background:#fff}
.topics{position:absolute;left:30px;right:30px;top:1600px;display:flex;justify-content:center;gap:16px}
.topics span{font-weight:900;font-size:46px;padding:16px 32px;border-radius:999px;background:#fff;color:#0d3a47;box-shadow:0 20px 44px rgba(0,0,0,.4)}
.tick{position:absolute;left:80px;right:80px;top:1530px;display:flex;flex-direction:column;gap:18px}
.tick div{display:flex;align-items:center;justify-content:space-between;padding:22px 36px;border-radius:34px;background:rgba(7,31,39,.94);
  border:2px solid rgba(255,255,255,.16);font-weight:900;font-size:46px;box-shadow:0 24px 56px rgba(0,0,0,.5)}
.tick small{font-family:-apple-system,Arial,sans-serif;font-size:30px;font-weight:700;color:rgba(255,255,255,.6);margin-inline-start:12px}
.tick .new{font-size:32px;font-weight:900;padding:6px 22px;border-radius:999px;background:#E25555}
#end{position:absolute;inset:0;display:flex;flex-direction:column;align-items:center;justify-content:center;text-align:center;padding-bottom:140px}
#end img.icon{width:260px;height:260px;border-radius:58px;box-shadow:0 30px 90px rgba(0,0,0,.55),0 0 0 3px rgba(255,255,255,.2)}
#end .nm{font-family:-apple-system,'Helvetica Neue',Arial,sans-serif;font-weight:800;font-size:80px;margin-top:30px;letter-spacing:-1px}
#end .sb{font-weight:800;font-size:48px;color:rgba(255,255,255,.85)}
#end h2{font-weight:900;font-size:132px;line-height:1.15;margin-top:60px;text-shadow:0 16px 50px rgba(0,0,0,.35)}
#end h2 em{color:#fff;background:#E25555;padding:0 34px 10px;border-radius:34px;display:inline-block;box-shadow:0 22px 60px rgba(226,85,85,.55)}
#end img.badge{height:150px;margin-top:70px}
#end .cta{margin-top:60px;font-weight:900;font-size:56px;padding:26px 70px;border-radius:999px;background:#fff;color:#0d3a47;box-shadow:0 22px 60px rgba(0,0,0,.4)}
#end .fine{margin-top:28px;font-weight:700;font-size:34px;color:rgba(255,255,255,.65)}
</style></head><body>
<div id="bg"></div><div class="blob" id="b1"></div><div class="blob" id="b2"></div>
<div id="hook">${reel.hook.map((w, i) => `<div class="w" id="hw${i}">${w}</div>`).join('')}<div id="hooksub">${reel.hookSub}</div></div>
${reel.caps.map((c, i) => `<div class="cap" id="cap${i}"><h1>${c[2]}</h1><p>${c[3]}</p></div>`).join('')}
<div id="stage"><div id="phone"><div class="screen"><div class="island"></div>${reel.clips.map((c, i) => `<img id="clip${i}">`).join('')}</div></div></div>
${reel.extra === 'outlets' ? `<div class="chips" id="chips">${OUTLETS.map(o => `<span>${o}</span>`).join('')}</div>` : ''}
${reel.extra === 'listen' ? `<div class="bigwave" id="bigwave">${'<i></i>'.repeat(28)}</div>
<div class="np" id="np"><div class="play"><svg width="46" height="46" viewBox="0 0 24 24" fill="#fff"><rect x="6" y="4" width="4" height="16" rx="1.5"/><rect x="14" y="4" width="4" height="16" rx="1.5"/></svg></div>
<div class="t"><b>ملخص العالم</b><span>يُقرأ لك الآن</span></div><div class="wave">${'<i></i>'.repeat(12)}</div></div>
<div class="topics" id="topics"><span>التقنية</span><span>المال</span><span>العالم</span><span>الموضة</span></div>` : ''}
${reel.extra === 'markets' ? `<div class="tick" id="tick"><div><span>إنفيديا <small>NVDA</small></span><span class="new">خبر جديد</span></div><div><span>غوغل <small>GOOGL</small></span><span class="new">خبر جديد</span></div><div><span>مايكروسوفت <small>MSFT</small></span><span class="new">خبر جديد</span></div></div>` : ''}
<div id="end"><img class="icon" src="file://${ICON}"><div class="nm">Scout</div><div class="sb">أخبار العالم بالعربية، كل صباح</div>
<h2>جرّب <em>3 أيام</em><br>مجانًا</h2>${BADGE ? `<img class="badge" src="file://${BADGE}">` : `<div class="cta">حمّله الآن من App Store</div>`}<div class="fine">ثم اشتراك شهري، ألغِ متى شئت</div></div>
<div id="flash"></div>
<script>
const R = ${JSON.stringify({ caps: reel.caps, clips: reel.clips, clipInfo, len: LEN })};
const cl = x => Math.max(0, Math.min(1, x));
const p = (t, a, b) => cl((t - a) / (b - a));
const eo = x => 1 - Math.pow(1 - cl(x), 3);
const eio = x => { x = cl(x); return x < .5 ? 4 * x * x * x : 1 - Math.pow(-2 * x + 2, 3) / 2; };
const back = x => { x = cl(x); const c = 1.9; return 1 + (c + 1) * Math.pow(x - 1, 3) + c * Math.pow(x - 1, 2); };  // overshoot pop
const $ = id => document.getElementById(id);
const ENDAT = 11.4, PHONE = R.clips[0][0];
const loads = [];
window.at = t => {
  loads.length = 0;
  // living background
  $('b1').style.transform = 'translate(' + (-200 + 160 * Math.sin(t * .5)) + 'px,' + (1000 + 120 * Math.cos(t * .4)) + 'px)';
  $('b2').style.transform = 'translate(' + (500 + 140 * Math.cos(t * .45)) + 'px,' + (-250 + 160 * Math.sin(t * .6)) + 'px)';
  // hook: each word slams in
  const hk = [...document.querySelectorAll('#hook .w')];
  const hout = eio(p(t, PHONE - .45, PHONE - .05));
  hk.forEach((w, i) => { const a = back(p(t, .08 + i * .32, .42 + i * .32)); w.style.opacity = cl(a * 3) * (1 - hout); w.style.transform = 'scale(' + (2.2 - 1.2 * a) + ') translateY(' + (-hout * 80) + 'px)'; });
  const hs = eo(p(t, .2 + hk.length * .32, .6 + hk.length * .32));
  $('hooksub').style.opacity = hs * (1 - hout); $('hooksub').style.transform = 'translateY(' + (1 - hs) * 40 + 'px)';
  // captions over the phone
  R.caps.forEach((c, i) => {
    const a = back(p(t, c[0] + .05, c[0] + .45)), out = 1 - eio(p(t, c[1] - .3, c[1]));
    const el = $('cap' + i); el.style.opacity = cl(a * 2) * out; el.style.transform = 'scale(' + (1.35 - .35 * a) + ')';
  });
  // the phone: rises tilted, sways, punches in on each cut, drops for the end card
  const up = back(p(t, PHONE - .25, PHONE + .5)), down = eio(p(t, ENDAT - .35, ENDAT + .25));
  let punch = 0; R.clips.forEach(c => { if (t >= c[0] && t < c[0] + .35) punch = 1 - eo(p(t, c[0], c[0] + .35)); });
  const ry = -10 + 6 * Math.sin(t * .7), rx = 5 + 2 * Math.cos(t * .5);
  $('phone').style.opacity = t < PHONE - .25 ? 0 : 1;
  $('phone').style.transform = 'translateY(' + ((1 - up) * 1300 + down * 1400) + 'px) rotateY(' + ry + 'deg) rotateX(' + rx + 'deg) rotateZ(' + (-1.5 * Math.sin(t * .6)) + 'deg) scale(' + (1 + .07 * punch) + ')';
  // the recordings, frame by frame
  R.clips.forEach((c, i) => {
    const img = $('clip' + i), info = R.clipInfo[c[1]], next = R.clips[i + 1];
    const on = t >= c[0] - .02 && (!next || t < next[0]);
    img.style.opacity = on ? 1 : 0;
    if (!on) return;
    const f = Math.min(info.n, Math.max(1, Math.round((t - c[0] + c[2]) * 30) + 1));
    img.style.transform = 'scale(' + (1 + .10 * p(t, c[0], next ? next[0] : ENDAT)) + ')'; img.style.transformOrigin = '50% 30%';
    const src = 'file://' + info.dir + '/' + String(f).padStart(4, '0') + '.jpg';
    if (img.getAttribute('src') !== src) { img.setAttribute('src', src); loads.push(img.decode().catch(() => {})); }
  });
  // white flash on each cut
  let fl = 0; [PHONE, R.clips[1][0], ENDAT].forEach(c => { if (t >= c && t < c + .18) fl = .5 * (1 - p(t, c, c + .18)); });
  $('flash').style.opacity = fl;
  // the extra layer
  const chips = $('chips');
  if (chips) {
    const n = chips.children.length;
    [...chips.children].forEach((c, i) => {
      const a = back(p(t, 1.15 + i * .1, 1.5 + i * .1)), gone = eio(p(t, PHONE - .5, PHONE - .1));
      const col = i % 2, row = Math.floor(i / 2);
      const x = (col ? 560 : 60) + (row % 2 ? 60 : 0), y = row * 112;
      const from = col ? 700 : -700;
      c.style.left = x + 'px'; c.style.top = y + 'px';
      c.style.opacity = cl(a * 2) * (1 - gone);
      c.style.transform = 'translateX(' + ((1 - a) * from + gone * (500 - x - 150)) + 'px) translateY(' + (gone * (-300 - y)) + 'px) scale(' + (1 - .6 * gone) + ')';
    });
  }
  const bw = $('bigwave');
  if (bw) {
    const a = eo(p(t, .9, 1.4)) * (1 - eio(p(t, PHONE - .5, PHONE - .1)));
    bw.style.opacity = a; bw.style.transform = 'scaleY(' + (.3 + .7 * a) + ')';
    [...bw.children].forEach((b, i) => { b.style.height = (50 + 340 * Math.abs(Math.sin(t * 7.1 + i * .55) * Math.cos(t * 2.3 + i * .21))) + 'px'; });
    const n = back(p(t, 4.0, 4.45)) * (1 - eio(p(t, 7.1, 7.4)));
    $('np').style.opacity = cl(n * 2); $('np').style.transform = 'translateY(' + (1 - n) * 120 + 'px) scale(' + (.85 + .15 * n) + ')';
    $('np').querySelector('.play').style.boxShadow = '0 0 0 ' + (18 * Math.abs(Math.sin(t * 3))) + 'px rgba(226,85,85,' + (.5 - .4 * Math.abs(Math.sin(t * 3))) + ')';
    [...$('np').querySelector('.wave').children].forEach((b, i) => { b.style.height = (16 + 64 * Math.abs(Math.sin(t * 8.3 + i * .8))) + 'px'; });
    [...$('topics').children].forEach((c, i) => { const a = back(p(t, 8.0 + i * .22, 8.4 + i * .22)) * (1 - eio(p(t, 11.0, 11.35))); c.style.opacity = cl(a * 2); c.style.transform = 'translateY(' + (1 - a) * 80 + 'px) scale(' + (.5 + .5 * a) + ') rotate(' + ((i % 2 ? 4 : -4) * (1 - a)) + 'deg)'; });
  }
  const tick = $('tick');
  if (tick) [...tick.children].forEach((c, i) => { const a = back(p(t, 4.1 + i * .25, 4.5 + i * .25)) * (1 - eio(p(t, 7.1, 7.4))); c.style.opacity = cl(a * 2); c.style.transform = 'translateX(' + (1 - a) * 200 + 'px)'; });
  // end card
  [...$('end').children].forEach((c, i) => { const a = back(p(t, ENDAT + .15 + i * .14, ENDAT + .55 + i * .14)); c.style.opacity = cl(a * 2); c.style.transform = 'translateY(' + (1 - a) * 70 + 'px) scale(' + (.8 + .2 * a) + ')'; });
  const icon = $('end').querySelector('.icon');
  if (t > ENDAT + .9) icon.style.transform = 'rotate(' + (3 * Math.sin((t - ENDAT) * 4)) + 'deg)';
  return Promise.all(loads);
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
      for (const t of [0.9, 2.2, 4.6, 8.8, 13.6]) {
        await pg.evaluate(t => window.at(t), t);
        await pg.screenshot({ path: path.join(OUT, `${reel.name}-${t}.jpg`), type: 'jpeg', quality: 80 });
      }
      console.log(reel.name, 'stills');
      continue;
    }
    const silent = path.join(OUT, '_html', reel.name + '.mp4');
    const ff = spawn('ffmpeg', ['-y', '-loglevel', 'error', '-f', 'image2pipe', '-framerate', String(FPS), '-c:v', 'mjpeg', '-i', '-',
      '-c:v', 'libx264', '-preset', 'slow', '-crf', '18', '-pix_fmt', 'yuv420p', '-profile:v', 'high', silent], { stdio: ['pipe', 'inherit', 'inherit'] });
    for (let f = 0; f < LEN * FPS; f++) {
      await pg.evaluate(t => window.at(t), f / FPS);
      const buf = await pg.screenshot({ type: 'jpeg', quality: 94 });
      if (!ff.stdin.write(buf)) await new Promise(r => ff.stdin.once('drain', r));
    }
    ff.stdin.end();
    await new Promise(r => ff.on('close', r));
    // the Saudi voice: in after a beat, faded out under the end card
    const voice = path.join(CLIPS, reel.voice + '.mp3');
    const mp4 = path.join(OUT, reel.name + '.mp4');
    const ms = Math.round(reel.voiceAt * 1000);
    execFileSync('ffmpeg', ['-y', '-v', 'error', '-i', silent, '-i', voice, '-filter_complex',
      `[1:a]adelay=${ms}|${ms},atrim=0:${LEN},afade=t=in:d=0.3,afade=t=out:st=${LEN - 2.2}:d=2.2,loudnorm=I=-14:TP=-1.5,apad[a]`,
      '-map', '0:v', '-map', '[a]', '-t', String(LEN), '-c:v', 'copy', '-c:a', 'aac', '-b:a', '160k', '-movflags', '+faststart', mp4]);
    console.log(mp4);
  }
  await browser.close();
})();
