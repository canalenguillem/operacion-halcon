"""Boceto 6 de Puerto Brisa (el diseño del mapa nuevo; solo dibuja docs/map/boceto_brisa.png).

Uso: python tools/map/boceto_brisa.py

Isla original con una ciudad partida por una ría. Boceto 6: ronda de autopista que rodea toda la isla
(con el Puente de la Bocana en la boca de la ría), el centro es moderno (rascacielos, sin casco medieval),
más puntos de interés y un tercer aeródromo, de tierra y sin vigilancia, en la meseta.

Calles generadas según el tipo de barrio (centro de rascacielos, ensanche en cuadrícula con
chaflanes, curvas de nivel en las colinas, callejuelas en las chabolas, manzanas grandes en el
polígono), relieve, autopistas con enlaces y pasos elevados, tren, puentes, zona roja y zona de droga.
Coordenadas del juego en metros: x hacia el este, z hacia el sur. Solo dibuja una imagen.
"""
import math
import random
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont, ImageFilter

OUT = Path(__file__).resolve().parents[2] / "docs" / "map" / "boceto_brisa.png"
R = random.Random(42)

# ================================================================== geografía
COAST_KEY = [
    (-3300, -1700), (-2900, -1950), (-2100, -2250), (-1500, -2150), (-1100, -2000), (-700, -2150),
    (0, -2350), (800, -2250), (1500, -2100), (2200, -1950), (2900, -1600), (3400, -1000), (3650, -420),
    # ría: orilla norte hacia dentro y orilla sur hacia fuera
    (3500, -230), (3050, -210), (2600, -200), (2150, -160), (1700, -110), (1350, -70),
    (1350, 70), (1700, 120), (2150, 190), (2600, 240), (3050, 260), (3550, 280),
    (3750, 800), (3550, 1450), (3200, 1950), (2500, 2300), (1500, 2420), (500, 2300), (-500, 2450),
    (-1500, 2300), (-2400, 1950), (-3200, 1450), (-4100, 650), (-4250, -300), (-3900, -1300),
]
CALM = set(COAST_KEY[13:25])


def densify(pts, step=60.0, amp=55.0, calm=None):
    out = []
    ph = R.uniform(0, 6.28)
    walked = 0.0
    for a, b in zip(pts, pts[1:] + pts[:1]):
        dd = math.dist(a, b)
        n = max(1, int(dd // step))
        nx, nz = -(b[1] - a[1]) / dd, (b[0] - a[0]) / dd
        quiet = calm is not None and a in calm and b in calm
        for i in range(n):
            t = i / n
            walked += dd / n
            w = 0 if quiet else amp * (math.sin(walked / 240 + ph) * 0.6 + math.sin(walked / 73) * 0.4)
            out.append((a[0] + (b[0] - a[0]) * t + nx * w, a[1] + (b[1] - a[1]) * t + nz * w))
    return out


COAST = densify(COAST_KEY, calm=CALM)
RIVER = [(1350, 0), (900, 60), (400, 200), (-100, 250), (-500, 330), (-800, 300)]  # de la presa a la ría
LAKE = densify([(-850, 180), (-1100, 0), (-1500, -80), (-1900, 50), (-2150, 300), (-1900, 520),
                (-1500, 600), (-1200, 520), (-950, 420)], 45, 35)
DAM = ((-830, 200), (-860, 420))
MARSH = [(2150, 1150), (2900, 1050), (3500, 1300), (3350, 1800), (2700, 2050), (2100, 1700)]
ISLOTE = densify([(3900, -1500), (4100, -1650), (4250, -1500), (4050, -1380)], 30, 10)

# ------------------------------------------------------------------ relieve: el del juego (ver height)


def seg_dist(p, a, b):
    ax, az = b[0] - a[0], b[1] - a[1]
    L = ax * ax + az * az
    t = 0 if L == 0 else max(0, min(1, ((p[0] - a[0]) * ax + (p[1] - a[1]) * az) / L))
    return math.hypot(p[0] - a[0] - ax * t, p[1] - a[1] - az * t)


def polyline_dist(p, line):
    return min(seg_dist(p, a, b) for a, b in zip(line, line[1:]))


def _load_relief():
    """La rejilla de alturas del juego (data/map/city.json, la genera brisa.py)."""
    import base64
    import json
    import struct
    rel = json.loads((OUT.parents[2] / "data" / "map" / "city.json").read_text(encoding="utf-8"))["relief"]
    vals = struct.unpack(f"<{rel['cols'] * rel['rows']}h", base64.b64decode(rel["data"]))
    return rel, vals


RELIEF, RELIEF_VALS = _load_relief()


def height(p):
    """Altura del terreno del juego en un punto (0 en el agua)."""
    rel = RELIEF
    fx = (p[0] - rel["origin"][0]) / rel["cell"]
    fz = (p[1] - rel["origin"][1]) / rel["cell"]
    c = max(0, min(rel["cols"] - 2, int(fx)))
    r = max(0, min(rel["rows"] - 2, int(fz)))
    u, v = max(0.0, min(1.0, fx - c)), max(0.0, min(1.0, fz - r))
    cols = rel["cols"]
    g = RELIEF_VALS
    a = g[r * cols + c] + (g[r * cols + c + 1] - g[r * cols + c]) * u
    b = g[(r + 1) * cols + c] + (g[(r + 1) * cols + c + 1] - g[(r + 1) * cols + c]) * u
    return max(0.0, (a + (b - a) * v) * rel["scale"])


# ================================================================== barrios y calles
def circle(c, r, n=30, wob=0.0):
    return [(c[0] + r * (1 + wob * math.sin(i * 2.3)) * math.cos(i / n * 6.283),
             c[1] + r * (1 + wob * math.sin(i * 2.3)) * math.sin(i / n * 6.283)) for i in range(n)]


# tipo de trama: medieval, ensanche, colina, chabolas, poligono, bloques, playa, puerto, pueblo, jardin
DISTRICTS = [
    # (clave, nombre, descripción, trama, color, polígono, extra)
    ("centro", "Centro", "rascacielos, ayuntamiento, plaza mayor, tiendas", "torres", (190, 198, 220),
     [(2700, -230), (2650, -650), (2900, -900), (3300, -830), (3450, -500), (3420, -240)], {"ang": 0.12}),
    ("ensanche", "El Ensanche", "cuadrícula con chaflanes, comercios, oficinas", "ensanche", (214, 206, 190),
     [(1500, -150), (1450, -1000), (2650, -1000), (2650, -650), (2700, -220), (2150, -170)], {"ang": 0.12}),
    ("ribera", "Nueva Ribera", "pisos nuevos, parque fluvial y museo junto a la ría", "bloques", (200, 206, 218),
     [(500, -130), (500, -520), (1450, -520), (1450, -110), (900, -60)], {"ang": -0.05}),
    ("sanroque", "San Roque", "barrio obrero de bloques, colegio, polideportivo", "bloques", (208, 200, 188),
     [(400, -540), (500, -1100), (1450, -1100), (1450, -540)], {"ang": 0.3}),
    ("altos", "Los Altos", "villas en la colina, calles en curva, miradores", "colina", (170, 205, 150),
     [(1250, -1150), (1500, -1850), (2300, -2000), (2900, -1650), (2800, -1050), (1600, -1050)], {"c": (2150, -1450)}),
    ("levante", "Playa de Levante", "paseo, hoteles, apartamentos", "playa", (232, 205, 220),
     [(2850, -1050), (2950, -1580), (3350, -1050), (3550, -600), (3300, -900)], {"ang": 0.9}),
    ("puerto", "El Puerto", "muelles, contenedores, astilleros, ferris", "puerto", (180, 192, 200),
     [(2600, 260), (3550, 300), (3700, 800), (3200, 950), (2600, 700)], {"ang": 0.05}),
    ("farol", "Barrio del Farol", "zona roja: clubs, neones, sex shops, pensiones", "denso", (232, 150, 170),
     [(2000, 210), (2600, 260), (2600, 650), (2100, 650)], {"fine": True}),
    ("sanlazaro", "San Lázaro", "torres de los 70 medio vacías, narcopisos", "bloques", (190, 170, 160),
     [(1400, 650), (1400, 220), (2000, 210), (2100, 650), (1800, 900)], {"ang": -0.4}),
    ("canas", "Las Cañas", "chabolas entre los cañaverales, punto de venta", "chabolas", (196, 165, 130),
     [(1500, 900), (1800, 900), (2100, 650), (2600, 700), (2400, 1100), (2150, 1150), (1650, 1250)], {}),
    ("fundicion", "La Fundición", "polígono, naves, desguaces, central eléctrica", "poligono", (196, 192, 180),
     [(400, 300), (1350, 150), (1400, 650), (1500, 900), (1600, 1250), (700, 1150), (350, 800)], {"ang": 0.08}),
    # pueblos
    ("villalba", "Villalba de la Sierra", "pueblo de montaña: plaza, iglesia, bar", "pueblo", (225, 200, 165),
     circle((-2250, 820), 260, wob=0.15), {}),
    ("morena", "Cala Morena", "pueblo pesquero, lonja, chiringuito", "pueblo", (225, 205, 175),
     [(-1500, -1950), (-1100, -1900), (-800, -2000), (-900, -1700), (-1400, -1650)], {}),
    ("santamarta", "Santa Marta", "aldea de la meseta, bodega", "pueblo", (225, 205, 175),
     circle((-500, -1350), 170, wob=0.2), {}),
]
AIRPORT = [(2550, 1250), (3550, 1500), (3300, 2000), (2300, 1750)]
AIRPORT_RW = [((2450, 1600), (3400, 1850)), ((2600, 1430), (3450, 1650))]
BASE = [(-3250, -1100), (-2050, -1100), (-2050, -450), (-3250, -450)]
BASE_RW = ((-3150, -760), (-2150, -820))
AERODROMO = [(-50, -1500), (950, -1380), (930, -1220), (-70, -1340)]  # tercer aeródromo: tierra, sin valla
AERODROMO_RW = ((50, -1400), (850, -1300))
CEMENTERIO = [(800, -1300), (1100, -1300), (1100, -1150), (800, -1150)]
ESTADIO = (950, -800)
VERTEDERO = [(-300, 900), (100, 850), (150, 1150), (-250, 1200)]

# ------------------------------------------------------------------ vías principales
AUTOPISTAS = [  # (nombre, puntos, carriles por sentido)
    ("AP-1 Autopista del Oeste", [(1100, -800), (300, -850), (-500, -700), (-1300, -600), (-2000, -650), (-2600, -300), (-3100, 100), (-3500, 400), (-3850, 450)], 3),
    ("A-7 Autovía de la Costa", [(3200, -1250), (2400, -2000), (1400, -2000), (1100, -1500), (1100, -800), (1150, -300),
                                 (1150, 400), (1300, 1000), (1900, 1300), (2450, 1450)], 3),
    ("Ronda Sur", [(1150, 400), (1900, 1000), (2600, 1050), (3300, 900)], 2),
    ("Ronda Norte", [(1100, -1150), (1600, -1050), (2300, -1000), (2850, -1050), (3200, -1250)], 2),
    ("AP-0 Ronda de la Isla", [(3200, -1250), (2400, -2000), (1400, -2000), (600, -2050), (-200, -1950), (-800, -1600),
                               (-1500, -1550), (-2100, -1750), (-2800, -1450), (-3550, -1050), (-3950, -400), (-3850, 450),
                               (-3400, 1000), (-2950, 1500), (-2350, 1800), (-1500, 2050), (-500, 2150), (500, 2050),
                               (1200, 1750), (1700, 1450), (1900, 1300), (2300, 1100), (2600, 1050), (3300, 900),
                               (3480, 550), (3480, 300), (3480, -260), (3520, -650), (3350, -1000), (3200, -1250)], 2),
]
AVENIDAS = [
    [(3420, -260), (2700, -230), (2150, -190), (1500, -150), (900, -80), (500, -140)],  # Paseo de la Ría
    [(1450, -1000), (2650, -230)],  # Diagonal del Ensanche
    [(2600, -210), (2600, 260)],  # Puente Viejo (piedra)
    [(2000, -170), (2000, 210)],  # Puente de Hierro (coches y tren)
    [(2600, 260), (2600, 700), (2400, 1100), (2550, 1300)],  # Avenida del Puerto al aeropuerto
    [(1450, -520), (500, -520)],
    [(2300, -1000), (2250, -1600), (2600, -1800)],
    [(400, 300), (-100, 250), (-800, 330)],  # carretera del valle hasta la presa
]
CARRETERAS = [
    [(-860, 420), (-1300, 700), (-1800, 800), (-2250, 950), (-2700, 1150), (-3100, 1150), (-3500, 900)],  # a Villalba
    [(-1300, 700), (-1500, 1000), (-1350, 1250), (-1550, 1450), (-1350, 1650), (-1500, 1900), (-1200, 2150)],  # Las Revueltas a Cala Negra
    [(-500, -700), (-500, -1350), (-900, -1700), (-1200, -1850)],  # a Santa Marta y Cala Morena
    [(-500, -1350), (300, -1700), (800, -2050)],
    [(-2600, -300), (-2250, 950)],
    [(1300, 1000), (900, 1400), (500, 2050)],  # de La Fundición a la costa sur
    [(-800, -1600), (-1150, -1800)],  # bajada a Cala Morena
    [(-800, 330), (-1200, 0), (-1600, -150), (-2000, -150), (-2600, -300)],  # norte del embalse
]
TREN = [(1650, -620), (1900, -400), (2000, -170), (2000, 210), (1950, 600), (2100, 1000), (2650, 1500),  # cercanías al aeropuerto
        ]
TREN_O = [(1650, -620), (900, -650), (100, -600), (-600, -450), (-1300, -380), (-2000, -300), (-2450, 150), (-2400, 650), (-2250, 950)]  # al pueblo
TUNNELS = [((-2420, 50), (-2420, 600))]

# puntos de interés
POIS = [
    (1, "Torre Brisa (rascacielos, helipuerto)", 3100, -520, "lm"),
    (2, "Plaza Mayor y Ayuntamiento", 2950, -330, "lm"),
    (3, "Centro comercial Bahía", 3250, -750, "vd"),
    (4, "Estación Central", 1650, -620, "pt"),
    (5, "Hospital General", 2200, -800, "vd"),
    (6, "Comisaría central", 2450, -450, "vd"),
    (7, "Museo de la Ribera", 1000, -300, "lm"),
    (8, "Estadio Municipal", 950, -800, "vd"),
    (9, "Centro comercial San Roque", 600, -950, "vd"),
    (10, "Universidad", 1900, -1250, "vd"),
    (11, "Mirador de Los Altos", 2150, -1550, "na"),
    (12, "Paseo, hoteles y noria de Levante", 3150, -1200, "ac"),
    (13, "Terminal de ferris", 3300, 450, "pt"),
    (14, "Astilleros", 3450, 700, "lm"),
    (15, "Calle de los Neones (clubs)", 2300, 430, "rj"),
    (16, "Torres de San Lázaro (narcopisos)", 1700, 500, "dr"),
    (17, "Las Cañas: punto de venta", 2100, 950, "dr"),
    (18, "Desguace y coches quemados", 1100, 1000, "dr"),
    (19, "Central eléctrica", 600, 600, "vd"),
    (20, "Aeropuerto (inicio)", 2950, 1700, "pt"),
    (21, "Las Marismas (aves, barcas)", 3000, 1300, "na"),
    (22, "Presa y Embalse de la Hoz", -850, 300, "na"),
    (23, "Cañón del río (kayak, puente colgante)", -400, 290, "na"),
    (24, "Base aérea (caza)", -2650, -780, "mi"),
    (25, "Peña Negra: radar y batería", -2300, 1500, "mi"),
    (26, "Las Revueltas: carretera de curvas", -1450, 1300, "ac"),
    (27, "Cala Negra (playa escondida)", -1200, 2250, "na"),
    (28, "Villalba: plaza e iglesia", -2250, 950, "lm"),
    (29, "Cala Morena: lonja", -1150, -1950, "lm"),
    (30, "Bodega y viñedos de la meseta", -900, -1000, "vd"),
    (31, "Faro del Cabo Oeste: batería", -4100, 100, "mi"),
    (32, "Cementerio", 950, -1220, "vd"),
    (33, "Vertedero", -100, 1030, "dr"),
    (34, "Gasolinera y área de servicio", -1300, -600, "vd"),
    (35, "Cárcel en el Islote del Moro", 4080, -1520, "lm"),
    (36, "Monasterio de Santa Clara", -3000, 1250, "lm"),
    (37, "Autódromo / karts", -1100, -1250, "ac"),
    (38, "Puente Nuevo (atirantado)", 1150, 0, "pt"),
    (39, "Puente de la Bocana (colgante)", 3480, 20, "pt"),
    (40, "Aeródromo de la Meseta (avionetas)", 450, -1300, "pt"),
    (41, "Club náutico y puerto deportivo", 3500, -850, "ac"),
    (42, "Campo de golf de Los Altos", 1700, -1700, "ac"),
    (43, "Mansión del narco", 2600, -1750, "dr"),
    (44, "Armería", 1850, -700, "vd"),
    (45, "Concesionario y taller tuning", 700, 300, "vd"),
    (46, "Estudios de cine", 1050, 650, "ac"),
    (47, "Parque de bomberos", 1800, -950, "vd"),
    (48, "Estación de autobuses", 2350, -280, "pt"),
    (49, "Antena de TV de El Fraile", -1300, 1650, "lm"),
    (50, "Cantera", -1750, 1250, "vd"),
    (51, "Parque eólico de la meseta", 200, -1050, "na"),
    (52, "Cortijo abandonado (laboratorio)", -2900, 600, "dr"),
    (53, "Camping y calas del sur", 200, 2250, "na"),
    (54, "Discoteca de playa", -650, -2050, "ac"),
    (55, "Rancho de caballos", -1800, -1150, "vd"),
    (56, "Faro del Norte", 0, -2250, "lm"),
]
GROUP = {
    "lm": ((120, 60, 20), "Monumentos y lugares"), "vd": ((60, 100, 160), "Vida cotidiana"),
    "ac": ((150, 40, 130), "Ocio"), "na": ((40, 120, 60), "Naturaleza"), "pt": ((20, 90, 180), "Transporte"),
    "rj": ((230, 40, 120), "Zona roja"), "dr": ((60, 60, 60), "Droga y marginalidad"), "mi": ((190, 30, 30), "Misión"),
}
BATTERIES = [(-3050, -1000), (-2200, -1000), (-2250, -550), (-2300, 1500), (-4100, 100)]
CAR_ROUTE = [(2950, 1600), (2450, 1450), (1900, 1300), (1300, 1000), (1150, 400), (1150, -300), (1100, -800), (300, -850),
             (-500, -700), (-1300, -600), (-2000, -650), (-2150, -760)]

# ================================================================== dibujo
X0, X1, Z0, Z1 = -4550.0, 4400.0, -2700.0, 2750.0
K = 0.27
PAD = 30
LEG = 660
W = int((X1 - X0) * K) + PAD * 2
H = int((Z1 - Z0) * K) + PAD * 2


def P(p):
    return (PAD + (p[0] - X0) * K, PAD + (p[1] - Z0) * K)


def font(size, bold=False):
    for name in (["arialbd.ttf", "DejaVuSans-Bold.ttf"] if bold else ["arial.ttf", "DejaVuSans.ttf"]):
        try:
            return ImageFont.truetype(name, size)
        except OSError:
            continue
    return ImageFont.load_default()


def point_in(p, poly):
    x, z = p
    inside = False
    j = len(poly) - 1
    for i in range(len(poly)):
        xi, zi = poly[i]
        xj, zj = poly[j]
        if (zi > z) != (zj > z) and x < (xj - xi) * (z - zi) / (zj - zi + 1e-12) + xi:
            inside = not inside
        j = i
    return inside


def smooth(pts, n=10):
    if len(pts) < 3:
        return pts
    ext = [pts[0]] + pts + [pts[-1]]
    out = []
    for i in range(1, len(ext) - 2):
        p0, p1, p2, p3 = ext[i - 1], ext[i], ext[i + 1], ext[i + 2]
        for k in range(n):
            t = k / n
            out.append(tuple(0.5 * ((2 * p1[j]) + (-p0[j] + p2[j]) * t + (2 * p0[j] - 5 * p1[j] + 4 * p2[j] - p3[j]) * t * t
                                    + (-p0[j] + 3 * p1[j] - 3 * p2[j] + p3[j]) * t ** 3) for j in range(2)))
    out.append(pts[-1])
    return out


def bbox(poly):
    xs = [p[0] for p in poly]
    zs = [p[1] for p in poly]
    return min(xs), min(zs), max(xs), max(zs)


# ------------------------------------------------------------------ generadores de calles (en metros)
def warped_grid(poly, step, warp, drop, ang=0.0, seed=0):
    """Cuadrícula deformada: con mucho `warp` y `drop` parece un casco medieval o unas chabolas."""
    rnd = random.Random(seed)
    x0, z0, x1, z1 = bbox(poly)
    cx, cz = (x0 + x1) / 2, (z0 + z1) / 2
    half = max(x1 - x0, z1 - z0) * 0.8
    n = int(half / step) + 1
    ca, sa = math.cos(ang), math.sin(ang)
    node = {}
    for i in range(-n, n + 1):
        for j in range(-n, n + 1):
            u, v = i * step + rnd.uniform(-warp, warp), j * step + rnd.uniform(-warp, warp)
            node[(i, j)] = (cx + u * ca - v * sa, cz + u * sa + v * ca)
    segs = []
    for i in range(-n, n + 1):
        for j in range(-n, n + 1):
            for di, dj in ((1, 0), (0, 1)):
                b = (i + di, j + dj)
                if b in node and rnd.random() > drop:
                    a = node[(i, j)]
                    if point_in(a, poly) or point_in(node[b], poly):
                        segs.append((a, node[b]))
    return segs


def ensanche(poly, step, ang, seed=0):
    """Manzanas cuadradas con chaflán en cada esquina (se dibujan como contorno de manzana)."""
    x0, z0, x1, z1 = bbox(poly)
    cx, cz = (x0 + x1) / 2, (z0 + z1) / 2
    half = max(x1 - x0, z1 - z0) * 0.8
    n = int(half / step) + 1
    ca, sa = math.cos(ang), math.sin(ang)
    blocks = []
    street = 20.0
    ch = 14.0
    for i in range(-n, n):
        for j in range(-n, n):
            u0, v0 = i * step + street / 2, j * step + street / 2
            s = step - street
            loc = [(u0 + ch, v0), (u0 + s - ch, v0), (u0 + s, v0 + ch), (u0 + s, v0 + s - ch), (u0 + s - ch, v0 + s),
                   (u0 + ch, v0 + s), (u0, v0 + s - ch), (u0, v0 + ch)]
            pts = [(cx + u * ca - v * sa, cz + u * sa + v * ca) for u, v in loc]
            mid = (sum(p[0] for p in pts) / 8, sum(p[1] for p in pts) / 8)
            if point_in(mid, poly):
                blocks.append(pts)
    return blocks


def hill_streets(poly, c, seed=0):
    """Calles que siguen las curvas de nivel de la colina, con rampas en zigzag y fondos de saco."""
    rnd = random.Random(seed)
    segs, culs = [], []
    for k, r in enumerate(range(150, 900, 85)):
        ph = rnd.uniform(0, 6.28)
        pts = []
        for i in range(0, 361, 4):
            a = math.radians(i)
            rr = r * (1 + 0.12 * math.sin(3 * a + ph) + 0.06 * math.sin(5 * a + k))
            pts.append((c[0] + rr * math.cos(a), c[1] + rr * 0.8 * math.sin(a)))
        run = []
        for p in pts:
            if point_in(p, poly):
                run.append(p)
            elif len(run) > 1:
                segs.append(run)
                run = []
            else:
                run = []
        if len(run) > 1:
            segs.append(run)
        # fondos de saco hacia fuera
        for _ in range(4):
            a = rnd.uniform(0, 6.28)
            rr = r * (1 + 0.12 * math.sin(3 * a + ph) + 0.06 * math.sin(5 * a + k))
            p = (c[0] + rr * math.cos(a), c[1] + rr * 0.8 * math.sin(a))
            q = (p[0] + 45 * math.cos(a + 0.4), p[1] + 45 * 0.8 * math.sin(a + 0.4))
            if point_in(p, poly) and point_in(q, poly):
                segs.append([p, q])
                culs.append(q)
    # rampas que bajan en zigzag
    for a0 in range(0, 360, 50):
        a = math.radians(a0 + rnd.uniform(-10, 10))
        pts = []
        for k, r in enumerate(range(150, 900, 85)):
            off = 0.09 if k % 2 else -0.09
            pts.append((c[0] + r * math.cos(a + off), c[1] + r * 0.8 * math.sin(a + off)))
        run = [p for p in pts if point_in(p, poly)]
        if len(run) > 1:
            segs.append(run)
    return segs, culs


def towers(poly, step, ang, seed=0, size=(26, 60)):
    rnd = random.Random(seed)
    x0, z0, x1, z1 = bbox(poly)
    out = []
    ca, sa = math.cos(ang), math.sin(ang)
    for i in range(int((x1 - x0) / step) + 3):
        for j in range(int((z1 - z0) / step) + 3):
            u, v = x0 - step + i * step + step / 2, z0 - step + j * step + step / 2
            if rnd.random() < 0.25:
                continue
            w, dd = size if rnd.random() < 0.5 else (size[1], size[0])
            c = (u, v)
            if not point_in(c, poly):
                continue
            pts = [(c[0] + x * ca - z * sa, c[1] + x * sa + z * ca) for x, z in ((-w / 2, -dd / 2), (w / 2, -dd / 2), (w / 2, dd / 2), (-w / 2, dd / 2))]
            out.append(pts)
    return out


# ------------------------------------------------------------------ lienzo y relieve
img = Image.new("RGB", (W + LEG, H), (82, 136, 186))
mask = Image.new("L", (W, H), 0)
md = ImageDraw.Draw(mask)
md.polygon([P(p) for p in COAST], fill=255)
md.polygon([P(p) for p in ISLOTE], fill=255)
img.paste((116, 170, 206), (0, 0), mask.filter(ImageFilter.GaussianBlur(24)).point(lambda v: min(255, v * 2)))

cell = 25.0
gw, gh = int((X1 - X0) / cell), int((Z1 - Z0) / cell)
relief = Image.new("RGB", (gw, gh))
px = relief.load()
H_MAX = 380.0
for j in range(gh):
    for i in range(gw):
        p = (X0 + (i + 0.5) * cell, Z0 + (j + 0.5) * cell)
        h = height(p)
        t = min(1.0, h / H_MAX)
        if t < 0.25:
            c = [b + (a - b) * (t / 0.25) for a, b in zip((150, 168, 104), (190, 194, 138))]
        elif t < 0.6:
            u = (t - 0.25) / 0.35
            c = [a + (b - a) * u for a, b in zip((150, 168, 104), (112, 140, 86))]
        else:
            u = (t - 0.6) / 0.4
            c = [a + (b - a) * u for a, b in zip((112, 140, 86), (170, 158, 134))]
        dh = height((p[0] - cell, p[1] - cell)) - h
        shade = max(-55, min(55, dh * 2.2))
        px[i, j] = tuple(int(max(0, min(255, v - shade))) for v in c)
relief = relief.resize((int((X1 - X0) * K), int((Z1 - Z0) * K)), Image.BICUBIC)
land = Image.new("RGB", (W, H), (190, 194, 138))
land.paste(relief, (PAD, PAD))
img.paste(land, (0, 0), mask)
d = ImageDraw.Draw(img, "RGBA")

# curvas de nivel cada 50 m
for j in range(gh - 1):
    for i in range(gw - 1):
        p = (X0 + (i + 0.5) * cell, Z0 + (j + 0.5) * cell)
        h0 = height(p)
        h1 = height((p[0] + cell, p[1]))
        h2 = height((p[0], p[1] + cell))
        for h_ in (h1, h2):
            if int(h0 // 50) != int(h_ // 50) and max(h0, h_) > 40:
                q = P(p)
                d.point(q, fill=(90, 80, 60, 120))
for poly in (COAST, ISLOTE):
    d.line([P(p) for p in poly + poly[:1]], fill=(224, 210, 162), width=4)

# agua interior: río, embalse, marismas
d.line([P(p) for p in smooth(RIVER)], fill=(82, 136, 186), width=int(60 * K) + 4)
d.polygon([P(p) for p in LAKE], fill=(70, 128, 182), outline=(205, 205, 175))
d.line([P(DAM[0]), P(DAM[1])], fill=(160, 160, 160), width=8)
d.polygon([P(p) for p in MARSH], fill=(120, 160, 140, 170))
for _ in range(400):
    p = (R.uniform(2100, 3500), R.uniform(1050, 2050))
    if point_in(p, MARSH):
        q = P(p)
        d.line([q[0], q[1], q[0] + R.uniform(-2, 2), q[1] - 5], fill=(80, 110, 70), width=1)

# campo: viñedos en la meseta, pinares en la sierra, olivos y huertas
rnd = random.Random(7)
urban = [dd[5] for dd in DISTRICTS] + [AIRPORT, BASE, LAKE, MARSH]
for _ in range(16000):
    p = (rnd.uniform(-3950, 3700), rnd.uniform(-2300, 2400))
    if not point_in(p, COAST) or any(point_in(p, u) for u in urban):
        continue
    q = P(p)
    h = height(p)
    if h > 120:
        if rnd.random() < 0.6:
            d.ellipse([q[0] - 3, q[1] - 3, q[0] + 3, q[1] + 3], fill=(55, 96, 50))
    elif -1700 < p[1] < -400 and -1500 < p[0] < 700:
        if rnd.random() < 0.25:
            d.line([q[0] - 4, q[1], q[0] + 4, q[1]], fill=(120, 100, 70), width=1)  # hileras de viña
    elif rnd.random() < 0.18:
        d.ellipse([q[0] - 2, q[1] - 2, q[0] + 2, q[1] + 2], fill=(120, 140, 85))

# ------------------------------------------------------------------ barrios
STREET = (252, 250, 244, 255)
for key, name, desc, kind, col, poly, extra in DISTRICTS:
    layer = Image.new("RGBA", img.size, (0, 0, 0, 0))
    ld = ImageDraw.Draw(layer)
    ld.polygon([P(p) for p in poly], fill=col + (235,))
    seed = hash(key) & 0xFFFF
    ang = extra.get("ang", 0.0)
    if kind == "medieval":
        step = 28 if extra.get("fine") else 34
        for a, b in warped_grid(poly, step, step * 0.38, 0.28, ang=0.3, seed=seed):
            ld.line([P(a), P(b)], fill=STREET, width=2)
    elif kind == "denso":
        for a, b in warped_grid(poly, 45, 5, 0.15, ang=0.12, seed=seed):
            ld.line([P(a), P(b)], fill=STREET, width=2)
    elif kind == "chabolas":
        for a, b in warped_grid(poly, 22, 10, 0.4, ang=0.5, seed=seed):
            ld.line([P(a), P(b)], fill=(240, 228, 205, 255), width=1)
    elif kind == "pueblo":
        for a, b in warped_grid(poly, 32, 12, 0.3, ang=0.2, seed=seed):
            ld.line([P(a), P(b)], fill=STREET, width=2)
    elif kind == "ensanche":
        for blk in ensanche(poly, 115, ang, seed):
            ld.polygon([P(p) for p in blk], fill=(200, 190, 172, 255), outline=(150, 140, 125, 255))
    elif kind == "torres":
        for a, b in warped_grid(poly, 130, 0, 0.0, ang=ang, seed=seed):
            ld.line([P(a), P(b)], fill=STREET, width=3)
        for t in towers(poly, 130, ang, seed, (40, 40)):
            ld.polygon([P(p) for p in t], fill=(110, 125, 160, 255))
    elif kind == "bloques":
        for a, b in warped_grid(poly, 160, 8, 0.1, ang=ang, seed=seed):
            ld.line([P(a), P(b)], fill=STREET, width=3)
        for t in towers(poly, 80, ang, seed, (22, 70)):
            ld.polygon([P(p) for p in t], fill=(150, 140, 130, 255))
    elif kind == "colina":
        segs, culs = hill_streets(poly, extra["c"], seed)
        for s in segs:
            ld.line([P(p) for p in s], fill=STREET, width=2, joint="curve")
        for c in culs:
            q = P(c)
            ld.ellipse([q[0] - 3, q[1] - 3, q[0] + 3, q[1] + 3], fill=STREET)
    elif kind == "poligono":
        for a, b in warped_grid(poly, 210, 0, 0.12, ang=ang, seed=seed):
            ld.line([P(a), P(b)], fill=STREET, width=4)
        for t in towers(poly, 105, ang, seed, (70, 45)):
            ld.polygon([P(p) for p in t], fill=(160, 165, 170, 255))
    elif kind == "playa":
        for a, b in warped_grid(poly, 90, 0, 0.05, ang=ang, seed=seed):
            ld.line([P(a), P(b)], fill=STREET, width=2)
    elif kind == "puerto":
        for a, b in warped_grid(poly, 170, 0, 0.3, ang=ang, seed=seed):
            ld.line([P(a), P(b)], fill=STREET, width=3)
        for k in range(5):  # muelles
            x = 2750 + k * 180
            ld.polygon([P((x, 290)), P((x + 60, 290)), P((x + 60, 120 if x < 3300 else 300)), P((x, 120 if x < 3300 else 300))], fill=(170, 175, 180, 255))
        for _ in range(140):  # contenedores
            p = (R.uniform(2900, 3600), R.uniform(380, 900))
            if point_in(p, poly):
                q = P(p)
                ld.rectangle([q[0], q[1], q[0] + 5, q[1] + 2], fill=R.choice([(190, 60, 50, 255), (50, 90, 160, 255), (60, 130, 70, 255), (200, 150, 50, 255)]))
    m = Image.new("L", img.size, 0)
    ImageDraw.Draw(m).polygon([P(p) for p in poly], fill=255)
    img.paste(layer, (0, 0), Image.composite(layer.getchannel("A"), Image.new("L", img.size, 0), m))
d = ImageDraw.Draw(img, "RGBA")

# neones de la zona roja
for _ in range(60):
    p = (R.uniform(2000, 2600), R.uniform(220, 650))
    if point_in(p, DISTRICTS[7][5]):
        q = P(p)
        d.ellipse([q[0] - 2, q[1] - 2, q[0] + 2, q[1] + 2], fill=R.choice([(255, 60, 160), (80, 220, 255), (255, 200, 60)]))
# coches quemados / puntos negros en Las Cañas y San Lázaro
for _ in range(40):
    p = (R.uniform(1400, 2600), R.uniform(250, 1250))
    if point_in(p, DISTRICTS[9][5]) or point_in(p, DISTRICTS[8][5]):
        q = P(p)
        d.rectangle([q[0] - 2, q[1] - 1, q[0] + 2, q[1] + 1], fill=(40, 35, 30))

# recintos
d.polygon([P(p) for p in AIRPORT], fill=(208, 208, 202), outline=(120, 120, 120))
for a, b in AIRPORT_RW:
    d.line([P(a), P(b)], fill=(55, 55, 60), width=10)
d.polygon([P(p) for p in BASE], fill=(150, 160, 128), outline=(190, 30, 30), width=3)
d.line([P(BASE_RW[0]), P(BASE_RW[1])], fill=(55, 55, 60), width=10)
d.polygon([P(p) for p in AERODROMO], fill=(196, 180, 140), outline=(130, 110, 80))
d.line([P(AERODROMO_RW[0]), P(AERODROMO_RW[1])], fill=(150, 120, 80), width=7)
d.polygon([P(p) for p in CEMENTERIO], fill=(150, 165, 140), outline=(90, 100, 85))
d.polygon([P(p) for p in VERTEDERO], fill=(150, 135, 110), outline=(100, 90, 70))
q = P(ESTADIO)
d.ellipse([q[0] - 16, q[1] - 11, q[0] + 16, q[1] + 11], fill=(230, 230, 230), outline=(100, 100, 100), width=2)
d.ellipse([q[0] - 9, q[1] - 5, q[0] + 9, q[1] + 5], fill=(90, 160, 80))


# ------------------------------------------------------------------ vías
def road(pts, w, fill, casing=None, curve=True):
    pp = [P(p) for p in (smooth(pts) if curve else pts)]
    if casing:
        d.line(pp, fill=casing, width=w + 4, joint="curve")
    d.line(pp, fill=fill, width=w, joint="curve")


for line in CARRETERAS:
    road(line, 4, (250, 246, 232), (110, 100, 90))
for line in AVENIDAS:
    road(line, 6, (255, 236, 160), (140, 120, 70))
# tren (vía con traviesas); en los túneles, discontinuo
for line in (TREN, TREN_O):
    pts = smooth(line, 12)
    for a, b in zip(pts, pts[1:]):
        inside_tunnel = any(seg_dist(a, t0, t1) < 120 for t0, t1 in TUNNELS)
        if inside_tunnel:
            if int(a[0] + a[1]) // 40 % 2 == 0:
                d.line([P(a), P(b)], fill=(60, 60, 60), width=2)
        else:
            d.line([P(a), P(b)], fill=(50, 50, 50), width=4)
            d.line([P(a), P(b)], fill=(230, 230, 230), width=1)
# autopistas: dos calzadas, enlaces y pasos elevados por encima de todo
for name, line, lanes in AUTOPISTAS:
    pts = smooth(line)
    pp = [P(p) for p in pts]
    w = 6 + lanes * 2
    d.line(pp, fill=(70, 50, 30), width=w + 8, joint="curve")
    d.line(pp, fill=(240, 150, 50), width=w + 2, joint="curve")
    d.line(pp, fill=(250, 235, 200), width=1)  # mediana
INTERCHANGES = [(1100, -800), (1150, 400), (1100, -1150), (-500, -700), (-2600, -300), (1900, 1300), (3200, -1250),
                (1400, -2000), (-3850, 450), (2600, 1050)]
for c in INTERCHANGES:  # trébol esquemático
    q = P(c)
    for dx, dz in ((1, 1), (-1, 1), (1, -1), (-1, -1)):
        d.ellipse([q[0] + dx * 9 - 7, q[1] + dz * 9 - 7, q[0] + dx * 9 + 7, q[1] + dz * 9 + 7], outline=(200, 120, 40), width=3)
# pasos elevados: marca blanca donde una autopista pasa por encima de otra vía
for name, line, lanes in AUTOPISTAS:
    pts = smooth(line)
    for other in AVENIDAS + CARRETERAS + [TREN, TREN_O]:
        op = smooth(other)
        for a, b in zip(pts, pts[1:]):
            for c, e in zip(op, op[1:]):
                den = (b[0] - a[0]) * (e[1] - c[1]) - (b[1] - a[1]) * (e[0] - c[0])
                if abs(den) < 1e-9:
                    continue
                t = ((c[0] - a[0]) * (e[1] - c[1]) - (c[1] - a[1]) * (e[0] - c[0])) / den
                u = ((c[0] - a[0]) * (b[1] - a[1]) - (c[1] - a[1]) * (b[0] - a[0])) / den
                if 0 <= t <= 1 and 0 <= u <= 1:
                    x = (a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t)
                    if any(math.dist(x, ic) < 120 for ic in INTERCHANGES):
                        continue
                    q = P(x)
                    dx, dz = (b[0] - a[0]), (b[1] - a[1])
                    L = math.hypot(dx, dz)
                    nx, nz = -dz / L, dx / L
                    for s in (-1, 1):
                        d.line([q[0] + nx * s * 9 - dx / L * 8, q[1] + nz * s * 9 - dz / L * 8,
                                q[0] + nx * s * 9 + dx / L * 8, q[1] + nz * s * 9 + dz / L * 8], fill=(255, 255, 255), width=3)
# puentes sobre la ría (dibujados encima)
for (a, b), col in ((((3480, -260), (3480, 300)), (200, 60, 40)), (((1150, -150), (1150, 160)), (255, 255, 255)), (((2000, -170), (2000, 210)), (90, 90, 90)), (((2600, -210), (2600, 260)), (170, 140, 100))):
    d.line([P(a), P(b)], fill=col, width=4)
q = P((1150, 0))
for s in (-1, 1):  # tirantes del puente nuevo
    d.line([q[0], q[1] - 12, q[0] + s * 10, q[1] + 6], fill=(255, 255, 255), width=1)
    d.line([q[0], q[1] - 12, q[0] + s * 10, q[1] - 30 + 6], fill=(255, 255, 255), width=1)


def dashed(pts, col, w, dash=16):
    walked, on, cur = 0.0, True, [P(pts[0])]
    for a, b in zip(pts, pts[1:]):
        pa, pb = P(a), P(b)
        seg = math.dist(pa, pb)
        t = 0.0
        while seg - t > 1e-6:
            step = min(dash - walked, seg - t)
            t += step
            walked += step
            q2 = (pa[0] + (pb[0] - pa[0]) * t / seg, pa[1] + (pb[1] - pa[1]) * t / seg)
            cur.append(q2)
            if walked >= dash:
                if on:
                    d.line(cur, fill=col, width=w)
                on, walked, cur = not on, 0.0, [q2]
    if on and len(cur) > 1:
        d.line(cur, fill=col, width=w)


dashed(smooth(CAR_ROUTE), (30, 30, 210), 5)
jet = [(-2700, -780), (-2900, 300), (-3500, 1300), (-4250, 2300)]
dashed(smooth(jet), (210, 20, 40), 5, 20)
q = P((-4250, 2300))
d.polygon([(q[0], q[1] + 14), (q[0] - 12, q[1] - 6), (q[0] + 12, q[1] - 6)], fill=(210, 20, 40))
f = font(14, True)
d.text((q[0] + 14, q[1] - 26), "Isla de los Cuervos\n(aeródromo clandestino,\na 6 km)", font=f, fill=(255, 255, 255))
for b in BATTERIES:
    q = P(b)
    d.regular_polygon((q[0], q[1], 11), 3, fill=(190, 30, 30), outline=(255, 255, 255))

# ------------------------------------------------------------------ rótulos


def label(txt, p, size, col=(20, 20, 20), stroke=(255, 255, 255), bold=True, center=True):
    fnt = font(size, bold)
    q = P(p)
    tw = d.textlength(txt, font=fnt)
    d.text((q[0] - (tw / 2 if center else 0), q[1] - size / 2), txt, font=fnt, fill=col, stroke_width=3, stroke_fill=stroke)


def big_label(txt, p, ang_deg, size, col):
    fnt = font(size, True)
    tw = int(d.textlength(txt, font=fnt)) + 12
    tile = Image.new("RGBA", (tw, size + 16), (0, 0, 0, 0))
    ImageDraw.Draw(tile).text((6, 4), txt, font=fnt, fill=col)
    tile = tile.rotate(ang_deg, expand=True, resample=Image.BICUBIC)
    q = P(p)
    img.paste(tile, (int(q[0] - tile.width / 2), int(q[1] - tile.height / 2)), tile)


LABEL_AT = {"centro": (3000, -800), "ensanche": (2000, -560), "ribera": (900, -380), "sanroque": (900, -1000),
            "altos": (2050, -1750), "levante": (3250, -1200), "puerto": (3150, 620), "farol": (2300, 330),
            "sanlazaro": (1700, 330), "canas": (2050, 1080), "fundicion": (800, 850), "villalba": (-2250, 700),
            "morena": (-1150, -1780), "santamarta": (-500, -1550)}
for key, name, desc, kind, col, poly, extra in DISTRICTS:
    label(name, LABEL_AT[key], 15)
big_label("PUERTO BRISA", (2250, -2450), 0, 44, (255, 255, 255, 220))
big_label("SIERRA DE PEÑAS NEGRAS", (-2400, 1950), -12, 26, (60, 50, 35, 200))
big_label("LA MESETA", (-200, -950), 0, 26, (60, 50, 35, 170))
big_label("RÍA DE SANTA ANA", (3850, 0), 90, 18, (255, 255, 255, 220))
big_label("LAS MARISMAS", (2900, 1900), 0, 18, (40, 60, 40, 200))
big_label("MAR MEDITERRÁNEO", (-500, 2600), 0, 26, (255, 255, 255, 150))
label("Embalse de la Hoz", (-1500, 280), 14, (20, 40, 80))
for name, line, lanes in AUTOPISTAS:
    m = smooth(line)[len(smooth(line)) // (6 if name.startswith("AP-0") else 2)]
    label(name.split(" ")[0], m, 13, (255, 255, 255), (150, 80, 20))

fp = font(13, True)
for n, name, x, z, g in POIS:
    q = P((x, z))
    d.ellipse([q[0] - 12, q[1] - 12, q[0] + 12, q[1] + 12], fill=GROUP[g][0], outline=(255, 255, 255), width=2)
    t = str(n)
    d.text((q[0] - d.textlength(t, font=fp) / 2, q[1] - 8), t, font=fp, fill=(255, 255, 255))

sb = (X0 + 250, Z1 - 200)
d.rectangle([P(sb), P((sb[0] + 500, sb[1] + 40))], fill=(30, 30, 30))
d.rectangle([P((sb[0] + 500, sb[1])), P((sb[0] + 1000, sb[1] + 40))], fill=(250, 250, 250))
d.text((P(sb)[0], P(sb)[1] - 22), "1 km", font=font(15, True), fill=(255, 255, 255))

# ------------------------------------------------------------------ leyenda
area = abs(sum(a[0] * b[1] - b[0] * a[1] for a, b in zip(COAST, COAST[1:] + COAST[:1]))) / 2e6
lx = W + 20
d.rectangle([W, 0, W + LEG, H], fill=(246, 243, 236))
d.text((lx, 18), "Boceto 6: Puerto Brisa", font=font(30, True), fill=(30, 30, 30))
y = 58
xs, zs = [p[0] for p in COAST], [p[1] for p in COAST]
for line in ("Ciudad moderna partida por una ría, barrios unidos por puentes;",
             "valle con embalse en un cañón, sierra, meseta de viñas.",
             "La AP-0 rodea toda la isla; tres pistas: aeropuerto, base y meseta.",
             f"Tierra ≈ {area:.0f} km² · {(max(xs) - min(xs)) / 1000:.1f} × {(max(zs) - min(zs)) / 1000:.1f} km.".replace(".", ",", 2)):
    d.text((lx, y), line, font=font(15), fill=(50, 50, 50))
    y += 20
y += 8
d.text((lx, y), "Barrios", font=font(17, True), fill=(30, 30, 30))
y += 24
for key, name, desc, kind, col, poly, extra in DISTRICTS:
    d.rectangle([lx, y + 2, lx + 16, y + 16], fill=col, outline=(90, 80, 70))
    d.text((lx + 24, y), f"{name}: {desc}", font=font(12), fill=(40, 40, 40))
    y += 18
y += 8
d.text((lx, y), "Puntos de interés", font=font(17, True), fill=(30, 30, 30))
y += 22
y0 = y
half = (len(POIS) + 1) // 2
for k, (n, name, x, z, g) in enumerate(POIS):
    cx = lx if k < half else lx + 320
    cy = y0 + (k if k < half else k - half) * 18
    d.ellipse([cx, cy + 1, cx + 15, cy + 16], fill=GROUP[g][0])
    t = str(n)
    d.text((cx + 7.5 - d.textlength(t, font=font(9, True)) / 2, cy + 3), t, font=font(9, True), fill=(255, 255, 255))
    d.text((cx + 20, cy), name, font=font(12), fill=(40, 40, 40))
y = y0 + half * 18 + 8
gx = lx
for k, (g, (col, txt)) in enumerate(GROUP.items()):
    cx = lx + (k % 2) * 320
    cy = y + (k // 2) * 18
    d.ellipse([cx, cy + 2, cx + 13, cy + 15], fill=col)
    d.text((cx + 20, cy), txt, font=font(12), fill=(40, 40, 40))
y += 4 * 18 + 8
for col, w, txt in (((240, 150, 50), 9, "Autopista (2-3 carriles por sentido) con enlaces; AP-0 rodea la isla"),
                    ((255, 236, 160), 6, "Avenida (Paseo de la Ría, Diagonal, puentes)"),
                    ((250, 246, 232), 4, "Carretera (Las Revueltas, costa, meseta)")):
    d.line([lx, y + 9, lx + 40, y + 9], fill=(70, 50, 30), width=w + 3)
    d.line([lx, y + 9, lx + 40, y + 9], fill=col, width=w)
    d.text((lx + 50, y), txt, font=font(12), fill=(40, 40, 40))
    y += 19
d.line([lx, y + 9, lx + 40, y + 9], fill=(50, 50, 50), width=4)
d.line([lx, y + 9, lx + 40, y + 9], fill=(230, 230, 230), width=1)
d.text((lx + 50, y), "Tren: cercanías al aeropuerto y línea al pueblo (con túnel)", font=font(12), fill=(40, 40, 40))
y += 19
d.line([lx + 12, y + 3, lx + 28, y + 3], fill=(255, 255, 255), width=3)
d.line([lx + 12, y + 15, lx + 28, y + 15], fill=(255, 255, 255), width=3)
d.rectangle([lx, y, lx + 40, y + 18], outline=(120, 120, 120))
d.text((lx + 50, y), "Paso elevado (la autopista pasa por encima)", font=font(12), fill=(40, 40, 40))
y += 19
d.ellipse([lx + 12, y + 2, lx + 26, y + 16], outline=(200, 120, 40), width=3)
d.text((lx + 50, y), "Enlace (trébol)", font=font(12), fill=(40, 40, 40))
y += 22
d.line([lx, y + 9, lx + 40, y + 9], fill=(30, 30, 210), width=5)
d.text((lx + 50, y), "Misión en coche: aeropuerto → A-7 → AP-1 → base (≈ 6 km)", font=font(12), fill=(40, 40, 40))
y += 19
d.line([lx, y + 9, lx + 40, y + 9], fill=(210, 20, 40), width=5)
d.text((lx + 50, y), "Misión en caza: base → sierra → Isla de los Cuervos", font=font(12), fill=(40, 40, 40))
y += 19
d.rectangle([lx, y + 3, lx + 40, y + 15], fill=(196, 180, 140), outline=(130, 110, 80))
d.line([lx + 4, y + 9, lx + 36, y + 9], fill=(150, 120, 80), width=4)
d.text((lx + 50, y), "Aeródromo de la Meseta: pista de tierra, sin valla ni soldados", font=font(12), fill=(40, 40, 40))

img.save(OUT)
print(OUT, img.size, f"area {area:.1f}", "coche", round(sum(math.dist(a, b) for a, b in zip(CAR_ROUTE, CAR_ROUTE[1:]))))
