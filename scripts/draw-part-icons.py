"""Draws Cram's part icons (Page, Chat, Note, Repeat, Task, Easel, Add) as ink over off-register colour.
Usage: draw-part-icons.py OUTDIR. Writes PartIconPaths.swift (for CraCore), part-icons.json and an SVG of each. Every path uses absolute M, C and Z only, on a 64 x 64 grid, y down."""
import json, math, random, sys
from pathlib import Path

INK = 2.1
OFF = (1.5, 1.3)          # how far the colour is printed off the ink line

def dist(a, b): return math.hypot(a[0]-b[0], a[1]-b[1])

def resample(pts, step, closed):
    p = pts + [pts[0]] if closed else pts
    L = [0]
    for a, b in zip(p, p[1:]): L.append(L[-1] + dist(a, b))
    n = max(3, round(L[-1] / step)); out = []; j = 0
    for i in range(n if closed else n + 1):
        t = L[-1] * i / n
        while j < len(L) - 2 and L[j+1] < t: j += 1
        d = L[j+1] - L[j] or 1; f = (t - L[j]) / d
        out.append((p[j][0] + (p[j+1][0]-p[j][0])*f, p[j][1] + (p[j+1][1]-p[j][1])*f))
    return out

def rounded(corners, closed=True):
    """[(x, y, r)] to dense points, each corner a quadratic round of radius r."""
    out = []; n = len(corners)
    for i, c in enumerate(corners):
        x, y, r = (*c, 0)[:3]
        if not closed and i in (0, n-1): out.append((x, y)); continue
        a, b = corners[i-1], corners[(i+1) % n]
        def toward(q):
            d = dist((x, y), q); k = min(r, d/2) / d if d else 0
            return (x + (q[0]-x)*k, y + (q[1]-y)*k)
        s, e = toward(a), toward(b)
        if r == 0: out.append((x, y)); continue
        for k in range(9):
            t = k / 8
            out.append(((1-t)**2*s[0] + 2*t*(1-t)*x + t*t*e[0], (1-t)**2*s[1] + 2*t*(1-t)*y + t*t*e[1]))
    return out

def rect(x0, y0, x1, y1, r): return rounded([(x0, y0, r), (x1, y0, r), (x1, y1, r), (x0, y1, r)])
def oval(cx, cy, rx, ry=None, a0=0, a1=360):
    ry = ry or rx; n = 60
    full = a1 - a0 >= 360
    return [(cx + rx*math.cos(math.radians(a0+(a1-a0)*i/n)), cy + ry*math.sin(math.radians(a0+(a1-a0)*i/n)))
            for i in range(n if full else n+1)]
def turn(pts, deg, c=(32, 32)):
    a = math.radians(deg); s, k = math.sin(a), math.cos(a)
    return [(c[0]+(x-c[0])*k-(y-c[1])*s, c[1]+(x-c[0])*s+(y-c[1])*k) for x, y in pts]

def bez(pts, closed):
    n = len(pts); g = (lambda i: pts[i % n]) if closed else (lambda i: pts[max(0, min(n-1, i))])
    f = lambda v: f"{v:.1f}".rstrip("0").rstrip(".")
    s = f"M{f(pts[0][0])} {f(pts[0][1])}"
    for i in range(n if closed else n-1):
        a, b, c, d = g(i-1), g(i), g(i+1), g(i+2)
        s += "C" + " ".join(f(v) for v in (b[0]+(c[0]-a[0])/6, b[1]+(c[1]-a[1])/6, c[0]-(d[0]-b[0])/6, c[1]-(d[1]-b[1])/6, c[0], c[1]))
    return s + "Z"

class Icon:
    def __init__(self, name, hover):
        self.name, self.hover, self.parts, self.rnd = name, hover, [], random.Random(name)
    def part(self, name, pivot=(32, 32)): self.parts.append({"name": name, "pivot": pivot, "layers": []}); return self
    def add(self, role, d): self.parts[-1]["layers"].append({"role": role, "d": d})
    def shake(self, pts, closed, amp):
        n = len(pts); amp *= min(1, sum(dist(a, b) for a, b in zip(pts, pts[1:])) / 90)
        w = [(self.rnd.uniform(.4, 1), k, self.rnd.uniform(0, 6.3), self.rnd.uniform(0, 6.3)) for k in (2, 3, 5)]
        s = sum(a for a, *_ in w); out = []
        for i, (x, y) in enumerate(pts):
            t = 2*math.pi*i/n * (1 if closed else .5)
            out.append((x + amp*sum(a*math.sin(k*t+p) for a, k, p, _ in w)/s*1.5, y + amp*sum(a*math.sin(k*t+q) for a, k, _, q in w)/s*1.5))
        return out
    def fill(self, role, pts, off=OFF): self.add(role, bez(resample([(x+off[0], y+off[1]) for x, y in pts], 1.8, True), True)); return self
    def ink(self, pts, closed=True, w=INK, role="ink", amp=.5):
        p = self.shake(resample(pts, 1.6, closed), closed, amp); n = len(p); ph = self.rnd.uniform(0, 6.3)
        L, R = [], []
        for i in range(n):
            a = p[(i-1) % n] if closed else p[max(0, i-1)]; b = p[(i+1) % n] if closed else p[min(n-1, i+1)]
            d = dist(a, b) or 1; nx, ny = -(b[1]-a[1])/d, (b[0]-a[0])/d
            t = i/n if closed else i/(n-1)
            h = w/2 * (1 + .14*math.sin(2*math.pi*t*(2 if closed else 1) + ph) + .05*math.sin(2*math.pi*t*5+ph))
            if not closed: h *= .62 + .38*math.sin(math.pi*min(1, max(0, t*.8+.12)))
            L.append((p[i][0]+nx*h, p[i][1]+ny*h)); R.append((p[i][0]-nx*h, p[i][1]-ny*h))
        if closed: self.add(role, bez(L, True) + bez(R[::-1], True)); return self
        def cap(a, b):   # half circle from a round to b
            c = ((a[0]+b[0])/2, (a[1]+b[1])/2); r = dist(a, b)/2; s = math.atan2(a[1]-c[1], a[0]-c[0])
            return [(c[0]+r*math.cos(s-math.pi*k/4), c[1]+r*math.sin(s-math.pi*k/4)) for k in (1, 2, 3)]
        self.add(role, bez(L + cap(L[-1], R[-1]) + R[::-1] + cap(R[0], L[0]), True)); return self
    def line(self, *c, w=INK, role="ink", amp=.3): return self.ink(rounded(list(c), False), False, w, role, amp)
    def hatch(self, *lines):
        for a, b in lines: self.ink([a, b], False, 1.3, "deep", .1)
        return self
    def solid(self, role, pts): self.add(role, bez(self.shake(resample(pts, .9, True), True, .15), True)); return self
    def shape(self, role, pts, w=INK, base="paper"):
        """paper under the ink, colour a little off it"""
        self.fill(base, pts, (0, 0))
        if role != base: self.fill(role, pts)
        return self.ink(pts, w=w)

def page():
    i = Icon("page", "The sun comes up over the hill"); T = lambda p: turn(p, -4)
    win = T(rect(6, 12, 57, 52, 7)); i.part("window").fill("paper", win, (0, 0))
    i.fill("soft", T(rounded([(6.5, 12.5, 7), (56.5, 12.5, 7), (56.5, 22, 0), (6.5, 22, 0)])), (0, 0))
    i.part("sun", (43, 31)).fill("pop", T(oval(43, 32, 5.6)), (.9, .8)).ink(T(oval(43, 32, 5.6)), w=1.8)
    i.part("hills")
    i.fill("main", T(rounded([(7, 44), (20, 31, 6), (32, 43, 5), (40, 38, 7), (56.5, 46), (56.5, 51.5, 6), (6.8, 51.5, 6)])), (0, 0))
    i.ink(T(rounded([(7, 43), (20, 30, 6), (33, 43)], False)), False, 2).ink(T(rounded([(29, 41), (40, 36.6, 7), (56, 45)], False)), False, 2)
    for x in (17, 21.5): i.ink(T([(x, 38), (x-3.4, 45)]), False, 1.3, amp=.1)
    i.part("frame").ink(win).ink(T([(6, 22), (57, 21.7)]), False, 2)
    for x in (13, 18, 23): i.solid("ink", T(oval(x, 17.2, 1.35)))
    i.ink(T([(31, 17.2), (49, 17)]), False, 1.7, amp=.15)
    return i

def chat():
    i = Icon("chat", "The front bubble bounces and its three dots type")
    b = rounded([(27, 7, 8), (59, 7, 8), (59, 32, 8), (56, 32, 1), (57.5, 39.5, 1), (48.5, 32, 1), (27, 32, 8)])
    i.part("answer", (56, 38)).shape("paper", b)
    i.line((34, 14.5), (52, 14), w=1.8).line((40, 20.5), (53, 20.5), w=1.8)
    f = turn(rounded([(5, 22, 11), (47, 22, 11), (47, 49, 11), (22, 49, 1), (11.5, 58.5, 1), (13.5, 49, 1), (5, 49, 11)]), -3, (26, 36))
    i.part("question", (13, 57)).shape("main", f).hatch(((36.5, 45.3), (39.8, 41)), ((40, 44.6), (43.6, 39.6)))
    i.part("dots")
    for x, y in ((16.5, 36.4), (26, 35.6), (35.5, 35.2)): i.solid("onmain", oval(x, y, 2.5))
    return i

def note():
    i = Icon("note", "The pencil writes a line"); T = lambda p: turn(p, -5, (28, 32))
    i.part("under").shape("soft", turn(rect(12, 13, 46, 57, 4), 3, (28, 34)), base="soft")
    s = T(rect(9, 10, 45, 55, 4)); i.part("sheet").fill("paper", s, (0, 0))
    i.fill("main", T(rounded([(9.4, 10.4, 4), (44.6, 10.4, 4), (44.6, 19.5), (9.4, 19.5)])), (0, 0)).ink(s).ink(T([(9, 19.8), (45, 19.6)]), False, 2)
    for x in (15.5, 23, 30.5, 38): i.ink(T([(x, 14.5), (x-.3, 6)]), False, 2.4, "line", .1)
    i.part("writing")
    for y, e in ((27, 37), (33.5, 33), (40, 27)): i.ink(T([(15, y), ((15+e)/2, y-.9), (e, y+.2)]), False, 1.7)
    P = lambda p: turn(p, 40, (45, 40)); i.part("pencil", (33, 54))
    i.fill("paper", P([(41, 47), (45, 57.5), (49, 47)]), (0, 0)).shape("pop", P(rounded([(41, 22, 2), (49, 22, 2), (49, 47), (41, 47)])))
    i.fill("main", P(rounded([(41, 21.5, 3), (49, 21.5, 3), (49, 27.5), (41, 27.5)])), (0, 0))
    i.ink(P(rounded([(41, 22, 3), (49, 22, 3), (49, 47, .6), (45, 58, 1), (41, 47, .6)])), w=2.1)
    i.ink(P([(41, 27.7), (49, 27.7)]), False, 1.8, amp=.1).ink(P([(41, 47), (45, 45.6), (49, 47)]), False, 1.7, amp=.1)
    i.ink(P([(45, 31), (45, 42)]), False, 1.3, amp=.15).solid("ink", P(rounded([(43.4, 53.4), (46.6, 53.4), (45, 58, .8)])))
    return i

def repeat():
    i = Icon("repeat", "The bells ring and the arrow runs once round"); c = (32, 36)
    i.part("legs").line((21, 50), (16.5, 57), w=3, role="line").line((43, 50), (47.5, 57), w=3, role="line")
    i.part("bells", (32, 20))
    for s, a in ((-1, -38), (1, 38)):
        dome = turn([(32+(x-32), y) for x, y in rounded([*oval(32, 13.5, 8, 7.5, 180, 360)])], a, c)
        i.shape("pop", dome, 2.1)
    i.line((32, 16), (32, 9.5), w=2.4, role="line").part("hammer", (32, 16)).solid("line", oval(32, 8.3, 2.7))
    i.part("case").shape("main", oval(*c, 19.5)).fill("paper", oval(*c, 14.2), (0, 0)).ink(oval(*c, 14.2), w=1.6)
    i.part("arrow", c)
    ring = oval(*c, 8.6, 8.6, -50, 235); i.ink(ring, False, 2.8, "deep", .2)
    e = ring[0]; i.line((e[0]-5.6, e[1]-.9), (e[0]+.3, e[1]+.2, .3), (e[0]+.3, e[1]-6), w=2.7, role="deep", amp=.1)
    i.part("hands", c).line((32, 30.7), (32, 36, .5), (35.6, 38), w=1.9, amp=.1)
    return i

def task():
    i = Icon("task", "The key winds and the little robot ticks its job off")
    i.part("key", (47, 45)).line((44, 45), (52, 45), w=2.6, role="line")
    for y in (40.8, 49.2): i.shape("pop", oval(55, y, 3.7, 4), 2)
    i.part("legs").line((26, 54), (25.6, 60), (21.5, 60), w=2.8, role="line").line((37, 54), (37.4, 60), (41.5, 60), w=2.8, role="line")
    i.part("arm", (19, 42)).line((20, 42), (12.5, 45, 3), (10, 37.5), w=2.6, role="line")
    i.part("body").shape("soft", rect(19, 36, 45, 55, 5))
    i.part("tick").line((26, 46), (30.3, 50.3, .4), (38.5, 41), w=2.8, role="deep", amp=.15)
    i.part("antenna", (32, 12)).line((32, 12), (32.6, 6.5), w=2.4, role="line").shape("pop", oval(33, 5.4, 3), 1.8)
    i.part("head", (32, 34)).shape("main", rect(13, 11, 51, 35, 9)).shape("paper", rect(18.5, 16, 45.5, 30, 6), 1.8)
    i.part("eyes", (32, 22))
    for x in (26, 38): i.solid("ink", oval(x, 21.8, 2, 2.5))
    i.line((29, 25.4), (32, 27.4, 3), (35, 25.2), w=1.7, amp=.05)
    return i

def easel():
    i = Icon("easel", "The brush stroke paints itself on")
    i.part("legs").line((24, 44), (13, 61), w=3, role="line").line((40, 44), (51, 61), w=3, role="line").line((32, 44), (32, 57), w=2.6, role="line").line((32, 12), (32, 4.5), w=3, role="line")
    b = turn(rect(9, 10, 55, 43, 3), -2, (32, 27)); i.part("canvas").shape("paper", b)
    i.part("dot", (44, 20)).fill("pop", oval(43.5, 20, 4.8), (.8, .7)).ink(oval(43.5, 20, 4.8), w=1.7)
    i.part("stroke").ink(rounded([(16, 24), (21, 15, 5), (24, 32, 7), (31, 21, 5), (33, 34, 6), (48, 32)], False), False, 5.6, "main", .3)
    i.part("tray").shape("soft", turn(rounded([(12, 42, 2), (52, 42, 2), (52, 47.5, 2), (12, 47.5, 2)]), -2, (32, 27)), 1.9)
    return i

def add():
    i = Icon("add", "The new sheet slides in beside the page")
    i.part("page").shape("paper", turn(rect(6, 14, 37, 52, 5), -4, (22, 33)))
    for y, e in ((23, 24), (29.5, 27), (36, 23), (42.5, 26)): i.ink(turn([(12, y), (e, y)], -4, (22, 33)), False, 1.8)
    T = lambda p: turn(p, 5, (43, 31))
    i.part("sheet", (43, 52)).shape("main", T(rect(29, 10, 58, 50, 6))).hatch(*[(tuple(T([a])[0]), tuple(T([b])[0])) for a, b in (((47, 47), (54.8, 38.5)), ((51.5, 47), (55, 43.2)))])
    i.ink(T([(43.7, 22), (43.7, 38)]), False, 3.6, "onmain", .1).ink(T([(35.7, 30), (51.7, 30)]), False, 3.6, "onmain", .1)
    return i

# One-colour versions for rows, the bar and buttons: strokes on a 16 x 16 grid, 1.5 wide, round ends.
SMALL = {
 "page": "M4 2.8H12Q14 2.8 14 4.8V11.2Q14 13.2 12 13.2H4Q2 13.2 2 11.2V4.8Q2 2.8 4 2.8M2.2 6.2H13.8M4.9 9.7H9.6",
 "chat": "M7.6 3.9V3.9Q7.6 2 9.6 2H12.4Q14.4 2 14.4 4V6Q14.4 7.8 13.3 8.2M3.7 5.6H8.7Q10.7 5.6 10.7 7.6V9.6Q10.7 11.6 8.7 11.6H6.2L3.5 14V11.6Q1.7 11.4 1.7 9.6V7.6Q1.7 5.6 3.7 5.6",
 "note": "M12 5.4V4.7Q12 3.2 10.5 3.2H4Q2.5 3.2 2.5 4.7V12.3Q2.5 13.8 4 13.8H6M5.2 1.8V4.3M9.2 1.8V4.3M5.2 7.4H8.2M8.4 13.9L8.9 11.6L12.9 7.6L14.6 9.3L10.6 13.3Z",
 "repeat": "M8 4A5.1 5.1 0 1 1 7.99 4M8 6.6V9.2L9.8 10.2M1.8 4.6Q2 2.4 4.4 1.9M14.2 4.6Q14 2.4 11.6 1.9M4.4 13L3.4 14.4M11.6 13L12.6 14.4",
 "task": "M5 4.6H11Q13.2 4.6 13.2 6.8V11.2Q13.2 13.4 11 13.4H5Q2.8 13.4 2.8 11.2V6.8Q2.8 4.6 5 4.6M8 4.4V2.2M1 8.2V9.8M15 8.2V9.8M5.6 9.2L7.3 10.9L10.5 7.5",
 "easel": "M3.4 3.6H12.6Q13.6 3.6 13.6 4.6V9.8Q13.6 10.8 12.6 10.8H3.4Q2.4 10.8 2.4 9.8V4.6Q2.4 3.6 3.4 3.6M8 3.5V1.8M5 11L3.6 14.2M11 11L12.4 14.2M5.2 8.2Q6.4 5 7.8 7.2T10.8 6.6",
 "add": "M6.4 13.2H4Q2 13.2 2 11.2V4.8Q2 2.8 4 2.8H12Q14 2.8 14 4.8V6.2M8 2.9V6.2M11.4 8.6V14M8.7 11.3H14.1",
}

def plain(d):
    """SMALL's H, V, T and full-circle A written out as M, L, Q, C and Z"""
    import re
    out, x, y, q = [], 0, 0, None; f = lambda v: f"{v:.2f}".rstrip("0").rstrip(".")
    for c, a in re.findall(r"([MLHVQTAZ])([^MLHVQTAZ]*)", d):
        n = [float(v) for v in re.findall(r"-?(?:\d+\.?\d*|\.\d+)", a)]
        if c == "Z": out.append("Z"); continue
        if c == "A":
            r = n[0]; cy = y + r; k = r*.5523; X = x
            for p in ((X+k, y, X+r, cy-k, X+r, cy), (X+r, cy+k, X+k, cy+r, X, cy+r), (X-k, cy+r, X-r, cy+k, X-r, cy), (X-r, cy-k, X-k, y, X, y)): out.append("C" + " ".join(map(f, p)))
            out.append("Z"); q = None; continue
        size = {"M": 2, "L": 2, "H": 1, "V": 1, "Q": 4, "T": 2}[c]
        for i in range(0, len(n), size):
            v = n[i:i+size]
            if c == "H": v = [v[0], y]
            if c == "V": v = [x, v[0]]
            if c == "T": q = (2*x-q[0], 2*y-q[1]); v = [*q, *v]
            if c == "Q": q = (v[0], v[1])
            out.append({"H": "L", "V": "L", "T": "Q"}.get(c, c) + " ".join(map(f, v))); x, y = v[-2:]
    return "".join(out)

def swift(icons):
    case = lambda n: f".{n}"
    o = ["// Written by scripts/draw-part-icons.py: change the drawing there, not here.", "import CoreGraphics", "", "extension PartIcon {", "    static let drawn: [PartIcon: [Part]] = ["]
    for i in icons:
        o.append(f"        {case(i.name)}: {i.name}Parts,")
    o += ["    ]", "", "    static let glyphs: [PartIcon: String] = ["]
    o += [f'        {case(i.name)}: "{plain(SMALL[i.name])}",' for i in icons] + ["    ]"]
    for i in icons:
        o += ["", f"    private static let {i.name}Parts: [Part] = ["]
        for p in i.parts:
            o.append(f'        Part(name: "{p["name"]}", pivot: CGPoint(x: {p["pivot"][0]}, y: {p["pivot"][1]}), layers: [')
            o += [f'            Layer(role: .{l["role"]}, path: "{l["d"]}"),' for l in p["layers"]] + ["        ]),"]
        o.append("    ]")
    return "\n".join(o + ["}", ""])

if __name__ == "__main__":
    out = Path(sys.argv[1]); out.mkdir(parents=True, exist_ok=True)
    icons = [f() for f in (page, chat, note, repeat, task, easel, add)]
    json.dump({"grid": 64, "smallGrid": 16, "smallStroke": 1.5, "icons": [{"name": i.name, "hover": i.hover, "parts": i.parts, "small": plain(SMALL[i.name])} for i in icons]},
              open(out/"part-icons.json", "w"), indent=1)
    var = {"ink": "#26232b", "line": "#26232b", "paper": "#fffdf7", "main": "#3f8fd6", "soft": "#cfe4f7", "deep": "#1f5d96", "pop": "#f4bd45", "onmain": "#fffdf7"}
    for i in icons:
        body = "".join(f'<g id="{p["name"]}">' + "".join(f'<path class="{l["role"]}" fill="{var[l["role"]]}" d="{l["d"]}"/>' for l in p["layers"]) + "</g>" for p in i.parts)
        (out/f"{i.name}.svg").write_text(f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 64 64">{body}</svg>\n')
        (out/f"{i.name}-small.svg").write_text(f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 16 16" fill="none" stroke="currentColor" stroke-width="1.5" stroke-linecap="round" stroke-linejoin="round"><path d="{plain(SMALL[i.name])}"/></svg>\n')
    (out/"PartIconPaths.swift").write_text(swift(icons))
