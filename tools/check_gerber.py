#!/usr/bin/env python3
"""Reads the factory files of a circuit board back, without anything from the game, and compares which
pads they join with what the game says. check_gerber.py BOARD.json FILES.zip [picture.png]

BOARD.json: {"w", "h", "pads": [{"x", "y", "w", "h", "hole", "copper"}]}, pads with the same copper number
belong together. Needs python3-pil and python3-numpy."""
import json, re, sys, zipfile
import numpy as np
from PIL import Image, ImageDraw

SCALE = 40  # pixels in a millimetre
MARGIN = 2.0


class Layer:
    """One Gerber file as a picture."""

    def __init__(self, text, w, h):
        self.h, self.size = h, (round((w + 2 * MARGIN) * SCALE), round((h + 2 * MARGIN) * SCALE))
        self.image = Image.new("1", self.size)
        self.pen = ImageDraw.Draw(self.image)
        self.shapes, self.shape, self.ink, self.at, self.flashes, self.lines = {}, None, 1, (0.0, 0.0), [], []
        self.area = None
        self.digits, self.unit, self.function = None, None, ""
        text = re.sub(r"\s*\n\s*", "", text)
        for block, word in re.findall(r"%(.*?)%|([^*%]*)\*", text):
            for order in block.split("*") if block else []:
                self.extended(order)
            if word:
                self.order(word)
        assert self.done, "no M02 at the end"

    done = False

    def extended(self, o):
        if o.startswith("FSLA"):
            m = re.fullmatch(r"FSLAX(\d)(\d)Y(\d)(\d)", o)
            assert m and m[1] == m[3] and m[2] == m[4], o
            self.digits = int(m[2])
        elif o.startswith("MO"):
            self.unit = {"MM": 1.0, "IN": 25.4}[o[2:]]
        elif o.startswith("ADD"):
            m = re.fullmatch(r"ADD(\d+)([A-Za-z_][\w.]*),?(.*)", o)
            self.shapes[int(m[1])] = (m[2], [float(v) * self.unit for v in m[3].split("X") if v])
        elif o in ("LPD", "LPC"):
            self.ink = int(o == "LPD")
        elif o.startswith("TF.FileFunction"):
            self.function = o.split(",", 1)[1]
        elif o and o[0] not in "T" and o not in ("LMN", "LR0.0", "LS1.0", "LR0", "LS1"):
            raise ValueError("unknown: " + o)

    def order(self, o):
        if o.startswith("G04"):
            return
        o = re.sub(r"^G0*1(?=\D|$)", "", o)
        if o in ("", "G75", "G74", "G71", "G90"):
            return
        if o == "M02":
            self.done = True
        elif o == "G36":
            self.area = []
        elif o == "G37":
            self.fill()
            self.area = None
        elif re.fullmatch(r"D[1-9]\d+", o):
            self.shape = self.shapes[int(o[1:])]
        else:
            m = re.fullmatch(r"(?:X(-?\d+))?(?:Y(-?\d+))?D0*([123])", o)
            assert m, "can't read " + o
            to = tuple(self.at[i] if m[i + 1] is None else int(m[i + 1]) / 10**self.digits * self.unit for i in (0, 1))
            if self.area is not None:
                if m[3] == "2":
                    self.fill()
                    self.area = [to]
                else:
                    self.area.append(to)
            elif m[3] == "1":
                self.line(self.at, to)
            elif m[3] == "3":
                self.flash(to)
            self.at = to

    def px(self, p):
        return ((p[0] + MARGIN) * SCALE, (self.h - p[1] + MARGIN) * SCALE)

    def fill(self):
        if self.area:
            assert self.area[0] == self.area[-1], "an area that isn't closed"
            self.pen.polygon([self.px(p) for p in self.area], fill=self.ink)
        self.area = []

    def dot(self, p, wide):
        (x, y), r = self.px(p), wide * SCALE / 2
        self.pen.ellipse([x - r, y - r, x + r, y + r], fill=self.ink)

    def line(self, a, b):
        kind, (wide, *_) = self.shape
        assert kind == "C", "only round pens draw lines"
        self.lines.append((a, b, wide))
        (x1, y1), (x2, y2) = self.px(a), self.px(b)
        long = np.hypot(x2 - x1, y2 - y1)
        if long > 0:
            nx, ny = (y1 - y2) / long * wide * SCALE / 2, (x2 - x1) / long * wide * SCALE / 2
            self.pen.polygon([(x1 + nx, y1 + ny), (x2 + nx, y2 + ny), (x2 - nx, y2 - ny), (x1 - nx, y1 - ny)], fill=self.ink)
        self.dot(a, wide)
        self.dot(b, wide)

    def flash(self, p):
        kind, s = self.shape
        self.flashes.append((p, kind, s))
        if kind == "C":
            self.dot(p, s[0])
        elif kind == "R":
            x, y = self.px(p)
            self.pen.rectangle([x - s[0] * SCALE / 2, y - s[1] * SCALE / 2, x + s[0] * SCALE / 2, y + s[1] * SCALE / 2], fill=self.ink)
        else:
            raise ValueError("a shape this can't draw: " + kind)

    def bits(self):
        return np.array(self.image)


def pieces(bits):
    """Numbers every connected piece, 0 for nothing there. Pixels that only touch at a corner don't count."""
    out = np.zeros(bits.shape, np.int32)
    up = [0]

    def root(a):
        while up[a] != a:
            up[a] = up[up[a]]
            a = up[a]
        return a

    before = []
    for y, row in enumerate(bits):
        edge = np.flatnonzero(np.diff(np.concatenate(([0], row.astype(np.int8), [0]))))
        now, k = [], 0
        for a, b in zip(edge[::2], edge[1::2]):
            n = 0
            while k < len(before) and before[k][1] <= a:
                k += 1
            j = k
            while j < len(before) and before[j][0] < b:
                if n:
                    up[root(before[j][2])] = root(n)
                else:
                    n = before[j][2]
                j += 1
            if not n:
                n = len(up)
                up.append(n)
            out[y, a:b] = n
            now.append((a, b, n))
        before = now
    return np.array([root(i) for i in range(len(up))])[out]


def drills(text):
    sizes, out, now, scale = {}, [], None, None
    lines = text.split()
    assert lines[0] == "M48" and lines[-1] == "M30"
    for l in lines:
        if l == "METRIC":
            scale = 1.0
        elif m := re.fullmatch(r"T(\d+)C([\d.]+)", l):
            sizes[int(m[1])] = float(m[2])
        elif m := re.fullmatch(r"T(\d+)", l):
            now = sizes.get(int(m[1]))
        elif m := re.fullmatch(r"X(-?[\d.]+)Y(-?[\d.]+)", l):
            out.append((float(m[1]) * scale, float(m[2]) * scale, now))
    return out


def main():
    board = json.load(open(sys.argv[1]))
    files = {n.rsplit(".", 1)[-1]: t for n, t in ((n, zipfile.ZipFile(sys.argv[2]).read(n).decode()) for n in zipfile.ZipFile(sys.argv[2]).namelist())}
    w, h, pads = board["w"], board["h"], board["pads"]
    layers = {k: Layer(files[k], w, h) for k in ("gtl", "gbl", "gts", "gbs", "gto", "gm1", "gtp") if k in files}
    holes = drills(files["drl"])
    spot = lambda x, y: (round((y + MARGIN) * SCALE), round((x + MARGIN) * SCALE))
    # The outline is the size of the board.
    ends = [p for a, b, _ in layers["gm1"].lines for p in (a, b)]
    assert (min(p[0] for p in ends), min(p[1] for p in ends), max(p[0] for p in ends), max(p[1] for p in ends)) == (0, 0, w, h), "outline"
    # Every pad has its hole, its opening in the paint, and its paste if it is flat.
    at = {(round(x, 3), round(h - y, 3)): d for x, y, d in holes}
    for p in pads:
        assert abs(at.get((round(p["x"], 3), round(p["y"], 3)), 0.0) - p["hole"]) < 1e-6, f"hole of {p}"
        inside = 0 < p["x"] < w and 0 < p["y"] < h
        for k in ("gts", "gbs") if p["hole"] else ("gts", "gtp"):
            assert not inside or layers[k].bits()[spot(p["x"], p["y"])], f"{k} at {p}"
    # What the copper joins. Holes join the two sides.
    front, back = pieces(layers["gtl"].bits()), pieces(layers["gbl"].bits())
    up = {}

    def root(a):
        while up.get(a, a) != a:
            a = up[a]
        return a

    for x, y, _ in holes:
        a, b = ("f", front[spot(x, h - y)]), ("b", back[spot(x, h - y)])
        assert a[1] and b[1], f"a hole without copper at {x}, {y}"
        up[root(a)] = root(b)
    here = [root(("f", front[spot(p["x"], p["y"])])) for p in pads]
    to, fro = {}, {}
    wrong = [i for i, (p, c) in enumerate(zip(pads, here)) if to.setdefault(p["copper"], c) != c or fro.setdefault(c, p["copper"]) != p["copper"]]
    assert not wrong, f"the files join something else at {[(pads[i]['x'], pads[i]['y']) for i in wrong[:5]]}"
    if len(sys.argv) > 3:
        out = np.zeros((*front.shape, 3), np.uint8)
        out[back > 0] = (30, 70, 160)
        out[front > 0] = (200, 60, 50)
        out[layers["gto"].bits()] = (240, 240, 240)
        out[layers["gm1"].bits()] = (240, 220, 60)
        Image.fromarray(out).save(sys.argv[3])
    print(f"{len(pads)} pads in {len(to)} pieces of copper, {len(holes)} holes, {len(layers)} layers: as the game says")


if __name__ == "__main__":
    main()
