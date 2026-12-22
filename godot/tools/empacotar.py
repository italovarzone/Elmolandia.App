"""Junta as texturas exportadas da versão web em atlas (dobro da resolução lógica).
uso: python3 empacotar.py <pasta com png/, dims.json e data_*.json> <projeto godot>"""
import json, sys, os, glob
import numpy as np
from PIL import Image
src, out = sys.argv[1], sys.argv[2]
dims = json.load(open(f'{src}/dims.json'))
def epx(a):
    """Amplia 2x arredondando as diagonais (mesma regra usada pelo herói)."""
    h, w = a.shape[:2]
    c = (a[..., 0].astype(np.int64) << 24) | (a[..., 1].astype(np.int64) << 16) | (a[..., 2].astype(np.int64) << 8) | a[..., 3]
    c[a[..., 3] == 0] = 0
    p = np.pad(c, 1)
    P, A, B, C, D = p[1:-1, 1:-1], p[:-2, 1:-1], p[1:-1, 2:], p[1:-1, :-2], p[2:, 1:-1]
    r = np.zeros((h * 2, w * 2), np.int64)
    r[::2, ::2] = np.where((C == A) & (C != D) & (A != B), A, P)
    r[::2, 1::2] = np.where((A == B) & (A != C) & (B != D), B, P)
    r[1::2, ::2] = np.where((D == C) & (D != B) & (C != A), C, P)
    r[1::2, 1::2] = np.where((B == D) & (B != A) & (D != C), D, P)
    return np.stack([(r >> 24) & 255, (r >> 16) & 255, (r >> 8) & 255, r & 255], -1).astype(np.uint8)
TILE = ('chao_', 'plat_', 'nuvens_', 'longe_', 'meio_', 'perto_', 'nevoa_', 'teto_')
SOLO = {'hall_parede', 'hall_rodape', 'hall_piso'}
SKIP = {'ceu', 'nuvens', 'colinas', 'arvores', 'gruta_ceu', 'estalactites', 'rochas', 'grama', 'terra', 'pedra', 'pedra_fundo', 'tabua'}
groups, meta = {}, {}
os.makedirs(f'{out}/art/solo', exist_ok=True)
for f in sorted(glob.glob(f'{src}/png/*.png')):
    k = os.path.basename(f)[:-4]
    if k in SKIP or k.startswith(('heroi_', 'braco_', 'icone_', 'hs_', 'ico_')): continue
    a = np.array(Image.open(f).convert('RGBA'))
    if k not in dims: a = epx(a)
    im = Image.fromarray(a)
    if k.startswith(TILE) or k in SOLO or k.endswith('_rua') or k.startswith(('ceu_',)):
        im.save(f'{out}/art/solo/{k}.png', optimize=True); meta[k] = ['solo', 0, 0, im.width, im.height]; continue
    g = k.split('_')[0] if k[0] == 'v' and k[1:2].isdigit() else ('hall' if k.startswith('hall_') else 'base')
    groups.setdefault(g, []).append((k, im))
for g, items in groups.items():
    items.sort(key=lambda t: (-t[1].height, -t[1].width))
    size = 2048 if g == 'base' else 1024
    pages, x, y, row = [], 0, 0, 0
    def new():
        pages.append(Image.new('RGBA', (size, size)))
    new()
    for k, im in items:
        w, h = im.width + 4, im.height + 4
        if x + w > size: x, y, row = 0, y + row, 0
        if y + h > size: new(); x = y = row = 0
        pages[-1].paste(im, (x + 2, y + 2))
        meta[k] = [f'{g}_{len(pages) - 1}', x + 2, y + 2, im.width, im.height]
        x += w; row = max(row, h)
    for i, p in enumerate(pages):
        box = p.getbbox()
        p.crop((0, 0, size, min(size, (box[3] + 3) // 4 * 4 + 4))).save(f'{out}/art/{g}_{i}.png', optimize=True)
json.dump(meta, open(f'{out}/data/atlas.json', 'w'), separators=(',', ':'))
base = json.load(open(f'{src}/data_pt.json'))
for l in ('pt', 'en', 'es'):
    json.dump(json.load(open(f'{src}/data_{l}.json'))['lang'] | {'server': json.load(open(f'{src}/data_{l}.json'))['server'], 'villages': {k: [[i, o['text']] for i, o in enumerate(v['ops']) if o['t'] == 'text'] for k, v in json.load(open(f'{src}/data_{l}.json'))['villages'].items()}, 'stalls': json.load(open(f'{src}/data_{l}.json'))['villages']['hall']['stalls']}, open(f'{out}/data/lang_{l}.json', 'w'), ensure_ascii=False, separators=(',', ':'))
json.dump({k: base[k] for k in ('zones', 'villages', 'art')}, open(f'{out}/data/mundo.json', 'w'), ensure_ascii=False, separators=(',', ':'))
json.dump(base['dict'], open(f'{out}/data/dic.json', 'w'), ensure_ascii=False, separators=(',', ':'))
os.makedirs(f'{out}/art/ico', exist_ok=True)
for n, p in base['icons'].items():
    open(f'{out}/art/ico/{n}.svg', 'w').write(f'<svg xmlns="http://www.w3.org/2000/svg" width="96" height="96" viewBox="0 0 24 24" fill="none" stroke="#fff" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round">{p}</svg>')
print(len(meta), {g: len(v) for g, v in groups.items()})
