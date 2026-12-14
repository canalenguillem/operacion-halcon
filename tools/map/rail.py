"""Ferrocarril de Puerto Brisa (M9, fase 4): trazado, rasante, estaciones y cruces con las calles.

Una sola línea de doble vía de Villalba de la Sierra al aeropuerto pasando por la Estación Central:
- la línea oeste (Villalba → Estación Central) sale a ras de la estación de Villalba (al pie del pueblo),
  sigue la orilla sur del embalse y el valle del río (la meseta queda 70 m por encima de la ciudad: no
  se puede bajar en tren), cruza en túnel la loma del cañón y entra en viaducto por La Fundición, el
  río y Nueva Ribera;
- las cercanías (Estación Central → aeropuerto) van en viaducto sobre el Ensanche, cruzan la ría junto
  al Puente de Hierro, siguen por la orilla sur y bajan por El Puerto (la ciudad del sur está alta junto
  a Las Cañas: por allí la Ronda Sur se cruzaría a 46 m) hasta el aeropuerto.

Cada tramo de control lleva un modo: «viaducto» (por encima de todo lo que cruza), «tunel» (por debajo,
con monte encima) o «libre» (sigue el terreno; las calles que cruza son pasos a nivel y las autovías se
cruzan por encima). La rasante es la que menos se aparta de lo que pide cada modo sin pasar de
MAX_GRADE, llana en las estaciones. Luego cada punto se clasifica por lo que queda: viaducto si va alto
sobre el suelo, túnel si va hondo y a ras («suelo») si no (ahí el terreno se explana como en una calle).
"""
from __future__ import annotations

import math

import layout as L

Vec = tuple[float, float]

STEP = 10.0  # metros entre puntos de la vía
MAX_GRADE = 0.045  # cercanías: hasta un 4,5 % (de un paso a nivel al viaducto siguiente, con calles cada 150 m)
HALF_WIDTH = 6.0  # media anchura de la plataforma (dos vías a 4 m entre ejes, más el balasto)
DECK_CLEAR = 8.5  # el carril va esto por encima de una autovía o avenida (7 m libres y el tablero)
STREET_CLEAR = 5.5  # y de una calle (4 m libres): con calles cada 150 m no da para más rampa
VIADUCT_ABOVE = 9.0  # en los tramos en viaducto, la altura que se busca sobre el suelo
TUNNEL_COVER = 12.0  # en los tramos en túnel, monte que queda como mínimo encima del carril
VIADUCT_MIN = 3.5  # más alto que esto sobre el suelo, va en viaducto (pilas)
TUNNEL_MIN = 10.0  # más hondo que esto, va en túnel
MIN_RUN = 60.0  # tramo más corto de viaducto o de túnel
STATION_LEN = 110.0  # andén (trenes de tres coches)
WATER_CLEAR = 12.0  # sobre la ría, el carril al menos a esta altura (pasan las barcas)  # longitud del andén
CROSS_REACH = 3.0  # el paso a nivel se queda a la altura de la calle hasta esto más allá de la calzada

# Puntos de control de oeste a este: (punto, modo del tramo que empieza en él, estación o None).
CONTROL: list[tuple[Vec, str, str | None]] = [
    ((-1790.0, 696.0), "libre", None),
    ((-1690.0, 688.0), "libre", "Villalba de la Sierra"),  # al pie del pueblo, que está en un alto
    ((-1450.0, 655.0), "libre", None),
    ((-1150.0, 630.0), "libre", None),
    ((-850.0, 570.0), "libre", None),
    ((-550.0, 490.0), "libre", None),
    ((-300.0, 540.0), "tunel", None),  # la loma al sur del cañón
    ((0.0, 600.0), "tunel", None),
    ((230.0, 540.0), "libre", None),
    ((330.0, 462.0), "viaducto", None),  # sale alta del túnel: por encima de las dos calles del borde
    ((488.0, 472.0), "libre", None),  # La Fundición, a ras por el centro de las manzanas
    ((636.0, 481.0), "libre", "La Fundición"),
    ((790.0, 488.0), "libre", None),
    ((900.0, 470.0), "viaducto", None),
    ((960.0, 440.0), "viaducto", None),
    ((1060.0, 330.0), "viaducto", None),
    ((1160.0, 210.0), "viaducto", None),
    ((1240.0, 110.0), "viaducto", None),
    ((1290.0, -60.0), "viaducto", None),
    ((1330.0, -250.0), "viaducto", None),
    ((1410.0, -470.0), "viaducto", None),
    ((1530.0, -620.0), "viaducto", None),
    ((1650.0, -640.0), "viaducto", "Estación Central"),
    ((1770.0, -636.0), "viaducto", None),
    ((1900.0, -590.0), "viaducto", None),
    ((1990.0, -480.0), "viaducto", None),
    ((2035.0, -330.0), "viaducto", None),
    ((2035.0, -150.0), "viaducto", None),
    ((2035.0, 180.0), "viaducto", None),
    ((2110.0, 222.0), "viaducto", None),  # por la orilla sur de la ría, sin cruzar calles
    ((2350.0, 222.0), "viaducto", None),
    ((2560.0, 225.0), "viaducto", None),
    ((2640.0, 290.0), "viaducto", None),  # baja por El Puerto junto a su avenida
    ((2645.0, 500.0), "viaducto", "El Puerto"),
    ((2660.0, 720.0), "viaducto", None),
    ((2740.0, 900.0), "viaducto", None),
    ((2780.0, 1050.0), "viaducto", None),  # la Ronda Sur, por el este (aquí va baja)
    ((2800.0, 1250.0), "libre", None),
    ((2770.0, 1390.0), "libre", None),
    ((2680.0, 1440.0), "libre", "Aeropuerto"),
    ((2540.0, 1445.0), "libre", None),
]


def _catmull_tagged(ctrl: list[tuple[Vec, str, str | None]], n: int = 12) -> list[tuple[Vec, int]]:
    """Curva suave por los puntos de control; cada punto lleva el índice del tramo de control."""
    pts = [c[0] for c in ctrl]
    ext = [pts[0]] + pts + [pts[-1]]
    out: list[tuple[Vec, int]] = []
    for i in range(1, len(ext) - 2):
        p0, p1, p2, p3 = ext[i - 1], ext[i], ext[i + 1], ext[i + 2]
        for k in range(n):
            t = k / n
            q = tuple(0.5 * ((2 * p1[j]) + (-p0[j] + p2[j]) * t + (2 * p0[j] - 5 * p1[j] + 4 * p2[j] - p3[j]) * t * t
                             + (-p0[j] + 3 * p1[j] - 3 * p2[j] + p3[j]) * t ** 3) for j in range(2))
            out.append((q, i - 1))
    out.append((pts[-1], len(pts) - 2))
    return out


def _resample(tagged: list[tuple[Vec, int]], step: float) -> list[tuple[Vec, int]]:
    out = [tagged[0]]
    carry = 0.0
    for (a, ia), (b, _ib) in zip(tagged, tagged[1:]):
        d = L.dist(a, b)
        if d < 1e-6:
            continue
        t = step - carry
        while t < d:
            out.append((L.lerp(a, b, t / d), ia))
            t += step
        carry = d - (t - step)
    if L.dist(out[-1][0], tagged[-1][0]) > step * 0.3:
        out.append(tagged[-1])
    return out


def _seg_cross(p1: Vec, p2: Vec, q1: Vec, q2: Vec):
    """Punto de corte de dos segmentos (o None) y la fracción a lo largo del primero."""
    d1 = (p2[0] - p1[0], p2[1] - p1[1])
    d2 = (q2[0] - q1[0], q2[1] - q1[1])
    den = d1[0] * d2[1] - d1[1] * d2[0]
    if abs(den) < 1e-9:
        return None
    w = (q1[0] - p1[0], q1[1] - p1[1])
    t = (w[0] * d2[1] - w[1] * d2[0]) / den
    u = (w[0] * d1[1] - w[1] * d1[0]) / den
    if 0.0 <= t <= 1.0 and 0.0 <= u <= 1.0:
        return (p1[0] + d1[0] * t, p1[1] + d1[1] * t), t, u
    return None


class Rail:
    """Calcula la línea. `ground(p)` es el relieve natural; `nodes`, `roads`, `node_y` la red de calles
    ya con altura; `widths` la anchura de calzada por tipo; `sidewalk` la de la acera."""

    def __init__(self, ground, nodes, roads, node_y, widths: dict, sidewalk: float, in_city) -> None:
        self.ground = ground
        self.nodes = nodes
        self.roads = roads
        self.node_y = node_y
        self.widths = widths
        self.sidewalk = sidewalk
        self.in_city = in_city
        tagged = _resample(_catmull_tagged(CONTROL), STEP)
        self.pts: list[Vec] = [p for p, _ in tagged]
        self.mode: list[str] = [CONTROL[i][1] for _, i in tagged]
        self.s: list[float] = [0.0]
        for a, b in zip(self.pts, self.pts[1:]):
            self.s.append(self.s[-1] + L.dist(a, b))
        self.cells: dict[tuple[int, int], list[int]] = {}
        for i, r in enumerate(roads):
            a, b = nodes[r["a"]], nodes[r["b"]]
            n = max(1, int(L.dist(a, b) // 25))
            for k in range(n + 1):
                q = L.lerp(a, b, k / n)
                cell = (int(q[0] // 50), int(q[1] // 50))
                self.cells.setdefault(cell, [])
                if i not in self.cells[cell]:
                    self.cells[cell].append(i)

    # ------------------------------------------------------------ calles

    def road_y(self, i: int, p: Vec) -> float:
        r = self.roads[i]
        a, b = self.nodes[r["a"]], self.nodes[r["b"]]
        ya, yb = self.node_y[r["a"]], self.node_y[r["b"]]
        d = L.dist(a, b)
        t = 0.0 if d < 1e-6 else max(0.0, min(1.0, ((p[0] - a[0]) * (b[0] - a[0]) + (p[1] - a[1]) * (b[1] - a[1])) / (d * d)))
        return ya + (yb - ya) * t

    def near_roads(self, p: Vec, reach: float) -> list[int]:
        out = []
        cx, cz = int(p[0] // 50), int(p[1] // 50)
        k = int(reach // 50) + 1
        for dx in range(-k, k + 1):
            for dz in range(-k, k + 1):
                for i in self.cells.get((cx + dx, cz + dz), ()):
                    r = self.roads[i]
                    if i not in out and L.seg_point_dist(p, self.nodes[r["a"]], self.nodes[r["b"]]) < reach:
                        out.append(i)
        return out

    def half(self, i: int) -> float:
        return self.widths[self.roads[i]["type"]] / 2.0 + self.sidewalk

    def floor_at(self, p: Vec) -> float:
        """Lo que hay debajo: en los barrios, la calle más alta a 40 m (el suelo sale de ellas); si no, el relieve."""
        g = max(0.0, self.ground(p))
        if self.in_city(p):
            ys = [self.road_y(i, p) for i in self.near_roads(p, 40.0) if not self.roads[i]["bridge"]]
            if ys:
                return max(ys)
        return g

    def crossings(self) -> list[dict]:
        """Calles que corta la vía: punto, índice de la calle, altura y fracción a lo largo de la vía."""
        out = []
        for k, (a, b) in enumerate(zip(self.pts, self.pts[1:])):
            for i in self.near_roads(L.lerp(a, b, 0.5), 60.0):
                r = self.roads[i]
                hit = _seg_cross(a, b, self.nodes[r["a"]], self.nodes[r["b"]])
                if hit:
                    q, t, _u = hit
                    out.append({"pos": q, "road": i, "s": self.s[k] + t * (self.s[k + 1] - self.s[k]), "k": k,
                                "y": self.road_y(i, q), "type": r["type"], "bridge": r["bridge"], "tunnel": r.get("tunnel", False)})
        return out

    def _near_road(self, c: dict, reach: float) -> list[int]:
        """Puntos de la vía cerca del cruce `c` que quedan a menos de `reach` de su calle."""
        r = self.roads[c["road"]]
        a, b = self.nodes[r["a"]], self.nodes[r["b"]]
        out = []
        for k in range(max(0, c["k"] - 8), min(len(self.pts), c["k"] + 10)):
            if L.seg_point_dist(self.pts[k], a, b) < reach:
                out.append(k)
        return out

    # ------------------------------------------------------------ rasante

    def solve(self) -> None:
        n = len(self.pts)
        nat = [self.ground(p) for p in self.pts]
        floor = [self.floor_at(p) for p in self.pts]
        target, lo, hi = [0.0] * n, [-1e9] * n, [1e9] * n
        weight = [1.0] * n  # cuánto tira la rasante hacia su objetivo
        for k in range(n):
            m = self.mode[k]
            if m == "viaducto":
                # el gálibo lo aseguran los cruces (abajo); entre ellos, el viaducto solo busca ir alto
                target[k] = max(floor[k] + VIADUCT_ABOVE, WATER_CLEAR if nat[k] < 0.0 else 0.0)
            elif m == "tunel":  # dentro del monte la rasante la deciden los tramos de los lados
                target[k] = nat[k] - TUNNEL_COVER
                weight[k] = 0.0
            else:
                target[k] = floor[k]
            lo[k] = max(lo[k], 0.8)
        pins: dict[int, float] = {}
        self.level: list[dict] = []
        self.over: list[dict] = []
        for c in self.crossings():
            m = self.mode[c["k"]]
            if m == "tunel" or c["tunnel"]:
                ks = self._near_road(c, self.half(c["road"]) + 6.0)
                for k in ks:
                    hi[k] = min(hi[k], c["y"] - DECK_CLEAR)
                self.over.append(dict(c, rail="debajo"))
            elif m == "viaducto" or c["type"] == "autovia" or c["bridge"]:
                clear = DECK_CLEAR if c["type"] in ("autovia", "avenida") or c["bridge"] else STREET_CLEAR
                for k in self._near_road(c, self.half(c["road"]) + 6.0):
                    lo[k] = max(lo[k], c["y"] + clear)
                self.over.append(dict(c, rail="encima"))
            else:  # paso a nivel: los puntos sobre la calzada, a su altura
                for k in self._near_road(c, self.half(c["road"]) + CROSS_REACH):
                    pins[k] = self.road_y(c["road"], self.pts[k])
                self.level.append(c)
        # estaciones: andén llano centrado en su punto de control
        self.stations: list[dict] = []
        for (p, _m, name) in CONTROL:
            if not name:
                continue
            kc = min(range(n), key=lambda k: L.dist(self.pts[k], p))
            half = int(STATION_LEN / 2 / STEP)
            ks = list(range(max(0, kc - half), min(n, kc + half + 1)))
            self.stations.append({"name": name, "k": kc, "ks": ks})
        for k, v in pins.items():
            lo[k] = hi[k] = v
        y = [min(max(target[k], lo[k]), hi[k]) for k in range(n)]
        g = MAX_GRADE * STEP

        def enforce(passes: int) -> None:
            """Pendiente máxima repartiendo la corrección entre los dos puntos (los fijos no se
            mueven), las estaciones llanas y los límites de cada punto."""
            for _ in range(passes):
                for order in (range(n - 1), range(n - 2, -1, -1)):
                    for k in order:
                        dy = y[k + 1] - y[k]
                        if abs(dy) <= g:
                            continue
                        fix = (abs(dy) - g) * (1.0 if dy > 0 else -1.0)
                        fa, fb = k in pins, k + 1 in pins
                        if fa and fb:
                            continue
                        if fa:
                            y[k + 1] -= fix
                        elif fb:
                            y[k] += fix
                        else:
                            y[k] += fix / 2.0
                            y[k + 1] -= fix / 2.0
                for st in self.stations:
                    avg = sum(y[k] for k in st["ks"]) / len(st["ks"])
                    for k in st["ks"]:
                        y[k] = avg
                for k in range(n):
                    y[k] = min(max(y[k], lo[k]), hi[k])

        for _ in range(60):
            enforce(20)
            for k in range(n):
                y[k] += 0.25 * weight[k] * (target[k] - y[k])
        enforce(400)
        for _ in range(30):  # acuerdos verticales
            y = [y[0]] + [(y[k - 1] + 2 * y[k] + y[k + 1]) / 4 if k not in pins else y[k] for k in range(1, n - 1)] + [y[-1]]
            enforce(10)
        enforce(600)
        self.y = y
        # lo que no se ha podido cumplir
        self.worst_grade = max(abs(y[k + 1] - y[k]) / STEP for k in range(n - 1))
        self.problems = []
        bad = [k for k in range(n) if y[k] < lo[k] - 1.0 or y[k] > hi[k] + 1.0]  # medio metro de gálibo de menos, pase
        for run in self._runs([str(k in bad) for k in range(n)]):
            if run[0] in bad:
                k = max(run, key=lambda j: max(lo[j] - y[j], y[j] - hi[j]))
                self.problems.append(f"de ({self.pts[run[0]][0]:.0f}, {self.pts[run[0]][1]:.0f}) a ({self.pts[run[-1]][0]:.0f}, "
                                     f"{self.pts[run[-1]][1]:.0f}): vía a {y[k]:.1f}, debería estar en [{lo[k]:.1f}, {hi[k]:.1f}]")
        for k, v in pins.items():
            if abs(y[k] - v) > 0.3:
                self.problems.append(f"paso a nivel en ({self.pts[k][0]:.0f}, {self.pts[k][1]:.0f}): vía a {y[k]:.1f}, calle a {v:.1f}")
        # clase de cada punto: viaducto, túnel o a ras
        kind = []
        for k in range(n):
            if k in pins:
                kind.append("suelo")
            elif y[k] - floor[k] > VIADUCT_MIN or (self.mode[k] == "viaducto" and y[k] - floor[k] > 1.5):
                kind.append("viaducto")
            elif nat[k] - y[k] > TUNNEL_MIN:
                kind.append("tunel")
            else:
                kind.append("suelo")
        # sin tramos sueltos: en los tramos libres, un viaducto de menos de MIN_RUN va a ras (terraplén);
        # y cualquier tramo de menos de MIN_RUN entre dos de la misma clase toma la de ellos
        for _ in range(3):
            runs = self._runs(kind)
            for j, run in enumerate(runs):
                short = len(run) * STEP < MIN_RUN and not any(k in pins for k in run)
                if not short:
                    continue
                if kind[run[0]] == "viaducto" and self.mode[run[0]] == "libre" and max(y[k] - floor[k] for k in run) < 6.0:
                    for k in run:
                        kind[k] = "suelo"
                elif 0 < j < len(runs) - 1 and kind[runs[j - 1][0]] == kind[runs[j + 1][0]]:
                    for k in run:
                        kind[k] = kind[runs[j - 1][0]]
        self.kind = kind
        for st in self.stations:
            st["y"] = y[st["k"]]

    @staticmethod
    def _runs(kind: list[str]) -> list[list[int]]:
        runs: list[list[int]] = []
        for k in range(len(kind)):
            if runs and kind[runs[-1][0]] == kind[k]:
                runs[-1].append(k)
            else:
                runs.append([k])
        return runs

    # ------------------------------------------------------------ salida

    def to_json(self) -> dict:
        def r1(v: float) -> float:
            return round(float(v), 1)
        stations = []
        for st in self.stations:
            ks = st["ks"]
            a, b = self.pts[ks[0]], self.pts[ks[-1]]
            stations.append({"name": st["name"], "s": r1(self.s[st["k"]]), "from": r1(self.s[ks[0]]), "to": r1(self.s[ks[-1]]),
                             "pos": [r1(self.pts[st["k"]][0]), r1(self.pts[st["k"]][1])], "y": round(st["y"], 2),
                             "kind": self.kind[st["k"]], "yaw": round(math.atan2(b[0] - a[0], b[1] - a[1]), 4)})
        return {
            "half_width": HALF_WIDTH,
            "pts": [[r1(p[0]), r1(p[1]), round(self.y[k], 2)] for k, p in enumerate(self.pts)],
            "kind": self.kind,
            "stations": stations,
            "crossings": [{"pos": [r1(c["pos"][0]), r1(c["pos"][1])], "s": r1(c["s"]), "road": c["road"], "y": round(c["y"], 2)}
                          for c in self.level],
        }

    def corridor_hits(self, corners: list[Vec], margin: float = 3.0) -> bool:
        """¿Pisa el rectángulo la plataforma de la vía (fuera de los túneles)?"""
        c = L.lerp(corners[0], corners[2], 0.5)
        rad = max(L.dist(c, q) for q in corners)
        for k in range(len(self.pts) - 1):
            if self.kind[k] == "tunel" and self.kind[k + 1] == "tunel":
                continue
            a, b = self.pts[k], self.pts[k + 1]
            if L.seg_point_dist(c, a, b) > rad + HALF_WIDTH + margin:
                continue
            for q in corners + [c]:
                if L.seg_point_dist(q, a, b) < HALF_WIDTH + margin:
                    return True
            for i in range(4):
                if _seg_cross(corners[i], corners[(i + 1) % 4], a, b):
                    return True
        return False

    def report(self) -> None:
        total = self.s[-1]
        counts = {}
        for k in range(len(self.kind) - 1):
            counts[self.kind[k]] = counts.get(self.kind[k], 0.0) + self.s[k + 1] - self.s[k]
        parts = ", ".join(f"{v:.0f} m en {k}" for k, v in sorted(counts.items()))
        print(f"tren: {total:.0f} m ({parts}); {len(self.stations)} estaciones; {len(self.level)} pasos a nivel; "
              f"{len(self.over)} cruces a distinto nivel; pendiente máxima {self.worst_grade * 100:.1f} %")
        for st in self.stations:
            print(f"  estación {st['name']}: {self.kind[st['k']]} a {st['y']:.1f} m")
        for c in self.level:
            print(f"  paso a nivel en ({c['pos'][0]:.0f}, {c['pos'][1]:.0f}) con una {c['type']}")
        for p in self.problems[:20]:
            print(f"  AVISO vía: {p}")
