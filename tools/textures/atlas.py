#!/usr/bin/env python3
"""Genera los atlas propios de assets/textures/: rótulos de tiendas, carteles y hojas.

Uso: python tools/textures/atlas.py [carpeta_de_descargas]

  signs.png   2×16 rótulos de 1024×128 (blanco sobre negro: el color lo pone el shader)
  ads.jpg     4×2 carteles de 512×1024
  foliage.png ramillete de hojas | ramillete de pino (512×512 cada uno). El color es variación
              alrededor del medio (0,5 = igual) y el alfa, el recorte.
Nombres y marcas, inventados. Las hojas salen de LeafSet024 y LeafSet019 de ambientCG (CC0).
"""
import math
import random
import subprocess
import sys
import tempfile
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFont

from pack import OUT, fetch, read

SIGNS = ["PANADERÍA LA ESPIGA", "CAFÉ BRISA", "FARMACIA", "LIBRERÍA EL FARO", "ZAPATERÍA LUNA", "BAR EL PUERTO",
         "MODA ALBA", "ÓPTICA MIRADOR", "FRUTERÍA SOL", "FERRETERÍA TORRES", "PELUQUERÍA RIZOS", "PESCADERÍA LA RÍA",
         "JOYERÍA CORAL", "FLORISTERÍA AZAHAR", "DISCOS VINILO 33", "HELADERÍA POLAR", "TINTORERÍA NÁCAR", "ESTANCO",
         "PAPELERÍA TINTA", "RESTAURANTE OLEAJE", "JUGUETES PEONZA", "BAZAR ORIENTE", "PIZZERÍA BRASA", "GIMNASIO ANCLA",
         "BANCO DE LA RÍA", "VIAJES HORIZONTE", "ELECTRÓNICA VOLTIO", "SUPERMERCADO COSTA", "MUEBLES ROBLE", "TAPAS Y VINOS",
         "INMOBILIARIA NORTE", "ULTRAMARINOS PEPA"]
FONTS = ["Open Sans:style=ExtraBold", "URW Gothic:style=Demi", "C059:style=Bold", "Noto Serif:style=Bold",
         "Liberation Sans:style=Bold", "P052:style=Bold Italic"]


def font(spec: str, size: int) -> ImageFont.FreeTypeFont:
    path = subprocess.run(["fc-match", "-f", "%{file}", spec], capture_output=True, text=True, check=True).stdout
    return ImageFont.truetype(path, size)


def fit(text: str, spec: str, width: int, size: int) -> ImageFont.FreeTypeFont:
    f = font(spec, size)
    while f.getlength(text) > width:
        size -= 2
        f = font(spec, size)
    return f


def signs() -> None:
    img = Image.new("L", (2048, 2048), 0)
    d = ImageDraw.Draw(img)
    for i, name in enumerate(SIGNS):
        f = fit(name, FONTS[i % len(FONTS)], 940, 82)
        d.text((i % 2 * 1024 + 512, i // 2 * 128 + 64), name, 255, font=f, anchor="mm")
    img.save(OUT / "signs.png")


def gradient(a: tuple, b: tuple) -> Image.Image:
    t = np.linspace(0, 1, 1024)[:, None, None]
    return Image.fromarray(np.broadcast_to(np.array(a) * (1 - t) + np.array(b) * t, (1024, 512, 3)).astype(np.uint8))


def ads() -> None:
    sheet = Image.new("RGB", (2048, 2048))

    def poster(i: int, a: tuple, b: tuple, title: str, sub: str, ink: tuple, art) -> None:
        im = gradient(a, b)
        d = ImageDraw.Draw(im)
        art(d)
        d.text((256, 740), title, ink, font=fit(title, FONTS[i % 3], 440, 120), anchor="mm")
        d.text((256, 850), sub, ink, font=fit(sub, FONTS[4], 430, 40), anchor="mm")
        sheet.paste(im, (i % 4 * 512, i // 4 * 1024))

    def can(d):
        d.ellipse((60, 120, 452, 512), fill=(255, 214, 90))
        d.rounded_rectangle((176, 150, 336, 600), 30, fill=(214, 30, 48))
        d.rectangle((176, 320, 336, 430), fill=(250, 250, 245))
        d.ellipse((190, 140, 322, 176), fill=(200, 204, 210))

    def plane(d):
        for k in range(5):
            d.line((0, 620 - k * 34, 512, 470 - k * 34), fill=(255, 255, 255), width=3 + k)
        d.polygon([(70, 400), (430, 190), (400, 290), (230, 400), (270, 520), (210, 500), (170, 420)], fill=(250, 250, 250))

    def eye(d):
        d.ellipse((40, 220, 472, 520), fill=(245, 250, 248))
        d.ellipse((146, 260, 366, 480), fill=(20, 150, 150))
        d.ellipse((206, 320, 306, 420), fill=(8, 22, 30))
        d.ellipse((270, 320, 306, 356), fill=(255, 255, 255))

    def note(d):
        for k in range(16):
            h = 60 + int(190 * abs(math.sin(k * 1.7)))
            d.rounded_rectangle((36 + k * 28, 370 - h, 54 + k * 28, 370 + h), 8, fill=(255, 90 + k * 8, 170))

    def orange(d):
        for x, y, r in ((170, 300, 130), (340, 400, 130), (190, 500, 100)):
            d.ellipse((x - r, y - r, x + r, y + r), fill=(255, 140, 20))
            d.ellipse((x - r * .55, y - r * .6, x - r * .1, y - r * .2), fill=(255, 190, 90))

    def wheel(d):
        d.ellipse((66, 170, 446, 550), fill=(24, 26, 30))
        d.ellipse((116, 220, 396, 500), fill=(190, 196, 204))
        for k in range(5):
            a = math.tau * k / 5
            d.line((256, 360, 256 + 130 * math.cos(a), 360 + 130 * math.sin(a)), fill=(60, 64, 72), width=26)

    def sea(d):
        d.ellipse((146, 130, 366, 350), fill=(255, 236, 170))
        for k in range(6):
            d.polygon([(x, 400 + k * 42 + 14 * math.sin(x / 34 + k)) for x in range(0, 513, 8)] + [(512, 660), (0, 660)],
                      fill=(10, 120 - k * 14, 170 - k * 12))

    def clock(d):
        d.ellipse((76, 170, 436, 530), outline=(236, 206, 130), width=22)
        d.line((256, 350, 256, 220), fill=(236, 206, 130), width=14)
        d.line((256, 350, 350, 400), fill=(236, 206, 130), width=14)

    poster(0, (250, 120, 40), (170, 20, 40), "BURBUJA", "El refresco de la isla", (255, 250, 235), can)
    poster(1, (30, 120, 210), (10, 40, 100), "AEROBRISA", "Vuela más alto", (255, 255, 255), plane)
    poster(2, (150, 225, 215), (60, 160, 160), "MIRA", "Ópticas de barrio", (8, 40, 48), eye)
    poster(3, (40, 14, 70), (10, 6, 24), "NOCTURNA", "Radio 98.3", (255, 190, 230), note)
    poster(4, (250, 240, 200), (245, 200, 110), "HUERTA", "Naranjas del valle", (110, 50, 0), orange)
    poster(5, (220, 222, 226), (150, 156, 166), "RUEDA+", "Neumáticos y taller", (20, 22, 26), wheel)
    poster(6, (255, 170, 110), (30, 70, 110), "CALA AZUL", "Tu casa frente al mar", (255, 250, 235), sea)
    poster(7, (22, 26, 34), (6, 8, 12), "MERIDIANO", "Relojes desde 1921", (236, 206, 130), clock)
    sheet.save(OUT / "ads.jpg", quality=90)


def leaves(asset: str, cache: Path, boxes: list, count: int, size: tuple, spread: float) -> np.ndarray:
    """Ramillete: hojas sueltas de `boxes` (fracciones del material) giradas y amontonadas."""
    z = fetch(asset, "1K", cache)
    rgba = np.dstack([read(z, "Color", "RGB"), read(z, "Opacity", "L")])
    src = Image.fromarray((rgba * 255).astype(np.uint8), "RGBA")
    w, h = src.size
    rng = random.Random(5)
    out = Image.new("RGBA", (512, 512))
    for k in range(count):
        b = rng.choice(boxes)
        leaf = src.crop((int(b[0] * w), int(b[1] * h), int(b[2] * w), int(b[3] * h)))
        s = rng.randint(*size)
        leaf = leaf.resize((s, int(s * leaf.height / leaf.width)), Image.LANCZOS)
        shade = 0.45 + 0.75 * k / count  # las de abajo, en sombra
        px = np.asarray(leaf, dtype=np.float32).copy()
        px[..., :3] *= shade * rng.uniform(0.85, 1.15)
        leaf = Image.fromarray(np.clip(px, 0, 255).astype(np.uint8), "RGBA").rotate(rng.uniform(0, 360), expand=True)
        a, r = rng.uniform(0, math.tau), spread * math.sqrt(rng.random())
        at = (int(256 + math.cos(a) * r - leaf.width / 2), int(256 + math.sin(a) * r - leaf.height / 2))
        out.alpha_composite(leaf, (max(0, min(at[0], 512 - leaf.width)), max(0, min(at[1], 512 - leaf.height))))
    a = np.asarray(out, dtype=np.float32) / 255
    lin = a[..., :3] ** 2.2
    mask = a[..., 3] > 0.5
    grey = lin.mean(axis=2, keepdims=True)  # casi gris: el tono de cada árbol lo pone el juego
    ratio = (grey / grey[mask].mean() * 0.85 + lin / lin[mask].mean(axis=0) * 0.15) * 0.5
    ratio[~mask] = 0.4  # sin cerco oscuro al reducir
    return np.dstack([np.clip(ratio, 0, 1), a[..., 3]])


def foliage(cache: Path) -> None:
    third = [(i / 3, j / 3, (i + 1) / 3, (j + 1) / 3) for i in range(3) for j in range(3)]
    leaf = leaves("LeafSet024", cache, third, 130, (70, 105), 190)
    pine = leaves("LeafSet019", cache, [(0, 0.28, 1, 0.64), (0, 0.63, 1, 1)], 26, (230, 300), 130)
    img = np.concatenate([leaf, pine], axis=1)
    Image.fromarray((img * 255 + 0.5).astype(np.uint8), "RGBA").save(OUT / "foliage.png")


if __name__ == "__main__":
    downloads = Path(sys.argv[1]) if len(sys.argv) > 1 else Path(tempfile.mkdtemp())
    downloads.mkdir(parents=True, exist_ok=True)
    signs()
    ads()
    foliage(downloads)
