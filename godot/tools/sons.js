// Grava em wav os sons e as músicas que a versão web toca com Web Audio.
// Uso: node sons.js <pasta com out.js (sons.ts empacotado) e sons/> <regiões separadas por vírgula> [vozes]
const { chromium } = require('playwright'); const fs = require('fs'); const http = require('http'); const path = require('path');
const [dir, themes, voices = ''] = process.argv.slice(2);
(async () => {
  const srv = http.createServer((q, r) => {
    const f = path.join(dir, decodeURIComponent(q.url.split('?')[0]));
    if (q.url === '/') { r.setHeader('content-type', 'text/html'); r.end('<!doctype html><meta charset=utf-8><script src=/out.js></script>'); }
    else if (fs.existsSync(f)) r.end(fs.readFileSync(f)); else { r.statusCode = 404; r.end(); }
  }).listen(0);
  const browser = await chromium.launch({ args: ['--autoplay-policy=no-user-gesture-required'] });
  const page = await browser.newPage(); page.on('pageerror', (e) => console.log('ERRO', e.message));
  await page.goto(`http://localhost:${srv.address().port}/`);
  await page.evaluate(() => R.loadAll());
  const man = await page.evaluate(() => R.manifest);
  const save = (name, b64) => fs.writeFileSync(path.join(dir, 'wav', name + '.wav'), Buffer.from(b64, 'base64'));
  for (const n of voices.split(',').filter(Boolean)) save(`voz_${n}`, await page.evaluate((n) => R.renderVoice(n), n));
  for (const theme of themes.split(',')) {
    const a = man.ambience[theme];
    for (let i = 0; i < a.beds.length; i++) save(`amb_${theme}_${i}`, await page.evaluate(([t, i]) => R.renderBed(t, i), [theme, i]));
    for (let i = 0; i < a.events.length; i++) for (let v = 0; v < 3; v++) save(`ev_${theme}_${i}_${v}`, await page.evaluate(([t, i]) => R.renderEvent(t, i), [theme, i]));
    const r = JSON.parse(await page.evaluate((id) => R.renderSong(id), theme));
    save(`musica_${theme}`, r.wav);
    console.log(theme, JSON.stringify([a.beds, a.events.map((e) => [...e.every, e.vol])]), 'pico', r.peak.toFixed(2));
  }
  await browser.close(); srv.close();
})();
