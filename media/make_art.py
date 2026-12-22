"""Draws every texture in Art/ (the window's look: battered iron, scarred hide and old blood).
Run it after changing something here:

    pip install pillow numpy
    python media/make_art.py

Things that get coloured in game are drawn in white and grey; the rest are painted. Sizes are
powers of two and files are 32-bit TGA, which every WoW client can load."""
import math
import os

import numpy as np
from PIL import Image, ImageDraw

OUT = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "Art")
rng = np.random.default_rng(1066)

IRON, RUST = (74, 71, 70), (104, 54, 30)
BONE = (206, 190, 158)
WOOD = (86, 56, 34)
BLOOD, BLOOD_WET = (84, 9, 8), (142, 18, 14)
INK = (7, 5, 5)


# --- Tools ---------------------------------------------------------------------------------

def smooth(x, lo=0.0, hi=1.0):
    x = np.clip((x - lo) / (hi - lo), 0, 1)
    return x * x * (3 - 2 * x)


def blur(a, sigma):
    """Gaussian blur, with the edges carried outwards."""
    pad = int(sigma * 3) + 1
    p = np.pad(a, pad, mode="edge")
    fy = np.fft.fftfreq(p.shape[0])[:, None]
    fx = np.fft.rfftfreq(p.shape[1])[None]
    out = np.fft.irfft2(np.fft.rfft2(p) * np.exp(-2 * (math.pi * sigma) ** 2 * (fx ** 2 + fy ** 2)), p.shape)
    return out[pad:-pad, pad:-pad]


def noise(shape, cell, octaves=4, fall=0.55):
    """Cloudy noise, 0..1 with 0.5 in the middle. cell is the size of the biggest blobs, in
    pixels: a number, or (y, x) for stretched ones."""
    cy, cx = cell if isinstance(cell, tuple) else (cell, cell)
    out, total, weight = np.zeros(shape), 0, 1.0
    for _ in range(octaves):
        grid = rng.random((max(2, int(shape[0] / cy) + 2), max(2, int(shape[1] / cx) + 2))).astype("float32")
        out += np.asarray(Image.fromarray(grid, "F").resize((shape[1], shape[0]), Image.BICUBIC)) * weight
        total, weight, cy, cx = total + weight, weight * fall, max(1, cy / 2), max(1, cx / 2)
    return np.clip(out / total, 0, 1)


def draw(shape, fn, ss=4):
    """A 0..1 mask of whatever fn(draw, scale) paints, smoothed."""
    h, w = shape
    img = Image.new("L", (w * ss, h * ss), 0)
    fn(ImageDraw.Draw(img), ss)
    return np.asarray(img.resize((w, h), Image.LANCZOS), float) / 255


def P(points, s):
    return [(x * s, y * s) for x, y in points]


def warp(a, amount, cell):
    """Pushes the picture around a little, so straight edges come out hand-made."""
    h, w = a.shape
    yy, xx = np.mgrid[0:h, 0:w].astype(float)
    y = np.clip(yy + (noise(a.shape, cell) - 0.5) * 4 * amount, 0, h - 1.001)
    x = np.clip(xx + (noise(a.shape, cell) - 0.5) * 4 * amount, 0, w - 1.001)
    y0, x0 = y.astype(int), x.astype(int)
    fy, fx = y - y0, x - x0
    return ((a[y0, x0] * (1 - fx) + a[y0, x0 + 1] * fx) * (1 - fy)
            + (a[y0 + 1, x0] * (1 - fx) + a[y0 + 1, x0 + 1] * fx) * fy)


def rough(mask, amount=1.5, cell=10, chips=0.5):
    """Hand-cut: wobbly edges with bits broken off them."""
    m = warp(mask, amount, cell)
    near_edge = 1 - smooth(np.abs(blur(m, amount * 1.6) - 0.5), 0.1, 0.48)
    broken = smooth(noise(m.shape, cell * 0.7, 3), 0.62, 0.68) * near_edge * chips * 2
    return np.clip(m - broken, 0, 1)


def light(height, strength=6.0, gloss=18):
    """Lights a height map from the top left: (how lit, how shiny)."""
    gy, gx = np.gradient(height * strength)
    n = 1 / np.sqrt(gx ** 2 + gy ** 2 + 1)
    lx, ly, lz = -0.5, -0.62, 0.6
    lit = (-gx * lx - gy * ly + lz) * n
    hx, hy, hz = lx, ly, lz + 1
    k = math.sqrt(hx * hx + hy * hy + hz * hz)
    return np.clip(lit, 0, 1.6), np.clip((-gx * hx - gy * hy + hz) * n / k, 0, 1) ** gloss


def rgb(color):
    return np.array(color, float)[None, None]


def mix(a, b, t):
    return a * (1 - t[..., None]) + b * t[..., None]


def over(img, color, alpha):
    """Paints color (a tuple or an image) over an (rgb, alpha) picture."""
    base, a = img
    color = rgb(color) if isinstance(color, tuple) else color
    out = alpha + a * (1 - alpha)
    mixed = (color * alpha[..., None] + base * (a * (1 - alpha))[..., None]) / np.maximum(out, 1e-6)[..., None]
    return mixed, out


def blank(shape):
    return np.zeros(shape + (3,)), np.zeros(shape)


def save(img, name, size=None):
    color, alpha = img
    data = np.dstack([np.clip(color, 0, 255), np.clip(alpha, 0, 1) * 255]) + 0.5
    pic = Image.fromarray(np.clip(data, 0, 255).astype("uint8"), "RGBA")
    if size:
        pic = pic.resize(size, Image.LANCZOS)
    os.makedirs(OUT, exist_ok=True)
    pic.save(os.path.join(OUT, name + ".tga"), compression="tga_rle")


def white(alpha, shade=None):
    shade = np.ones(alpha.shape) if shade is None else shade
    return np.dstack([shade * 255] * 3), alpha


# --- Materials -------------------------------------------------------------------------------

def iron(height, color=IRON, rust=1.0):
    """Hammered, scratched and rusty metal with this height map."""
    shape = height.shape
    hammered = height + noise(shape, 26, 3) * 0.55 + noise(shape, 5, 2) * 0.10
    lit, shine = light(hammered, 7.0)
    out = rgb(color) * (0.30 + 0.95 * lit)[..., None] * (0.72 + 0.56 * noise(shape, 40))[..., None]
    out = out + rgb((190, 184, 176)) * (shine * 0.42)[..., None]
    patches = smooth(noise(shape, 34, 5), 0.52, 0.68) * 0.75 * rust
    return mix(out, rgb(RUST) * (0.25 + 0.85 * lit)[..., None], patches)


def scratches(shape, count, length, angle=None):
    """Thin nicks from blades, as a height map (negative)."""
    def fn(d, s):
        for _ in range(count):
            x, y = rng.random() * shape[1], rng.random() * shape[0]
            a = rng.random() * math.pi if angle is None else angle + rng.normal(0, 0.35)
            l = length * (0.4 + rng.random())
            d.line(P([(x, y), (x + math.cos(a) * l, y + math.sin(a) * l)], s), fill=int(90 + 160 * rng.random()), width=max(1, s // 2 + 1))
    return -draw(shape, fn)


def splatter(shape, cx, cy, size, drops=60, toward=None, spread=math.pi):
    """Blood: a ragged pool with drops thrown out of it."""
    def fn(d, s):
        steps = 46
        spikes = [size * (0.62 + 0.38 * rng.random() + (0.75 * rng.random() if rng.random() < 0.2 else 0)) for _ in range(steps)]
        d.polygon(P([(cx + math.cos(i / steps * math.tau) * r, cy + math.sin(i / steps * math.tau) * r)
                     for i, r in enumerate(spikes)], s), fill=255)
        for _ in range(drops):
            a = rng.random() * math.tau if toward is None else toward + rng.normal(0, spread / 3)
            far = size * (1.0 + rng.exponential(1.1))
            r = size * 0.16 * rng.random() ** 2.2 + size * 0.018
            x, y = cx + math.cos(a) * far, cy + math.sin(a) * far
            d.ellipse(((x - r) * s, (y - r) * s, (x + r) * s, (y + r) * s), fill=255)
            tail = r * (1 + 5 * rng.random())  # drops trail back to where they came from
            d.polygon(P([(x - math.sin(a) * r * 0.7, y + math.cos(a) * r * 0.7), (x + math.sin(a) * r * 0.7, y - math.cos(a) * r * 0.7),
                         (x - math.cos(a) * tail, y - math.sin(a) * tail)], s), fill=255)
    soft = blur(draw(shape, fn), max(0.6, size * 0.035))
    return smooth(soft, 0.36, 0.62)


# --- Window ------------------------------------------------------------------------------------

def slash(d, s, x, y, length, angle, width, bend=0.0):
    """One long cut, pointed at both ends."""
    left, right = [], []
    for i in range(25):
        t = i / 24
        a = angle + bend * (t - 0.5)
        px, py = x + math.cos(a) * length * (t - 0.5), y + math.sin(a) * length * (t - 0.5)
        w = width * math.sin(math.pi * t) ** 0.7 * (0.75 + 0.5 * rng.random()) / 2
        left.append((px - math.sin(a) * w, py + math.cos(a) * w))
        right.append((px + math.sin(a) * w, py - math.cos(a) * w))
    d.polygon(P(left + right[::-1], s), fill=255)


def background():
    """Scarred hide, stretched over the whole window (800 x 542)."""
    shape = h, w = 542, 800
    yy, xx = np.mgrid[0:h, 0:w].astype(float)
    pores = noise(shape, 5, 2)
    creases = np.abs(noise(shape, 46, 4) - 0.5) * 2

    def claws(d, s):
        for i in range(4):  # across the top right
            slash(d, s, 600 + i * 34, 62 + i * 9, 190 - abs(i - 1.4) * 34, 2.12, 7.5 - abs(i - 1.5) * 1.6, 0.35)
        for i in range(3):  # low on the left
            slash(d, s, 80 + i * 30, 462 + i * 6, 130 - i * 16, 0.95, 4.6, -0.3)

    cuts = warp(draw(shape, claws), 1.3, 9)
    height = pores * 0.5 + smooth(creases, 0, 0.16) * 0.5 - blur(cuts, 1.4) * 5.0 + scratches(shape, 60, 46) * 0.7
    lit, shine = light(height, 3.4, 24)
    hide = mix(rgb((38, 28, 24)), rgb((24, 19, 19)), noise(shape, 170, 4))
    img = hide * (0.42 + 0.86 * lit)[..., None] + rgb((120, 100, 84)) * (shine * 0.10)[..., None]
    img = mix(img, rgb((9, 5, 5)), smooth(blur(cuts, 0.8), 0.35, 0.8))

    pools = np.maximum.reduce([
        splatter(shape, 716, 40, 34, 90, 2.5, 2.4),
        splatter(shape, 776, 508, 58, 90, math.pi * 1.2, 1.9),
        splatter(shape, 18, 300, 22, 40, 0.1, 1.6) * 0.8,
    ])
    dried = pools * (0.55 + 0.45 * smooth(noise(shape, 22, 4), 0.25, 0.6))
    img = mix(img, rgb((62, 8, 8)) * (0.45 + 0.75 * lit)[..., None], dried * 0.78)
    # Quiet in the middle, where the text goes; darker towards the edges.
    edge = np.minimum(np.minimum(xx, w - xx), np.minimum(yy, h - yy))
    img = img * (0.42 + 0.58 * smooth(edge, 0, 70))[..., None]
    save((img, np.ones(shape)), "background", (512, 512))


def frame():
    """The window's rim: iron bands held by rivets, spiked plates on the corners. Drawn for one
    size: 840 x 582 on screen (the window plus 20 all round) in the top 710 rows of the file."""
    shape = h, w = 710, 1024
    k = 1024 / 840
    x0, y0, x1, y1 = 14 * k, 14 * k, 826 * k, 568 * k  # outside of the bands
    band = 17 * k

    def ring(d, s):
        d.rectangle((x0 * s, y0 * s, x1 * s, y1 * s), fill=255)
        d.rectangle(((x0 + band) * s, (y0 + band) * s, (x1 - band) * s, (y1 - band) * s), fill=0)

    def flips(points):
        for fx, fy in ((0, 0), (1, 0), (0, 1), (1, 1)):
            yield [(w - x if fx else x, h - y if fy else y) for x, y in points]

    plate = [(12, 12), (92, 14), (112, 26), (94, 46), (62, 44), (45, 62), (47, 94), (26, 112), (14, 92)]
    spikes = [[(26, 12), (1, 1), (12, 26)], [(66, 15), (80, 0), (90, 16)], [(15, 66), (0, 80), (16, 90)]]

    def corners(d, s):
        for shape_ in [plate] + spikes:
            for p in flips(shape_):
                d.polygon(P(p, s), fill=255)

    def straps(d, s):  # short plates over the joins in the bands
        for x in (0.36, 0.665):
            for y in (y0 - 3 * k, y1 - band - 3 * k):
                cx = x * w
                d.polygon(P([(cx - 25, y), (cx + 23, y + 2), (cx + 26, y + band + 6 * k), (cx - 23, y + band + 5 * k)], s), fill=255)
        for x in (x0 - 3 * k, x1 - band - 3 * k):
            cy = 0.5 * h
            d.polygon(P([(x, cy - 25), (x + band + 6 * k, cy - 22), (x + band + 5 * k, cy + 25), (x + 1, cy + 23)], s), fill=255)

    def nicks(d, s):  # where blades bit into the rim
        for _ in range(30):
            side, t, deep, wide = rng.integers(4), 0.13 + 0.74 * rng.random(), 5 + 9 * rng.random(), 2 + 4 * rng.random()
            lean = rng.normal(0, 7)
            if side < 2:
                x, y, q = t * w, (y0 - 3 if side == 0 else y1 + 3), (1 if side == 0 else -1)
                d.polygon(P([(x - wide, y), (x + wide, y), (x + lean, y + deep * q)], s), fill=255)
            else:
                y, x, q = t * h, (x0 - 3 if side == 2 else x1 + 3), (1 if side == 2 else -1)
                d.polygon(P([(x, y - wide), (x, y + wide), (x + deep * q, y + lean)], s), fill=255)

    cut = draw(shape, nicks)
    bands = np.clip(warp(draw(shape, ring), 1.5, 30) - cut, 0, 1)
    plates = np.clip(rough(draw(shape, corners), 1.3, 16, 0.35), 0, 1)
    joins = rough(draw(shape, straps), 1.3, 14, 0.35)
    solid = np.maximum.reduce([bands, plates, joins])

    rivets = []
    for x in np.linspace(0.17, 0.83, 9):
        rivets += [(x * w, y0 + band / 2, 5.0), (x * w, y1 - band / 2, 5.0)]
    for y in np.linspace(0.25, 0.75, 5):
        rivets += [(x0 + band / 2, y * h, 5.0), (x1 - band / 2, y * h, 5.0)]
    for p in flips([(33, 33), (78, 30), (30, 78)]):
        rivets += [(x, y, 7.5 if i == 0 else 5.6) for i, (x, y) in enumerate(p)]

    yy, xx = np.mgrid[0:h, 0:w].astype(float)
    dome, seat = np.zeros(shape), np.zeros(shape)
    for x, y, r in rivets:
        dist = np.hypot(xx - x, yy - y) / r
        dome = np.maximum(dome, np.sqrt(np.clip(1 - dist ** 2, 0, 1)) * r / 5)
        seat = np.maximum(seat, smooth(1.5 - dist, 0, 0.5) * smooth(dist, 0.7, 1.05))

    height = (blur(bands, 1.6) * 1.1 + blur(joins, 1.3) * 1.5 + blur(plates, 1.6) * 2.1 + dome * 2.4
              + scratches(shape, 420, 30) * 0.55)
    metal = iron(height)
    metal = metal * (1 - 0.62 * seat)[..., None]                                   # grime around the rivets
    metal = mix(metal, rgb((176, 170, 162)), blur(cut, 1.0) * solid * 0.55)         # bright, fresh cuts

    red = np.maximum.reduce([
        splatter(shape, w - 40, 30, 30, 50, 2.6, 2.2), splatter(shape, 30, h - 44, 24, 40, -1.1, 2.0),
        splatter(shape, 0.60 * w, y0 + 6, 17, 36), splatter(shape, w - 130, y1 - 4, 26, 40),
    ])
    lit, shine = light(height, 5.0, 30)
    gore = rgb(BLOOD) * (0.45 + 0.9 * lit)[..., None] + rgb((210, 90, 76)) * (shine * 0.35)[..., None]
    metal = mix(metal, gore, red * 0.88)

    img = blank(shape)
    img = over(img, INK, np.clip(blur(solid, 4.5) * 1.15, 0, 0.9))                 # shadow on the hide
    img = over(img, INK, smooth(blur(solid, 1.3), 0.12, 0.4))                       # dark outline
    img = over(img, metal, smooth(solid, 0.35, 0.75))
    full = np.zeros((1024, 1024, 3)), np.zeros((1024, 1024))
    full[0][:h], full[1][:h] = img[0], img[1]
    save(full, "frame")


# --- Parts that are coloured in game --------------------------------------------------------------

def tab():
    """A plate hanging off the bottom of the window: its lower edge is torn."""
    shape = h, w = 128, 512

    def fn(d, s):
        low = [(498, 92)]
        x = 480
        while x > 22:
            low.append((x, 104 + 17 * rng.random()))
            x -= 9 + 22 * rng.random()
        d.polygon(P([(7, -8), (505, -8), (501, 60)] + low + [(14, 94), (10, 58)], s), fill=255)

    m = rough(draw(shape, fn), 2.0, 22, 0.5)
    yy, xx = np.mgrid[0:h, 0:w].astype(float)
    height = blur(m, 2.6) * 2.2 + noise(shape, 30, 4) * 0.8 + scratches(shape, 46, 46, 0.6) * 0.8
    lit, shine = light(height, 5.0)
    shade = (0.30 + 0.62 * lit) * (0.74 + 0.5 * noise(shape, 60)) + shine * 0.16
    save(white(smooth(m, 0.3, 0.7), np.clip(shade, 0, 1)), "tab", (256, 64))
    # Its edge, bright where the metal is worn.
    rim = np.clip(smooth(m, 0.3, 0.7) - smooth(blur(m, 2.2), 0.62, 0.92), 0, 1) * (0.45 + 0.75 * noise(shape, 26))
    save(white(np.clip(rim, 0, 1)), "tab_edge", (256, 64))


def button():
    """A strip of beaten metal with a nail at each end. Stretched to the button's size."""
    shape = h, w = 128, 512

    def fn(d, s):
        top = [(x, 9 + 7 * rng.random()) for x in range(14, 500, 34)]
        low = [(x, 113 + 7 * rng.random()) for x in range(498, 12, -31)]
        d.polygon(P([(5, 30), (12, 12)] + top + [(502, 14), (507, 40), (503, 70), (508, 96), (499, 115)] + low + [(8, 108), (11, 74)], s), fill=255)

    m = rough(draw(shape, fn), 1.6, 18, 0.55)
    yy, xx = np.mgrid[0:h, 0:w].astype(float)
    dome = np.zeros(shape)
    for x in (27, w - 27):  # wide on the texture, round once it's squeezed
        dome = np.maximum(dome, np.sqrt(np.clip(1 - np.hypot((xx - x) / 9, (yy - h / 2) / 11) ** 2, 0, 1)))
    height = blur(m, 3.0) * 2.6 + noise(shape, 26, 4) * 0.6 + dome * 3.0 + scratches(shape, 30, 60, 0.5) * 0.8
    lit, shine = light(height, 4.6)
    shade = (0.34 + 0.66 * lit) * (0.80 + 0.36 * noise(shape, 70)) + shine * 0.2
    save(white(smooth(m, 0.3, 0.7), np.clip(shade, 0, 1)), "button", (256, 64))
    rim = np.clip(smooth(m, 0.3, 0.7) - smooth(blur(m, 3.0), 0.62, 0.95), 0, 1) * (0.5 + 0.7 * noise(shape, 26))
    save(white(np.clip(rim * 1.2, 0, 1)), "button_edge", (256, 64))


def plates():
    """Panels: a rough slab and its scored outline. The corners keep their size, the rest stretches."""
    shape = (256, 256)
    box = [(9, 26), (24, 9), (120, 5), (232, 10), (248, 24), (246, 130), (250, 230), (234, 247), (130, 250), (22, 246), (7, 232), (11, 120)]
    m = rough(draw(shape, lambda d, s: d.polygon(P(box, s), fill=255)), 2.2, 26, 0.6)
    save(white(smooth(m, 0.3, 0.7), 0.80 + 0.34 * noise(shape, 90, 5)), "plate", (128, 128))
    line = np.clip(smooth(m, 0.3, 0.7) - smooth(blur(m, 3.4), 0.70, 0.96), 0, 1)
    worn = 0.35 + 0.85 * smooth(noise(shape, 40, 4), 0.3, 0.62)
    save(white(np.clip(line * worn * 1.15, 0, 1)), "plate_edge", (128, 128))


def icon_frame():
    shape = h, w = 256, 256
    out = rough(draw(shape, lambda d, s: d.polygon(P([(8, 14), (22, 5), (236, 9), (249, 24), (246, 240), (230, 250), (16, 247), (6, 230)], s), fill=255)), 3.0, 34, 0.5)
    hole = draw(shape, lambda d, s: d.polygon(P([(35, 38), (222, 33), (219, 222), (36, 219)], s), fill=255))
    m = np.clip(out - warp(hole, 2, 40), 0, 1)
    yy, xx = np.mgrid[0:h, 0:w].astype(float)
    dome = np.zeros(shape)
    for x in (23, w - 23):
        for y in (23, h - 23):
            dome = np.maximum(dome, np.sqrt(np.clip(1 - (np.hypot(xx - x, yy - y) / 11) ** 2, 0, 1)))
    lit, shine = light(blur(m, 4) * 5 + noise(shape, 24, 3) * 1.2 + dome * 6, 3.4)
    shade = np.clip((0.25 + 0.75 * lit) * (0.75 + 0.45 * noise(shape, 40)) + shine * 0.3, 0, 1)
    img = over(blank(shape), INK, smooth(blur(m, 5), 0.18, 0.5) * 0.9)
    save(over(img, np.dstack([shade * 255] * 3), smooth(m, 0.3, 0.7)), "icon_frame", (64, 64))


def strokes():
    """Light and shadow, a dragged smear of blood, and the scored line under headings."""
    x = np.linspace(0, 1, 512)[None]
    streaks = noise((64, 512), (3, 150), 4, 0.6)
    y = np.linspace(-1, 1, 64)[:, None]
    reach = 0.25 + 0.95 * noise((64, 512), (7, 700), 2)
    body = smooth(reach - x, 0, 0.35) * (0.35 + 0.95 * smooth(streaks, 0.32, 0.62))
    body *= smooth(1.03 - np.abs(y) + (noise((64, 512), (64, 40)) - 0.5) * 0.35, 0, 0.12)
    save(white(np.clip(body, 0, 1)), "smear", (256, 32))

    shape = (32, 1024)
    yy, xx = np.mgrid[0:32, 0:1024].astype(float)
    t = xx / 1023
    middle = 15 + (noise((2, 1024), (2, 160), 3)[0][None] - 0.5) * 9
    thick = (1 - t) ** 0.7 * (1.4 + 4.6 * noise((2, 1024), (2, 60), 4)[0][None]) * smooth(t, 0, 0.02)
    line = smooth(thick - np.abs(yy - middle), -0.8, 0.9)
    second = smooth((1 - np.abs(t - 0.3) / 0.3).clip(0) * 1.7 - np.abs(yy - middle - 7 - 6 * t), -0.6, 0.8) * 0.6
    save(white(np.maximum(line, second)), "gash", (512, 16))

    v = np.linspace(0, 1, 256)[:, None]
    save(white(np.tile(smooth(1 - v), (1, 8))), "fade_v")
    yy, xx = np.mgrid[0:128, 0:128] / 127 * 2 - 1
    box = np.zeros((128, 128))
    box[34:94, 34:94] = 1
    save(white(blur(box, 12)), "shadow")
    shade = 0.62 + 0.5 * noise((32, 256), (5, 60), 3) - 0.22 * np.linspace(0, 1, 32)[:, None]
    save(white(np.ones((32, 256)), np.clip(shade, 0, 1)), "bar", (128, 16))


# --- Emblem and small icons -------------------------------------------------------------------------

def turn(points, deg, cx, cy, scale=1.0):
    a = math.radians(deg)
    return [(cx + (x * math.cos(a) - y * math.sin(a)) * scale, cy + (x * math.sin(a) + y * math.cos(a)) * scale) for x, y in points]


AXE_BLADE = [(0.015, -0.375), (0.09, -0.40), (0.165, -0.475), (0.215, -0.41), (0.203, -0.375), (0.236, -0.345), (0.24, -0.29),
             (0.212, -0.268), (0.232, -0.235), (0.205, -0.15), (0.16, -0.105), (0.09, -0.205), (0.015, -0.225)]
AXE_BACK = [(-0.015, -0.355), (-0.07, -0.36), (-0.175, -0.30), (-0.07, -0.245), (-0.015, -0.24)]
AXE_SHAFT = [(-0.021, -0.44), (0.019, -0.43), (0.024, 0.0), (0.019, 0.44), (-0.024, 0.45), (-0.018, 0.0)]

SWORD = [(-0.045, 0.16), (-0.048, 0.02), (-0.028, -0.01), (-0.047, -0.05), (-0.044, -0.22), (-0.022, -0.245), (-0.041, -0.28),
         (-0.036, -0.38), (0.004, -0.48), (0.038, -0.37), (0.043, -0.16), (0.018, -0.13), (0.045, -0.09), (0.046, 0.16)]
SWORD_HILT = [[(-0.16, 0.15), (0.15, 0.165), (0.165, 0.215), (-0.15, 0.21)],
              [(-0.026, 0.2), (0.026, 0.2), (0.024, 0.37), (-0.024, 0.37)],
              [(-0.05, 0.37), (0.045, 0.36), (0.052, 0.44), (-0.04, 0.45)]]


def skull_parts(d, s, cx, cy, k, part):
    """The bone (part "bone") or the holes in it (part "holes")."""
    def E(x, y, rx, ry, fill=255):
        d.ellipse(((cx + (x - rx) * k) * s, (cy + (y - ry) * k) * s, (cx + (x + rx) * k) * s, (cy + (y + ry) * k) * s), fill=fill)

    def G(points, fill=255):
        d.polygon(P([(cx + x * k, cy + y * k) for x, y in points], s), fill=fill)

    if part == "bone":
        E(0, -0.12, 0.43, 0.39)
        G([(-0.43, -0.08), (0.43, -0.08), (0.37, 0.17), (0.24, 0.22), (0.23, 0.50), (0.13, 0.55), (-0.14, 0.545), (-0.22, 0.49), (-0.245, 0.22), (-0.375, 0.16)])
    else:
        G([(-0.33, -0.09), (-0.24, -0.13), (-0.07, -0.01), (-0.075, 0.09), (-0.17, 0.15), (-0.31, 0.10)])  # scowling eyes
        G([(0.33, -0.10), (0.25, -0.14), (0.07, -0.01), (0.08, 0.10), (0.18, 0.145), (0.31, 0.09)])
        G([(0.0, 0.10), (0.065, 0.25), (0.018, 0.235), (0.0, 0.26), (-0.02, 0.235), (-0.062, 0.25)])
        for x in (-0.15, -0.09, -0.03, 0.035, 0.095, 0.155):  # teeth
            G([(x - 0.011, 0.335), (x + 0.011, 0.335), (x + 0.008, 0.53), (x - 0.006, 0.54)])
        G([(-0.20, 0.415), (0.2, 0.405), (0.2, 0.43), (-0.2, 0.442)])
        G([(0.075, 0.335), (0.135, 0.34), (0.13, 0.41), (0.08, 0.41)])  # one knocked out
        G([(0.13, -0.51), (0.155, -0.51), (0.13, -0.40), (0.20, -0.32), (0.165, -0.24), (0.21, -0.14), (0.185, -0.13),
           (0.13, -0.24), (0.165, -0.31), (0.10, -0.39)])  # split by a blade


def crest():
    """A cracked skull over two notched axes."""
    n = 512
    shape = (n, n)
    img = blank(shape)

    def paint(mask, height, color, metal=False, gloss=0.35):
        nonlocal img
        edge = smooth(mask, 0.3, 0.7)
        img = over(img, INK, smooth(blur(mask, 4.5), 0.12, 0.34))
        if metal:
            img = over(img, iron(height, color, 0.7), edge)
        else:
            lit, shine = light(height, 5.0, 22)
            grime = 0.62 + 0.62 * noise(shape, 60, 5)
            img = over(img, rgb(color) * ((0.20 + 1.0 * lit) * grime)[..., None] + rgb((255, 240, 214)) * (shine * gloss)[..., None], edge)
        return edge

    yy, xx = np.mgrid[0:n, 0:n].astype(float)
    for deg, flip in ((-43, 1), (43, -1)):
        def part(points):
            pts = [(x * flip, y) for x, y in points]
            return rough(draw(shape, lambda d, s: d.polygon(P(turn(pts, -deg, 0.5, 0.52, 1.02), s * n), fill=255), 2), 1.6, 20, 0.35)
        shaft, blade, back = part(AXE_SHAFT), part(AXE_BLADE), part(AXE_BACK)
        paint(shaft, blur(shaft, 7) * 9 + noise(shape, 12) * 1.2, WOOD, gloss=0.08)
        head = np.maximum(blade, back)
        edge = paint(head, np.minimum(blur(head, 9) * 13, 8.5) + scratches(shape, 40, 60) * 1.6, (104, 103, 104), metal=True)
        a = math.radians(-deg)
        ex, ey = (0.5 + (0.23 * flip * math.cos(a) + 0.29 * math.sin(a)) * 1.02) * n, (0.52 + (0.23 * flip * math.sin(a) - 0.29 * math.cos(a)) * 1.02) * n
        red = splatter(shape, ex, ey, 40, 40) * edge
        img = over(img, rgb(BLOOD_WET) * (0.5 + 0.6 * noise(shape, 30))[..., None], red * 0.9)

    bone = rough(draw(shape, lambda d, s: skull_parts(d, s * n, 0.5, 0.52, 0.56, "bone"), 2), 1.6, 24, 0.25)
    holes = warp(draw(shape, lambda d, s: skull_parts(d, s * n, 0.5, 0.52, 0.56, "holes"), 2), 1.6, 18)
    height = np.minimum(blur(bone, 24) * 34, 26) - blur(holes, 4) * 9 + noise(shape, 34, 5) * 2.2
    edge = paint(bone, height, BONE, gloss=0.12)
    img = over(img, (14, 7, 6), smooth(holes, 0.3, 0.75) * edge)
    # Blood from the split and out of the eyes.
    def runs(d, s):
        for x, top, low, r in ((0.585, 0.24, 0.44, 5), (0.606, 0.33, 0.70, 4), (0.40, 0.57, 0.76, 5), (0.375, 0.56, 0.66, 3), (0.62, 0.575, 0.86, 4)):
            d.line(P([(x * n, top * n), ((x + 0.006) * n, (top + low) / 2 * n), (x * n, low * n)], s), fill=255, width=int(r * 2 * s))
            q = r * 1.5
            d.ellipse(((x * n - q) * s, (low * n - q) * s, (x * n + q) * s, (low * n + q) * s), fill=255)
    red = np.maximum(warp(draw(shape, runs, 2), 2.0, 26), splatter(shape, 0.585 * n, 0.25 * n, 24, 40) * edge)
    lit, shine = light(blur(red, 3) * 5, 3.0, 26)
    img = over(img, rgb(BLOOD_WET) * (0.35 + 0.85 * lit)[..., None] + rgb((255, 170, 150)) * (shine * 0.35)[..., None], smooth(red, 0.35, 0.7) * 0.95)
    save(img, "crest", (256, 256))


def glyphs():
    big = 256

    def make(name, fn, size=64, wobble=2.0, chips=0.45):
        m = rough(draw((big, big), lambda d, s: fn(d, s * big), 2), wobble, 26, chips)
        save(white(smooth(m, 0.3, 0.7)), name, (size, size))

    def swords(d, s):
        for deg in (-45, 45):
            for shape in [SWORD] + SWORD_HILT:
                p = P(turn(shape, deg, 0.5, 0.5, 1.08), s)
                d.line(p + p[:2], fill=0, width=int(0.05 * s))
            for shape in [SWORD] + SWORD_HILT:
                d.polygon(P(turn(shape, deg, 0.5, 0.5, 1.08), s), fill=255)

    def helm(d, s):
        d.polygon(P([(0.2, 0.34), (0.27, 0.16), (0.5, 0.06), (0.73, 0.16), (0.8, 0.34), (0.79, 0.74), (0.64, 0.93), (0.5, 0.97), (0.36, 0.93), (0.21, 0.74)], s), fill=255)
        d.polygon(P([(0.25, 0.39), (0.465, 0.44), (0.465, 0.51), (0.25, 0.47)], s), fill=0)
        d.polygon(P([(0.75, 0.39), (0.535, 0.44), (0.535, 0.51), (0.75, 0.47)], s), fill=0)
        for x in (0.32, 0.41, 0.59, 0.68):
            d.line(P([(x, 0.6), (x, 0.78)], s), fill=0, width=int(0.035 * s))
        d.polygon(P([(0.60, 0.07), (0.66, 0.1), (0.585, 0.33), (0.565, 0.32)], s), fill=0)  # a dent from a sword

    def coins(d, s):
        for cx, cy, r in ((0.64, 0.36, 0.26), (0.37, 0.62, 0.30)):
            for grow, fill in ((0.045, 0), (0, 255)):
                q = r + grow
                d.ellipse(((cx - q) * s, (cy - q) * s, (cx + q) * s, (cy + q) * s), fill=fill)
            q = r * 0.72
            d.ellipse(((cx - q) * s, (cy - q) * s, (cx + q) * s, (cy + q) * s), outline=0, width=int(0.03 * s))
            for a in (0, 90):
                d.polygon(P(turn([(-0.028, -r * 0.45), (0.028, -r * 0.45), (0.02, r * 0.45), (-0.02, r * 0.45)], a + 8, cx, cy), s), fill=0)

    def banner(d, s):
        d.polygon(P([(0.16, 0.04), (0.235, 0.03), (0.245, 0.98), (0.17, 0.98)], s), fill=255)
        d.polygon(P([(0.27, 0.1), (0.93, 0.13), (0.86, 0.24), (0.92, 0.36), (0.80, 0.42), (0.90, 0.58), (0.72, 0.56), (0.70, 0.72), (0.58, 0.60), (0.47, 0.70), (0.27, 0.63)], s), fill=255)
        for deg in (-40, 40):
            d.polygon(P(turn([(-0.022, -0.17), (0.0, -0.21), (0.022, -0.17), (0.022, 0.17), (-0.022, 0.17)], deg, 0.53, 0.36), s), fill=0)

    make("swords", swords)
    make("helm", helm)
    make("coins", coins)
    make("banner", banner)
    bone = draw((big, big), lambda d, s: skull_parts(d, s * big, 0.5, 0.5, 0.9, "bone"), 2)
    holes = draw((big, big), lambda d, s: skull_parts(d, s * big, 0.5, 0.5, 0.9, "holes"), 2)
    save(white(smooth(rough(np.clip(bone - holes * 1.2, 0, 1), 1.6, 26, 0.3), 0.3, 0.7)), "skull", (64, 64))

    make("check", lambda d, s: d.polygon(P([(0.08, 0.5), (0.2, 0.42), (0.42, 0.62), (0.9, 0.12), (0.95, 0.2), (0.45, 0.9), (0.36, 0.86)], s), fill=255), 32)
    make("close", lambda d, s: [d.polygon(P(p, s), fill=255) for p in (
        [(0.08, 0.14), (0.18, 0.07), (0.55, 0.45), (0.95, 0.93), (0.45, 0.58)], [(0.93, 0.1), (0.84, 0.05), (0.42, 0.42), (0.05, 0.96), (0.56, 0.55)])], 32, 1.6, 0.2)
    make("arrow", lambda d, s: d.polygon(P([(0.08, 0.2), (0.5, 0.36), (0.93, 0.17), (0.52, 0.9)], s), fill=255), 32)
    make("star", lambda d, s: d.polygon(P([(0.5, 0.02), (0.6, 0.38), (0.98, 0.4), (0.68, 0.6), (0.8, 0.97), (0.5, 0.75), (0.19, 0.96), (0.33, 0.6), (0.03, 0.38), (0.4, 0.37)], s), fill=255), 32)
    save(white(smooth(rough(draw((big, big), lambda d, s: d.ellipse((13 * s, 13 * s, 243 * s, 243 * s), fill=255)), 4.5, 40, 0.7), 0.3, 0.7)), "disc", (64, 64))
    save(white(splatter((big, big), 128, 128, 84, 34)), "splat", (64, 64))

    # The king's crown: painted, since it's also used inside text (which can't always be tinted).
    shape = (big, big)
    crown = rough(draw(shape, lambda d, s: d.polygon(P([(24, 214), (14, 78), (72, 132), (88, 58), (128, 112), (150, 24), (176, 120), (226, 62), (238, 208), (130, 226)], s), fill=255)), 3, 30, 0.4)
    lit, shine = light(blur(crown, 9) * 13 + noise(shape, 30, 4) * 2.4, 3.0)
    color = mix(rgb((206, 150, 58)), rgb((120, 72, 34)), smooth(noise(shape, 50, 4), 0.42, 0.7))
    img = over(blank(shape), INK, smooth(blur(crown, 5), 0.15, 0.45))
    img = over(img, color * (0.34 + 0.95 * lit)[..., None] + rgb((255, 236, 190)) * (shine * 0.4)[..., None], smooth(crown, 0.3, 0.7))
    save(img, "crown", (64, 64))


if __name__ == "__main__":
    for step in (background, frame, tab, button, plates, icon_frame, strokes, crest, glyphs):
        step()
    total = sum(os.path.getsize(os.path.join(OUT, f)) for f in os.listdir(OUT))
    print(f"{len(os.listdir(OUT))} textures, {total / 1024:.0f} KB")
