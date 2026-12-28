import Phaser from 'phaser';
import * as T from './src/textures';
import * as V from './src/villages';
import { farGrowth } from './src/balance';
import { THEME_ART, THEME_IDS, ensureTheme } from './src/scenery';
import { getZone, MONSTERS, PHASE_COUNT, AREAS_PER_PHASE, PHASE_MONSTERS, BOSS_PHASES, ARCHETYPES, phaseName, phaseTheme, levelRange, portalDestination } from './src/phases';
import { GEAR, KITS, SLOT_LABEL, describeStats } from './src/gear';
import { POWERS } from './src/powers';
import { ITEMS } from './src/items';
import { HELMETS, NPCS } from './src/config';
import * as A from './src/appearance';
import { ATTRIBUTES } from './src/attributes';
import { STORIES } from './src/ui/dialogue';
import { VENDORS } from './src/ui/shop';
import { TIPS } from './src/ui/loading';
import { CHANGELOG } from './src/changelog';
import { HELP_TOUCH } from './src/ui/help';
import { PATHS } from './src/ui/icons';
import { KNOWN } from './src/i18n/server';
import { en } from './src/i18n/en';
import { es } from './src/i18n/es';
const S = 2;
const W: any = window;
W.dims = {};
function patch(tm: any) {
  const orig = tm.createCanvas.bind(tm);
  tm.createCanvas = (key: string, w: number, h: number) => {
    w = Math.ceil(w); h = Math.ceil(h);
    const tex = orig(key, w * S, h * S);
    if (!tex) { console.log('sem textura', key); return tex; }
    const ctx = tex.getContext();
    const st = ctx.setTransform.bind(ctx);
    ctx.setTransform = (a: any, b?: any, c?: any, d?: any, e?: any, f?: any) => st(a * S, b * S, c * S, d * S, e * S, f * S);
    ctx.setTransform(1, 0, 0, 1, 0, 0);
    W.dims[key] = [w, h];
    return tex;
  };
}
class Node {
  constructor(public d: any, public rec: any) {}
  get x() { return this.d.x; } set x(v) { this.d.x = v; }
  get y() { return this.d.y; }
  get scaleX() { return this.d.sx ?? 1; } get scaleY() { return this.d.sy ?? 1; }
  setOrigin(x = 0.5, y = x) { this.d.ox = x; this.d.oy = y; return this; }
  setDepth(z: number) { this.d.z = z; return this; }
  setScale(x: number, y = x) { this.d.sx = x; this.d.sy = y; return this; }
  setTint(c: number) { this.d.tint = c; return this; }
  setAlpha(a: number) { this.d.a = a; return this; }
  setAngle(a: number) { this.d.rot = a; return this; }
  setFlipX(f: boolean) { this.d.fx = f; return this; }
  setBlendMode(b: any) { this.d.add = b === 1 || b === 'ADD'; return this; }
  setDisplaySize(w: number, h: number) { this.d.dw = w; this.d.dh = h; return this; }
  setFillStyle(c: number, a = 1) { this.d.fill = c; this.d.fa = a; return this; }
  setStrokeStyle(w: number, c: number, a = 1) { this.d.sw = w; this.d.sc = c; this.d.sa = a; return this; }
  setTexture(k: string) { if (this.rec.cap) this.rec.cap.push([this, k]); else this.d.key = k; return this; }
  setText(s: string) { this.d.text = s; return this; }
  get width() { return 40; } get height() { return 20; }
  // graphics
  fillStyle(c: number, a = 1) { this.d.cur = [c, a]; return this; }
  fillTriangle(...p: number[]) { (this.d.tris ??= []).push([this.d.cur[0], ...p]); return this; }
  destroy() {}
}
function recorder(scene: any) {
  const rec: any[] = []; const R: any = { cap: null };
  const add = (d: any) => { rec.push(d); const n = new Node(d, R); (n as any).idx = rec.length - 1; return n; };
  return {
    rec, textures: scene.textures, make: scene.make,
    add: {
      image: (x: number, y: number, key: string) => add({ t: 'image', x, y, key }),
      sprite: (x: number, y: number, key: string) => add({ t: 'image', x, y, key }),
      tileSprite: (x: number, y: number, w: number, h: number, key: string) => add({ t: 'tile', x, y, w, h, key }),
      rectangle: (x: number, y: number, w: number, h: number, fill = 0, fa = 1) => add({ t: 'rect', x, y, w, h, fill, fa }),
      polygon: (x: number, y: number, pts: number[], fill: number, fa: number) => add({ t: 'poly', x, y, pts, fill, fa }),
      text: (x: number, y: number, text: any, style: any) => add({ t: 'text', x, y, text: Array.isArray(text) ? text.join('\n') : text, style }),
      graphics: () => add({ t: 'gfx' }),
      particles: (x: number, y: number, key: string, cfg: any) => add({ t: 'parts', x, y, key, cfg }),
    },
    tweens: { add: (c: any) => { const { targets, ...rest } = c; for (const k of Object.keys(rest)) if (typeof rest[k] === 'function') { rest['flip' + k] = true; delete rest[k]; } rec.push({ t: 'tween', i: (targets as any).idx, ...rest }); } },
    time: { addEvent: (c: any) => {
      if (c.delay > 4000) { rec.push({ t: 'talk', delay: c.delay }); return; }
      R.cap = []; c.callback(); c.callback(); const cap = R.cap; R.cap = null;
      if (cap.length === 2) { cap[0][0].d.frames = [cap[1][1], cap[0][1]]; cap[0][0].d.ms = c.delay; }
    }, delayedCall() {} },
  } as any;
}
W.run = (scene: any) => {
  const gz = [] as any[];
  const zones: any = {};
  const zid = ['tutorial', 'mercadao'];
  for (let p = 1; p <= PHASE_COUNT; p++) for (let a = 1; a <= AREAS_PER_PHASE; a++) zid.push(`fase_${p}_${a}`);
  const names: any = {};
  for (const id of zid) { const z: any = { ...getZone(id) }; names[id] = { name: z.name, signs: (z.signs ?? []).map((s: any) => s.text), bs: (z.buildings ?? []).map((b: any) => b.sign ?? '') }; z.dest = z.portals.map((p: any) => ({ index: p.index, ...portalDestination(z, p.index) })); zones[id] = z; delete z.name; }
  const villages: any = {};
  for (let p = 1; p <= PHASE_COUNT; p++) {
    const r = recorder(scene);
    V.ensureVillageArt(r, p);
    const z: any = getZone(`fase_${p}_1`);
    V.decorateVillage(r, p, 480, z.safeUntil);
    const door = V.buildMarketEntrance(r, p, 480);
    for (const b of z.buildings) V.animateBuilding(r, p, b.kind, b.x * 32 + 16, 480);
    villages[p] = { door, ops: r.rec };
  }
  const r = recorder(scene);
  V.buildHallBackground(r, 480, 60 * 32);
  const hall = V.buildMarketHall(r, 480);
  villages.hall = { door: hall.door, zefa: (hall.zefa as any).idx, ops: r.rec, stalls: (V as any).HALL_STALLS };
  const pw: any = {};
  for (const [id, p] of Object.entries(POWERS) as any) { const { stats, describe, ...rest } = p; pw[id] = { ...rest, stats: Array.from({ length: 100 }, (_, i) => stats(i + 1)), desc: Array.from({ length: 100 }, (_, i) => describe(stats(i + 1))) }; }
  const gear: any = {};
  for (const [id, g] of Object.entries(GEAR) as any) gear[id] = { ...g, bonus: describeStats(g.stats) };
  const items: any = {};
  for (const [id, it] of Object.entries(ITEMS) as any) { const { gear: _g, ...rest } = it; items[id] = rest; }
  const ph = Array.from({ length: PHASE_COUNT }, (_, i) => ({ name: phaseName(i + 1), theme: phaseTheme(i + 1), levels: levelRange(i + 1), monsters: PHASE_MONSTERS[i], boss: BOSS_PHASES.includes(i + 1) }));
  return {
    zones, villages,
    lang: { names, monsters: MONSTERS, archetypes: ARCHETYPES, phases: ph, items, gear, kits: KITS, slots: SLOT_LABEL, powers: pw, helmets: HELMETS, npcs: NPCS, attributes: ATTRIBUTES, stories: STORIES, vendors: VENDORS, tips: TIPS, changelog: CHANGELOG, help: HELP_TOUCH, looks: A.APPEARANCE_FIELDS },
    // quantas vezes a vida (de monstros e mascotes) cresce do nível 100 ao 1000
    lifeGrowth: Array.from({ length: 901 }, (_, i) => Number(farGrowth(100 + i).damage.toFixed(5))),
    art: { hero: T.HERO_ART, skins: A.SKIN_TONES, tunics: A.TUNIC_COLORS, hairs: A.HAIR_COLORS, eyes: A.EYE_COLORS, pants: A.PANTS_COLORS, boots: A.BOOT_COLORS, capes: A.CAPE_COLORS, themes: THEME_ART },
    dict: { en, es }, server: KNOWN.map((k: any) => ({ src: k.match.source, fields: k.fields, out: k.out })), icons: PATHS,
  };
};
W.start = () => new Promise((ok) => new Phaser.Game({ type: Phaser.CANVAS, width: 64, height: 64, scene: { create(this: any) { patch(this.textures); T.generateTextures(this); for (const t of THEME_IDS) ensureTheme(this, t); W.scene = this; ok(1); } } }));
W.keys = () => W.scene.textures.getTextureKeys().filter((k: string) => !k.startsWith('__'));
W.png = (k: string) => { const s = W.scene.textures.get(k).getSourceImage(); const c = s as HTMLCanvasElement; return c.toDataURL('image/png').split(',')[1]; };
