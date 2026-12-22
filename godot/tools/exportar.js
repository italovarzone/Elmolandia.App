const { chromium } = require('playwright'); const fs = require('fs'); const http = require('http');
(async () => {
  const srv = http.createServer((q, r) => { if (q.url === '/out.js') r.end(fs.readFileSync(__dirname + '/out.js')); else { r.setHeader('content-type', 'text/html'); r.end('<!doctype html><meta charset=utf-8><body><div id=stage></div><script src=/out.js></script>'); } }).listen(8099);
  const b = await chromium.launch(); fs.mkdirSync(__dirname + '/png', { recursive: true });
  for (const lang of ['pt', 'en', 'es']) {
    const ctx = await b.newContext(); await ctx.addInitScript((l) => { localStorage.setItem('elmos:idioma', l); let s = 7; Math.random = () => (s = (s * 16807) % 2147483647) / 2147483647; }, lang);
    const p = await ctx.newPage(); p.on('pageerror', (e) => console.log('err', e.message)); p.on('console', (m) => console.log(m.text().slice(0, 200)));
    await p.goto('http://localhost:8099/'); await p.evaluate(() => start());
    const d = JSON.parse(await p.evaluate(() => JSON.stringify(run(window.scene))));
    fs.writeFileSync(__dirname + `/data_${lang}.json`, JSON.stringify(d));
    if (lang === 'pt') {
      const keys = await p.evaluate(() => keys()); fs.writeFileSync(__dirname + '/dims.json', JSON.stringify(await p.evaluate(() => dims)));
      for (const k of keys) fs.writeFileSync(__dirname + `/png/${k}.png`, Buffer.from(await p.evaluate((k) => png(k), k), 'base64'));
      console.log(keys.length, 'texturas');
    }
  }
  await b.close(); srv.close();
})();
