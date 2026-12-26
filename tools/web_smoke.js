// Проверка веб-сборки в невидимом браузере: локальный сервер, Edge/Chrome по CDP,
// ошибки Lua и JS, снимки экрана, мышь и настоящие касания.
//
//   node tools/web_smoke.js <папка сборки> <куда снимки> [--size=1280x720] [--lang=ru] [--query=battle=1]
//        [--touch=1] [--dpr=2] [--platform=1] [--save=@файл.json] [--cfg=void.fake_day=3] [--gpu=1] [--steps="ready;shot:boot"]
//
// Шаги: ready — дождаться игры | wait:<с> | until:<js>,<с> — ждать условия | shot:<имя> | js:<выражение> | expect:<js>
//       tap:<кнопка> — по имени из window.__game.buttons | click:<x>,<y> | gui:<x>,<y> — в единицах интерфейса 1920×1080 | press / move / release:<x>,<y> — мышь
//       down:<палец>,<x>,<y> | to:<палец>,<x>,<y> | up:<палец> — касания, несколько пальцев сразу
//       key:<клавиша> | hold:<клавиша>,<с> | keydown / keyup:<клавиша> | size:<w>,<h> | hide | show | fps | prof | screencast:<имя>,<с>
// Координаты — в точках страницы. --touch=1 — телефон: касания и мобильный User-Agent.
// --platform=1 — подставная площадка с рекламой, покупками и таблицами (tools/web/fake_platform.js), журнал в window.__log.
const fs = require('fs');
const path = require('path');
const http = require('http');
const { spawn } = require('child_process');

const [, , BUNDLE, OUT_ARG, ...rest] = process.argv;
let OUT = OUT_ARG;
if (!OUT || OUT.startsWith('--')) {
  if (OUT) rest.unshift(OUT);
  OUT = 'captures/smoke';
}
if (!BUNDLE || BUNDLE.startsWith('--')) {
  console.error('usage: node tools/web_smoke.js <bundle_dir> <out_dir> [--size=WxH] [--steps=...]');
  process.exit(2);
}
const opt = { size: '1280x720', secs: '8', lang: '', steps: '', cfg: '', dpr: '1', save: '', platform: '', query: '', touch: '', gpu: '1', uncap: '' };
for (const a of rest) {
  const m = a.match(/^--(\w+)=([\s\S]*)$/);
  if (m) opt[m[1]] = m[2];
}
if (opt.save.startsWith('@')) opt.save = fs.readFileSync(opt.save.slice(1), 'utf8').trim();
const [VW, VH] = opt.size.split('x').map(Number);
if (!Number.isFinite(VW) || !Number.isFinite(VH)) {
  console.error('bad --size:', JSON.stringify(opt.size));
  process.exit(2);
}
const FAKE = path.join(__dirname, 'web', 'fake_platform.js');
const PORT = 8760 + Math.floor(Math.random() * 400);
const DBG_PORT = 9360 + Math.floor(Math.random() * 400);
function findPlaywrightChrome() {
  const base = path.join(process.env.LOCALAPPDATA || '', 'ms-playwright');
  if (!base || !fs.existsSync(base)) return null;
  const dirs = fs.readdirSync(base);
  for (const dir of dirs) {
    if (dir.startsWith('chromium_headless_shell-')) {
      const exe = path.join(base, dir, 'chrome-headless-shell-win64', 'chrome-headless-shell.exe');
      if (fs.existsSync(exe)) return exe;
    }
  }
  for (const dir of dirs) {
    if (dir.startsWith('chromium-')) {
      const exe = path.join(base, dir, 'chrome-win64', 'chrome.exe');
      if (fs.existsSync(exe)) return exe;
    }
  }
  return null;
}
const BROWSER = process.env.SMOKE_BROWSER || [
  'C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe',
  'C:/Program Files/Google/Chrome/Application/chrome.exe',
  '/usr/bin/google-chrome',
  '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome',
].find(p => fs.existsSync(p)) || findPlaywrightChrome();

if (!BROWSER) { console.error('No Edge/Chrome found'); process.exit(1); }
fs.mkdirSync(OUT, { recursive: true });

function patchedIndex() {
  let html = fs.readFileSync(path.join(BUNDLE, 'index.html'), 'utf8');
  const args = [];
  if (opt.lang) args.push(`--config=void.lang=${opt.lang}`);
  if (opt.cfg) for (const kv of opt.cfg.split(',')) args.push(`--config=${kv}`);
  if (args.length) {
    const re = /(<script id=["']engine-setup["'][^>]*>)/;
    if (!re.test(html)) console.error('WARN: engine-setup script tag not found, parameters not injected');
    html = html.replace(re, `$1\nCUSTOM_PARAMETERS["engine_arguments"] = ${JSON.stringify(args)};`);
  }
  // маяк игры и журнал сообщений площадке
  const boot = `<script>
window.__smoke = 1; window.__log = [];
${opt.save ? `try { localStorage.setItem('__smoke_save', ${JSON.stringify(opt.save)}); } catch (e) {}` : ''}
${opt.platform ? 'window.__fake = 1;' : ''}
${fs.existsSync(FAKE) ? fs.readFileSync(FAKE, 'utf8') : 'function __spy() {}'}
</script>`;
  html = html.replace('<head>', '<head>\n' + boot)
    .replace('function startEngine() {', 'function startEngine() { if (window.bridge) __spy();')
    // сборка для Poki ждёт их SDK: подставляем пустышку, во внешнюю сеть проверка не ходит
    .replace(/<script[^>]*src="https:[^>]*poki-sdk[^>]*><\/script>/g, `<script>
window.PokiSDK = new Proxy({}, { get: (_, k) => function () { window.__log.push('poki:' + String(k)); if (k === 'getDeviceInfo') return { deviceCategory: 'desktop' }; if (k === 'getURLParam') return ''; return Promise.resolve(k === 'rewardedBreak'); } });
window.addEventListener('load', () => window.poki_sdk_loaded && poki_sdk_loaded());</script>`)
    .replace(/<script[^>]*src="https:[^>]*><\/script>/g, '')
    .replace(/https:\/\/bridge\.playgama\.com\/[^'"]*playgama-bridge\.js/g, './playgama-bridge.js');
  if (opt.lang) {
    html = html.replace('<head>', `<head>\n<script>Object.defineProperty(navigator, 'language', { get: function () { return '${opt.lang}'; } });Object.defineProperty(navigator, 'languages', { get: function () { return ['${opt.lang}']; } });</script>`);
  }
  return html;
}

const MIME = {
  '.html': 'text/html', '.js': 'application/javascript', '.wasm': 'application/wasm', '.css': 'text/css',
  '.png': 'image/png', '.json': 'application/json', '.ogg': 'audio/ogg', '.jpg': 'image/jpeg',
};
const srv = http.createServer((req, res) => {
  const url = decodeURIComponent(req.url.split('?')[0]);
  if (url === '/' || url === '/index.html') {
    res.writeHead(200, { 'Content-Type': 'text/html' });
    res.end(patchedIndex());
    return;
  }
  const root = path.resolve(BUNDLE);
  const fp = path.resolve(path.join(root, url));
  if (fp.startsWith(root)) {
    if (fs.existsSync(fp) && fs.statSync(fp).isFile()) {
      res.writeHead(200, { 'Content-Type': MIME[path.extname(fp)] || 'application/octet-stream' });
      fs.createReadStream(fp).pipe(res);
      return;
    }
  }
  res.writeHead(404); res.end();
});

srv.listen(PORT, '127.0.0.1', async () => {
  const userData = path.resolve(OUT, '_prof_' + PORT);
  const proc = spawn(BROWSER, [
    '--headless=new', ...(opt.gpu === '1' ? ['--use-angle=d3d11', '--ignore-gpu-blocklist'] : ['--disable-gpu', '--use-angle=swiftshader', '--enable-unsafe-swiftshader']),
    // --uncap=1: кадры без ограничения частоты, иначе невидимый браузер держит 32 кадра и fps ничего не говорит
    ...(opt.uncap === '1' ? ['--disable-frame-rate-limit', '--disable-gpu-vsync'] : []),
    '--autoplay-policy=no-user-gesture-required', `--remote-debugging-port=${DBG_PORT}`,
    `--window-size=${VW},${VH}`, `--user-data-dir=${userData}`,
    '--no-first-run', '--no-default-browser-check', 'about:blank',
  ], { stdio: 'ignore' });
  console.error(`browser ${path.basename(BROWSER)} pid=${proc.pid} ui=${PORT} cdp=${DBG_PORT}`);
  proc.on('error', e => console.error('browser error:', e.message));
  proc.on('exit', (code, sig) => console.error('browser exit:', code, sig));

  const killBrowser = () => {
    if (!proc || proc.killed) return;
    try {
      if (process.platform === 'win32') {
        // дождаться: иначе скрипт выйдет раньше, чем браузер закроется
        require('child_process').spawnSync('taskkill', ['/pid', String(proc.pid), '/T', '/F'], { stdio: 'ignore' });
      } else {
        proc.kill('SIGKILL');
      }
    } catch {}
  };

  const sleep = ms => new Promise(r => setTimeout(r, ms));
  let ws;
  let lastList = null;
  let lastErr = null;
  for (let i = 0; i < 40; i++) {
    await sleep(250);
    try {
      lastList = await (await fetch(`http://127.0.0.1:${DBG_PORT}/json`)).json();
      const page = lastList.find(t => t.type === 'page');
      if (page) { ws = new WebSocket(page.webSocketDebuggerUrl); break; }
    } catch (e) { lastErr = e; }
  }
  if (!ws) {
    killBrowser();
    srv.close();
    console.error('CDP connect failed', lastErr ? String(lastErr.message) : '', lastList ? JSON.stringify(lastList).slice(0, 300) : 'no /json');
    process.exit(1);
  }

  let msgId = 0;
  let errors = 0;
  let screencast = null;
  const cdp = (method, params = {}) => new Promise(res => {
    const id = ++msgId;
    const onMsg = ev => {
      const d = JSON.parse(ev.data);
      if (d.id === id) { ws.removeEventListener('message', onMsg); res(d.result); }
    };
    ws.addEventListener('message', onMsg);
    ws.send(JSON.stringify({ id, method, params }));
  });
  ws.addEventListener('message', ev => {
    const d = JSON.parse(ev.data);
    if (d.method === 'Page.screencastFrame') {
      if (screencast) {
        const p = path.join(OUT, `${screencast.name}_${String(screencast.n++).padStart(4, '0')}.jpg`);
        fs.writeFileSync(p, Buffer.from(d.params.data, 'base64'));
        screencast.list.push([path.basename(p), d.params.metadata.timestamp]);
      }
      ws.send(JSON.stringify({ id: ++msgId, method: 'Page.screencastFrameAck', params: { sessionId: d.params.sessionId } }));
      return;
    }
    if (d.method === 'Runtime.consoleAPICalled') {
      const line = d.params.args.map(a => a.value !== undefined ? a.value : a.description).join(' ');
      if (/ERROR:[A-Z]+|stack traceback|attempt to (index|call|perform|compare|concatenate)/.test(line)) {
        errors++;
        console.log('[lua-err]', line.trim());
      } else if (process.env.SMOKE_VERBOSE) console.log('[console]', line.trim());
    } else if (d.method === 'Runtime.exceptionThrown') {
      errors++;
      const ex = d.params.exceptionDetails;
      console.error('[js-err]', ex.text, ex.exception && ex.exception.description);
    }
  });

  await new Promise(r => ws.addEventListener('open', r));
  await cdp('Runtime.enable');
  await cdp('Page.enable');
  const TOUCH = opt.touch === '1';
  const metrics = (w, h) => cdp('Emulation.setDeviceMetricsOverride', { width: w, height: h, deviceScaleFactor: Number(opt.dpr), mobile: TOUCH });
  await metrics(VW, VH);
  if (TOUCH) {
    await cdp('Emulation.setTouchEmulationEnabled', { enabled: true, maxTouchPoints: 5 });
    await cdp('Emulation.setUserAgentOverride', { userAgent: 'Mozilla/5.0 (Linux; Android 14; Pixel 8) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/140.0.0.0 Mobile Safari/537.36', platform: 'Linux armv8l' });
  }
  await cdp('Page.navigate', { url: `http://127.0.0.1:${PORT}/${opt.query ? '?' + opt.query : ''}` });
  const fingers = new Map();
  const touch = type => cdp('Input.dispatchTouchEvent', { type, touchPoints: [...fingers].map(([id, p]) => ({ id, x: p[0], y: p[1], radiusX: 8, radiusY: 8, force: 1 })) });

  const shot = async name => {
    const s = await cdp('Page.captureScreenshot', { format: 'png' });
    const p = path.join(OUT, `${name}_${VW}x${VH}.png`);
    fs.writeFileSync(p, Buffer.from(s.data, 'base64'));
    console.log('shot:', p);
  };
  const evalJs = async expr => {
    const r = await cdp('Runtime.evaluate', { expression: expr, returnByValue: true, awaitPromise: true });
    return r && r.result ? r.result.value : undefined;
  };
  const mouse = (type, x, y) => cdp('Input.dispatchMouseEvent', { type, x, y, button: 'left', clickCount: 1 });
  const poke = async (x, y) => {
    if (TOUCH) {
      fingers.set(9, [x, y]); await touch('touchStart'); await sleep(90);
      fingers.delete(9); await touch('touchEnd');
    } else {
      await mouse('mouseMoved', x, y); await mouse('mousePressed', x, y); await sleep(90); await mouse('mouseReleased', x, y);
    }
  };
  const KEYS = {
    Escape: 27, Space: 32, ArrowLeft: 37, ArrowUp: 38, ArrowRight: 39, ArrowDown: 40, Enter: 13,
    F6: 117, F7: 118, F8: 119, F9: 120, F10: 121, KeyQ: 81, KeyA: 65, KeyD: 68, KeyW: 87, KeyS: 83, KeyE: 69, KeyR: 82, KeyF: 70, KeyC: 67, KeyP: 80, ShiftLeft: 16, Tab: 9, Digit1: 49, Digit2: 50, Backspace: 8,
  };
  const key = async (name, type) => {
    const code = KEYS[name] || name.toUpperCase().charCodeAt(0);
    await cdp('Input.dispatchKeyEvent', { type, key: name === 'Space' ? ' ' : name, code: name, windowsVirtualKeyCode: code, nativeVirtualKeyCode: code });
  };
  const setHidden = hidden => evalJs(`(function(){
    Object.defineProperty(document, 'hidden', { configurable: true, get: function(){ return ${hidden}; } });
    Object.defineProperty(document, 'visibilityState', { configurable: true, get: function(){ return '${hidden ? 'hidden' : 'visible'}'; } });
    document.dispatchEvent(new Event('visibilitychange'));
    return document.visibilityState;
  })()`);

  // дальше идти нет смысла: снимок того, что на экране, и конец прогона
  // координаты из игры — в точках холста, мышь — в точках страницы
  const K = "(function () { var c = document.querySelector('canvas'); return c && c.clientWidth ? c.width / c.clientWidth : 1; })()";
  const stop = async why => { errors++; console.log('[fail]', why); await shot('fail'); };

  // список кадров с длительностями: ffmpeg -f concat -i <имя>.txt
  const castList = c => {
    const l = c.list;
    fs.writeFileSync(path.join(OUT, c.name + '.txt'), l.map(([f, t], i) => `file '${f}'\nduration ${(i + 1 < l.length ? l[i + 1][1] - t : 0.04).toFixed(4)}`).join('\n') + '\n');
  };
  if (!opt.steps) {
    await sleep(Number(opt.secs) * 1000);
    await shot('boot');
  } else {
    for (const step of opt.steps.split(';').filter(Boolean)) {
      const idx = step.indexOf(':');
      const cmd = idx < 0 ? step : step.slice(0, idx);
      const arg = idx < 0 ? '' : step.slice(idx + 1);
      const n = arg.split(',').map(Number);
      if (cmd === 'wait') await sleep(n[0] * 1000);
      else if (cmd === 'ready' || cmd === 'until') {
        const cut = arg.lastIndexOf(',');
        const cond = cmd === 'ready' ? "window.__game || (window.Module && Module.calledRun)" : arg.slice(0, cut);
        const limit = cmd === 'ready' ? 40 : Number(arg.slice(cut + 1));
        const t0 = Date.now();
        let ok = false;
        while (Date.now() - t0 < limit * 1000) {
          ok = await evalJs(`!!(${cond})`);
          if (ok) break;
          await sleep(100);
        }
        if (cmd === 'ready') console.log('ready:', ((Date.now() - t0) / 1000).toFixed(1) + ' s');
        if (!ok) { await stop('не дождались: ' + cond); break; }
      } else if (cmd === 'expect') {
        const v = await evalJs(arg);
        if (!v) { errors++; console.log('[fail] expect', arg, '=>', JSON.stringify(v)); }
      } else if (cmd === 'tap') {
        // кнопка может появиться не сразу (анимация, смена экрана): ждём до 5 с
        let b = null;
        for (let k = 0; k < 50 && !b; k++) {
          if (k) await sleep(100);
          b = await evalJs(`(function () { var g = window.__game, b = g && g.buttons && g.buttons[${JSON.stringify(arg)}], k = ${K}; return b && { x: b.x / k, y: b.y / k }; })()`);
        }
        if (!b) {
          await stop('нет кнопки ' + arg + ', есть: ' + await evalJs('Object.keys((window.__game || {}).buttons || {}).join(" ")'));
          break;
        } else {
          await poke(b.x, b.y);
          await sleep(250);
        }
      }
      else if (cmd === 'shot') await shot(arg || 'step');
      else if (cmd === 'click') {
        await poke(n[0], n[1]);
        await sleep(150);
      } else if (cmd === 'gui') {
        // единицы интерфейса (1920 x 1080 по центру экрана, y вверх) -> точки страницы
        const [w, h] = await evalJs('[innerWidth, innerHeight]'), k = Math.min(w / 1920, h / 1080);
        await poke(w / 2 + (n[0] - 960) * k, h / 2 - (n[1] - 540) * k);
        await sleep(250);
      } else if (cmd === 'drag') {
        await mouse('mouseMoved', n[0], n[1]);
        await mouse('mousePressed', n[0], n[1]);
        for (let k = 1; k <= 10; k++) {
          await sleep(30);
          await mouse('mouseMoved', n[0] + (n[2] - n[0]) * k / 10, n[1] + (n[3] - n[1]) * k / 10);
        }
        await sleep(120);
        await mouse('mouseReleased', n[2], n[3]);
        await sleep(150);
      } else if (cmd === 'press') {
        await mouse('mouseMoved', n[0], n[1]);
        await mouse('mousePressed', n[0], n[1]);
        await sleep(120);
      } else if (cmd === 'move') {
        await mouse('mouseMoved', n[0], n[1]);
        await sleep(120);
      } else if (cmd === 'release') {
        await mouse('mouseReleased', n[0], n[1]);
        await sleep(150);
      } else if (cmd === 'key') {
        await key(arg, 'keyDown'); await sleep(60); await key(arg, 'keyUp'); await sleep(120);
      } else if (cmd === 'keydown' || cmd === 'keyup') {
        await key(arg, cmd === 'keydown' ? 'keyDown' : 'keyUp'); await sleep(40);
      } else if (cmd === 'down' || cmd === 'to') {
        fingers.set(n[0], [n[1], n[2]]);
        await touch(cmd === 'down' ? 'touchStart' : 'touchMove'); await sleep(40);
      } else if (cmd === 'up') {
        fingers.delete(n[0]); await touch('touchEnd'); await sleep(40);
      } else if (cmd === 'hold') {
        const [k, secs] = arg.split(',');
        await key(k, 'keyDown'); await sleep(Number(secs) * 1000); await key(k, 'keyUp');
      } else if (cmd === 'fps') {
        const ms = Number(arg) || 2000;
        const v = await evalJs(`new Promise(resolve => { let n = 0; const t0 = performance.now(); function f(){ n++; if (performance.now() - t0 < ${ms}) requestAnimationFrame(f); else resolve(n / ((performance.now() - t0) / 1000)); } requestAnimationFrame(f); })`);
        console.log('fps:', typeof v === 'number' ? v.toFixed(1) : v);
      } else if (cmd === 'prof') {
        // куда уходит время процессора: самые дорогие функции
        await cdp('Profiler.enable');
        await cdp('Profiler.start');
        await sleep(n[0] || 2000);
        const { profile } = await cdp('Profiler.stop');
        const self = {}, dt = profile.timeDeltas;
        const names = Object.fromEntries(profile.nodes.map(x => [x.id, x.callFrame.functionName || '(anon)']));
        profile.samples.forEach((id, k) => { self[names[id]] = (self[names[id]] || 0) + dt[k] / 1000; });
        console.log('prof, мс:', Object.entries(self).sort((x, y) => y[1] - x[1]).slice(0, 14).map(x => x[0] + ' ' + x[1].toFixed(0)).join(' | '));
      } else if (cmd === 'screencast') {
        const [name, secs] = arg.split(',');
        screencast = { name: name || 'cast', n: 0, list: [] };
        await cdp('Page.startScreencast', { format: 'jpeg', quality: 82, maxWidth: VW, maxHeight: VH, everyNthFrame: 1 });
        await sleep((Number(secs) || 4) * 1000);
        await cdp('Page.stopScreencast');
        console.log('screencast:', screencast.name, screencast.n, 'frames');
        castList(screencast);
        screencast = null;
      } else if (cmd === 'startcast') {
        screencast = { name: arg || 'cast', n: 0, list: [] };
        await cdp('Page.startScreencast', { format: 'jpeg', quality: 82, maxWidth: VW, maxHeight: VH, everyNthFrame: 1 });
        console.log('screencast: start', screencast.name);
      } else if (cmd === 'stopcast') {
        await cdp('Page.stopScreencast');
        if (screencast) { console.log('screencast:', screencast.name, screencast.n, 'frames'); castList(screencast); }
        screencast = null;
      } else if (cmd === 'hide') console.log('visibility:', await setHidden(true));
      else if (cmd === 'show') console.log('visibility:', await setHidden(false));
      else if (cmd === 'js') console.log(`js ${arg} =>`, JSON.stringify(await evalJs(arg)));
      else if (cmd === 'size') {
        await metrics(n[0], n[1]);
        await sleep(350);
      }
      else console.error('unknown step', step);
    }
  }
  console.log(`ошибок: ${errors}`);
  ws.close();
  killBrowser();
  srv.close();
  await sleep(500);
  try { fs.rmSync(userData, { recursive: true, force: true }); } catch {}
  process.exit(errors ? 1 : 0);
});
