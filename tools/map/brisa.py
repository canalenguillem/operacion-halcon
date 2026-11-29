"""Genera la isla de Puerto Brisa: data/map/city.json y los planos de docs/map/.

Uso: python tools/map/brisa.py

Fase 1 (M9): la geografía (costa con la ría, río, embalse, marismas e islotes), el relieve
(rejilla de alturas que lee `Terrain`), las vías principales con su altura (pendiente máxima según
el tipo de vía) y los datos de la misión. Las calles de los barrios y los edificios llegan en las
fases siguientes.

Coordenadas del juego en metros: x hacia el este, z hacia el sur (el norte es -z).
Reutiliza el grafo y la limpieza de calles de `layout.py`.
"""
from __future__ import annotations

import base64
import json
import math
import random
import struct
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).parent))
import layout as L  # noqa: E402  (grafo, limpieza y geometría)

Vec = tuple[float, float]
ROOT = Path(__file__).resolve().parents[2]
OUT_JSON = ROOT / "data" / "map" / "city.json"
OUT_PNG = ROOT / "docs" / "map" / "plano.png"
rng = random.Random(42)

# Tipos de vía: anchura de la calzada (m), prioridad al fundir tramos y pendiente máxima.
ROAD_WIDTH = dict(L.ROAD_WIDTH, carretera=8.0)
L.PRIORITY["carretera"] = 3
MAX_GRADE = {"autovia": 0.06, "avenida": 0.08, "calle": 0.12, "carretera": 0.12, "callejon": 0.15, "muelle": 0.05}
BRIDGE_GRADE = 0.04
SIDEWALK = 3.0

# ================================================================== geografía

COAST_KEY: list[Vec] = [
    (-3600, -1250), (-2900, -1950), (-2100, -2250), (-1500, -2150), (-1100, -2000), (-700, -2150),
    (0, -2350), (800, -2250), (1500, -2100), (2200, -1950), (2900, -1600), (3400, -1000), (3650, -420),
    # la ría: orilla norte hacia dentro y orilla sur hacia fuera
    (3500, -230), (3050, -210), (2600, -200), (2150, -160), (1700, -110), (1350, -70),
    (1350, 70), (1700, 120), (2150, 190), (2600, 240), (3050, 260), (3550, 280),
    (3750, 800), (3550, 1450), (3200, 1950), (2500, 2300), (1500, 2420), (500, 2300), (-500, 2450),
    (-1500, 2300), (-2400, 1950), (-3200, 1400), (-3850, 600), (-4000, -300),
]
CALM = set(COAST_KEY[13:25])  # la ría queda lisa (muelles y paseos)


def densify_coast(pts: list[Vec], step: float, amp: float, calm: set | None = None) -> list[Vec]:
    out: list[Vec] = []
    ph = rng.uniform(0, 6.28)
    walked = 0.0
    for a, b in zip(pts, pts[1:] + pts[:1]):
        d = L.dist(a, b)
        n = max(1, int(d // step))
        nx, nz = -(b[1] - a[1]) / d, (b[0] - a[0]) / d
        quiet = calm is not None and a in calm and b in calm
        for i in range(n):
            t = i / n
            walked += d / n
            w = 0.0 if quiet else amp * (math.sin(walked / 240 + ph) * 0.6 + math.sin(walked / 73) * 0.4)
            out.append((round(a[0] + (b[0] - a[0]) * t + nx * w, 1), round(a[1] + (b[1] - a[1]) * t + nz * w, 1)))
    return out


COAST = densify_coast(COAST_KEY, 60.0, 55.0, CALM)
# Río: de la presa del embalse a la cabecera de la ría (agua al nivel del mar, en un cañón).
RIVER: list[Vec] = [(-830, 310), (-500, 330), (-100, 250), (400, 200), (900, 60), (1350, 0)]
RIVER_WIDTH = 30.0
LAKE_LEVEL = 28.0
LAKE = densify_coast([(-850, 180), (-1100, 0), (-1500, -80), (-1900, 50), (-2150, 300), (-1900, 520),
                      (-1500, 600), (-1200, 520), (-950, 420)], 45.0, 30.0)
DAM: list[Vec] = [(-835, 170), (-850, 440)]
MARSH: list[Vec] = [(1650, 1350), (2100, 1250), (2300, 1450), (2250, 2050), (1700, 2150), (1500, 1750)]
# Islotes: el del aeródromo clandestino (destino de la misión) y el de la cárcel.
DEST: Vec = (-7000.0, 4000.0)
ISLETS = [{"id": "aerodromo", "center": [DEST[0], DEST[1]], "radius": 480.0},
          {"id": "moro", "center": [4080.0, -1520.0], "radius": 170.0}]

# ------------------------------------------------------------------ relieve (parámetros)
RIDGES = [  # (polilínea, altura, anchura de la campana)
    ([(-3500, 800), (-2900, 1250), (-2300, 1450), (-1500, 1500), (-700, 1550)], 290.0, 430.0),  # Sierra de Peñas Negras
    ([(-3500, -1350), (-2900, -1850), (-2100, -2050)], 130.0, 300.0),  # lomas del noroeste
    ([(-1000, -150), (-1600, -330), (-2300, -230), (-2700, 250)], 150.0, 360.0),  # cerros del cañón
]
PEAKS = [  # (centro, altura, radio)
    ((-2300, 1450), 370.0, 450.0), ((-700, 1550), 290.0, 380.0),  # Peña Negra y El Fraile
    ((2150, -1450), 115.0, 520.0),  # colina de Los Altos
    ((3050, -560), 45.0, 230.0),  # colina del castillo
    ((-200, -1100), 70.0, 1200.0),  # la meseta
    ((500, 1450), 55.0, 480.0),  # Cerro de la Horca
]
RIA_AXIS: list[Vec] = RIVER + [(2150, 15), (3000, 25), (3700, 30)]
# Collados por donde las carreteras cruzan la sierra y los cerros: (centro, cuánto baja, radio).
SADDLES = [((-1480, 1450), 0.8, 420.0), ((-2800, 250), 0.75, 380.0), ((-2550, -60), 0.6, 300.0)]

# ================================================================== barrios, zonas y misión


def circle(c: Vec, r: float, n: int = 30, wob: float = 0.0) -> list[Vec]:
    return [(round(c[0] + r * (1 + wob * math.sin(i * 2.3)) * math.cos(i / n * 6.283), 1),
             round(c[1] + r * (1 + wob * math.sin(i * 2.3)) * math.sin(i / n * 6.283), 1)) for i in range(n)]


DISTRICTS = [  # id, nombre, estilo (paleta de suelo y de edificios), rótulo, polígono
    {"id": "casco", "name": "Casco Viejo", "style": "casco_antiguo", "label": (3000, -760),
     "poly": [(2700, -230), (2650, -650), (2900, -900), (3300, -830), (3450, -500), (3420, -240)]},
    {"id": "ensanche", "name": "El Ensanche", "style": "bloques", "label": (2000, -560),
     "poly": [(1500, -150), (1450, -1000), (2650, -1000), (2650, -650), (2700, -220), (2150, -170)]},
    {"id": "ribera", "name": "Nueva Ribera", "style": "rascacielos", "label": (900, -380),
     "poly": [(500, -130), (500, -520), (1450, -520), (1450, -110), (900, -60)]},
    {"id": "sanroque", "name": "San Roque", "style": "bloques", "label": (900, -1000),
     "poly": [(400, -540), (500, -1100), (1450, -1100), (1450, -540)]},
    {"id": "altos", "name": "Los Altos", "style": "mansiones", "label": (2050, -1750),
     "poly": [(1250, -1150), (1500, -1850), (2300, -2000), (2900, -1650), (2800, -1050), (1600, -1050)]},
    {"id": "levante", "name": "Playa de Levante", "style": "ocio", "label": (3250, -1200),
     "poly": [(2850, -1050), (2950, -1580), (3350, -1050), (3550, -600), (3300, -900)]},
    {"id": "puerto", "name": "El Puerto", "style": "muelles", "label": (3150, 620),
     "poly": [(2600, 260), (3550, 300), (3700, 800), (3200, 950), (2600, 700)]},
    {"id": "farol", "name": "Barrio del Farol", "style": "ocio", "label": (2300, 330),
     "poly": [(2000, 210), (2600, 260), (2600, 650), (2100, 650)]},
    {"id": "sanlazaro", "name": "San Lázaro", "style": "bloques", "label": (1700, 330),
     "poly": [(1400, 650), (1400, 220), (2000, 210), (2100, 650), (1800, 900)]},
    {"id": "canas", "name": "Las Cañas", "style": "chabolas", "label": (2050, 1080),
     "poly": [(1500, 900), (1800, 900), (2100, 650), (2600, 700), (2400, 1100), (2150, 1150), (1650, 1250)]},
    {"id": "fundicion", "name": "La Fundición", "style": "naves", "label": (800, 850),
     "poly": [(400, 300), (1350, 150), (1400, 650), (1500, 900), (1600, 1250), (700, 1150), (350, 800)]},
    {"id": "villalba", "name": "Villalba de la Sierra", "style": "pueblo", "label": (-2250, 700),
     "poly": circle((-2250, 950), 300, wob=0.15)},
    {"id": "morena", "name": "Cala Morena", "style": "pueblo", "label": (-1150, -1780),
     "poly": [(-1500, -1950), (-1100, -1900), (-800, -2000), (-900, -1700), (-1400, -1650)]},
    {"id": "santamarta", "name": "Santa Marta", "style": "pueblo", "label": (-500, -1550),
     "poly": circle((-500, -1350), 170, wob=0.2)},
]
# Barrios llanos: el relieve se suaviza mucho dentro (no así en el casco ni en Los Altos).
FLAT_DISTRICTS = {"ensanche", "ribera", "sanroque", "puerto", "farol", "sanlazaro", "canas", "fundicion", "levante"}

# Aeropuerto (pista este-oeste junto a las marismas) y base aérea en la llanura del oeste.
RUNWAY = [(2150, 1800), (3200, 1800), (3200, 1850), (2150, 1850)]
TAXIWAY = [(2200, 1745), (3150, 1745), (3150, 1765), (2200, 1765)]
APRON = [(2350, 1650), (2900, 1650), (2900, 1740), (2350, 1740)]
TERMINAL = [(2380, 1590), (2880, 1590), (2880, 1645), (2380, 1645)]
PARKING = [(2450, 1480), (2850, 1480), (2850, 1560), (2450, 1560)]
PLAYER_START: Vec = (2650.0, 1572.0)
CAR_SPOTS: list[Vec] = [(2500, 1530), (2560, 1530), (2680, 1530), (2740, 1530), (2800, 1530)]
BASE_CENTER: Vec = (-2700.0, -780.0)  # la base mide 700 × 600 m y su puerta está en el lado sur
BASE = [(BASE_CENTER[0] - 350, BASE_CENTER[1] - 300), (BASE_CENTER[0] + 350, BASE_CENTER[1] - 300),
        (BASE_CENTER[0] + 350, BASE_CENTER[1] + 300), (BASE_CENTER[0] - 350, BASE_CENTER[1] + 300)]
GATE: Vec = (BASE_CENTER[0], BASE_CENTER[1] + 300)
ROUTE_SAMS: list[Vec] = [(-2300, 1500), (-3880, 120)]  # Peña Negra y el faro del Cabo Oeste
CEMENTERIO = [(800, -1300), (1100, -1300), (1100, -1150), (800, -1150)]
ESTADIO = [(880, -860), (1030, -860), (1030, -740), (880, -740)]
VERTEDERO = [(-300, 900), (100, 850), (150, 1150), (-250, 1200)]
GOLF = [(2350, -1950), (2800, -1700), (2650, -1500), (2300, -1700)]
BEACH = [(2950, -1580), (3150, -1450), (3400, -1050), (3330, -1000), (3080, -1400), (2900, -1530)]

ZONES = {"aeropuerto": [(2100, 1440), (3250, 1440), (3250, 1900), (2100, 1900)], "base_aerea": BASE,
         "marismas": MARSH, "cementerio": CEMENTERIO, "estadio": ESTADIO, "vertedero": VERTEDERO, "golf": GOLF}

# Terreno aplanado: (polígono, altura, metros de transición).
PADS = [(ZONES["aeropuerto"], 0.0, 260.0), (BASE, 0.0, 320.0), (MARSH, 0.3, 120.0)]

POIS = [
    ("catedral", "Catedral y Plaza Mayor", (3050, -380)), ("castillo", "Castillo de San Telmo", (3100, -620)),
    ("mercado", "Mercado Central", (2850, -330)), ("estacion", "Estación Central", (1650, -620)),
    ("hospital", "Hospital General", (2200, -800)), ("ayuntamiento", "Ayuntamiento", (2450, -450)),
    ("torre", "Torre Ribera", (1000, -300)), ("estadio", "Estadio Municipal", (955, -800)),
    ("centro_comercial", "Centro comercial", (600, -950)), ("universidad", "Universidad", (1900, -1250)),
    ("mirador", "Mirador de Los Altos", (2150, -1550)), ("levante", "Playa de Levante", (3150, -1250)),
    ("ferris", "Terminal de ferris", (3300, 450)), ("astilleros", "Astilleros", (3450, 700)),
    ("neones", "Calle de los Neones", (2300, 430)), ("san_lazaro", "Torres de San Lázaro", (1700, 500)),
    ("canas", "Las Cañas", (2100, 950)), ("desguace", "Desguace", (1100, 1000)),
    ("central", "Central eléctrica", (600, 600)), ("aeropuerto", "Aeropuerto (inicio)", (2650, 1600)),
    ("marismas", "Las Marismas", (1900, 1700)), ("presa", "Presa del Embalse de la Hoz", (-850, 300)),
    ("canon", "Cañón del río", (-400, 330)), ("base", "Base aérea (misión del caza)", (BASE_CENTER[0], BASE_CENTER[1])),
    ("pena_negra", "Peña Negra", (-2300, 1500)), ("revueltas", "Las Revueltas", (-1450, 1300)),
    ("cala_negra", "Cala Negra", (-1200, 2150)), ("villalba", "Villalba de la Sierra", (-2250, 950)),
    ("cala_morena", "Cala Morena", (-1150, -1950)), ("bodega", "Bodega de la meseta", (-300, -1100)),
    ("faro_oeste", "Faro del Cabo Oeste", (-3880, 120)), ("cementerio", "Cementerio", (950, -1220)),
    ("vertedero", "Vertedero", (-100, 1030)), ("gasolinera", "Gasolinera", (-1300, -600)),
    ("carcel", "Cárcel del Islote del Moro", (4080, -1520)), ("monasterio", "Monasterio de Santa Clara", (-2700, 620)),
    ("karts", "Circuito de karts", (-100, -1700)), ("puente_nuevo", "Puente Nuevo", (1150, 0)),
]

# ================================================================== vías principales (fase 1)
# (puntos de control, tipo, origen, extremos que se conservan, puede cruzar el agua)
AUTOPISTAS = [
    ([(1100, -800), (300, -850), (-500, -700), (-1300, -600), (-2000, -560), (-2400, -300), (-2700, -170), (-3100, 100)], "autovia", "ap1", False),
    ([(3200, -1250), (2750, -1580), (2200, -1780), (1550, -1800), (1150, -1450), (1100, -800), (1150, -300),
      (1150, 400), (1300, 1000), (1900, 1300), (2450, 1440), (2650, 1440)], "autovia", "a7", True),
    ([(1150, 400), (1900, 1000), (2600, 1050), (3300, 900)], "avenida", "ronda_sur", False),
    ([(1100, -1150), (1600, -1050), (2300, -1000), (2850, -1050), (3200, -1250)], "avenida", "ronda_norte", False),
]
AVENIDAS = [
    ([(3420, -280), (2700, -250), (2150, -210), (1500, -170), (900, -110), (500, -150)], "paseo_ria", False),
    ([(1450, -1000), (2650, -250)], "diagonal", False),
    ([(2600, -250), (2600, 300)], "puente_viejo", True),
    ([(2000, -210), (2000, 250)], "puente_hierro", True),
    ([(2600, 300), (2600, 700), (2450, 1100), (2550, 1440)], "av_puerto", False),
    ([(1450, -540), (500, -540)], "av_sanroque", False),
    ([(2300, -1000), (1950, -1220), (2450, -1380), (2100, -1580), (2600, -1760)], "av_altos", False),
    ([(500, 300), (-100, 260), (-700, 380), (-900, 470)], "valle", False),
    ([(-2560, -230), (-2680, -340), (GATE[0], GATE[1] + 2)], "acceso_base", False),
]
CARRETERAS = [
    [(-900, 470), (-1300, 700), (-1800, 800), (-2250, 950)],  # a Villalba
    [(-1300, 700), (-1550, 950), (-1350, 1150), (-1600, 1300), (-1400, 1450), (-1600, 1650), (-1350, 1850), (-1450, 2050), (-1200, 2150)],  # Las Revueltas
    [(-500, -700), (-500, -1350), (-900, -1700), (-1150, -1880)],  # a Santa Marta y Cala Morena
    [(-1150, -1880), (-1700, -1600), (-2400, -1300), (-3150, -1150), (-3400, -700), (-3600, -200), (-3700, 120)],
    [(-500, -1350), (300, -1700), (800, -2050)],
    [(-2700, -170), (-2750, 250), (-2550, 700), (-2250, 950)],
    [(1300, 1000), (900, 1450), (300, 1950), (-300, 2200), (-800, 2250), (-1200, 2150)],  # costa sur
    [(-900, 470), (-1250, 50), (-1650, -150), (-2050, -170), (-2400, -300)],  # norte del embalse
    [(-3100, 100), (-3700, 120)],  # al faro
]


def catmull(pts: list[Vec], n: int = 10) -> list[Vec]:
    if len(pts) < 3:
        return list(pts)
    ext = [pts[0]] + pts + [pts[-1]]
    out: list[Vec] = []
    for i in range(1, len(ext) - 2):
        p0, p1, p2, p3 = ext[i - 1], ext[i], ext[i + 1], ext[i + 2]
        for k in range(n):
            t = k / n
            out.append(tuple(0.5 * ((2 * p1[j]) + (-p0[j] + p2[j]) * t + (2 * p0[j] - 5 * p1[j] + 4 * p2[j] - p3[j]) * t * t
                                    + (-p0[j] + 3 * p1[j] - 3 * p2[j] + p3[j]) * t ** 3) for j in range(2)))
    out.append(pts[-1])
    return out


def resample(pts: list[Vec], step: float) -> list[Vec]:
    """Puntos cada `step` metros a lo largo de la polilínea (conserva el primero y el último)."""
    out = [pts[0]]
    carry = 0.0
    for a, b in zip(pts, pts[1:]):
        d = L.dist(a, b)
        t = step - carry
        while t < d:
            out.append(L.lerp(a, b, t / d))
            t += step
        carry = d - (t - step)
    if L.dist(out[-1], pts[-1]) > step * 0.3:
        out.append(pts[-1])
    else:
        out[-1] = pts[-1]
    return out


def add_road(ctrl: list[Vec], kind: str, source: str, keep_ends: bool, bridge: bool) -> None:
    L.add(resample(catmull(ctrl), 25.0), kind, source, keep_ends, bridge)


# ================================================================== relieve


def smoothstep(e0: float, e1: float, x: float) -> float:
    t = max(0.0, min(1.0, (x - e0) / (e1 - e0)))
    return t * t * (3 - 2 * t)


def polyline_dist(p: Vec, line: list[Vec]) -> float:
    return min(L.seg_point_dist(p, a, b) for a, b in zip(line, line[1:]))


def poly_dist(p: Vec, poly: list[Vec]) -> float:
    """0 dentro del polígono; si no, distancia al borde."""
    if L.point_in_poly(p, poly):
        return 0.0
    return min(L.seg_point_dist(p, a, b) for a, b in zip(poly, poly[1:] + poly[:1]))


class Noise:
    """Ruido de valor suavizado en varias octavas (sin dependencias)."""

    def __init__(self, seed: int) -> None:
        r = random.Random(seed)
        self.perm = [r.random() for _ in range(4096)]

    def _v(self, i: int, j: int) -> float:
        return self.perm[(i * 1619 + j * 31337) & 4095]

    def value(self, x: float, z: float) -> float:
        i, j = math.floor(x), math.floor(z)
        fx, fz = x - i, z - j
        sx, sz = fx * fx * (3 - 2 * fx), fz * fz * (3 - 2 * fz)
        a = self._v(i, j) + (self._v(i + 1, j) - self._v(i, j)) * sx
        b = self._v(i, j + 1) + (self._v(i + 1, j + 1) - self._v(i, j + 1)) * sx
        return a + (b - a) * sz

    def fbm(self, x: float, z: float) -> float:
        total, amp, freq = 0.0, 1.0, 1.0
        for _ in range(4):
            total += (self.value(x * freq, z * freq) - 0.5) * amp
            amp *= 0.5
            freq *= 2.1
        return total


CELL = 20.0
GX0, GZ0 = -4300.0, -2700.0
GCOLS, GROWS = 431, 271


def row_intervals(poly: list[Vec], z: float) -> list[tuple[float, float]]:
    xs = []
    n = len(poly)
    for i in range(n):
        a, b = poly[i], poly[(i + 1) % n]
        if (a[1] > z) != (b[1] > z):
            xs.append(a[0] + (z - a[1]) * (b[0] - a[0]) / (b[1] - a[1]))
    xs.sort()
    return [(xs[i], xs[i + 1]) for i in range(0, len(xs) - 1, 2)]


def land_mask() -> list[list[bool]]:
    mask = []
    for r in range(GROWS):
        z = GZ0 + r * CELL
        iv = row_intervals(COAST, z)
        mask.append([any(x0 <= GX0 + c * CELL <= x1 for x0, x1 in iv) for c in range(GCOLS)])
    return mask


def coast_distance(mask: list[list[bool]]) -> list[list[float]]:
    """Distancia (m) de cada celda de tierra al agua, con una transformada de chaflán en dos pasadas."""
    big = 1e9
    d = [[(big if mask[r][c] else 0.0) for c in range(GCOLS)] for r in range(GROWS)]
    s, dg = CELL, CELL * math.sqrt(2)
    for r in range(GROWS):
        for c in range(GCOLS):
            if d[r][c] == 0.0:
                continue
            v = d[r][c]
            if r > 0:
                v = min(v, d[r - 1][c] + s)
                if c > 0:
                    v = min(v, d[r - 1][c - 1] + dg)
                if c < GCOLS - 1:
                    v = min(v, d[r - 1][c + 1] + dg)
            if c > 0:
                v = min(v, d[r][c - 1] + s)
            d[r][c] = v
    for r in range(GROWS - 1, -1, -1):
        for c in range(GCOLS - 1, -1, -1):
            v = d[r][c]
            if v == 0.0:
                continue
            if r < GROWS - 1:
                v = min(v, d[r + 1][c] + s)
                if c > 0:
                    v = min(v, d[r + 1][c - 1] + dg)
                if c < GCOLS - 1:
                    v = min(v, d[r + 1][c + 1] + dg)
            if c < GCOLS - 1:
                v = min(v, d[r][c + 1] + s)
            d[r][c] = v
    return d


NOISE = Noise(9)


def relief_at(p: Vec, coast_d: float) -> float:
    """Altura natural del terreno en un punto de tierra (sin calles)."""
    h = 0.0
    for line, hh, w in RIDGES:
        h = max(h, hh * math.exp(-(polyline_dist(p, line) / w) ** 2))
    for c, hh, r in PEAKS:
        h = max(h, hh * math.exp(-(L.dist(p, c) / r) ** 2))
    for c, depth, r in SADDLES:
        h *= 1.0 - depth * math.exp(-(L.dist(p, c) / r) ** 2)
    h += NOISE.fbm(p[0] / 420.0, p[1] / 420.0) * (6.0 + 0.22 * h)
    h = max(h, 1.0)
    # valle del río y de la ría
    v = polyline_dist(p, RIA_AXIS)
    h *= min(1.0, 0.18 + v / 650.0)
    # barrios llanos
    for d in DISTRICTS:
        if d["id"] in FLAT_DISTRICTS:
            w = 1.0 - smoothstep(0.0, 160.0, poly_dist(p, d["poly"]))
            if w > 0:
                h = h + (1.5 + h * 0.15 - h) * w
    # charcas de la marisma
    if L.point_in_poly(p, MARSH) and NOISE.value(p[0] / 70.0, p[1] / 70.0) > 0.68:
        h = -2.0
    # el embalse: el vaso baja poco a poco desde la orilla y la orilla queda siempre por encima
    edge = min(L.seg_point_dist(p, a, b) for a, b in zip(LAKE, LAKE[1:] + LAKE[:1]))
    if L.point_in_poly(p, LAKE):
        return LAKE_LEVEL - min(10.0, 1.0 + edge * 0.12)
    rim = LAKE_LEVEL + 1.0 + edge * 0.2
    w = 1.0 - smoothstep(0.0, 120.0, edge)
    if h < rim and w > 0:
        h = h + (rim - h) * w
    # la costa baja hasta la playa
    h *= smoothstep(0.0, 170.0, coast_d)
    h += 0.8 * smoothstep(0.0, 40.0, coast_d)
    # recintos aplanados (aeropuerto y base a 0: sus edificios se apoyan ahí)
    for poly, level, blend in PADS:
        w = 1.0 - smoothstep(0.0, blend, poly_dist(p, poly))
        if w > 0:
            h = h + (level - h) * w
    return h


def build_relief() -> list[list[float]]:
    mask = land_mask()
    cd = coast_distance(mask)
    grid = []
    for r in range(GROWS):
        z = GZ0 + r * CELL
        row = []
        for c in range(GCOLS):
            x = GX0 + c * CELL
            row.append(relief_at((x, z), cd[r][c]) if mask[r][c] else -3.0)
        grid.append(row)
    return grid


def sample(grid: list[list[float]], p: Vec) -> float:
    fx = (p[0] - GX0) / CELL
    fz = (p[1] - GZ0) / CELL
    c = max(0, min(GCOLS - 2, int(math.floor(fx))))
    r = max(0, min(GROWS - 2, int(math.floor(fz))))
    u, v = max(0.0, min(1.0, fx - c)), max(0.0, min(1.0, fz - r))
    a = grid[r][c] + (grid[r][c + 1] - grid[r][c]) * u
    b = grid[r + 1][c] + (grid[r + 1][c + 1] - grid[r + 1][c]) * u
    return a + (b - a) * v


def encode(grid: list[list[float]]) -> str:
    raw = b"".join(struct.pack("<h", max(-32000, min(32000, int(round(h * 10))))) for row in grid for h in row)
    return base64.b64encode(raw).decode("ascii")


# ================================================================== grafo


def river_wet() -> list[Vec]:
    """Polígono del cauce (para no dejar calles dentro del agua)."""
    left, right = [], []
    half = RIVER_WIDTH / 2.0
    for i, p in enumerate(RIVER):
        a = RIVER[max(i - 1, 0)]
        b = RIVER[min(i + 1, len(RIVER) - 1)]
        d = L.dist(a, b)
        nx, nz = -(b[1] - a[1]) / d, (b[0] - a[0]) / d
        left.append((p[0] + nx * half, p[1] + nz * half))
        right.append((p[0] - nx * half, p[1] - nz * half))
    return left + right[::-1]


NO_ROADS = [LAKE, MARSH, BASE, RUNWAY, TAXIWAY, APRON, TERMINAL]


def clean_edges(g: L.Graph) -> int:
    """Quita los tramos que pisan agua (salvo los puentes) o recintos; marca los de puente."""
    wet = river_wet()
    removed = 0
    for key in list(g.edges):
        a, b = g.pos[key[0]], g.pos[key[1]]
        e = g.edges[key]
        samples = [L.lerp(a, b, t / 6) for t in range(7)]
        on_water = any((not L.point_in_poly(p, COAST)) or L.point_in_poly(p, wet) for p in samples)
        e["bridge"] = on_water
        bad = on_water and not e["bridge_ok"]
        mid = L.lerp(a, b, 0.5)
        bad = bad or any(L.point_in_poly(mid, z) for z in NO_ROADS)
        if bad:
            del g.edges[key]
            removed += 1
    return removed


def grade_nodes(g: L.Graph, grid: list[list[float]]) -> dict[int, float]:
    """Altura de cada cruce: la del terreno, corregida para que ningún tramo pase de su pendiente máxima."""
    adj = g.adjacency()
    y: dict[int, float] = {}
    for n in adj:
        p = g.pos[n]
        y[n] = sample(grid, p) if L.point_in_poly(p, COAST) else 0.0
    for n in adj:  # sobre el agua: al menos un poco por encima
        if not L.point_in_poly(g.pos[n], COAST):
            y[n] = 1.2
    # los cruces dentro de un recinto aplanado (o en su borde) quedan fijos a su altura
    fixed: set[int] = set()
    for n in adj:
        for poly, level, _blend in PADS:
            if poly_dist(g.pos[n], poly) < 5.0:
                y[n] = level
                fixed.add(n)
    ground = dict(y)
    on_land = {n: L.point_in_poly(g.pos[n], COAST) for n in adj}
    edges = [((a, b), (BRIDGE_GRADE if e["bridge"] else MAX_GRADE.get(e["kind"], 0.1)) * L.dist(g.pos[a], g.pos[b]))
             for (a, b), e in g.edges.items()]

    def enforce(passes: int) -> float:
        worst = 0.0
        for _ in range(passes):
            worst = 0.0
            for (a, b), limit in edges:
                dy = y[a] - y[b]
                if abs(dy) > limit:
                    fix = (abs(dy) - limit) / 2.0 * (1 if dy > 0 else -1)
                    if a in fixed and b in fixed:
                        continue
                    if a in fixed:
                        y[b] += fix * 2.0
                    elif b in fixed:
                        y[a] -= fix * 2.0
                    else:
                        y[a] -= fix
                        y[b] += fix
                    worst = max(worst, abs(fix))
            if worst < 0.005:
                break
        return worst

    # alterna: respetar la pendiente y volver hacia el terreno (reparte desmonte y terraplén)
    for _ in range(60):
        enforce(40)
        for n in adj:
            if on_land[n] and n not in fixed:
                y[n] += 0.25 * (ground[n] - y[n])
    enforce(2000)
    return y


# ================================================================== plano


def render(path: Path, grid, nodes, node_y, roads) -> None:
    from PIL import Image, ImageDraw, ImageFont

    k = 0.25
    pad = 20
    w = int(GCOLS * CELL * k) + pad * 2
    h = int(GROWS * CELL * k) + pad * 2

    def P(p: Vec) -> tuple[float, float]:
        return (pad + (p[0] - GX0) * k, pad + (p[1] - GZ0) * k)

    def font(size: int, bold: bool = False):
        for name in (["arialbd.ttf", "DejaVuSans-Bold.ttf"] if bold else ["arial.ttf", "DejaVuSans.ttf"]):
            try:
                return ImageFont.truetype(name, size)
            except OSError:
                continue
        return ImageFont.load_default()

    img = Image.new("RGB", (GCOLS, GROWS))
    px = img.load()
    for r in range(GROWS):
        for c in range(GCOLS):
            hh = grid[r][c]
            if hh <= -2.5:
                px[c, r] = (84, 138, 188)
                continue
            if hh < -0.5:
                px[c, r] = (100, 150, 175)
                continue
            t = min(1.0, max(0.0, hh / 380.0))
            base = [int(190 + (150 - 190) * min(1, t * 3)), int(194 + (168 - 194) * min(1, t * 3)), int(138 + (104 - 138) * min(1, t * 3))]
            if t > 0.33:
                u = (t - 0.33) / 0.67
                base = [int(150 + (170 - 150) * u), int(168 + (158 - 168) * u), int(104 + (134 - 104) * u)]
            left = grid[r][c - 1] if c > 0 else hh
            up = grid[r - 1][c] if r > 0 else hh
            shade = max(-50, min(50, ((left + up) / 2 - hh) * 1.6))
            px[c, r] = tuple(int(max(0, min(255, v - shade))) for v in base)
    img = img.resize((int(GCOLS * CELL * k), int(GROWS * CELL * k)), Image.BICUBIC)
    canvas = Image.new("RGB", (w, h), (84, 138, 188))
    canvas.paste(img, (pad, pad))
    d = ImageDraw.Draw(canvas, "RGBA")
    d.polygon([P(p) for p in LAKE], fill=(70, 128, 182), outline=(205, 205, 175))
    d.line([P(p) for p in RIVER], fill=(84, 138, 188), width=int(RIVER_WIDTH * k) + 2)
    for dd in DISTRICTS:
        d.polygon([P(p) for p in dd["poly"]], outline=(90, 80, 70, 200))
    for poly in (BASE, ZONES["aeropuerto"]):
        d.polygon([P(p) for p in poly], outline=(190, 30, 30), width=2)
    d.polygon([P(p) for p in RUNWAY], fill=(55, 55, 60))
    for r in roads:
        a, b = nodes[r["a"]], nodes[r["b"]]
        col = (240, 150, 50) if r["type"] == "autovia" else (255, 236, 160) if r["type"] == "avenida" else (250, 246, 232)
        wd = 5 if r["type"] == "autovia" else 4 if r["type"] == "avenida" else 3
        if r["bridge"]:
            col = (255, 255, 255)
        d.line([P(a), P(b)], fill=col, width=wd)
    f = font(14, True)
    for dd in DISTRICTS:
        q = P(dd["label"])
        tw = d.textlength(dd["name"], font=f)
        d.text((q[0] - tw / 2, q[1] - 8), dd["name"], font=f, fill=(20, 20, 20), stroke_width=3, stroke_fill=(255, 255, 255))
    d.text((pad + 10, pad + 10), "Puerto Brisa (fase 1: isla, relieve y vías principales)", font=font(22, True), fill=(255, 255, 255))
    path.parent.mkdir(parents=True, exist_ok=True)
    canvas.save(path)


# ================================================================== salida


def to_list(poly) -> list[list[float]]:
    return [[round(float(x), 1), round(float(z), 1)] for x, z in poly]


def main() -> None:
    L.COAST[:] = COAST
    print("relieve…")
    grid = build_relief()
    print("vías…")
    for ctrl, kind, source, bridge in AUTOPISTAS:
        add_road(ctrl, kind, source, True, bridge)
    for ctrl, source, bridge in AVENIDAS:
        add_road(ctrl, "avenida", source, True, bridge)
    for ctrl in CARRETERAS:
        add_road(ctrl, "carretera", "carretera", True, False)
    g = L.build_graph()
    L.contract_short(g, 8.0)
    removed = clean_edges(g)
    L.prune_stubs(g, 30.0)
    L.largest_component(g)
    node_y = grade_nodes(g, grid)
    used = sorted({i for key in g.edges for i in key})
    nodes, roads = L.compact(g)
    ys = [round(node_y[i], 2) for i in used]
    cut = max(abs(node_y[i] - sample(grid, g.pos[i])) for i in used if L.point_in_poly(g.pos[i], COAST))
    data = {
        "version": 3,
        "note": "Generado por tools/map/brisa.py; no editar a mano.",
        "road_width": ROAD_WIDTH,
        "sidewalk": SIDEWALK,
        "player_start": list(PLAYER_START),
        "nodes": nodes,
        "node_y": ys,
        "roads": roads,
        "river": {"line": to_list(RIVER), "width": RIVER_WIDTH},
        "island": to_list(COAST),
        "islets": ISLETS,
        "lakes": [{"id": "hoz", "poly": to_list(LAKE), "level": LAKE_LEVEL, "dam": to_list(DAM)}],
        "relief": {"origin": [GX0, GZ0], "cell": CELL, "cols": GCOLS, "rows": GROWS, "scale": 0.1, "data": encode(grid)},
        "beach": to_list(BEACH),
        "piers": [],
        "hills": [],
        "railway": [],
        "districts": [{"id": d["id"], "name": d["name"], "style": d["style"], "poly": to_list(d["poly"])} for d in DISTRICTS],
        "zones": {k: to_list(v) for k, v in ZONES.items()},
        "airport": {"runway": to_list(RUNWAY), "taxiway": to_list(TAXIWAY), "apron": to_list(APRON),
                    "terminal": to_list(TERMINAL), "parking": to_list(PARKING)},
        "mission": {"base_center": list(BASE_CENTER), "dest": list(DEST), "route_sams": to_list(ROUTE_SAMS),
                    "car_spots": to_list(CAR_SPOTS)},
        "pois": [{"id": i, "name": n, "pos": [float(p[0]), float(p[1])]} for i, n, p in POIS],
        "landmarks": [],
        "buildings_format": ["x", "z", "yaw", "ancho", "fondo", "alto", "tipo", "variante"],
        "buildings": [],
        "containers_format": ["x", "z", "yaw", "pisos", "variante"],
        "containers": [],
    }
    OUT_JSON.parent.mkdir(parents=True, exist_ok=True)
    OUT_JSON.write_text(json.dumps(data, ensure_ascii=False, separators=(",", ":")), encoding="utf-8", newline="\n")
    render(OUT_PNG, grid, nodes, ys, roads)
    land = sum(1 for row in grid for v in row if v > -2.5) * CELL * CELL / 1e6
    print(f"{len(nodes)} cruces, {len(roads)} tramos ({sum(1 for r in roads if r['bridge'])} de puente), "
          f"{removed} quitados; tierra {land:.1f} km²; mayor desmonte o terraplén {cut:.1f} m; "
          f"altura máxima {max(max(r) for r in grid):.0f} m")


if __name__ == "__main__":
    main()
