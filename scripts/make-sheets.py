#!/usr/bin/env python3
"""Turn generated 4x2 sprite sheets into the WebP sheets the app ships.

Usage: make-sheets.py <folder of <name>.png sheets>   (needs Pillow, numpy, scipy)

Writes Resources/images/doge-<name>-sheet.webp. Clears the faint haze the image
model leaves in "transparent" areas, drops stray specks, makes white fur opaque
and stands every doge on the same ground line.
"""
import sys
from concurrent.futures import ProcessPoolExecutor
from pathlib import Path

import numpy as np
from PIL import Image
from scipy import ndimage

CELL, COLUMNS, ROWS = 512, 4, 2
GROUND = 484  # y of the feet; DogeStageView draws its shadow here
AIRBORNE = {"happy-5-balloon", "focused-4-rocket"}


def clean(sheet: Image.Image) -> np.ndarray:
    px = np.array(sheet.convert("RGBA")).astype(float)
    alpha = np.clip((px[..., 3] - 40) / (225 - 40), 0, 1)
    labels, count = ndimage.label(alpha > 0.05)
    sizes = ndimage.sum(np.ones_like(labels), labels, range(1, count + 1))
    alpha[np.isin(labels, np.flatnonzero(sizes < 60) + 1)] = 0
    # Soft pixels belong only inside or right beside solid artwork; the rest is haze.
    artwork = ndimage.binary_fill_holes(alpha > 0.85)
    alpha[~ndimage.binary_dilation(artwork, iterations=2)] = 0
    px[..., 3] = alpha * 255
    return px


def convert(path: Path) -> str:
    out = Path(__file__).resolve().parent.parent / "Resources/images"
    sheet = Image.open(path)
    assert sheet.size == (CELL * COLUMNS, CELL * ROWS), f"{path.name}: {sheet.size}"
    px = clean(sheet)
    solid = px[..., 3] > 128
    # The usual lowest pixel in each row, so one hop or puff of breath can't move the ground.
    feet = [
        int(np.median([
            np.flatnonzero(solid[r * CELL:(r + 1) * CELL, c * CELL:(c + 1) * CELL].any(axis=1)).max()
            for c in range(COLUMNS)
        ]))
        for r in range(ROWS)
    ]
    result = np.zeros_like(px)
    for r in range(ROWS):
        shift = 0 if path.stem in AIRBORNE else GROUND - feet[r]
        for c in range(COLUMNS):
            box = np.s_[r * CELL:(r + 1) * CELL, c * CELL:(c + 1) * CELL]
            cell = px[box]
            edge = np.concatenate([cell[0], cell[-1], cell[:, 0], cell[:, -1]])[:, 3]
            if edge.max() > 128:
                print(f"  warning: {path.stem} frame {r * COLUMNS + c + 1} touches its cell edge")
            moved = np.zeros_like(cell)
            if shift >= 0:
                moved[shift:] = cell[:CELL - shift]
            else:
                moved[:shift] = cell[-shift:]
            result[box] = moved
    target = out / f"doge-{path.stem}-sheet.webp"
    Image.fromarray(result.round().astype("uint8"), "RGBA").save(target, quality=90, method=6)
    return (f"{target.name}  {target.stat().st_size // 1024} KB  feet at {feet}")


if __name__ == "__main__":
    with ProcessPoolExecutor(6) as pool:
        for line in pool.map(convert, sorted(Path(sys.argv[1]).glob("*.png"))):
            print(line)
