#!/usr/bin/env python3
"""Texturas del personaje a partir del paquete CC0 de MakeHuman. Uso: textures.py carpeta_del_paquete
La ropa de soldado es la misma chaqueta y pantalón, pasada a verde militar con manchas de camuflaje."""
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageFilter

SRC = Path(sys.argv[1])
OUT = Path(__file__).resolve().parents[2] / "assets" / "textures" / "people"


def load(path: str, size: int, mode: str = "RGB") -> Image.Image:
    return Image.open(SRC / path).convert(mode).resize((size, size), Image.LANCZOS)


def camo(img: Image.Image) -> Image.Image:
    a = np.asarray(img, dtype=np.float32) / 255
    grey = a @ np.array([0.3, 0.59, 0.11])
    # el detalle (arrugas, costuras) sin el color ni el dibujo de la camisa y el vaquero
    blur = np.asarray(Image.fromarray((grey * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(24)), dtype=np.float32) / 255
    detail = np.clip(grey / np.maximum(blur, 0.05), 0.55, 1.45)
    rng = np.random.default_rng(4)
    out = np.broadcast_to(np.array([0.21, 0.24, 0.14]), a.shape).copy()
    for color, share, cells in (([0.14, 0.17, 0.09], 0.6, 46), ([0.27, 0.24, 0.15], 0.7, 40), ([0.08, 0.085, 0.06], 0.77, 52)):
        noise = Image.fromarray((rng.random((cells, cells)) * 255).astype(np.uint8)).resize(img.size, Image.BICUBIC)
        out[np.asarray(noise) / 255 > share] = color
    return Image.fromarray((np.clip(out * detail[..., None], 0, 1) * 255).astype(np.uint8))


OUT.mkdir(parents=True, exist_ok=True)
suit = load("clothes/male_casualsuit05/male_casualsuit05_diffuse.png", 1024)
suit.save(OUT / "suit.jpg", quality=90)
camo(suit).save(OUT / "suit_army.jpg", quality=90)
load("clothes/male_casualsuit05/male_casualsuit05_normal.png", 1024).save(OUT / "suit_normal.jpg", quality=92, subsampling=0)
load("clothes/shoes05/shoes05_diffuse.png", 512).save(OUT / "shoes.jpg", quality=90)
load("skins/young_caucasian_male/young_caucasian_male_diffuse.png" if (SRC / "skins/young_caucasian_male/young_caucasian_male_diffuse.png").exists()
     else str(next((SRC / "skins/young_caucasian_male").glob("*.png")).relative_to(SRC)), 1024).save(OUT / "skin.jpg", quality=90)
load("hair/short02/short02_diffuse.png", 512, "RGBA").save(OUT / "hair.png")
load("eyes/materials/brown_eye.png", 256, "RGB").save(OUT / "eye.jpg", quality=90)
