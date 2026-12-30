"""Paints the deep-space art: three nebula plates, three planet surfaces and a cloud tile.

python tools/gen_space.py      (numpy, scipy, Pillow)   -> assets/campaign/space/
"""
from pathlib import Path
import numpy as np
from scipy.ndimage import map_coordinates, gaussian_filter
from PIL import Image

OUT = Path(__file__).resolve().parents[1] / 'assets/campaign/space'
OUT.mkdir(parents=True, exist_ok=True)
W, H = 2048, 1184


def noise(shape, cells, rng, wrap=False):
    """Smooth value noise; `wrap` makes it tile."""
    gy, gx = max(2, int(cells)), max(2, int(cells * shape[1] / shape[0]))
    g = rng.random((gy, gx))
    y = np.linspace(0, gy, shape[0], endpoint=False); x = np.linspace(0, gx, shape[1], endpoint=False)
    yy, xx = np.meshgrid(y, x, indexing='ij')
    return map_coordinates(g, [yy, xx], order=3, mode='grid-wrap')


def fbm(shape, cells, octaves, rng, gain=.52, ridged=False, wrap=False):
    out = np.zeros(shape); amp = 1; tot = 0
    for _ in range(octaves):
        n = noise(shape, cells, rng, wrap)
        if ridged: n = 1 - np.abs(n * 2 - 1); n = n * n
        out += n * amp; tot += amp; amp *= gain; cells *= 2.03 if not wrap else 2
    return out / tot


def warp(img, dx, dy, k):
    yy, xx = np.meshgrid(np.arange(img.shape[0]), np.arange(img.shape[1]), indexing='ij')
    return map_coordinates(img, [yy + (dy - .5) * k, xx + (dx - .5) * k], order=1, mode='grid-wrap')


def smooth(a, lo, hi): t = np.clip((a - lo) / (hi - lo), 0, 1); return t * t * (3 - 2 * t)


def star_colour(t):
    """Black-body-ish tint for a temperature in 0..1 (cool to hot)."""
    stops = np.array([[1, .62, .38], [1, .82, .62], [1, .95, .88], [.86, .92, 1], [.66, .78, 1]])
    x = t * 4; i = np.clip(x.astype(int), 0, 3); f = (x - i)[:, None]
    return stops[i] * (1 - f) + stops[i + 1] * f


def stars(rng, density, count):
    """Real skies: many faint stars, very few bright ones, gathered where the dust is thin."""
    img = np.zeros((H, W, 3))
    y, x = rng.random(count * 4) * (H - 9) + 4, rng.random(count * 4) * (W - 9) + 4
    keep = rng.random(count * 4) < density[y.astype(int), x.astype(int)]
    y, x = y[keep][:count], x[keep][:count]
    mag = rng.pareto(1.55, len(y)) * .075 + .035
    col = star_colour(np.clip(rng.normal(.58, .24, len(y)), 0, .999))
    for py, px, m, c in zip(y, x, mag, col):
        m = min(m, 2.4); r = .52 + min(m, 1.6) * .42; k = int(r * 3 + 2)
        iy, ix = int(py), int(px); ys = np.arange(iy - k, iy + k + 1); xs = np.arange(ix - k, ix + k + 1)
        ys = ys[(ys >= 0) & (ys < H)]; xs = xs[(xs >= 0) & (xs < W)]
        d2 = (ys[:, None] - py) ** 2 + (xs[None] - px) ** 2
        g = np.exp(-d2 / (2 * r * r)) * min(m * 1.5, 1.35) + np.exp(-np.sqrt(d2) / (r * 1.7)) * m * .10
        img[ys[0]:ys[-1] + 1, xs[0]:xs[-1] + 1] += g[..., None] * c
    return img


def plate(index, seed, low, high, hot, amount, centre):
    rng = np.random.default_rng(seed); shape = (H, W)
    ax, ay = fbm(shape, 2.4, 5, rng), fbm(shape, 2.4, 5, rng)
    gas = warp(fbm(shape, 2.2, 8, rng, .56), ax, ay, 520)
    veil = warp(fbm(shape, 3.2, 8, rng, .58, ridged=True), ay, ax, 420)
    dust = warp(fbm(shape, 3.0, 8, rng, .58), ax[::-1], ay, 460)
    yy, xx = np.meshgrid(np.linspace(-1, 1, H), np.linspace(-1.73, 1.73, W), indexing='ij')
    # A diagonal river of gas keeps the flight lane itself calm and dark.
    a = centre[2]; u = (xx - centre[0]) * np.cos(a) + (yy - centre[1]) * np.sin(a); v = -(xx - centre[0]) * np.sin(a) + (yy - centre[1]) * np.cos(a)
    river = np.exp(-(v + (ax - .5) * 1.5) ** 2 / .20) * (.55 + .45 * np.cos(u * 1.1) ** 2)
    body = smooth(gas, .40, .74) * (.18 + river)
    fil = smooth(veil, .34, .72) ** 1.6 * body
    dark = smooth(dust, .46, .66)
    trans = 1 - .86 * dark * np.clip(river * 1.3, .15, 1)
    img = np.zeros((H, W, 3))
    img += np.array(low) * (.30 + .9 * smooth(gas, .25, .8))[..., None] * .55
    img += np.array(high) * body[..., None] * 1.0
    img += np.array(hot) * (fil * smooth(body, .20, .75))[..., None] * 1.5
    core = np.exp(-((u) ** 2 / .22 + (v) ** 2 / .06)) * smooth(gas, .35, .7)
    img += np.array(hot) * core[..., None] * .55
    img *= trans[..., None]
    # dust edges catch light from the glowing side
    gy, gx = np.gradient(gaussian_filter(dust, 3)); rim = np.clip((gx * .7 + gy * .7) * 46, 0, 1) * smooth(body, .12, .5)
    img += np.array(hot) * rim[..., None] * .20
    img = img * amount
    dens = np.clip(.22 + .75 * river + .25 * gas, 0, 1) * (1 - .85 * dark)
    img += stars(rng, dens, 5200) * .62
    img = 1 - np.exp(-img * 1.25)
    img = np.clip(img, 0, 1) ** (1 / 2.2)
    img += rng.random(img.shape[:2])[..., None] / 255 - .5 / 255     # dither the 8-bit steps
    Image.fromarray((np.clip(img, 0, 1) * 255 + .5).astype(np.uint8)).save(OUT / f'sky-{index}.png', optimize=True)


def sphere_noise(rng, cells, octaves, gain=.55, ridged=False, w=1024, h=512, stretch=(1, 1, 1)):
    """Noise sampled on a sphere, so the equirectangular map has no seam or pinched poles."""
    lat = (np.arange(h) + .5) / h * np.pi; lon = np.arange(w) / w * 2 * np.pi
    la, lo = np.meshgrid(lat, lon, indexing='ij')
    p = np.stack([np.sin(la) * np.cos(lo) * stretch[0], np.cos(la) * stretch[1], np.sin(la) * np.sin(lo) * stretch[2]])
    out = np.zeros((h, w)); amp = 1; tot = 0
    for o in range(octaves):
        n = 24; g = rng.random((n, n, n)); q = (p * cells + rng.random(3)[:, None, None] * 9) % n
        v = map_coordinates(g, q.reshape(3, -1), order=1 if o > 3 else 3, mode='grid-wrap').reshape(h, w)
        if ridged: v = 1 - np.abs(v * 2 - 1)
        out += v * amp; tot += amp; amp *= gain; cells *= 2.07
    return out / tot


def ramp(t, stops):
    xs = [s[0] for s in stops]; return np.stack([np.interp(t, xs, [s[1][c] for s in stops]) for c in range(3)], -1)


def save_planet(name, rgb, alpha):
    """RGB = surface, A = relief for the terminator (or night-side glow for the molten world)."""
    a = np.dstack([np.clip(rgb, 0, 1), np.clip(alpha, 0, 1)])
    Image.fromarray((a * 255).astype(np.uint8), 'RGBA').save(OUT / name, optimize=True)


def planets():
    rng = np.random.default_rng(11)          # shattered moon: cratered, cold, grey-blue
    h = sphere_noise(rng, 2.0, 8, .55); r = sphere_noise(rng, 3.0, 7, .55, True)
    lat = (np.arange(512) + .5) / 512 * np.pi; lon = np.arange(1024) / 1024 * 2 * np.pi
    la, lo = np.meshgrid(lat, lon, indexing='ij'); P = np.stack([np.sin(la) * np.cos(lo), np.cos(la), np.sin(la) * np.sin(lo)], -1)
    relief = h * .75 + r * .25
    for _ in range(520):
        c = rng.normal(size=3); c /= np.linalg.norm(c); s = min(.30, .012 + rng.pareto(1.9) * .014)
        d = np.arccos(np.clip(P @ c, -1, 1)) / s; m = d < 1.7
        relief[m] += (np.where(d[m] < 1, (d[m] ** 2 - 1) * .11, 0) + np.exp(-((d[m] - 1) / .16) ** 2) * .07) * min(1, s * 14)
    t = np.clip((relief - relief.mean()) * 1.7 + .5, 0, 1)
    save_planet('planet-0.png', ramp(t, [(0, (.10, .12, .15)), (.45, (.26, .28, .31)), (.7, (.40, .40, .40)), (1, (.62, .60, .57))]), t)
    rng = np.random.default_rng(23)          # storm giant: sheared bands and vortices
    turb = sphere_noise(rng, 2.6, 7, .58, stretch=(1, 2.6, 1)); fine = sphere_noise(rng, 5, 7, .6, stretch=(1, 4.5, 1))
    y = np.cos(la); b = y + (turb - .5) * .20 + (fine - .5) * .07
    for _ in range(9):
        c = rng.normal(size=3); c[1] *= .45; c /= np.linalg.norm(c); s = .04 + rng.random() * .10
        dx = ((np.arctan2(P[..., 2], P[..., 0]) - np.arctan2(c[2], c[0]) + np.pi) % (2 * np.pi) - np.pi) * .55; dy = y - c[1]
        d = np.sqrt(dx ** 2 + (dy * 1.7) ** 2) / s; b += np.exp(-d * d) * .13 * np.cos(d * 2.4)
    band = .5 + .5 * np.sin(b * 17 + np.sin(b * 41) * .7); band2 = .5 + .5 * np.sin(b * 63 + 1.3)
    t = np.clip(band * .62 + band2 * .16 + fine * .30 - .04, 0, 1)
    save_planet('planet-1.png', ramp(t, [(0, (.13, .11, .20)), (.35, (.27, .23, .36)), (.6, (.46, .38, .48)), (.82, (.66, .56, .58)), (1, (.84, .77, .72))]), t)
    rng = np.random.default_rng(37)          # molten world: black crust split by glowing rifts
    crust = sphere_noise(rng, 2.4, 8, .56); wx = sphere_noise(rng, 2.0, 5)
    rift = 1 - np.abs(sphere_noise(rng, 3.4, 6, .52) * 2 - 1 + (wx - .5) * .35) * 6.5
    hot = np.clip(rift, 0, 1) ** 2.2 * smooth(crust, .30, .62) + smooth(1 - crust, .60, .74) * .85
    save_planet('planet-2.png', ramp(crust, [(.25, (.05, .035, .035)), (.55, (.17, .11, .095)), (.8, (.33, .22, .17))]), np.clip(hot, 0, 1))


def cloud_tile():
    rng = np.random.default_rng(5); n = 512
    a = fbm((n, n), 4, 7, rng, .55, wrap=True); b = fbm((n, n), 4, 4, rng, .5, wrap=True); c = fbm((n, n), 4, 4, rng, .5, wrap=True)
    t = smooth(warp(a, b, c, 110), .42, .78)
    Image.fromarray((t * 255).astype(np.uint8)).save(OUT / 'cloud.png', optimize=True)


def rock_normal():
    rng = np.random.default_rng(8); n = 256
    h = fbm((n, n), 5, 6, rng, .62, wrap=True) + .5 * fbm((n, n), 9, 4, rng, .5, True, True)
    gx = np.roll(h, -1, 1) - np.roll(h, 1, 1); gy = np.roll(h, -1, 0) - np.roll(h, 1, 0)
    v = np.dstack([-gx * 14, gy * 14, np.ones((n, n))]); v /= np.linalg.norm(v, axis=2, keepdims=True)
    Image.fromarray(((v * .5 + .5) * 255).astype(np.uint8)).save(OUT / 'rock_normal.png', optimize=True)


if __name__ == '__main__':
    rock_normal()
    plate(0, 101, (.006, .014, .034), (.030, .085, .150), (.17, .30, .40), .80, (.55, -.25, -.55))
    plate(1, 204, (.010, .010, .040), (.085, .045, .200), (.34, .20, .52), .78, (-.65, .10, .60))
    plate(2, 309, (.020, .009, .012), (.170, .050, .032), (.60, .24, .10), .74, (.45, .15, -.35))
    planets(); cloud_tile()
