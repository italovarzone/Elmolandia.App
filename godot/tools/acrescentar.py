"""Acrescenta ao app o que a versão web ganhou (fases, monstros, equipamentos, vilas, desenhos),
sem mexer no que já estava aqui: o app tem textos e desenhos próprios nas fases antigas.
uso: python3 tools/acrescentar.py <pasta com png/, dims.json e data_*.json>   (na pasta godot)"""
import glob, json, os, sys
import numpy as np
from PIL import Image
from epx import epx

src = sys.argv[1]
dims = json.load(open(f'{src}/dims.json'))
atlas = json.load(open('data/atlas.json'))
strips = json.load(open('data/faixas.json'))
LAYER = ('nuvens_', 'longe_', 'meio_', 'perto_', 'nevoa_', 'teto_')
GROUND = ('chao_', 'plat_')
SKIP = {'ceu', 'nuvens', 'colinas', 'arvores', 'gruta_ceu', 'estalactites', 'rochas', 'grama', 'terra', 'pedra', 'pedra_fundo', 'tabua'}


def solo(k, im):
    im.save(f'art/solo/{k}.png', optimize=True)
    atlas[k] = ['solo', 0, 0, im.width, im.height]


groups = {}
for f in sorted(glob.glob(f'{src}/png/*.png')):
    k = os.path.basename(f)[:-4]
    if k in atlas or k in SKIP or k.startswith(('heroi_', 'braco_', 'icone_', 'hs_', 'ico_', 'item_eq_')): continue
    im = Image.open(f).convert('RGBA')
    if k not in dims: im = Image.fromarray(epx(np.array(im)))
    if k.startswith(LAYER):
        im = im.resize(dims[k], Image.BOX)
        box = im.getchannel('A').getbbox()
        strips[k] = [max(0, box[1] - 1), min(im.height, box[3] + 1)]
        solo(k, im)
    elif k.startswith(GROUND): solo(k, im.resize([round(v * 2 / 3) for v in dims[k]], Image.NEAREST))
    elif k.startswith('ceu_') or k.endswith('_rua'): solo(k, im)
    else:
        if k.startswith('sol_'): im = im.resize(dims[k], Image.BOX)
        g = k.split('_')[0] if k[0] == 'v' and k[1:2].isdigit() else 'longe'
        groups.setdefault(g, []).append((k, im))

for g, items in groups.items():
    items.sort(key=lambda t: (-t[1].height, -t[1].width))
    size = 2048 if g == 'longe' else 1024
    pages, x, y, row = [Image.new('RGBA', (size, size))], 0, 0, 0
    for k, im in items:
        w, h = im.width + 4, im.height + 4
        if x + w > size: x, y, row = 0, y + row, 0
        if y + h > size:
            pages.append(Image.new('RGBA', (size, size))); x = y = row = 0
        pages[-1].paste(im, (x + 2, y + 2))
        atlas[k] = [f'{g}_{len(pages) - 1}', x + 2, y + 2, im.width, im.height]
        x += w; row = max(row, h)
    for i, p in enumerate(pages):
        p.crop((0, 0, size, min(size, (p.getbbox()[3] + 3) // 4 * 4 + 4))).save(f'art/{g}_{i}.png', optimize=True)


def dump(p, d):
    json.dump(d, open(p, 'w'), ensure_ascii=False, separators=(',', ':'))


def critters(ops):
    """Os bichos da vila andam com o relógio do app: a imagem e o passo dela viram um só pedido."""
    for i, o in enumerate(ops):
        if o['t'] != 'image' or not o.get('key', '').startswith('v_bicho_'): continue
        j = next(n for n, t in enumerate(ops) if t['t'] == 'tween' and t['i'] == i)
        t = ops[j]
        ops[i] = {'t': 'critter', 'theme': o['key'][8:-2], 'y': o['y'], 'from': o['x'], 'to': t['x'], 'speed': round(abs(t['x'] - o['x']) / t['duration'] * 1000)}
        ops[j] = {'t': 'nada'}
    return ops


dump('data/atlas.json', atlas)
dump('data/faixas.json', strips)
web = {l: json.load(open(f'{src}/data_{l}.json')) for l in ('pt', 'en', 'es')}
base = web['pt']
world = json.load(open('data/mundo.json'))
for k, z in base['zones'].items():
    if k in world['zones']: world['zones'][k]['dest'] = z.get('dest', world['zones'][k].get('dest'))
    else: world['zones'][k] = z
    if world['zones'][k].get('dest') is None: world['zones'][k].pop('dest', None)
for k, v in base['villages'].items():
    if k not in world['villages']:
        critters(v['ops']); world['villages'][k] = v
for k, v in base['art']['themes'].items(): world['art']['themes'].setdefault(k, v)
world['lifeGrowth'] = base['lifeGrowth']
dump('data/mundo.json', world)
for l, w in web.items():
    p = f'data/lang_{l}.json'
    d, n = json.load(open(p)), w['lang']
    for part in ('names', 'monsters', 'archetypes', 'items', 'gear'):
        for k, v in n[part].items(): d[part].setdefault(k, v)
    for k, m in d['monsters'].items(): m['drops'] = n['monsters'][k]['drops']
    d['phases'] += n['phases'][len(d['phases']):]
    for c in d['kits']: d['kits'][c] += n['kits'][c][len(d['kits'][c]):]
    for k, v in w['villages'].items():
        d['villages'].setdefault(k, [[i, o['text']] for i, o in enumerate(v['ops']) if o['t'] == 'text'])
    known = {x['src'] for x in d['server']}
    d['server'] += [x for x in w['server'] if x['src'] not in known]
    dump(p, d)
dic = json.load(open('data/dic.json'))
for l in dic:
    for k, v in base['dict'][l].items(): dic[l].setdefault(k, v)
dump('data/dic.json', dic)
print(len(atlas), {g: len(v) for g, v in groups.items()})
