# Ozark OS backgrounds: 8 off-road designs, dark and light. python3 gen.py W H OUTDIR
import math, random, sys, os
import numpy as np
import cairocffi as cairo
import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt

W, H = int(sys.argv[1]), int(sys.argv[2])
OUT = sys.argv[3]
S = min(W / 1280.0, H / 800.0)

def hx(h, a=1.0):
    h = h.lstrip('#'); return (int(h[0:2], 16) / 255, int(h[2:4], 16) / 255, int(h[4:6], 16) / 255, a)

def new():
    s = cairo.ImageSurface(cairo.FORMAT_RGB24, W, H)
    return s, cairo.Context(s)

def vgrad(c, stops, y0=0, y1=None):
    g = cairo.LinearGradient(0, y0, 0, H if y1 is None else y1)
    for t, col in stops: g.add_color_stop_rgba(t, *hx(col))
    c.set_source(g); c.paint()

def smooth_noise(w, h, cells, octaves, seed):
    r = np.random.default_rng(seed)
    out = np.zeros((h, w)); amp = 1.0
    for o in range(octaves):
        gw, gh = int(cells * w / h) + 3, cells + 3
        g = r.standard_normal((gh, gw))
        ys = np.linspace(0, gh - 3, h); xs = np.linspace(0, gw - 3, w)
        y0 = ys.astype(int); x0 = xs.astype(int)
        fy = (ys - y0)[:, None]; fx = (xs - x0)[None, :]
        fy = fy * fy * (3 - 2 * fy); fx = fx * fx * (3 - 2 * fx)
        a = g[y0][:, x0]; b = g[y0][:, x0 + 1]; cc = g[y0 + 1][:, x0]; d = g[y0 + 1][:, x0 + 1]
        out += amp * ((a * (1 - fx) + b * fx) * (1 - fy) + (cc * (1 - fx) + d * fx) * fy)
        cells *= 2; amp /= 2
    return out

def ridge(n, base, rough, seed):
    r = np.random.default_rng(seed)
    x = np.linspace(0, 1, n); y = np.zeros(n); amp = rough
    for k in range(1, 7):
        y += amp * np.sin(2 * math.pi * 1.5 * 2 ** (k - 1) * r.uniform(0.8, 1.2) * x + r.uniform(0, 2 * math.pi))
        amp *= 0.5
    return base + y

def fill_ridge(c, y, col):
    n = len(y)
    c.move_to(0, H)
    for i in range(n): c.line_to(i * W / (n - 1), y[i])
    c.line_to(W, H); c.close_path(); c.set_source_rgba(*hx(col)); c.fill()

def pine(c, x, base, h, col):
    w = h * 0.38; top = base - h
    c.move_to(x, top)
    for k in range(4):
        t = (k + 1) / 4
        c.line_to(x + w * t * 0.5 + w * 0.12, top + h * t * 0.85); c.line_to(x + w * t * 0.25, top + h * t * 0.85)
    c.line_to(x + 2 * S, base + 6 * S); c.line_to(x - 2 * S, base + 6 * S)
    for k in range(3, -1, -1):
        t = (k + 1) / 4
        c.line_to(x - w * t * 0.25, top + h * t * 0.85); c.line_to(x - w * t * 0.5 - w * 0.12, top + h * t * 0.85)
    c.close_path(); c.set_source_rgba(*hx(col)); c.fill()

def stars(c, n, ymax, seed, alpha=(0.1, 0.5)):
    r = random.Random(seed)
    for _ in range(n):
        c.set_source_rgba(1, 1, 1, r.uniform(*alpha))
        c.arc(r.uniform(0, W), r.uniform(0, ymax), r.uniform(0.5, 1.3) * S, 0, 2 * math.pi); c.fill()

def save(s, name, dark):
    s.write_to_png(os.path.join(OUT, f"{name}-{'dark' if dark else 'light'}.png"))

# 1 · Topo map
def topo(dark):
    s, c = new()
    c.set_source_rgba(*hx('#101316' if dark else '#eef1ee')); c.paint()
    z = smooth_noise(W // 4, H // 4, 6, 5, 11)
    fig = plt.figure()
    cs = plt.contour(np.arange(z.shape[1]) * 4, np.arange(z.shape[0]) * 4, z, levels=np.linspace(z.min(), z.max(), 34))
    plt.close(fig)
    line = '#3ddc97' if dark else '#1f7a55'
    for i, segs in enumerate(cs.allsegs):
        major = i % 5 == 0
        c.set_source_rgba(*hx(line, (0.16 if major else 0.075) if dark else (0.2 if major else 0.1)))
        c.set_line_width((1.6 if major else 1.0) * S)
        for seg in segs:
            if len(seg) < 3: continue
            c.move_to(*seg[0])
            for p in seg[1:]: c.line_to(*p)
            c.stroke()
    save(s, "topo", dark)

# 2 · Ozark ridges (night / morning)
def ridges(dark):
    s, c = new()
    if dark:
        vgrad(c, [(0, '#0c1119'), (0.55, '#18222f'), (1, '#1d2734')])
        stars(c, 140, H * 0.45, 3, (0.08, 0.35))
        c.set_source_rgba(*hx('#e8e3d3', 0.85)); c.arc(W * 0.78, H * 0.17, 26 * S, 0, 2 * math.pi); c.fill()
        c.set_source_rgba(*hx('#0c1119')); c.arc(W * 0.78 + 10 * S, H * 0.17 - 6 * S, 23 * S, 0, 2 * math.pi); c.fill()
        layers = ['#243142', '#1c2735', '#151e29', '#10171f', '#0b0f14']; fog = (0.6, 0.7, 0.8, 0.035)
    else:
        vgrad(c, [(0, '#dfe8f1'), (0.6, '#eef2f6'), (1, '#f4f6f8')])
        c.set_source_rgba(*hx('#ffffff', 0.9)); c.arc(W * 0.78, H * 0.18, 34 * S, 0, 2 * math.pi); c.fill()
        layers = ['#d2dbe5', '#c5d0dc', '#b7c4d1', '#a9b8c6', '#9cacbb']; fog = (1, 1, 1, 0.22)
    bases = [0.42, 0.52, 0.62, 0.73, 0.84]; roughs = [0.06, 0.07, 0.08, 0.07, 0.06]
    for li, col in enumerate(layers):
        y = ridge(400, bases[li], roughs[li], 20 + li) * H
        fill_ridge(c, y, col)
        if li >= 3:
            rr = random.Random(50 + li); x = 0
            while x < W:
                i = min(399, int(x / W * 399))
                pine(c, x, y[i], rr.uniform(18, 46) * S * (1.4 if li == 4 else 1.0), col)
                x += rr.uniform(6, 22) * S
        fg = cairo.LinearGradient(0, bases[li] * H - 0.02 * H, 0, bases[li] * H + 0.12 * H)
        fg.add_color_stop_rgba(0, *fog[:3], 0); fg.add_color_stop_rgba(0.5, *fog); fg.add_color_stop_rgba(1, *fog[:3], 0)
        c.set_source(fg); c.paint()
    save(s, "ridges", dark)

# 3 · Tire tracks
def tracks(dark):
    s, c = new()
    c.set_source_rgba(*hx('#141517' if dark else '#ece7df')); c.paint()
    r = np.random.default_rng(5)
    grain = cairo.ImageSurface(cairo.FORMAT_A8, W, H)
    buf = np.zeros((H, grain.get_stride()), np.uint8); buf[:, :W] = (r.random((H, W)) > 0.93) * 40
    grain.get_data()[:] = buf.tobytes()
    c.set_source_rgba(*hx('#8a7a64' if dark else '#b3a48c')); c.mask_surface(grain, 0, 0)
    tread = ('#34302a', 0.95) if dark else ('#cdc2b2', 1.0)
    for off in (0.0, 0.17):
        pts = [(-0.1 * W + t * 1.2 * W, H * (1.05 - 1.1 * t) + 0.16 * H * math.sin(t * math.pi * 2.0) + off * H) for t in [i / 80 for i in range(81)]]
        tw = 96 * S
        for i in range(len(pts) - 1):
            (x0, y0), (x1, y1) = pts[i], pts[i + 1]
            ang = math.atan2(y1 - y0, x1 - x0); n = max(1, int(math.hypot(x1 - x0, y1 - y0) / (26 * S)))
            for b in range(n):
                t = b / n
                c.save(); c.translate(x0 + (x1 - x0) * t, y0 + (y1 - y0) * t); c.rotate(ang)
                for side in (-1, 1):
                    c.move_to(0, side * 6 * S); c.line_to(-14 * S, side * tw / 2); c.line_to(-4 * S, side * tw / 2); c.line_to(10 * S, side * 6 * S); c.close_path()
                c.set_source_rgba(*hx(*tread)); c.fill(); c.restore()
    v = cairo.RadialGradient(W / 2, H / 2, H * 0.2, W / 2, H / 2, W * 0.75)
    v.add_color_stop_rgba(0, 0, 0, 0, 0); v.add_color_stop_rgba(1, 0, 0, 0, 0.55 if dark else 0.06)
    c.set_source(v); c.paint()
    save(s, "tracks", dark)

# 4 · Trail to the mesas (night / day)
def trail(dark):
    s, c = new()
    hz = H * 0.62
    if dark:
        vgrad(c, [(0, '#07090f'), (1, '#1a1d2b')], 0, hz)
        r = random.Random(9)
        for _ in range(900):
            t = r.uniform(0, 1); by = H * (0.05 + 0.45 * t) + r.gauss(0, 40 * S)
            if by > hz: continue
            c.set_source_rgba(0.85, 0.88, 1, r.uniform(0.04, 0.16)); c.arc(t * W + r.gauss(0, 10 * S), by, r.uniform(0.4, 0.9) * S, 0, 2 * math.pi); c.fill()
        stars(c, 260, H * 0.58, 10, (0.15, 0.6))
        mesas = ['#1f2232', '#191c2a', '#171a28']; ground = ('#15151a', '#0b0b0e'); rut = '#2a2824'
    else:
        vgrad(c, [(0, '#dce6f0'), (1, '#f3ede4')], 0, hz)
        mesas = ['#e3d3c0', '#dccab4', '#d6c2aa']; ground = ('#efe6da', '#e6dccd'); rut = '#d3c5b2'
    def mesa(x0, w, h, col):
        c.move_to(x0, hz); c.line_to(x0 + w * 0.12, hz - h); c.line_to(x0 + w * 0.82, hz - h)
        c.line_to(x0 + w * 0.88, hz - h * 0.7); c.line_to(x0 + w, hz); c.close_path(); c.set_source_rgba(*hx(col)); c.fill()
    mesa(W * 0.33, W * 0.14, 70 * S, mesas[0]); mesa(W * 0.02, W * 0.3, 120 * S, mesas[1]); mesa(W * 0.58, W * 0.36, 165 * S, mesas[2])
    g = cairo.LinearGradient(0, hz, 0, H); g.add_color_stop_rgba(0, *hx(ground[0])); g.add_color_stop_rgba(1, *hx(ground[1]))
    c.rectangle(0, hz, W, H - hz); c.set_source(g); c.fill()
    vx = W * 0.47
    for side in (-1, 1):
        def rx(t): return vx - W * 0.16 * t ** 1.5 + W * 0.1 * math.sin(t * 4.0) * t + side * W * 0.075 * t ** 1.2
        c.move_to(rx(0), hz)
        for i in range(1, 41):
            t = i / 40; c.line_to(rx(t), hz + (H - hz) * t)
        c.set_source_rgba(*hx(rut)); c.set_line_width(14 * S); c.stroke()
    save(s, "trail", dark)

# 5 · Dunes
def dunes(dark):
    s, c = new()
    if dark:
        vgrad(c, [(0, '#0d0f17'), (0.5, '#1b1b26'), (1, '#251f22')])
        stars(c, 120, H * 0.4, 21, (0.08, 0.4))
        cols = [('#2a2228', '#33292c'), ('#211c22', '#2b2327'), ('#19161b', '#221d21'), ('#121014', '#1a1619')]
    else:
        vgrad(c, [(0, '#e7eef4'), (0.5, '#f5efe4'), (1, '#f3e6d1')])
        cols = [('#ecdcc3', '#f3e7d3'), ('#e5d1b2', '#efdfc6'), ('#ddc6a3', '#e9d6b8'), ('#d4bb94', '#e2cba8')]
    for li, (shade, lit) in enumerate(cols):
        base = H * (0.5 + li * 0.13)
        r = np.random.default_rng(40 + li)
        n = 300; x = np.linspace(0, W, n)
        y = base + 0.06 * H * np.sin(x / W * math.pi * (1.4 + li * 0.5) + r.uniform(0, 6)) + 0.025 * H * np.sin(x / W * math.pi * 5 + r.uniform(0, 6))
        # the shaded side, then the lit face from each crest
        c.move_to(0, H)
        for i in range(n): c.line_to(x[i], y[i])
        c.line_to(W, H); c.close_path(); c.set_source_rgba(*hx(shade)); c.fill()
        c.move_to(0, H)
        for i in range(n): c.line_to(x[i], y[i] + (0 if (i // 60) % 2 == 0 else 0.03 * H * math.sin((i % 60) / 60 * math.pi)))
        c.line_to(W, H); c.close_path()
        g = cairo.LinearGradient(0, 0, W, 0)
        g.add_color_stop_rgba(0, *hx(lit, 0.0)); g.add_color_stop_rgba(0.5, *hx(lit, 0.8)); g.add_color_stop_rgba(1, *hx(lit, 0.0))
        c.set_source(g); c.fill()
        # wind ripples
        c.set_source_rgba(*hx(lit, 0.35 if dark else 0.6)); c.set_line_width(1.2 * S)
        for k in range(6):
            yy = base + (k + 1) * 0.018 * H
            c.move_to(0, yy)
            for i in range(0, n, 3): c.line_to(x[i], yy + 0.01 * H * math.sin(x[i] / W * 30 + k))
            c.stroke()
    save(s, "dunes", dark)

# 6 · Boulders (rock crawl): rounded rocks in a wash, lit from the upper left
def rocks(dark):
    s, c = new()
    vgrad(c, [(0, '#111316'), (0.55, '#15171a'), (1, '#1a1c1f')] if dark else [(0, '#f3f2ef'), (0.55, '#eeebe6'), (1, '#e6e2db')])
    shade, lit, shadow = ('#1c1f23', '#2c3036', '#08090a') if dark else ('#d4cfc6', '#eeebe5', '#b9b2a6')
    r = random.Random(77)
    rocks = []
    for _ in range(18):
        cy = H * (0.62 + 0.45 * r.random() ** 0.8)
        rocks.append((r.uniform(-0.05, 1.05) * W, cy, r.uniform(60, 170) * S * (0.5 + cy / H * 0.6)))
    rocks.sort(key=lambda t: t[1])
    for cx, cy, rad in rocks:
        k = 10
        pts = []
        for n in range(k):
            a = n / k * 2 * math.pi
            rr = rad * r.uniform(0.8, 1.08)
            pts.append((cx + rr * math.cos(a) * 1.25, cy + rr * math.sin(a) * (0.62 if math.sin(a) < 0 else 0.3)))
        def path():
            # smooth closed curve through the points
            m = len(pts)
            mids = [((pts[n][0] + pts[(n + 1) % m][0]) / 2, (pts[n][1] + pts[(n + 1) % m][1]) / 2) for n in range(m)]
            c.move_to(*mids[-1])
            for n in range(m):
                p = pts[n]; q = mids[n]
                c.curve_to(p[0], p[1], p[0], p[1], q[0], q[1])
            c.close_path()
        # its shadow on the ground
        c.save(); c.translate(rad * 0.18, rad * 0.12); path(); c.set_source_rgba(*hx(shadow, 0.5 if dark else 0.35)); c.fill(); c.restore()
        g = cairo.RadialGradient(cx - rad * 0.5, cy - rad * 0.55, rad * 0.1, cx, cy, rad * 1.3)
        g.add_color_stop_rgba(0, *hx(lit)); g.add_color_stop_rgba(1, *hx(shade))
        path(); c.set_source(g); c.fill()
    save(s, "rocks", dark)

# 7 · Forest trail: pines either side, fog, a trail into the woods
def forest(dark):
    s, c = new()
    if dark:
        vgrad(c, [(0, '#0d1213'), (1, '#172021')]); far, mid, near, fogc, path_col = '#1b2526', '#141c1d', '#0b1011', (0.7, 0.8, 0.8), '#1f2422'
    else:
        vgrad(c, [(0, '#e9efec'), (1, '#f4f6f3')]); far, mid, near, fogc, path_col = '#cfdcd6', '#b7c8c0', '#9fb3aa', (1, 1, 1), '#dfe3dc'
    r = random.Random(8)
    for depth, col, hmin, hmax, step in ((0, far, 120, 220, 18), (1, mid, 200, 360, 30), (2, near, 380, 700, 70)):
        x = -20 * S
        while x < W + 20 * S:
            # a clearing in the middle, wider in front
            gap = (0.42 - 0.05 * depth, 0.58 + 0.05 * depth)
            if not (gap[0] * W < x < gap[1] * W):
                base = H * (0.7 + depth * 0.12)
                pine(c, x, base, r.uniform(hmin, hmax) * S, col)
            x += r.uniform(0.6, 1.2) * step * S
        g = cairo.LinearGradient(0, H * 0.4, 0, H)
        g.add_color_stop_rgba(0, *fogc, 0.0); g.add_color_stop_rgba(0.6, *fogc, 0.05 if dark else 0.25); g.add_color_stop_rgba(1, *fogc, 0.0)
        c.set_source(g); c.paint()
    # the trail: winding in from the bottom, fading into the fog
    def edge(t, side):
        return W * (0.5 + 0.06 * math.sin(t * 3.2)) + side * W * (0.01 + 0.09 * t * t)
    ys = [H * (0.72 + 0.28 * (i / 40)) for i in range(41)]
    c.move_to(edge(0, -1), ys[0])
    for i in range(1, 41): c.line_to(edge(i / 40, -1), ys[i])
    for i in range(40, -1, -1): c.line_to(edge(i / 40, 1), ys[i])
    c.close_path()
    g = cairo.LinearGradient(0, H * 0.72, 0, H)
    g.add_color_stop_rgba(0, *hx(path_col, 0.0)); g.add_color_stop_rgba(0.5, *hx(path_col, 0.8)); g.add_color_stop_rgba(1, *hx(path_col))
    c.set_source(g); c.fill()
    save(s, "forest", dark)

# 8 · Nav grid: coordinates, a compass rose, a dashed route
def navgrid(dark):
    s, c = new()
    c.set_source_rgba(*hx('#0f1215' if dark else '#f1f3f2')); c.paint()
    line = '#3ddc97' if dark else '#1f7a55'
    step = 64 * S
    for i in range(int(W / step) + 2):
        c.set_source_rgba(*hx(line, 0.07 if i % 4 else 0.13)); c.set_line_width(1 * S)
        c.move_to(i * step, 0); c.line_to(i * step, H); c.stroke()
    for j in range(int(H / step) + 2):
        c.set_source_rgba(*hx(line, 0.07 if j % 4 else 0.13))
        c.move_to(0, j * step); c.line_to(W, j * step); c.stroke()
    # compass rose, bottom right
    cx, cy, R = W * 0.84, H * 0.74, 150 * S
    c.set_source_rgba(*hx(line, 0.18)); c.set_line_width(1.5 * S)
    for rr in (R, R * 0.72): c.arc(cx, cy, rr, 0, 2 * math.pi); c.stroke()
    for k in range(72):
        a = k / 72 * 2 * math.pi; l = 14 if k % 9 == 0 else 6
        c.move_to(cx + R * math.cos(a), cy + R * math.sin(a)); c.line_to(cx + (R - l * S) * math.cos(a), cy + (R - l * S) * math.sin(a)); c.stroke()
    for k in range(8):
        a = k / 8 * 2 * math.pi - math.pi / 2; l = R * (0.95 if k % 2 == 0 else 0.55)
        c.move_to(cx, cy)
        c.line_to(cx + 12 * S * math.cos(a + math.pi / 2), cy + 12 * S * math.sin(a + math.pi / 2))
        c.line_to(cx + l * math.cos(a), cy + l * math.sin(a))
        c.line_to(cx + 12 * S * math.cos(a - math.pi / 2), cy + 12 * S * math.sin(a - math.pi / 2))
        c.close_path(); c.set_source_rgba(*hx(line, 0.22 if k == 0 else 0.12)); c.fill()
    # a dashed route with waypoints
    pts = [(0.06, 0.82), (0.18, 0.64), (0.3, 0.7), (0.42, 0.48), (0.55, 0.42), (0.63, 0.24), (0.78, 0.18), (0.95, 0.08)]
    c.set_source_rgba(*hx(line, 0.3)); c.set_line_width(2.5 * S); c.set_dash([10 * S, 8 * S])
    c.move_to(pts[0][0] * W, pts[0][1] * H)
    for p in pts[1:]: c.line_to(p[0] * W, p[1] * H)
    c.stroke(); c.set_dash([])
    for p in pts[1:-1]:
        c.arc(p[0] * W, p[1] * H, 5 * S, 0, 2 * math.pi); c.set_source_rgba(*hx(line, 0.35)); c.fill()
    save(s, "navgrid", dark)

for f in (topo, ridges, tracks, trail, dunes, rocks, forest, navgrid):
    for d in (True, False):
        f(d)
