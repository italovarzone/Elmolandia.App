"""Desenha art/controles.png: discos, analógico, setas e cadeado dos botões de toque.
Tudo numa folha só, para a placa de vídeo desenhar a interface em poucas chamadas."""
import math, os
from PIL import Image, ImageDraw
K = 4  # desenha 4x maior e reduz: bordas lisas
W, H = 512, 512
sheet = Image.new('RGBA', (W, H))

def cell(w, h, fn, x, y):
    im = Image.new('RGBA', (w * K, h * K))
    fn(im)
    # reduz com alfa pré-multiplicado para não criar borda escura
    sheet.paste(im.convert('RGBa').resize((w, h), Image.LANCZOS).convert('RGBA'), (x, y))

def disc(im, cx, cy, r, c):
    l = Image.new('RGBA', im.size)
    ImageDraw.Draw(l).ellipse([(cx - r) * K, (cy - r) * K, (cx + r) * K, (cy + r) * K], fill=c)
    im.alpha_composite(l)

def ring(im, cx, cy, r, w, c):
    l = Image.new('RGBA', im.size)
    ImageDraw.Draw(l).ellipse([(cx - r) * K, (cy - r) * K, (cx + r) * K, (cy + r) * K], outline=c, width=round(w * K))
    im.alpha_composite(l)

def line(im, pts, w, c):
    l = Image.new('RGBA', im.size)
    d = ImageDraw.Draw(l)
    q = [(x * K, y * K) for x, y in pts]
    d.line(q, fill=c, width=round(w * K), joint='curve')
    for x, y in (q[0], q[-1]): d.ellipse([x - w * K / 2, y - w * K / 2, x + w * K / 2, y + w * K / 2], fill=c)
    im.alpha_composite(l)

g = lambda v, a=255: (v, v, v, a)
# botão: raio 112 no centro (128,124); tons de cinza, a cor entra na hora de desenhar
def button(im):
    disc(im, 128, 132, 114, (0, 0, 0, 90))
    disc(im, 128, 124, 112, g(112))
    disc(im, 128, 124, 106, g(218))
    disc(im, 128, 108, 89, g(242))
    ring(im, 128, 124, 111, 4, g(255, 80))
cell(256, 256, button, 0, 0)
# base do analógico: raio 66 lógico = 126 px
def base(im):
    disc(im, 128, 128, 126, (13, 8, 26, 77))
    ring(im, 128, 128, 125, 5, g(255, 95))
    r = 126 * 58 / 66
    for k in range(4):
        a = k * math.pi / 2
        d, n = (math.cos(a), math.sin(a)), (-math.sin(a), math.cos(a))
        p = lambda f, s: (128 + d[0] * f + n[0] * s, 128 + d[1] * f + n[1] * s)
        line(im, [p(r - 11, 11), p(r, 0), p(r - 11, -11)], 5, g(255, 105))
cell(256, 256, base, 256, 0)
def knob(im):
    disc(im, 64, 68, 54, (0, 0, 0, 77))
    disc(im, 64, 62, 54, (131, 88, 38, 235))
    disc(im, 64, 62, 48, (201, 135, 58, 240))
    disc(im, 64, 54, 36, (255, 233, 163, 90))
cell(128, 128, knob, 0, 256)
cell(128, 128, lambda im: disc(im, 64, 64, 62, g(255)), 128, 256)  # disco liso
def chev(im, dx, dy):
    k = 37
    n = (-dy, dx)
    for i in range(2):
        t = (64 + dx * k * (1.05 - i * .95), 64 + dy * k * (1.05 - i * .95))
        line(im, [(t[0] - dx * k * .8 + n[0] * k, t[1] - dy * k * .8 + n[1] * k), t, (t[0] - dx * k * .8 - n[0] * k, t[1] - dy * k * .8 - n[1] * k)], 14, g(255))
cell(128, 128, lambda im: chev(im, 0, -1), 256, 256)
cell(128, 128, lambda im: chev(im, 1, 0), 384, 256)
def lock(im):
    disc(im, 32, 32, 30, (26, 20, 31, 242))
    l = Image.new('RGBA', im.size)
    d = ImageDraw.Draw(l)
    d.arc([21 * K, 14 * K, 43 * K, 38 * K], 180, 360, fill=(255, 211, 77, 255), width=5 * K)
    d.rounded_rectangle([18 * K, 27 * K, 46 * K, 47 * K], 3 * K, fill=(255, 211, 77, 255))
    im.alpha_composite(l)
cell(64, 64, lock, 0, 384)
sheet.paste((255, 255, 255, 255), (72, 392, 88, 408))  # ponto cheio, para retângulos
cell(256, 128, lambda im: None, 128, 384)
def halo(im): ring(im, 64, 64, 60, 5, g(255))
cell(128, 128, halo, 128, 384)
sheet.save(os.path.join(os.path.dirname(__file__), '..', 'art', 'controles.png'))
