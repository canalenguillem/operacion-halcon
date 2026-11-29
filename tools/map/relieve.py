"""Mapa del relieve de Puerto Brisa: colores por altura, sombreado, curvas de nivel y cimas.

Uso: python tools/map/relieve.py  →  docs/map/relieve.png
Lee la rejilla de alturas que hay en el juego (data/map/city.json, la genera tools/map/brisa.py).
"""
import base64
import json
import math
import struct
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "docs" / "map" / "relieve.png"
data = json.loads((ROOT / "data" / "map" / "city.json").read_text(encoding="utf-8"))
rel = data["relief"]
CELL, COLS, ROWS = rel["cell"], rel["cols"], rel["rows"]
GX0, GZ0 = rel["origin"]
raw = base64.b64decode(rel["data"])
vals = struct.unpack(f"<{COLS * ROWS}h", raw)
H = [[vals[r * COLS + c] * rel["scale"] for c in range(COLS)] for r in range(ROWS)]

PX = 4  # píxeles por celda de 20 m → 1 px = 5 m
PAD = 40
LEG = 330
MW, MH = COLS * PX, ROWS * PX
W, HH = MW + PAD * 2 + LEG, MH + PAD * 2
STEP = 25.0  # curva de nivel cada 25 m; maestra cada 100 m

# colores por altura (de verde a pardo y blanco en las cimas)
RAMP = [(0, (118, 168, 98)), (40, (158, 190, 112)), (100, (205, 205, 140)), (170, (220, 190, 130)),
        (250, (190, 145, 95)), (330, (150, 110, 80)), (400, (235, 230, 225))]
SEA, LAKE = (96, 146, 196), (82, 136, 190)


def ramp(h):
    for (h0, c0), (h1, c1) in zip(RAMP, RAMP[1:]):
        if h <= h1:
            t = max(0.0, (h - h0) / (h1 - h0))
            return [a + (b - a) * t for a, b in zip(c0, c1)]
    return list(RAMP[-1][1])


def hpx(x, y):
    """Altura en un píxel del mapa, interpolada entre celdas."""
    fx, fy = x / PX - 0.5, y / PX - 0.5
    c = max(0, min(COLS - 2, int(fx)))
    r = max(0, min(ROWS - 2, int(fy)))
    u, v = max(0.0, min(1.0, fx - c)), max(0.0, min(1.0, fy - r))
    a = H[r][c] + (H[r][c + 1] - H[r][c]) * u
    b = H[r + 1][c] + (H[r + 1][c + 1] - H[r + 1][c]) * u
    return a + (b - a) * v


def P(p):
    return (PAD + (p[0] - GX0) / CELL * PX, PAD + (p[1] - GZ0) / CELL * PX)


def font(size, bold=False):
    for name in (["arialbd.ttf", "DejaVuSans-Bold.ttf"] if bold else ["arial.ttf", "DejaVuSans.ttf"]):
        try:
            return ImageFont.truetype(name, size)
        except OSError:
            continue
    return ImageFont.load_default()


# ------------------------------------------------------------------ relieve
hm = [[hpx(x, y) for x in range(MW)] for y in range(MH)]
img = Image.new("RGB", (W, HH), (246, 243, 236))
mp = Image.new("RGB", (MW, MH))
px = mp.load()
for y in range(MH):
    for x in range(MW):
        h = hm[y][x]
        if h < -1.0:
            px[x, y] = SEA
            continue
        c = ramp(h)
        # sombreado con luz del noroeste
        dx = hm[y][min(MW - 1, x + 1)] - hm[y][max(0, x - 1)]
        dy = hm[min(MH - 1, y + 1)][x] - hm[max(0, y - 1)][x]
        shade = max(-0.45, min(0.45, -(dx + dy) * 0.09))
        c = [v * (1 + shade) for v in c]
        # curvas de nivel
        h_r, h_d = hm[y][min(MW - 1, x + 1)], hm[min(MH - 1, y + 1)][x]
        if h > 2 and (int(h // STEP) != int(h_r // STEP) or int(h // STEP) != int(h_d // STEP)):
            major = int(h // 100) != int(h_r // 100) or int(h // 100) != int(h_d // 100)
            k = 0.55 if major else 0.78
            c = [v * k for v in c]
        px[x, y] = tuple(int(max(0, min(255, v))) for v in c)
img.paste(mp, (PAD, PAD))
d = ImageDraw.Draw(img, "RGBA")

for lake in data["lakes"]:
    d.polygon([P(p) for p in lake["poly"]], fill=LAKE + (255,), outline=(60, 100, 150))
d.line([P(p) for p in data["river"]["line"]], fill=LAKE, width=max(2, int(data["river"]["width"] / CELL * PX)), joint="curve")

# vías principales, finas, para orientarse
nodes = data["nodes"]
for rd in data["roads"]:
    if rd["type"] in ("autovia", "avenida", "carretera"):
        w = 3 if rd["type"] == "autovia" else 2
        d.line([P(nodes[rd["a"]]), P(nodes[rd["b"]])], fill=(60, 50, 40, 150), width=w)

# cimas: máximos locales en 300 m a la redonda
peaks = []
R = 15
for r in range(R, ROWS - R, 3):
    for c in range(R, COLS - R, 3):
        h = H[r][c]
        if h < 60:
            continue
        if all(H[r + i][c + j] <= h for i in range(-R, R + 1, 3) for j in range(-R, R + 1, 3)):
            p = (GX0 + (c + 0.5) * CELL, GZ0 + (r + 0.5) * CELL)
            if all(math.dist(p, q) > 500 for q, _ in peaks):
                peaks.append((p, h))
NAMES = {"Peña Negra": (-2300, 1450), "El Fraile": (-700, 1550), "Los Altos": (2150, -1450),
         "La Meseta": (-200, -1100), "Cerro de la Horca": (500, 1450)}
fb, fs = font(15, True), font(13, True)
for p, h in peaks:
    q = P(p)
    d.polygon([(q[0], q[1] - 8), (q[0] - 7, q[1] + 5), (q[0] + 7, q[1] + 5)], fill=(40, 30, 20), outline=(255, 255, 255))
    name = next((n for n, c in NAMES.items() if math.dist(c, p) < 600
                 and min(peaks, key=lambda pk: math.dist(c, pk[0]))[0] == p), "")  # cada nombre, a su cima más cercana
    txt = f"{name} {h:.0f} m" if name else f"{h:.0f} m"
    d.text((q[0] + 10, q[1] - 8), txt, font=fb if name else fs, fill=(30, 25, 20), stroke_width=3, stroke_fill=(255, 255, 255))
for txt, p in (("Embalse de la Hoz", (-1500, 270)), ("Ría", (2300, 20)), ("Base aérea", (-2700, -780)),
               ("Aeropuerto", (2950, 1650)), ("Ciudad", (2000, -500))):
    q = P(p)
    f = font(14, True)
    d.text((q[0] - d.textlength(txt, font=f) / 2, q[1] - 7), txt, font=f, fill=(20, 40, 80), stroke_width=3, stroke_fill=(255, 255, 255))

# escala
sb = P((GX0 + 300, GZ0 + ROWS * CELL - 250))
d.rectangle([sb[0], sb[1], sb[0] + 1000 / CELL * PX, sb[1] + 10], fill=(30, 30, 30))
d.text((sb[0], sb[1] - 22), "1 km", font=font(15, True), fill=(255, 255, 255))

# ------------------------------------------------------------------ leyenda
lx = PAD + MW + 30
d.text((lx, 30), "Relieve de Puerto Brisa", font=font(24, True), fill=(30, 30, 30))
y = 70
for line in ("El que hay ahora en el juego", "(fase 1; data/map/city.json).",
             f"Curvas de nivel cada {STEP:.0f} m,", "las gruesas cada 100 m.",
             "Luz del noroeste.", f"Altura máxima: {max(max(r) for r in H):.0f} m."):
    d.text((lx, y), line, font=font(15), fill=(60, 60, 60))
    y += 21
y += 20
d.text((lx, y), "Altura", font=font(17, True), fill=(30, 30, 30))
y += 30
top = RAMP[-1][0]
bar_h = 360
for i in range(bar_h):
    h = top * (1 - i / bar_h)
    d.line([lx, y + i, lx + 40, y + i], fill=tuple(int(v) for v in ramp(h)))
d.rectangle([lx, y, lx + 40, y + bar_h], outline=(90, 90, 90))
for h in range(0, int(top) + 1, 50):
    yy = y + bar_h * (1 - h / top)
    d.line([lx + 40, yy, lx + 50, yy], fill=(60, 60, 60), width=1)
    d.text((lx + 56, yy - 8), f"{h} m", font=font(13), fill=(40, 40, 40))
y += bar_h + 30
d.rectangle([lx, y, lx + 40, y + 20], fill=SEA, outline=(90, 90, 90))
d.text((lx + 56, y + 2), "Mar", font=font(13), fill=(40, 40, 40))
y += 30
d.rectangle([lx, y, lx + 40, y + 20], fill=LAKE, outline=(90, 90, 90))
d.text((lx + 56, y + 2), "Embalse, río y ría", font=font(13), fill=(40, 40, 40))
y += 30
d.line([lx, y + 10, lx + 40, y + 10], fill=(60, 50, 40), width=3)
d.text((lx + 56, y + 2), "Vías principales", font=font(13), fill=(40, 40, 40))
y += 30
d.polygon([(lx + 20, y + 2), (lx + 13, y + 15), (lx + 27, y + 15)], fill=(40, 30, 20))
d.text((lx + 56, y + 2), "Cima (altura en metros)", font=font(13), fill=(40, 40, 40))

img.save(OUT)
print(OUT, img.size, len(peaks), "cimas")
