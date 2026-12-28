"""Ampliação 2x que arredonda as diagonais, usada nas texturas e no herói."""
import numpy as np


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
