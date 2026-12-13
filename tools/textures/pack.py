#!/usr/bin/env python3
"""Descarga los materiales CC0 de ambientCG y los empaqueta en assets/textures/.

Uso: python tools/textures/pack.py [carpeta_de_descargas]

Cada material queda en dos imágenes:
  <nombre>_color.jpg   suelos: variación alrededor de su color medio (0,5 = igual), porque el
                       color lo pone el juego; fachadas: el color con la oclusión ya aplicada.
  <nombre>_detail.jpg  R y G = relieve (normal OpenGL), B = rugosidad.
"""
import io
import sys
import tempfile
import urllib.request
import zipfile
from pathlib import Path

import numpy as np
from PIL import Image

OUT = Path(__file__).resolve().parents[2] / "assets" / "textures"
# nombre → (material de ambientCG, resolución, es fachada)
MATERIALS = {
    "asphalt": ("Asphalt031", "1K", False),
    "paving": ("PavingStones136", "1K", False),
    "grass": ("Grass004", "1K", False),
    "concrete": ("Concrete034", "1K", False),
    "facade_windows": ("Facade024A", "2K", True),
    "facade_pillars": ("Facade022A", "2K", True),
    "facade_glass": ("Facade023A", "2K", True),
}


def fetch(asset: str, res: str, cache: Path) -> zipfile.ZipFile:
    path = cache / f"{asset}_{res}.zip"
    if not path.exists():
        req = urllib.request.Request(f"https://ambientcg.com/get?file={asset}_{res}-JPG.zip",
                                     headers={"User-Agent": "Mozilla/5.0"})
        path.write_bytes(urllib.request.urlopen(req, timeout=120).read())
    return zipfile.ZipFile(path)


def read(z: zipfile.ZipFile, name: str, mode: str) -> np.ndarray | None:
    for n in z.namelist():
        if n.endswith(f"_{name}.jpg"):
            return np.asarray(Image.open(io.BytesIO(z.read(n))).convert(mode), dtype=np.float32) / 255.0
    return None


def save(a: np.ndarray, name: str) -> None:
    img = Image.fromarray((np.clip(a, 0, 1) * 255 + 0.5).astype(np.uint8))
    img.save(OUT / name, quality=90, subsampling=0)


def main() -> None:
    cache = Path(sys.argv[1]) if len(sys.argv) > 1 else Path(tempfile.mkdtemp())
    cache.mkdir(parents=True, exist_ok=True)
    OUT.mkdir(parents=True, exist_ok=True)
    for name, (asset, res, facade) in MATERIALS.items():
        z = fetch(asset, res, cache)
        color, normal = read(z, "Color", "RGB"), read(z, "NormalGL", "RGB")
        rough, ao = read(z, "Roughness", "L"), read(z, "AmbientOcclusion", "L")
        if ao is not None:
            color = color * (0.4 + 0.6 * ao[..., None])
        if not facade:
            lin = color ** 2.2
            grey = np.repeat(lin.mean(axis=2, keepdims=True), 3, axis=2)
            lin = grey / grey.mean() * 0.7 + lin / lin.mean(axis=(0, 1)) * 0.3
            color = lin * 0.5
        save(color, f"{name}_color.jpg")
        save(np.dstack([normal[..., 0], normal[..., 1], rough]), f"{name}_detail.jpg")
        print(name, asset, res, color.shape)


if __name__ == "__main__":
    main()
