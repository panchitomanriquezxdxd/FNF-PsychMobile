#!/usr/bin/env python3
"""
Optimiza los PNG del juego bajandoles la calidad (cuantizacion a paleta de colores).

- NO cambia las dimensiones, asi que los atlas (.xml / .json) siguen siendo validos.
- Conserva la transparencia (alpha).
- Solo reemplaza un archivo si el resultado pesa menos que el original.

Uso:  python3 setup/optimize_pngs.py [carpeta ...] [--colors 256] [--min-kb 8]
Por defecto procesa la carpeta `assets`.
Requiere Pillow:  pip install pillow
"""
import argparse
import io
import os
import sys

from PIL import Image


def optimize(path, colors, min_bytes):
    size = os.path.getsize(path)
    if size < min_bytes:
        return size, size, False
    try:
        with Image.open(path) as im:
            im.load()
            if im.mode == "P":
                return size, size, False  # ya esta en paleta
            im = im.convert("RGBA")
            has_alpha = im.getchannel("A").getextrema()[0] < 255
            if has_alpha:
                q = im.quantize(colors=colors, method=Image.Quantize.FASTOCTREE, dither=Image.Dither.NONE)
            else:
                q = im.convert("RGB").quantize(colors=colors, method=Image.Quantize.MEDIANCUT, dither=Image.Dither.NONE)
            buf = io.BytesIO()
            q.save(buf, format="PNG", optimize=True)
    except Exception as e:  # archivo raro/corrupto: se deja tal cual
        print(f"  omitido {path}: {e}")
        return size, size, False

    new = buf.getvalue()
    if len(new) >= size:
        return size, size, False
    with open(path, "wb") as f:
        f.write(new)
    return size, len(new), True


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("folders", nargs="*", default=["assets"])
    ap.add_argument("--colors", type=int, default=256)
    ap.add_argument("--min-kb", type=int, default=8)
    args = ap.parse_args()

    before = after = changed = total = 0
    for folder in args.folders:
        for root, _, files in os.walk(folder):
            for name in files:
                if not name.lower().endswith(".png"):
                    continue
                total += 1
                b, a, ok = optimize(os.path.join(root, name), args.colors, args.min_kb * 1024)
                before += b
                after += a
                changed += ok

    mb = 1024 * 1024
    print(f"PNG: {total} revisados, {changed} optimizados. {before / mb:.1f} MB -> {after / mb:.1f} MB")
    return 0


if __name__ == "__main__":
    sys.exit(main())
