"""Genera la isla de Puerto Brisa: data/map/city.json y los planos de docs/map/.

Uso: python tools/map/brisa.py

Fase 1 (M9): la geografía (costa con la ría, río, embalse, marismas e islotes), el relieve
(rejilla de alturas que lee `Terrain`: sierra, lomas y barrancos en el campo, ciudad en suave pendiente
hacia la ría), las vías principales con su altura (pendiente máxima según el tipo de vía), la AP-0 que
rodea la isla y los datos de la misión. Boceto 6 (docs/map/boceto_brisa.png).
Fase 2: la red de calles está trazada a mano en data/map/streets.json (cada calle con su tipo y sus
puntos); aquí solo se cruza, se le da altura y se comprueba (finales sin salida no marcados, calles
cortadas). Edificios a lo largo de las calles (con `layout.py`; la fase 5 los afina), y el ensanche
con manzanas en chaflán.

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
import rail as R  # noqa: E402  (ferrocarril: trazado, rasante, estaciones y cruces)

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
    (-3300, -1700), (-2900, -1950), (-2100, -2250), (-1500, -2150), (-1100, -2000), (-700, -2150),
    (0, -2350), (800, -2250), (1500, -2100), (2200, -1950), (2900, -1600), (3400, -1000), (3650, -420),
    # la ría: orilla norte hacia dentro y orilla sur hacia fuera
    (3500, -230), (3050, -210), (2600, -200), (2150, -160), (1700, -110), (1350, -70),
    (1350, 70), (1700, 120), (2150, 190), (2600, 240), (3050, 260), (3550, 280),
    (3750, 800), (3550, 1450), (3200, 1950), (2500, 2300), (1500, 2420), (500, 2300), (-500, 2450),
    (-1500, 2300), (-2400, 1950), (-3200, 1450), (-4100, 650), (-4250, -300), (-3900, -1300),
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


def coast_inset(near_a: Vec, near_b: Vec, d, every: int = 3, soften: int = 3) -> list[Vec]:
    """Polilínea a `d` metros tierra adentro de la costa (negativo: mar adentro), desde el punto de
    costa más cercano a `near_a` hasta el más cercano a `near_b` (en el orden de COAST). `d` puede ser
    una función del punto de costa. Suaviza las ondas cortas de la costa para que una carretera la
    siga sin eses."""
    n = len(COAST)
    ia = min(range(n), key=lambda i: L.dist(COAST[i], near_a))
    ib = min(range(n), key=lambda i: L.dist(COAST[i], near_b))
    idx = [(ia + k) % n for k in range((ib - ia) % n + 1)]
    pts = []
    for i in idx:
        a, b = COAST[(i - 2) % n], COAST[(i + 2) % n]
        ln = L.dist(a, b)
        nx, nz = -(b[1] - a[1]) / ln, (b[0] - a[0]) / ln
        p = COAST[i]
        if not L.point_in_poly((p[0] + nx * 5.0, p[1] + nz * 5.0), COAST):
            nx, nz = -nx, -nz  # la normal, hacia tierra
        dd = d(p) if callable(d) else d
        pts.append((p[0] + nx * dd, p[1] + nz * dd))
    out = []
    for k in range(len(pts)):
        win = pts[max(0, k - soften):k + soften + 1]
        out.append((round(sum(q[0] for q in win) / len(win), 1), round(sum(q[1] for q in win) / len(win), 1)))
    return out[::every] + ([out[-1]] if (len(out) - 1) % every else [])


def coast_band(near_a: Vec, near_b: Vec, d0: float, d1: float) -> list[Vec]:
    """Franja de costa entre `d0` y `d1` metros tierra adentro (negativo: mar adentro)."""
    return coast_inset(near_a, near_b, d0, 1, 1) + coast_inset(near_a, near_b, d1, 1, 1)[::-1]


# Playas: (desde, hasta, anchura de arena). La franja entra 25 m en el mar para cubrir la orilla.
BEACH_SPANS = [((2950, -1580), (3380, -1050), 60.0),  # Playa de Levante
               ((300, -2330), (850, -2240), 55.0),  # Playa de Mar Azul (norte)
               ((-1400, -2120), (-850, -2080), 45.0),  # Cala Morena
               ((1350, 2400), (650, 2310), 60.0),  # Playa Dorada (sur)
               ((300, 2330), (-300, 2420), 45.0),  # playa del camping
               ((-4120, 650), (-4230, 0), 55.0)]  # Playa de Poniente (oeste)
BEACHES = [coast_band(a, b, -25.0, w) for a, b, w in BEACH_SPANS]
# Urbanizaciones de adosados frente al mar: (id, nombre, desde, hasta, franja tierra adentro).
URBANIZATIONS = [("doradaurb", "Urbanización Playa Dorada", (1300, 2400), (700, 2310), 70.0, 330.0),
                 ("marazul", "Urbanización Mar Azul", (330, -2320), (830, -2245), 70.0, 250.0),
                 ("poniente", "Urbanización Poniente", (-4130, 600), (-4220, 60), 70.0, 290.0)]
WEST_URB: Vec = (-4180, 330)


def ring_inset(p: Vec) -> float:
    """La AP-0 va a 150 m de la costa; junto a la urbanización de Poniente se aparta para dejarle sitio."""
    return 150.0 + 190.0 * (1.0 - smoothstep(380.0, 700.0, L.dist(p, WEST_URB)))


def smoothstep(e0: float, e1: float, x: float) -> float:
    t = max(0.0, min(1.0, (x - e0) / (e1 - e0)))
    return t * t * (3 - 2 * t)


# Tramo sur y oeste de la AP-0: sigue la costa a distancia fija (carretera de acantilado).
RING_COAST = coast_inset((-200, 2400), (-2150, -2250), ring_inset)
FARO: Vec = coast_inset((-4250, -300), (-4250, -300), 45.0, 1, 0)[0]


def ring_point(p: Vec) -> Vec:
    """Punto del tramo costero de la AP-0 más cercano a `p` (para que otra vía acabe en ella)."""
    return min(RING_COAST, key=lambda q: L.dist(q, p))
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
    ([(-3050, 1150), (-2900, 1250), (-2300, 1450), (-1500, 1500), (-700, 1550)], 290.0, 430.0),  # Sierra de Peñas Negras
    ([(-3500, -1350), (-2900, -1850), (-2100, -2050)], 130.0, 300.0),  # lomas del noroeste
    ([(-1000, -150), (-1600, -330), (-2300, -230), (-2700, 250)], 150.0, 360.0),  # cerros del cañón
]
PEAKS = [  # (centro, altura, radio)
    ((-2300, 1450), 370.0, 450.0), ((-700, 1550), 290.0, 380.0),  # Peña Negra y El Fraile
    ((2150, -1450), 85.0, 640.0),  # colina de Los Altos (suave: sus calles suben en curvas)
    ((-200, -1100), 70.0, 1200.0),  # la meseta
    ((500, 1450), 55.0, 480.0),  # Cerro de la Horca
]
RIA_AXIS: list[Vec] = RIVER + [(2150, 15), (3000, 25), (3700, 30)]
# Collados por donde las carreteras cruzan la sierra y los cerros: (centro, cuánto baja, radio).
SADDLES = [((-1480, 1450), 0.8, 420.0), ((-2800, 250), 0.75, 380.0), ((-2550, -60), 0.6, 300.0),
           ((-2150, -480), 0.7, 380.0)]  # el último: paso de la AP-1 por los cerros del cañón

# ================================================================== barrios, zonas y misión


def circle(c: Vec, r: float, n: int = 30, wob: float = 0.0) -> list[Vec]:
    return [(round(c[0] + r * (1 + wob * math.sin(i * 2.3)) * math.cos(i / n * 6.283), 1),
             round(c[1] + r * (1 + wob * math.sin(i * 2.3)) * math.sin(i / n * 6.283), 1)) for i in range(n)]


DISTRICTS = [  # id, nombre, estilo (paleta de suelo y de edificios), rótulo, polígono
    {"id": "centro", "name": "Centro", "style": "rascacielos", "label": (3000, -800),
     "poly": [(2700, -230), (2650, -650), (2900, -900), (3300, -830), (3450, -500), (3420, -240)]},
    {"id": "ensanche", "name": "El Ensanche", "style": "ensanche", "label": (2000, -560),
     "poly": [(1500, -150), (1450, -1000), (2650, -1000), (2650, -650), (2700, -220), (2150, -170)]},
    {"id": "ribera", "name": "Nueva Ribera", "style": "bloques", "label": (900, -380),
     "poly": [(500, -130), (500, -520), (1450, -520), (1450, -110), (900, -60)]},
    {"id": "sanroque", "name": "San Roque", "style": "bloques", "label": (900, -1000),
     "poly": [(400, -540), (500, -1100), (1450, -1100), (1450, -540)]},
    {"id": "altos", "name": "Los Altos", "style": "mansiones", "label": (2050, -1750),
     "poly": [(1250, -1150), (1500, -1850), (2300, -2000), (2900, -1650), (2800, -1050), (1600, -1050)]},
    {"id": "levante", "name": "Playa de Levante", "style": "ocio", "label": (3250, -1200),
     "poly": [(2850, -1050), (2950, -1580), (3350, -1050), (3550, -600), (3300, -900)]},
    {"id": "puerto", "name": "El Puerto", "style": "muelles", "label": (3150, 620),
     "poly": [(2600, 260), (3550, 300), (3700, 800), (3200, 950), (2600, 700)]},
    {"id": "farol", "name": "Barrio del Farol", "style": "zona_roja", "label": (2300, 330),
     "poly": [(2000, 210), (2600, 260), (2600, 650), (2100, 650)]},
    {"id": "sanlazaro", "name": "San Lázaro", "style": "bloques", "label": (1700, 330),
     "poly": [(1400, 650), (1400, 220), (2000, 210), (2100, 650), (1800, 900)]},
    {"id": "canas", "name": "Las Cañas", "style": "chabolas", "label": (2050, 1080),
     "poly": [(1500, 900), (1800, 900), (2100, 650), (2600, 700), (2400, 1100), (2150, 1150), (1650, 1250)]},
    {"id": "fundicion", "name": "La Fundición", "style": "naves", "label": (800, 850),
     "poly": [(400, 300), (1350, 150), (1400, 650), (1500, 900), (1600, 1250), (700, 1150), (350, 800)]},
    {"id": "villalba", "name": "Villalba de la Sierra", "style": "pueblo", "label": (-2250, 580),
     "poly": circle((-2250, 820), 260, wob=0.15)},
    {"id": "morena", "name": "Cala Morena", "style": "pueblo", "label": (-1150, -1780),
     "poly": [(-1500, -1950), (-1100, -1900), (-800, -2000), (-900, -1700), (-1400, -1650)]},
    {"id": "santamarta", "name": "Santa Marta", "style": "pueblo", "label": (-500, -1550),
     "poly": circle((-500, -1350), 170, wob=0.2)},
]
for _uid, _name, _a, _b, _d0, _d1 in URBANIZATIONS:
    _poly = coast_band(_a, _b, _d0, _d1)
    DISTRICTS.append({"id": _uid, "name": _name, "style": "adosados", "poly": _poly,
                      "label": (sum(q[0] for q in _poly) / len(_poly), sum(q[1] for q in _poly) / len(_poly))})
# Barrios urbanos: el terreno se suaviza en una pendiente suave hacia la ría (no en Los Altos, que es una colina).
CITY_DISTRICTS = {"centro", "ensanche", "ribera", "sanroque", "farol", "sanlazaro", "canas", "fundicion", "levante"}
DOCK_LEVEL = 2.0  # el puerto, llano y a ras de muelle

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
ROUTE_SAMS: list[Vec] = [(-2300, 1500), FARO]  # Peña Negra y el faro del Cabo Oeste
# Aeródromo de la Meseta: pista de tierra sin valla ni soldados (el sitio fácil para coger una avioneta).
AIRFIELD = {"runway": [(50, -1425), (850, -1325), (850, -1295), (50, -1395)],
            "apron": [(380, -1320), (560, -1300), (560, -1250), (380, -1270)]}
AIRFIELD_ZONE = [(-20, -1470), (920, -1350), (900, -1210), (-40, -1330)]
CEMENTERIO = [(800, -1300), (1100, -1300), (1100, -1150), (800, -1150)]
ESTADIO = [(880, -860), (1030, -860), (1030, -740), (880, -740)]
VERTEDERO = [(-300, 900), (100, 850), (150, 1150), (-250, 1200)]
GOLF = [(2350, -1950), (2800, -1700), (2650, -1500), (2300, -1700)]

ZONES = {"aeropuerto": [(2100, 1440), (3250, 1440), (3250, 1900), (2100, 1900)], "base_aerea": BASE,
         "aerodromo": AIRFIELD_ZONE,
         "marismas": MARSH, "cementerio": CEMENTERIO, "estadio": ESTADIO, "vertedero": VERTEDERO, "golf": GOLF}

# Terreno aplanado: (polígono, altura, metros de transición).
PADS: list = [(ZONES["aeropuerto"], 0.0, 260.0), (BASE, 0.0, 320.0), (MARSH, 0.3, 120.0),
              (AIRFIELD_ZONE, None, 180.0),
              (DISTRICTS[11]["poly"], None, 220.0)]  # Villalba, en un rellano de la ladera  # None: a la altura natural del terreno en su centro

POIS = [
    ("plaza_mayor", "Plaza Mayor y Ayuntamiento", (2950, -330)), ("torre", "Torre Brisa (rascacielos)", (3100, -520)),
    ("bahia", "Centro comercial Bahía", (3250, -750)), ("estacion", "Estación Central", (1650, -620)),
    ("hospital", "Hospital General", (2200, -800)), ("comisaria", "Comisaría central", (2450, -450)),
    ("museo", "Museo de la Ribera", (1000, -300)), ("estadio", "Estadio Municipal", (955, -800)),
    ("centro_comercial", "Centro comercial", (600, -950)), ("universidad", "Universidad", (1900, -1250)),
    ("mirador", "Mirador de Los Altos", (2150, -1550)), ("levante", "Playa de Levante", (3050, -1300)),
    ("ferris", "Terminal de ferris", (3300, 450)), ("astilleros", "Astilleros", (3450, 700)),
    ("neones", "Calle de los Neones", (2300, 430)), ("san_lazaro", "Torres de San Lázaro", (1700, 500)),
    ("canas", "Las Cañas", (2100, 950)), ("desguace", "Desguace", (1100, 1000)),
    ("central", "Central eléctrica", (600, 600)), ("aeropuerto", "Aeropuerto (inicio)", (2650, 1600)),
    ("marismas", "Las Marismas", (1900, 1700)), ("presa", "Presa del Embalse de la Hoz", (-850, 300)),
    ("canon", "Cañón del río", (-400, 330)), ("base", "Base aérea (misión del caza)", (BASE_CENTER[0], BASE_CENTER[1])),
    ("pena_negra", "Peña Negra", (-2300, 1500)), ("revueltas", "Las Revueltas", (-1450, 1300)),
    ("cala_negra", "Cala Negra", (-1200, 2150)), ("villalba", "Villalba de la Sierra", (-2250, 950)),
    ("cala_morena", "Cala Morena", (-1150, -1950)), ("bodega", "Bodega de la meseta", (-300, -1100)),
    ("faro_oeste", "Faro del Cabo Oeste", FARO), ("cementerio", "Cementerio", (950, -1220)),
    ("vertedero", "Vertedero", (-100, 1030)), ("gasolinera", "Gasolinera", (-1300, -600)),
    ("carcel", "Cárcel del Islote del Moro", (4080, -1520)), ("monasterio", "Monasterio de Santa Clara", (-2700, 620)),
    ("karts", "Circuito de karts", (-1100, -1250)), ("puente_nuevo", "Puente Nuevo", (1150, 0)),
    ("bocana", "Puente de la Bocana", (3480, 360)), ("aerodromo", "Aeródromo de la Meseta", (450, -1240)),
    ("club_nautico", "Club náutico", (3330, -900)), ("golf", "Campo de golf", (2550, -1720)),
    ("mansion", "Mansión del narco", (2700, -1450)), ("armeria", "Armería", (1850, -700)),
    ("concesionario", "Concesionario y taller", (800, 420)), ("cine", "Estudios de cine", (1050, 650)),
    ("bomberos", "Parque de bomberos", (1800, -950)), ("autobuses", "Estación de autobuses", (2350, -330)),
    ("antena", "Antena de TV de El Fraile", (-700, 1550)), ("cantera", "Cantera", (-1750, 1250)),
    ("eolico", "Parque eólico", (200, -1050)), ("cortijo", "Cortijo abandonado", (-2950, 650)),
    ("camping", "Camping del sur", (150, 2230)), ("discoteca", "Discoteca de playa", (-650, -2040)),
    ("rancho", "Rancho de caballos", (-1800, -1150)), ("faro_norte", "Faro del Norte", (0, -2240)),
]

# ================================================================== vías principales (fase 1)
# (puntos de control, tipo, origen, extremos que se conservan, puede cruzar el agua)
AUTOPISTAS = [
    ([(1100, -800), (300, -850), (-500, -700), (-1300, -600), (-2000, -560), (-2400, -300), (-2700, -170), (-3100, 100),
      (-3550, 200), ring_point((-4100, 230))], "autovia", "ap1", False),
    ([(3200, -1250), (2750, -1580), (2200, -1780), (1550, -1800), (1150, -1450), (1100, -800), (1150, -300),
      (1150, 400), (1300, 1000), (1900, 1300), (2450, 1440), (2650, 1440)], "autovia", "a7", True),
    ([(1150, 400), (1900, 1000), (2600, 1050), (3300, 900)], "autovia", "ronda_sur", False),
    # AP-0 Ronda de la Isla: con la A-7 y la Ronda Sur cierra el anillo alrededor de toda la isla
    ([(1550, -1800), (900, -1990), (200, -2010), (-500, -1820), (-1000, -1580), (-1550, -1780)] + RING_COAST[::-1] + [(400, 2100), (900, 1700), (1300, 1000)], "autovia", "ap0", False),
    ([(3300, 900), (3480, 600), (3480, 300), (3480, -290), (3440, -620), (3330, -950), (3200, -1250)], "autovia", "ap0", True),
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
    [(-1300, 700), (-1550, 950), (-1350, 1150), (-1600, 1300), (-1400, 1450), (-1600, 1650), (-1350, 1850), (-1450, 2050), ring_point((-1200, 2250))],  # Las Revueltas
    [(-500, -700), (-500, -1350), (-900, -1700), (-1150, -1880)],  # a Santa Marta y Cala Morena
    [(-500, -1350), (300, -1700), (800, -2050)],
    [(-2700, -170), (-2750, 250), (-2550, 700), (-2250, 950)],
    [(-900, 470), (-1250, 50), (-1650, -150), (-2050, -170), (-2400, -300)],  # norte del embalse
    [ring_point(FARO), L.lerp(ring_point(FARO), FARO, 0.75)],  # al faro (acaba antes de la batería)
    [(150, -1440), (120, -1640)],  # al aeródromo de la meseta
    [(620, 1820), (950, 2150)],  # a la Urbanización Playa Dorada
    [(550, -1940), (560, -2140)],  # a la Urbanización Mar Azul
    [ring_point(WEST_URB), coast_inset(WEST_URB, WEST_URB, 150.0, 1, 0)[0]],  # a la Urbanización Poniente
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


# ================================================================== relieve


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
GX0, GZ0 = -4600.0, -2700.0
GCOLS, GROWS = 446, 271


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
ROLL = Noise(23)  # lomas del campo
GULLY = Noise(51)  # barrancos
ROLL_AMP = 55.0  # metros de las lomas (típico ±16 m)
ROLL_SIZE = 1300.0  # anchura de las lomas
GULLY_DEPTH = 10.0
GULLY_SIZE = 700.0
CITY_SLOPE = 0.03  # la ciudad sube 3 cm por metro desde la ría…
CITY_MAX = 34.0  # …hasta 34 m como mucho
CITY_WAVES = 14.0  # y ondula ± esto
SHELF_HEIGHT = 30.0  # repisa costera: altura máxima junto al mar…
SHELF_WIDTH = 220.0  # …en los primeros metros desde la orilla…
SHELF_SLOPE = 0.85  # …y lo que sube luego, como mucho, por cada metro tierra adentro


def relief_at(p: Vec, coast_d: float, pads: bool = True) -> float:
    """Altura natural del terreno en un punto de tierra (sin calles)."""
    h = 0.0
    for line, hh, w in RIDGES:
        h = max(h, hh * math.exp(-(polyline_dist(p, line) / w) ** 2))
    for c, hh, r in PEAKS:
        h = max(h, hh * math.exp(-(L.dist(p, c) / r) ** 2))
    for c, depth, r in SADDLES:
        h *= 1.0 - depth * math.exp(-(L.dist(p, c) / r) ** 2)
    h += NOISE.fbm(p[0] / 420.0, p[1] / 420.0) * (6.0 + 0.22 * h)
    # lomas suaves por todo el campo y barrancos estrechos donde el ruido cruza por cero
    h += 10.0 + ROLL.fbm(p[0] / ROLL_SIZE, p[1] / ROLL_SIZE) * ROLL_AMP
    g = abs(GULLY.fbm(p[0] / GULLY_SIZE, p[1] / GULLY_SIZE))
    h -= GULLY_DEPTH * max(0.0, 1.0 - g * 9.0) ** 2
    h = max(h, 1.0)
    # valle del río y de la ría
    v = polyline_dist(p, RIA_AXIS)
    h *= min(1.0, 0.18 + v / 650.0)
    # ciudad: pendiente suave hacia la ría con ondulaciones; el puerto, llano a ras de muelle
    for d in DISTRICTS:
        city = d["id"] in CITY_DISTRICTS
        if city or d["id"] == "puerto":
            w = 1.0 - smoothstep(0.0, 160.0, poly_dist(p, d["poly"]))
            if w > 0:
                target = DOCK_LEVEL
                if city:
                    target = (2.0 + min(CITY_MAX, max(0.0, v - 120.0) * CITY_SLOPE)
                              + NOISE.fbm(p[0] / 600.0, p[1] / 600.0) * CITY_WAVES)
                h = h + (target - h) * w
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
    # repisa costera (por donde va la AP-0): baja junto al mar y la montaña sube en acantilado detrás
    h = min(h, SHELF_HEIGHT + max(0.0, coast_d - SHELF_WIDTH) * SHELF_SLOPE)
    # la costa baja hasta la playa
    h *= smoothstep(0.0, 170.0, coast_d)
    h += 0.8 * smoothstep(0.0, 40.0, coast_d)
    # playas: arena casi llana que entra suave en el agua
    for b, box in BEACH_BOXES:
        if box[0] - 60 <= p[0] <= box[2] + 60 and box[1] - 60 <= p[1] <= box[3] + 60:
            w = 1.0 - smoothstep(0.0, 60.0, poly_dist(p, b))
            if w > 0:
                h = h + (min(h, 0.5 + coast_d * 0.02) - h) * w
    # recintos aplanados (aeropuerto y base a 0: sus edificios se apoyan ahí)
    if pads:
        for poly, level, blend in PADS:
            w = 1.0 - smoothstep(0.0, blend, poly_dist(p, poly))
            if w > 0:
                h = h + (pad_level(poly, level) - h) * w
    return h


_PAD_LEVELS: dict[int, float] = {}
BEACH_BOXES = [(b, (min(q[0] for q in b), min(q[1] for q in b), max(q[0] for q in b), max(q[1] for q in b))) for b in BEACHES]


def pad_level(poly: list[Vec], level: float | None) -> float:
    """Altura de un recinto aplanado; si es None, la natural del terreno en su centro."""
    if level is not None:
        return level
    key = id(poly)
    if key not in _PAD_LEVELS:
        c = (sum(q[0] for q in poly) / len(poly), sum(q[1] for q in poly) / len(poly))
        _PAD_LEVELS[key] = round(relief_at(c, 1000.0, pads=False), 1)
    return _PAD_LEVELS[key]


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


NO_ROADS = [LAKE, MARSH, BASE, RUNWAY, TAXIWAY, APRON, TERMINAL] + BEACHES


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


def grade_nodes(g: L.Graph, grid: list[list[float]], over: list[tuple] = ()) -> dict[int, float]:
    """Altura de cada cruce: la del terreno, corregida para que ningún tramo pase de su pendiente máxima
    y para que bajo cada paso elevado queden CLEARANCE metros libres (sube la autovía y, un poco, baja
    la calle de abajo)."""
    adj = g.adjacency()
    y: dict[int, float] = {}
    for n in adj:
        p = g.pos[n]
        y[n] = sample(grid, p) if L.point_in_poly(p, COAST) else 0.0
    for n in adj:  # sobre el agua: al menos un poco por encima; en tierra, nunca bajo el mar
        if not L.point_in_poly(g.pos[n], COAST):
            y[n] = 1.2
        else:
            y[n] = max(y[n], MIN_ROAD_Y)
    # los cruces dentro de un recinto aplanado (o en su borde) quedan fijos a su altura
    fixed: set[int] = set()
    for n in adj:
        for poly, level, _blend in PADS:
            if poly_dist(g.pos[n], poly) < 5.0:
                y[n] = pad_level(poly, level)
                fixed.add(n)
    on_land = {n: L.point_in_poly(g.pos[n], COAST) for n in adj}
    # en los barrios la rasante no sigue cada bulto del relieve: el objetivo de cada cruce es la media
    # del terreno a URBAN_GROUND_R metros a la redonda (solo la tierra)
    urban = {n for n in adj if on_land[n] and n not in fixed
             and any(L.point_in_poly(g.pos[n], d["poly"]) for d in DISTRICTS)}
    for n in urban:
        y[n] = max(MIN_ROAD_Y, urban_ground(grid, g.pos[n]))
    ground = dict(y)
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
            for _x, (ua, ub), tu, (la, lb), tl in over:
                yu = y[ua] + (y[ub] - y[ua]) * tu
                yl = y[la] + (y[lb] - y[la]) * tl
                d = CLEARANCE - (yu - yl)
                if d > 0.005:
                    up = d if (la in fixed and lb in fixed) else d * 0.8
                    # la calle de abajo no baja del nivel del mar (se inundaría): sube más la de arriba
                    room = min(y[n] - MIN_ROAD_Y for n in (la, lb))
                    if d - up > room:
                        up = d - max(0.0, room)
                    for n in (ua, ub):
                        if n not in fixed:
                            y[n] += up
                    for n in (la, lb):
                        if n not in fixed:
                            y[n] -= d - up
                    worst = max(worst, d)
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
    # acuerdos verticales en los barrios: cada cruce se acerca a la media de sus vecinos (sin jorobas
    # ni baches de un cruce a otro), sin pasar de la pendiente máxima ni perder el gálibo
    for _ in range(URBAN_SMOOTH_PASSES):
        new = {}
        for n in urban:
            nb = adj[n]
            if nb:
                new[n] = 0.5 * y[n] + 0.5 * sum(y[m] for m in nb) / len(nb)
        for n, v in new.items():
            y[n] = max(MIN_ROAD_Y, v)
        enforce(20)
    enforce(2000)
    return y


def urban_ground(grid: list[list[float]], p: Vec) -> float:
    """Altura media de la tierra a URBAN_GROUND_R metros a la redonda de `p`."""
    total, count = 0.0, 0
    r = URBAN_GROUND_R
    for k in range(-4, 5):
        for j in range(-4, 5):
            q = (p[0] + k * r / 4.0, p[1] + j * r / 4.0)
            if k * k + j * j <= 16 and L.point_in_poly(q, COAST):
                total += sample(grid, q)
                count += 1
    return total / count if count else sample(grid, p)


# ================================================================== barrios: datos de su trama (fase 2)
# Las calles están en data/map/streets.json (trazadas a mano; el primer borrador salió de estas
# rejillas). Aquí queda lo que necesitan los edificios y las isletas: la rejilla de cada barrio
# (ángulo en grados, separación entre calles de una familia y de la otra; la del ensanche coloca sus
# manzanas), las plazas de los pueblos y las rotondas.
DISTRICT_GRIDS = {
    "centro": (8, 85, 85, {"avenue_every": 3}),
    "ensanche": (7, 113, 113, {"avenue_every": 4}),
    "ribera": (-3, 100, 90, {}),
    "sanroque": (17, 130, 110, {}),
    "levante": (50, 110, 80, {}),
    "puerto": (3, 150, 115, {}),
    "farol": (7, 55, 50, {"kind": "callejon", "line_jitter": 5, "wobble_m": 3}),
    "sanlazaro": (-23, 130, 120, {}),
    "canas": (25, 60, 55, {"kind": "callejon", "line_jitter": 12, "angle_jitter": 7, "wobble_m": 8}),
    "fundicion": (5, 170, 150, {}),
}
for _uid, _name, _a, _b, _d0, _d1 in URBANIZATIONS:  # calles paralelas a la playa
    DISTRICT_GRIDS[_uid] = (math.degrees(math.atan2(_b[1] - _a[1], _b[0] - _a[0])), 75, 110, {})
# Pueblos: plaza redonda en el centro. (id, centro de la plaza, calles que salen de ella)
TOWNS = [("villalba", (-2250, 820), 7), ("morena", (-1150, -1850), 5), ("santamarta", (-500, -1350), 6)]
TOWN_PLAZA_R = 20.0
# Rotondas: (centro, radio). En los cruces grandes de avenidas y a la entrada de los pueblos.
ROUNDABOUTS: list[tuple[Vec, float]] = [
    ((2650, -250), 30.0),  # Diagonal, Paseo de la Ría y Puente Viejo
    ((1450, -1000), 28.0),  # arranque de la Diagonal
    ((2300, -1000), 28.0),  # Ronda Norte y avenida de Los Altos
    ((2600, 700), 28.0),  # avenida del Puerto
    ((-900, 470), 26.0),  # carretera del valle y a Villalba
    ((-1300, 700), 26.0),  # Las Revueltas
]
# Paseo marítimo de Levante: avenida por detrás de la playa.
PASEO_LEVANTE = coast_inset((2950, -1580), (3380, -1050), 85.0, 2, 2)
ENSANCHE_BLOCK = {"street_margin": 13.0, "chamfer": 12.0, "depth": 15.0, "height": (17.0, 26.0)}
L.BUILDING_STYLES["pueblo"] = ((7, 12), (8, 12), (5, 9), 0.5, 0.5, "casa")
# zona roja: casas viejas y estrechas, pegadas, de 3 a 5 plantas (bares y clubs en los bajos)
L.BUILDING_STYLES["zona_roja"] = ((8, 14), (10, 16), (9.5, 16), 0.5, 0.0, "farol")
L.BUILDING_STYLES["adosados"] = ((6.0, 7.5), (10, 12), (6.5, 7.5), 3.0, 0.0, "adosado")  # en hilera, con jardín delante
L.ROAD_WIDTH["carretera"] = ROAD_WIDTH["carretera"]


def ensanche_buildings(pl) -> list[list]:
    """Manzanas del ensanche: edificios en todo el perímetro con las esquinas en chaflán y patio
    dentro. Las manzanas salen de la misma rejilla que sus calles."""
    d = next(dd for dd in DISTRICTS if dd["id"] == "ensanche")
    ang, sx, sz, _kw = DISTRICT_GRIDS["ensanche"]
    a = math.radians(ang)
    d0 = (math.cos(a), math.sin(a))
    n0 = (-d0[1], d0[0])  # normal de la primera familia de calles
    n1 = (-d0[0], -d0[1])  # normal de la segunda
    m, ch, dep = ENSANCHE_BLOCK["street_margin"], ENSANCHE_BLOCK["chamfer"], ENSANCHE_BLOCK["depth"]
    side = sx - 2 * m
    out = []
    projs0 = [q[0] * n0[0] + q[1] * n0[1] for q in d["poly"]]
    projs1 = [q[0] * n1[0] + q[1] * n1[1] for q in d["poly"]]
    for k in range(math.floor(min(projs0) / sx), math.ceil(max(projs0) / sx)):
        for j in range(math.floor(min(projs1) / sz), math.ceil(max(projs1) / sz)):
            cu, cv = (k + 0.5) * sx, (j + 0.5) * sz
            c = (n0[0] * cu + n1[0] * cv, n0[1] * cu + n1[1] * cv)
            if not L.point_in_poly(c, d["poly"]):
                continue
            h = round(L.rng.uniform(*ENSANCHE_BLOCK["height"]), 1)
            var = L.rng.randrange(100)
            pieces = []
            # cuatro fachadas: (dirección hacia la calle, dirección a lo largo de la fachada)
            for out_dir, along in ((n0, n1), ((-n0[0], -n0[1]), n1), (n1, n0), ((-n1[0], -n1[1]), n0)):
                off = side / 2 - dep / 2
                cc = (c[0] + out_dir[0] * off, c[1] + out_dir[1] * off)
                pieces.append((cc, along, side - 2 * ch, out_dir))
            # chaflanes: a 45°, en cada esquina
            for s0 in (1, -1):
                for s1 in (1, -1):
                    o = ((n0[0] * s0 + n1[0] * s1) / math.sqrt(2), (n0[1] * s0 + n1[1] * s1) / math.sqrt(2))
                    along = (-o[1], o[0])
                    off = (side / 2 - ch / 2) * math.sqrt(2) - dep / 2
                    cc = (c[0] + o[0] * off, c[1] + o[1] * off)
                    pieces.append((cc, along, ch * math.sqrt(2) + 2.0, o))
            # se comprueban todas contra calles y otros edificios antes de ocupar ninguna: entre
            # ellas se tocan en las esquinas a propósito (la manzana es un solo bloque)
            ok = [(cc, along, w, face, L.rect_corners(cc, along, w, dep)) for cc, along, w, face in pieces]
            ok = [o for o in ok if pl.free(o[4])]
            for cc, along, w, face, corners in ok:
                pl.take(corners)
                yaw = math.atan2(-face[0], -face[1])
                out.append([round(cc[0], 1), round(cc[1], 1), round(yaw, 3), round(w, 1), dep, h, "bloque", var])
    return out


# Edificios singulares (fase 5): (id, tipo, ancho, fondo, cerca de). Se colocan antes que los demás
# edificios, en el primer hueco libre en espiral alrededor de su punto (`layout.place_landmarks`),
# sin pisar la vía del tren. El tipo decide el modelo (`BuildingsBuilder._landmark`).
LANDMARKS = [
    ("ayuntamiento", "ayuntamiento", 50, 34, (2950, -300)),
    ("torre_brisa", "rascacielos", 38, 38, (3100, -520)),
    ("banco", "banco", 34, 34, (3020, -620)),
    ("bahia", "centro_comercial", 64, 44, (3250, -750)),
    ("hotel_levante", "hotel_alto", 34, 26, (3060, -1180)),
    ("hospital", "hospital", 70, 40, (2200, -800)),
    ("comisaria", "comisaria", 40, 28, (2450, -450)),
    ("autobuses", "autobuses", 70, 34, (2350, -330)),
    ("armeria", "armeria", 20, 14, (1850, -700)),
    ("bomberos", "bomberos", 42, 30, (1800, -950)),
    ("universidad", "universidad", 90, 40, (1900, -1250)),
    ("museo", "museo", 60, 40, (1000, -300)),
    ("centro_comercial", "centro_comercial", 80, 55, (600, -950)),
    ("ferris", "ferris", 60, 30, (3300, 450)),
    ("casino", "casino", 34, 26, (2300, 430)),
    ("central", "central", 70, 50, (600, 600)),
    ("concesionario", "concesionario", 50, 30, (800, 420)),
    ("gasolinera", "gasolinera", 30, 20, (-1300, -600)),
    ("monasterio", "catedral", 26, 44, (-2700, 620)),
]


def place_landmarks(pl, rail) -> list[dict]:
    """Los singulares de LANDMARKS, sin pisar la vía del tren."""
    L.LANDMARKS = LANDMARKS
    free = pl.free
    pl.free = lambda corners, margin=0.3: free(corners, margin) and not rail.corridor_hits(corners)
    try:
        return L.place_landmarks(pl)
    finally:
        pl.free = free


def place_district_buildings(nodes, roads, rail) -> tuple[list[list], list[dict]]:
    L.DISTRICTS = [{"id": d["id"], "style": d["style"], "poly": d["poly"]} for d in DISTRICTS]
    L.NO_ROADS = dict(ZONES, lago=LAKE, pista=AIRFIELD["runway"], **{f"playa{i}": b for i, b in enumerate(BEACHES)},
                      **{f"rotonda{i}": [L.polar(c, a, r - 4) for a in range(0, 360, 30)]
                         for i, (c, r) in enumerate(ROUNDABOUTS)})
    L.BEACH = []  # las playas van en NO_ROADS
    L.RIVER = RIVER
    L.RIVER_WIDTH = RIVER_WIDTH
    L.FINANCIAL_CORE = (3080.0, -560.0)
    pl = L.Placer(nodes, roads)
    landmarks = place_landmarks(pl, rail)
    return ensanche_buildings(pl) + L.place_buildings(pl) + L.infill_slums(pl, 3000), landmarks


# ================================================================== red de calles (trazada a mano)
STREETS_JSON = ROOT / "data" / "map" / "streets.json"
# Un final de calle sin salida que no esté marcado como fondo de saco ("end": "saco") es un error,
# y dos finales a menos de esta distancia son una calle cortada.
GAP_MAX = 60.0


# Vías a distinto nivel: las autovías van en su propio nivel y solo se unen a las demás vías en los
# enlaces (cruces con avenidas y carreteras, y donde una vía acaba en la autovía); en los demás
# cruces la autovía pasa por encima con un paso elevado de al menos CLEARANCE metros libres.
CLEARANCE = 7.0
MIN_ROAD_Y = 0.5  # ninguna calle en tierra por debajo (el mar está a -1 y el agua lo taparía)
URBAN_GROUND_R = 100.0  # en los barrios, la rasante sigue la media del relieve en este radio…
URBAN_SMOOTH_PASSES = 30  # …y se suaviza entre cruces vecinos estas veces
LINK_KINDS = {"avenida", "carretera"}


class LevelGraph(L.Graph):
    """Grafo en el que cada cruce es de un nivel: dos puntos cercanos solo se funden si son del mismo."""

    def __init__(self) -> None:
        super().__init__()
        self.level: list[int] = []

    def node_at(self, p: Vec, level: int, snap: float = 4.0) -> int:
        cx, cz = int(p[0] // 20), int(p[1] // 20)
        for dx in (-1, 0, 1):
            for dz in (-1, 0, 1):
                for i in self._cell[(cx + dx, cz + dz)]:
                    if self.level[i] == level and L.dist(self.pos[i], p) < snap:
                        return i
        self.pos.append(p)
        self.level.append(level)
        self._cell[(cx, cz)].append(len(self.pos) - 1)
        return len(self.pos) - 1


def build_level_graph(streets: list[dict], force: frozenset = frozenset()) -> tuple[LevelGraph, list[tuple[Vec, int, int]]]:
    """Como layout.build_graph, pero las autovías no se cortan con las calles: esos cruces son pasos
    elevados (se devuelven: punto y los dos polígonos de calle). Con avenidas y carreteras, y donde una
    vía acaba sobre la autovía, sí se unen (enlaces)."""
    segs = []
    for k, st in enumerate(streets):
        pts = [tuple(q) for q in st["pts"]]
        lvl = 1 if st["kind"] == "autovia" else 0
        for i, (a, b) in enumerate(zip(pts, pts[1:])):
            if L.dist(a, b) > 0.5:
                segs.append({"a": a, "b": b, "st": k, "lvl": lvl, "kind": st["kind"], "ts": [0.0, 1.0],
                             "first": i == 0, "last": i == len(pts) - 2})
    buckets: dict[tuple[int, int], list[int]] = {}
    for i, sg in enumerate(segs):
        x0, x1 = sorted((sg["a"][0], sg["b"][0]))
        z0, z1 = sorted((sg["a"][1], sg["b"][1]))
        for cx in range(int(x0 // 100) - 1, int(x1 // 100) + 1):
            for cz in range(int(z0 // 100) - 1, int(z1 // 100) + 1):
                buckets.setdefault((cx, cz), []).append(i)
    seen = set()
    crossings = []
    links: list[Vec] = []
    for idx in buckets.values():
        for ii in range(len(idx)):
            for jj in range(ii + 1, len(idx)):
                i, j = idx[ii], idx[jj]
                if (i, j) in seen:
                    continue
                seen.add((i, j))
                sa, sb = segs[i], segs[j]
                if sa["st"] == sb["st"] and abs(i - j) == 1:
                    continue
                hit = L.seg_intersection(sa["a"], sa["b"], sb["a"], sb["b"])
                if not hit:
                    continue
                if sa["lvl"] != sb["lvl"]:
                    low = sb if sa["lvl"] == 1 else sa
                    tl = hit[1] if sa["lvl"] == 1 else hit[0]
                    # enlace: con avenidas y carreteras, o si la vía de abajo acaba justo ahí
                    ln = L.dist(low["a"], low["b"])
                    ends_here = (low["first"] and tl * ln < 10.0) or (low["last"] and (1 - tl) * ln < 10.0)
                    if ends_here:  # la vía acaba en la autovía: el trocito que la pasa se quita
                        if low["first"] and tl * ln < 10.0:
                            low["lo"] = max(low.get("lo", 0.0), tl)
                        else:
                            low["hi"] = min(low.get("hi", 1.0), tl)
                    x = L.lerp(sa["a"], sa["b"], hit[0])
                    if low["kind"] not in LINK_KINDS and not ends_here and (round(x[0]), round(x[1])) not in force:
                        up = sa if sa["lvl"] == 1 else sb
                        crossings.append((x, up["st"], low["st"]))
                        continue
                    links.append(x)
                sa["ts"].append(hit[0])
                sb["ts"].append(hit[1])
    g = LevelGraph()
    link_cells: dict[tuple[int, int], list[Vec]] = {}
    for x in links:
        link_cells.setdefault((int(x[0] // 20), int(x[1] // 20)), []).append(x)

    def level_at(q: Vec, lvl: int) -> int:
        """En un enlace las dos vías comparten el cruce (nivel 0)."""
        cx, cz = int(q[0] // 20), int(q[1] // 20)
        for dx in (-1, 0, 1):
            for dz in (-1, 0, 1):
                if any(L.dist(q, x) < 4.0 for x in link_cells.get((cx + dx, cz + dz), ())):
                    return 0
        return lvl

    for sg in segs:
        lo, hi = round(sg.get("lo", 0.0), 6), round(sg.get("hi", 1.0), 6)
        ts = sorted(set(round(t, 6) for t in sg["ts"] if lo <= round(t, 6) <= hi))
        pts_t = [L.lerp(sg["a"], sg["b"], t) for t in ts]
        ids = [g.node_at(q, level_at(q, sg["lvl"])) for q in pts_t]
        st = streets[sg["st"]]
        if sg["first"]:
            g.keep.add(ids[0])
        if sg["last"]:
            g.keep.add(ids[-1])
        for a, b in zip(ids, ids[1:]):
            g.add_edge(a, b, st["kind"], st["district"], st.get("bridge", False))
    return g, crossings


def impossible_crossings(g: L.Graph, over: list[tuple]) -> frozenset:
    """Pasos elevados que no caben: la calle de abajo y la autovía están unidas por un camino tan corto
    que no hay sitio para subir CLEARANCE metros con su pendiente. Esos cruces se dejan a nivel."""
    import heapq
    adj: dict[int, list[tuple[int, float]]] = {}
    for (a, b), e in g.edges.items():
        ln = L.dist(g.pos[a], g.pos[b])
        adj.setdefault(a, []).append((b, ln))
        adj.setdefault(b, []).append((a, ln))
    reach = CLEARANCE / 0.06 * 0.5 + CLEARANCE / 0.12 * 0.5  # la mitad la sube la autovía y la otra la baja la calle
    out = set()
    for x, (ua, ub), _tu, (la, lb), _tl in over:
        dist = {la: 0.0, lb: 0.0}
        heap = [(0.0, la), (0.0, lb)]
        hit = False
        while heap:
            dd, n = heapq.heappop(heap)
            if n in (ua, ub):
                hit = True
                break
            if dd > dist.get(n, 1e18) or dd > reach:
                continue
            for m, ln in adj.get(n, []):
                if dd + ln < dist.get(m, 1e18):
                    dist[m] = dd + ln
                    heapq.heappush(heap, (dd + ln, m))
        if hit:
            out.add((round(x[0]), round(x[1])))
    return frozenset(out)


def crossing_edges(g: L.Graph, crossings: list[tuple[Vec, int, int]]) -> list[tuple]:
    """Para cada paso elevado: (punto, tramo de arriba, t en él, tramo de abajo, t en él)."""
    def on_edge(x: Vec, upper: bool):
        best = None
        for (a, b), e in g.edges.items():
            if (e["kind"] == "autovia") != upper:
                continue
            pa, pb = g.pos[a], g.pos[b]
            if min(pa[0], pb[0]) - 1 > x[0] or max(pa[0], pb[0]) + 1 < x[0] or min(pa[1], pb[1]) - 1 > x[1] or max(pa[1], pb[1]) + 1 < x[1]:
                continue
            d = L.seg_point_dist(x, pa, pb)
            if d < 1.0 and (best is None or d < best[0]):
                ln = L.dist(pa, pb)
                t = 0.0 if ln < 1e-6 else ((x[0] - pa[0]) * (pb[0] - pa[0]) + (x[1] - pa[1]) * (pb[1] - pa[1])) / ln ** 2
                best = (d, (a, b), max(0.0, min(1.0, t)))
        return best
    out = []
    for x, _up, _low in crossings:
        u, lo = on_edge(x, True), on_edge(x, False)
        if u and lo:
            out.append((x, u[1], u[2], lo[1], lo[2]))
    return out


# Túneles (artificiales: la vía sigue en su trinchera, con muros y techo): tramos de autovía o
# carretera que van más de TUNNEL_CUT metros por debajo del terreno natural, lejos de los cruces.
TUNNEL_CUT = 15.0
TUNNEL_KINDS = {"autovia", "carretera"}


def ys_by_index(used: list[int], node_y: dict[int, float]) -> list[float]:
    return [node_y[i] for i in used]


def mark_tunnels(nodes, roads, ys, grid) -> None:
    deg: dict[int, int] = {}
    for r in roads:
        deg[r["a"]] = deg.get(r["a"], 0) + 1
        deg[r["b"]] = deg.get(r["b"], 0) + 1
    count = 0
    for r in roads:
        r["tunnel"] = False
        if r["type"] not in TUNNEL_KINDS or r["bridge"] or deg[r["a"]] > 2 or deg[r["b"]] > 2:
            continue
        a, b = nodes[r["a"]], nodes[r["b"]]
        cuts = [sample(grid, L.lerp(tuple(a), tuple(b), t)) - (ys[r["a"]] + (ys[r["b"]] - ys[r["a"]]) * t) for t in (0.0, 0.5, 1.0)]
        if min(cuts) > TUNNEL_CUT:
            r["tunnel"] = True
            count += 1
    print(f"{count} tramos en túnel")


def overpass_list(g: L.Graph, over: list[tuple]) -> list[dict]:
    """Pasos elevados para el juego: punto y los índices (en `roads`) del tramo de arriba y el de abajo."""
    index = {key: i for i, (key, _e) in enumerate(sorted(g.edges.items()))}
    out, seen = [], set()
    for x, u, _tu, lo, _tl in over:
        key = (round(x[0] / 3), round(x[1] / 3))  # el mismo cruce puede salir dos veces (en un vértice)
        if u in index and lo in index and key not in seen:
            seen.add(key)
            out.append({"at": [round(x[0], 1), round(x[1], 1)], "upper": index[u], "lower": index[lo]})
    return out


def load_streets() -> list[dict]:
    """La red de calles de data/map/streets.json: la fuente única (no se genera ni se limpia sola)."""
    return json.loads(STREETS_JSON.read_text(encoding="utf-8"))["streets"]


def street_report(g: L.Graph, streets: list[dict]) -> list[str]:
    """Problemas de la red: finales sin salida no marcados y calles cortadas. Los imprime y los devuelve."""
    adj = g.adjacency()
    ends_ok = []
    for st in streets:
        if st.get("end") == "saco":
            ends_ok.append(tuple(st["pts"][-1]))
        if st.get("start") == "saco":
            ends_ok.append(tuple(st["pts"][0]))
    dead = [n for n, nb in adj.items() if len(nb) == 1 and not any(L.dist(g.pos[n], q) < 3.0 for q in ends_ok)]
    out = [f"sin salida en ({g.pos[n][0]:.0f}, {g.pos[n][1]:.0f})" for n in dead]
    for i, a in enumerate(dead):
        for b in dead[i + 1:]:
            if L.dist(g.pos[a], g.pos[b]) < GAP_MAX:
                out.append(f"calle cortada entre ({g.pos[a][0]:.0f}, {g.pos[a][1]:.0f}) y ({g.pos[b][0]:.0f}, {g.pos[b][1]:.0f})")
    print(f"red: {len(streets)} calles; {len(dead)} finales sin salida no marcados")
    return out


# ================================================================== plano


def render(path: Path, grid, nodes, node_y, roads, rail=None) -> None:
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
    if rail is not None:  # vía del tren: negra a ras, gris en túnel, morada en viaducto; estaciones en blanco
        colors = {"suelo": (40, 40, 40), "tunel": (150, 150, 150), "viaducto": (130, 40, 160)}
        for j in range(len(rail.pts) - 1):  # (no `k`: es la escala que usa P)
            d.line([P(rail.pts[j]), P(rail.pts[j + 1])], fill=colors[rail.kind[j]], width=4)
        for st in rail.stations:
            q = P(rail.pts[st["k"]])
            d.rectangle([q[0] - 7, q[1] - 7, q[0] + 7, q[1] + 7], fill=(255, 255, 255), outline=(40, 40, 40), width=2)
        for c in rail.level:
            q = P(c["pos"])
            d.line([q[0] - 6, q[1] - 6, q[0] + 6, q[1] + 6], fill=(220, 30, 30), width=3)
            d.line([q[0] - 6, q[1] + 6, q[0] + 6, q[1] - 6], fill=(220, 30, 30), width=3)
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
    print("calles…")
    streets = load_streets()
    g, crossings = build_level_graph(streets)
    forced = impossible_crossings(g, crossing_edges(g, crossings))
    if forced:
        g, crossings = build_level_graph(streets, forced)
        print(f"{len(forced)} cruces con la autovía a nivel (no cabe el paso elevado)")
    removed = clean_edges(g)
    loose = len(g.edges)
    L.largest_component(g)
    loose -= len(g.edges)
    problems = street_report(g, streets)
    over = crossing_edges(g, crossings)
    print(f"{len(over)} pasos elevados")
    if removed or loose:
        print(f"AVISO: {removed} tramos sobre agua o recintos y {loose} sueltos de la red: corrige streets.json")
    node_y = grade_nodes(g, grid, over)
    used = sorted({i for key in g.edges for i in key})
    nodes, roads = L.compact(g)
    mark_tunnels(nodes, roads, ys_by_index(used, node_y), grid)
    ys = [round(node_y[i], 2) for i in used]
    print("tren…")
    city = [d["poly"] for d in DISTRICTS if d["id"] in CITY_DISTRICTS]
    rail = R.Rail(lambda p: sample(grid, p) if L.point_in_poly(p, COAST) else -3.0, nodes, roads, ys,
                  ROAD_WIDTH, SIDEWALK, lambda p: any(L.point_in_poly(p, c) for c in city))
    rail.solve()
    rail.report()
    print("edificios…")
    buildings, landmarks = place_district_buildings(nodes, roads, rail)
    print(f"{len(landmarks)} de {len(LANDMARKS)} edificios singulares")
    before = len(buildings)
    buildings = [b for b in buildings if not rail.corridor_hits(L.rect_corners((b[0], b[1]), (math.cos(-b[2]), math.sin(-b[2])), b[3], b[4]))]
    print(f"{before - len(buildings)} edificios quitados por la vía del tren")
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
        "beaches": [to_list(b) for b in BEACHES],
        "piers": [],
        "hills": [],
        "railway": rail.to_json(),
        "districts": [{"id": d["id"], "name": d["name"], "style": d["style"], "poly": to_list(d["poly"])} for d in DISTRICTS],
        "zones": {k: to_list(v) for k, v in ZONES.items()},
        "airport": {"runway": to_list(RUNWAY), "taxiway": to_list(TAXIWAY), "apron": to_list(APRON),
                    "terminal": to_list(TERMINAL), "parking": to_list(PARKING)},
        "mission": {"base_center": list(BASE_CENTER), "dest": list(DEST), "route_sams": to_list(ROUTE_SAMS),
                    "car_spots": to_list(CAR_SPOTS)},
        "pois": [{"id": i, "name": n, "pos": [float(p[0]), float(p[1])]} for i, n, p in POIS],
        "landmarks": landmarks,
        "buildings_format": ["x", "z", "yaw", "ancho", "fondo", "alto", "tipo", "variante"],
        "buildings": buildings,
        "dead_ends": [[float(q[0]), float(q[1])] for st in streets for k, q in ((-1, st["pts"][-1]), (0, st["pts"][0]))
                      if st.get("end" if k == -1 else "start") == "saco"],
        "overpasses": overpass_list(g, over),
        "roundabouts": [{"center": [float(c[0]), float(c[1])], "radius": r} for c, r in ROUNDABOUTS]
        + [{"center": [float(c[0]), float(c[1])], "radius": TOWN_PLAZA_R, "plaza": True} for _t, c, _n in TOWNS],
        "containers_format": ["x", "z", "yaw", "pisos", "variante"],
        "containers": [],
    }
    OUT_JSON.parent.mkdir(parents=True, exist_ok=True)
    OUT_JSON.write_text(json.dumps(data, ensure_ascii=False, separators=(",", ":")), encoding="utf-8", newline="\n")
    render(OUT_PNG, grid, nodes, ys, roads, rail)
    land = sum(1 for row in grid for v in row if v > -2.5) * CELL * CELL / 1e6
    print(f"{len(nodes)} cruces, {len(roads)} tramos ({sum(1 for r in roads if r['bridge'])} de puente), "
          f"{removed} quitados; tierra {land:.1f} km²; mayor desmonte o terraplén {cut:.1f} m; "
          f"altura máxima {max(max(r) for r in grid):.0f} m; {len(buildings)} edificios")


if __name__ == "__main__":
    main()
