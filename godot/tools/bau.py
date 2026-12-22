"""Desenha art/bau.png: o baú das recompensas, fechado e aberto (dois quadros de 32x30 pixels, ampliados 6x)."""
from PIL import Image, ImageDraw
K, W, H = 6, 32, 30
O, D, M, L, G, Y, B = '#2a160c', '#6b3a18', '#8f5123', '#b46c30', '#d99a26', '#ffe07a', '#140a06'
im = Image.new('RGBA', (W * 2, H), (0, 0, 0, 0)); d = ImageDraw.Draw(im)

def body(x):
    d.rectangle((x + 2, 15, x + 29, 28), fill=O); d.rectangle((x + 3, 16, x + 28, 27), fill=M)
    for y in (19, 23): d.line((x + 3, y, x + 28, y), fill=D)
    d.line((x + 3, 16, x + 28, 16), fill=L); d.rectangle((x + 3, 26, x + 28, 27), fill=D)
    for a in (5, 23): d.rectangle((x + a, 15, x + a + 3, 28), fill=G); d.line((x + a, 15, x + a, 28), fill=Y)

body(0)
d.rounded_rectangle((2, 4, 29, 15), 5, fill=O); d.rounded_rectangle((3, 5, 28, 14), 4, fill=L)
d.rectangle((3, 11, 28, 14), fill=M); d.line((6, 6, 25, 6), fill='#d08a48')
for a in (5, 23): d.rectangle((a, 5, a + 3, 15), fill=G); d.line((a, 5, a, 15), fill=Y)
d.rectangle((2, 14, 29, 15), fill=O)
d.rectangle((13, 12, 18, 19), fill=O); d.rectangle((14, 13, 17, 18), fill=G); d.line((14, 13, 14, 18), fill=Y); d.rectangle((15, 15, 16, 16), fill=O)

x = W
d.rounded_rectangle((x + 2, 0, x + 29, 12), 4, fill=O); d.rounded_rectangle((x + 3, 1, x + 28, 11), 3, fill=D)
d.rectangle((x + 5, 4, x + 26, 12), fill=B)
for a in (5, 23): d.rectangle((x + a, 1, x + a + 3, 3), fill=G)
d.rectangle((x + 2, 11, x + 29, 16), fill=O); d.rectangle((x + 4, 12, x + 27, 15), fill='#ffb52e')
for a, y in ((5, 11), (9, 10), (13, 11), (16, 9), (20, 11), (24, 10)):
    d.ellipse((x + a, y, x + a + 3, y + 3), fill=Y, outline=G)
body(x); d.rectangle((x + 14, 16, x + 17, 19), fill=G); d.line((x + 14, 16, x + 14, 19), fill=Y)
im.resize((W * 2 * K, H * K), Image.NEAREST).save('art/bau.png')
