// uso: node tools/cenario.cjs <pasta do jogo web>   (na pasta godot; precisa do Playwright)
const { execFileSync } = require('child_process'); const fs = require('fs'); const os = require('os'); const path = require('path'); const http = require('http');
const { chromium } = require('playwright');
(async () => {
  const web = path.resolve(process.argv[2]); const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'cen-'));
  fs.cpSync(path.join(web, 'src'), path.join(dir, 'src'), { recursive: true }); fs.copyFileSync(path.join(__dirname, 'cenario.ts'), path.join(dir, 'entry.ts')); fs.symlinkSync(path.join(web, 'node_modules'), path.join(dir, 'node_modules'));
  fs.writeFileSync(path.join(dir, 'cfg.mjs'), "export default { input: './entry.ts', output: { file: './out.js', format: 'iife', codeSplitting: false }, moduleTypes: { '.css': 'empty', '.webp': 'dataurl', '.png': 'dataurl', '.ogg': 'empty', '.m4a': 'empty' } }");
  execFileSync(path.join(web, 'node_modules/.bin/rolldown'), ['-c', 'cfg.mjs'], { cwd: dir, stdio: ['ignore', 'ignore', 'inherit'] });
  const srv = http.createServer((q, r) => { if (q.url === '/out.js') return r.end(fs.readFileSync(path.join(dir, 'out.js'))); r.setHeader('content-type', 'text/html'); r.end('<!doctype html><meta charset=utf-8><body><div id=stage></div><script src=/out.js></script>'); }).listen(8098);
  const b = await chromium.launch(); const p = await b.newPage(); p.on('pageerror', (e) => console.log('ERRO', e.message));
  await p.addInitScript(() => localStorage.setItem('elmos:idioma', 'pt')); await p.goto('http://localhost:8098/');
  const d = await p.evaluate(() => cenario());
  fs.mkdirSync('art/cenario', { recursive: true });
  for (const f of Object.keys(d.phases)) fs.writeFileSync(`art/cenario/${f}.webp`, Buffer.from(await p.evaluate((n) => folha(n), f), 'base64'));
  const world = JSON.parse(fs.readFileSync('data/mundo.json')); const golden = JSON.parse(fs.readFileSync('../test/golden.json'));
  for (const [id, z] of Object.entries(d.zones)) { Object.assign(world.zones[id], z); if (golden.zones[id]) Object.assign(golden.zones[id], { platforms: z.platforms, portals: z.portals, spawns: z.spawns }); }
  world.ambience = d.phases;
  fs.writeFileSync('data/mundo.json', JSON.stringify(world)); fs.writeFileSync('../test/golden.json', JSON.stringify(golden));
  console.log(Object.keys(d.phases).length, 'fases', Object.keys(d.zones).length, 'areas');
  await b.close(); srv.close(); fs.rmSync(dir, { recursive: true });
})().catch((e) => { console.log('ERRO', e.message); process.exit(1); });
