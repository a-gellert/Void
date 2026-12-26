// Подставная площадка для проверок в браузере (tools/web_smoke.js вставляет файл в страницу).
// Журнал window.__log: всё, что игра сообщила площадке. С ключом --platform=1 ещё и отвечает за неё:
// реклама показывается и закрывается, покупки проходят, таблица лиги заполнена.
function __spy() {
  var real = window.bridge, log = window.__log, full = window.__fake;
  if (!real) return;
  var bind = function (o, k) { var v = o[k]; return typeof v === 'function' ? v.bind(o) : v; };
  var over = function (o, fake) {
    return new Proxy({}, { get: function (_, k) { return k in fake ? (typeof fake[k] === 'function' && fake[k].get ? fake[k].get() : fake[k]) : bind(o, k); } });
  };
  var wait = function (ms) { return new Promise(function (r) { setTimeout(r, ms); }); };
  var handlers = {}, emit = function (name, s) { (handlers[name] || []).forEach(function (f) { f(s); }); };
  window.__emit = emit;
  var parts = {
    platform: over(real.platform, {
      sendMessage: function (x) { log.push(x); return Promise.resolve(); },
      on: function (name, f) { (handlers[name] = handlers[name] || []).push(f); }
    })
  };
  if (full) {
    var price = { skin_prism: 79, skin_magma: 79, skin_aurora: 79, skin_gold: 129, trail_rainbow: 49, trail_inferno: 49, trail_pulse: 49, style_pack: 299 };
    var owned = [], user = { in: false }, scores = {};
    var show = function (kind, ev, states) {
      log.push('ad:' + kind);
      states.reduce(function (p, s) { return p.then(function () { return wait(s === 'opened' ? 60 : 400); }).then(function () { log.push(kind + ':' + s); emit(ev, s); }); }, Promise.resolve());
    };
    parts.advertisement = over(real.advertisement, {
      isInterstitialSupported: true, isRewardedSupported: true,
      on: function (name, f) { (handlers[name] = handlers[name] || []).push(f); },
      showInterstitial: function () { show('interstitial', 'interstitial_state_changed', ['opened', 'closed']); },
      showRewarded: function (p) { log.push('placement:' + p); show('rewarded', 'rewarded_state_changed', window.__adFail ? ['opened', 'closed'] : ['opened', 'rewarded', 'closed']); }
    });
    parts.payments = over(real.payments, {
      isSupported: true,
      getCatalog: function () { return Promise.resolve(Object.keys(price).map(function (id) { return { id: id, price: price[id] + ' YAN', priceValue: price[id], priceCurrencyCode: 'YAN' }; })); },
      purchase: function (id) { log.push('buy:' + id); return wait(200).then(function () { if (window.__buyFail) throw new Error('cancel'); owned.push(id); return { id: id }; }); },
      getPurchases: function () { return Promise.resolve((window.__owned || owned).map(function (id) { return { id: id }; })); },
      consumePurchase: function (id) { log.push('consume:' + id); return Promise.resolve({}); }
    });
    parts.leaderboards = over(real.leaderboards, {
      type: 'in_game',
      setScore: function (id, v) { scores[id] = v; log.push('score:' + id + ':' + v); return Promise.resolve(); },
      getEntries: function (id) {
        // Половина строк — прошлая неделя: игра должна их спрятать.
        var week = Math.floor((Date.now() / 1000 - 1767571200) / 604800), old = (week - 1) * 1e6;
        var names = ['Марина К.', 'dragon_77', 'Олег', 'Ayşe', 'João', 'kot-pilot', 'Света', 'Mr. Pink', '', 'Тимур'];
        var rows = names.map(function (n, i) { return { id: 'p' + i, name: n, score: week * 1e6 + 90 - i * 9, rank: i + 1 }; });
        if (scores[id]) rows.push({ id: 'me', name: 'Я', score: scores[id], rank: 11 });
        rows.push({ id: 'old', name: 'Прошлая неделя', score: old + 999, rank: 12 });
        return Promise.resolve(rows);
      }
    });
    parts.player = over(real.player, {
      isAuthorizationSupported: true, id: 'me', authorize: function () { user.in = true; log.push('authorize'); return Promise.resolve(); },
      isAuthorized: Object.assign(function () {}, { get: function () { return user.in; } })
    });
  }
  window.bridge = new Proxy(real, {
    set: function (t, k, v) { t[k] = v; return true; },
    get: function (t, k) { return parts[k] || bind(t, k); }
  });
}
