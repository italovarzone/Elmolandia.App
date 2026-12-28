"""Monta art/mapa_<região>.webp: a paisagem do mapa ilustrado, dos cartões de missão e da tela do herói.
Usa as camadas do cenário do jogo em cima e um chão com enfeites embaixo, por onde passa a trilha.
uso: python3 tools/mapa.py [regiões]   (sem nada, faz todas)"""
import json, math, random, sys
from PIL import Image, ImageDraw
W, H, SKY = 912, 624, 270  # 570x390 no jogo, com 1,6x de definição
A = json.load(open('data/atlas.json'))
GROUND = {'campos': '#6fbd5e', 'floresta': '#3a6b45', 'pantano': '#5c6a43', 'gruta': '#352a57', 'deserto': '#e6b473', 'neve': '#e3ecf8', 'vulcao': '#3a1c17',
          'ceu': '#dfeefb', 'mar': '#2c6f86', 'doces': '#f6bcd0', 'relogio': '#8a6440', 'noite': '#3d3357', 'lua': '#8b8f9f', 'jurassico': '#4f8a3a', 'sombra': '#2b1d3d', 'divino': '#efe2bd'}
pages = {}

def deco(k):
    p, x, y, w, h = A[k][:5]
    if p == 'solo': return Image.open(f'art/solo/{k}.png').convert('RGBA')
    pages.setdefault(p, Image.open(f'art/{p}.png').convert('RGBA'))
    return pages[p].crop((x, y, x + w, y + h))

def shade(c, k):
    return tuple(max(0, min(255, round(v * k))) for v in c)

for n, (th, hexa) in enumerate(GROUND.items()):
    if len(sys.argv) > 1 and th not in sys.argv[1:]: continue
    rnd = random.Random(n + 3)
    im = Image.open(f'art/solo/ceu_{th}.png').convert('RGB').resize((W, SKY + 90)).convert('RGBA')
    full = Image.new('RGBA', (W, H)); full.paste(im, (0, 0)); im = full
    layers = ['nuvens', 'longe', 'meio'] + (['perto'] if th == 'floresta' else [])
    for l in layers:
        try: s = Image.open(f'art/solo/{l}_{th}.png').convert('RGBA')
        except FileNotFoundError: continue
        k = W / s.width * (1.0 if l == 'nuvens' else 1.15)
        s = s.resize((round(s.width * k), round(s.height * k)), Image.LANCZOS)
        im.alpha_composite(s.crop((0, 0, W, s.height)), (0, 0 if l == 'nuvens' else SKY - s.height + 24))
    base = tuple(int(hexa[i:i + 2], 16) for i in (1, 3, 5))
    d = ImageDraw.Draw(im)
    # faixas onduladas, mais escuras perto de quem olha; as bordas têm a mesma altura para emendar
    for i in range(6):
        y0 = SKY - 8 + i * 62
        pts = [(x, y0 + 13 * math.sin(2 * math.pi * x / W * (1 + i % 3) + i * 1.7)) for x in range(0, W + 1, 6)]
        d.polygon(pts + [(W, H), (0, H)], fill=shade(base, 1.06 - i * 0.055) + (255,))
    names = sorted(k for k in A if k.startswith('deco_' + th + '_'))
    spots = sorted((rnd.uniform(SKY + 26, H - 6), rnd.uniform(20, W - 20), rnd.choice(names)) for _ in range(26))
    for y, x, k in spots:
        s = deco(k); z = 0.55 + 0.5 * (y - SKY) / (H - SKY)
        if s.height > 130: z *= 0.6
        s = s.resize((max(1, round(s.width * z)), max(1, round(s.height * z))), Image.LANCZOS)
        im.alpha_composite(s, (max(0, min(W - s.width, round(x - s.width / 2))), max(0, min(H - s.height, round(y - s.height)))))
    im.convert('RGB').save(f'art/mapa_{th}.webp', quality=88, method=6)
