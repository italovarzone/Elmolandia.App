// Leva do jogo web para o app: o mapa de cada área e a ambientação das fases (ambience.ts).
// Empacotado por tools/cenario.cjs e aberto numa página, porque as peças são desenhadas em canvas.
import { AMBIENCE, phaseSheet, placeScenery, placeTowers, WALL_H } from './src/ambience';
import { AREAS_PER_PHASE, areaId, getZone, PHASE_COUNT } from './src/phases';
import { THEME_ART, THEME_GROUND } from './src/scenery';

const SCALE = 2;
const hex = (c: number) => `#${c.toString(16).padStart(6, '0')}`;
const sheets: Record<number, string> = {};
(window as any).cenario = () => {
  const phases: any = {};
  const zones: any = {};
  for (let f = 1; f <= PHASE_COUNT; f++) {
    const theme = getZone(areaId(f, 1)).theme;
    const g = THEME_GROUND[theme];
    const c = THEME_ART[theme].sky[1];
    const sheet = phaseSheet(f, theme, hex(c), [hex(g.fillLight), hex(g.fillDark), hex(g.topLight)], () => document.createElement('canvas'), SCALE);
    const cv = document.createElement('canvas');
    cv.width = Math.ceil(sheet.w * SCALE);
    cv.height = Math.ceil((sheet.h * SCALE) / 4) * 4;
    sheet.paint(cv.getContext('2d')!);
    sheets[f] = cv.toDataURL('image/webp', 0.9).split(',')[1];
    const ids = Object.keys(sheet.frames);
    const a = AMBIENCE[f - 1];
    phases[f] = {
      sky: a.sky, land: a.land, particles: a.particles ?? THEME_ART[theme].particles, edge: g.edge, light: g.fillLight, ids,
      frames: ids.map((k) => { const q = sheet.frames[k]; return [q.x, q.y, q.w, q.h].map((v) => Math.round(v * SCALE)); }),
      sway: ids.map((k) => (sheet.sway.has(k) ? 1 : 0)), pad: 3, wall: WALL_H,
    };
    for (let n = 1; n <= AREAS_PER_PHASE; n++) {
      const z = getZone(areaId(f, n));
      zones[z.id] = {
        widthTiles: z.widthTiles, platforms: z.platforms, portals: z.portals, spawns: z.spawns, towers: placeTowers(z),
        // por peça: número, x, y, espelhada, camada
        scenery: placeScenery(z).flatMap((p) => [ids.indexOf(p.id), p.x, p.y, p.flip ? 1 : 0, p.layer]).join(','),
      };
    }
  }
  return { phases, zones };
};
(window as any).folha = (f: number) => sheets[f];
