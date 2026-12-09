#!/usr/bin/env python3
"""
Generates original, palette-locked 16-bit pixel-art sprites for the 4 new
Cozy Pixel World animals (Rabbit, Bird, Hedgehog, Fox) + foreground grass depth tufts.
Preserves all existing Cat and background assets untouched.
Also renders a 4x visual inspection sheet (sprite lineup + 720pt panoramic village preview).
"""

from __future__ import annotations

import argparse
import os
import struct
import sys
import zlib
from pathlib import Path
from typing import Dict, List, Optional, Tuple

RGBA = Tuple[int, int, int, int]
ASSETS_ROOT = Path(
    os.environ.get(
        "COZY_WORLD_ASSETS_DIR",
        str(Path(__file__).resolve().parent.parent / "assets"),
    )
)


def hex_rgba(h: str, a: int = 255) -> RGBA:
    h = h.lstrip("#")
    return (int(h[0:2], 16), int(h[2:4], 16), int(h[4:6], 16), a)


def write_png(path: Path, width: int, height: int, pixels: List[List[RGBA]]) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    raw = bytearray()
    for y in range(height):
        raw.append(0)
        row = pixels[y]
        for x in range(width):
            raw.extend(row[x])

    def chunk(tag: bytes, data: bytes) -> bytes:
        crc = zlib.crc32(tag + data) & 0xFFFFFFFF
        return struct.pack("!I", len(data)) + tag + data + struct.pack("!I", crc)

    ihdr = struct.pack("!IIBBBBB", width, height, 8, 6, 0, 0, 0)
    idat = zlib.compress(bytes(raw), level=9)
    path.write_bytes(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", ihdr) + chunk(b"IDAT", idat) + chunk(b"IEND", b""))


def make_grid(w: int, h: int, fill: RGBA = (0, 0, 0, 0)) -> List[List[RGBA]]:
    return [[fill for _ in range(w)] for _ in range(h)]


def parse_sprite(rows: List[str], palette: Dict[str, RGBA]) -> Tuple[int, int, List[List[RGBA]]]:
    h = len(rows)
    w = max(len(r) for r in rows)
    grid = make_grid(w, h)
    for y, row in enumerate(rows):
        for x, ch in enumerate(row):
            if ch != "." and ch != " ":
                grid[y][x] = palette[ch]
    return w, h, grid


def save_sprite(rel_path: str, rows: List[str], palette: Dict[str, RGBA]) -> Tuple[int, int, List[List[RGBA]]]:
    w, h, grid = parse_sprite(rows, palette)
    write_png(ASSETS_ROOT / rel_path, w, h, grid)
    return w, h, grid


# ==============================================================================
# SHARED COZY 16-BIT OUTLINE & SHADOW (matches Cat & Village exactly)
# ==============================================================================
OUTLINE = hex_rgba("#3B2219")
EYE = hex_rgba("#231817")
SHADOW = (26, 20, 30, 88)

# 1. RABBIT PALETTE — Soft oat/cream with rosy ears & fluffy white tail
RABBIT_PAL: Dict[str, RGBA] = {
    "o": OUTLINE,
    "e": EYE,
    "s": SHADOW,
    "w": hex_rgba("#FFF8EC"),  # Sunlit cream highlight
    "c": hex_rgba("#F2E2C9"),  # Warm oat mid fur
    "d": hex_rgba("#D1B999"),  # Soft taupe shade
    "p": hex_rgba("#E8939E"),  # Rosy inner ear / nose
    "t": hex_rgba("#FFFFFF"),  # Fluffy cotton tail
}

# 2. BIRD PALETTE — Cozy village bluebird with warm apricot breast
BIRD_PAL: Dict[str, RGBA] = {
    "o": OUTLINE,
    "e": EYE,
    "s": SHADOW,
    "b": hex_rgba("#5A8EBF"),  # Sky-slate blue mid
    "h": hex_rgba("#82B6E0"),  # Sunlit blue highlight
    "d": hex_rgba("#3B648E"),  # Deep wing blue shade
    "r": hex_rgba("#F09D65"),  # Warm apricot breast
    "c": hex_rgba("#FCE4C4"),  # Cream belly
    "y": hex_rgba("#F2C14E"),  # Golden beak
}

# 3. HEDGEHOG PALETTE — Warm walnut quills & soft sandy face
HEDGEHOG_PAL: Dict[str, RGBA] = {
    "o": OUTLINE,
    "e": EYE,
    "s": SHADOW,
    "q": hex_rgba("#7D5640"),  # Chestnut quill mid
    "h": hex_rgba("#A3785C"),  # Sunlit quill highlight
    "d": hex_rgba("#593B2C"),  # Deep quill shadow
    "f": hex_rgba("#EED8BC"),  # Sandy cream face
    "m": hex_rgba("#D4B694"),  # Shaded muzzle/belly
    "n": hex_rgba("#35221B"),  # Tiny button nose
}

# 4. FOX PALETTE — Friendly russet-auburn coat, cream chest & fluffy white-tipped tail
FOX_PAL: Dict[str, RGBA] = {
    "o": OUTLINE,
    "e": EYE,
    "s": SHADOW,
    "r": hex_rgba("#D95B2B"),  # Warm russet mid
    "h": hex_rgba("#F2884B"),  # Sunlit auburn highlight
    "d": hex_rgba("#9E3B1D"),  # Deep russet shade
    "c": hex_rgba("#FCEFD9"),  # Cream cheeks, chest & tail tip
    "k": hex_rgba("#4A3028"),  # Dark socks & ear tips
    "p": hex_rgba("#E7939C"),  # Soft inner ear
}

FG_GRASS_PAL: Dict[str, RGBA] = {
    "1": hex_rgba("#3B6E47", 230),
    "2": hex_rgba("#629B59", 240),
    "3": hex_rgba("#92C46C", 245),
}


def generate_rabbit() -> Dict[str, Tuple[int, int, List[List[RGBA]]]]:
    """11x11 canvas, facing RIGHT. Row 10 = shadow, Row 9 = paws."""
    sprites = {
        "rabbit/idle_0.png": [
            ".....oo.oo.",
            ".....opoopo",
            ".....oc.oc.",
            "....owwwco.",
            "....occeco.",
            "...oowccpo.",
            "..otowccdo.",
            "..otowccdo.",
            "...oocddco.",
            "...oo..ooo.",
            "..ssssssss.",
        ],
        "rabbit/ear_0.png": [
            "....oo..oo.",
            "...opo..opo",
            "....oc..oc.",
            "....owwwco.",
            "....occeco.",
            "...oowccpo.",
            "..otowccdo.",
            "..otowccdo.",
            "...oocddco.",
            "...oo..ooo.",
            "..ssssssss.",
        ],
        "rabbit/ear_1.png": [
            "......oo...",
            "...oo.opo..",
            "..opoooc...",
            "....owwwco.",
            "....occeco.",
            "...oowccpo.",
            "..otowccdo.",
            "..otowccdo.",
            "...oocddco.",
            "...oo..ooo.",
            "..ssssssss.",
        ],
        "rabbit/look_0.png": [
            ".....oo.oo.",
            ".....opoopo",
            ".....oc.oc.",
            "....owwwco.",
            "....ocecco.",
            "....owccpo.",
            "...oowccdo.",
            "..otowccdo.",
            "...oocddco.",
            "...oo..ooo.",
            "..ssssssss.",
        ],
        "rabbit/hop_0.png": [
            "...........",
            "....oo.oo..",
            "...opoopo..",
            "....oc.oc..",
            "....owwwco.",
            "...oocceco.",
            "..otowccpo.",
            "..otowccdo.",
            "...oocddco.",
            "..ooo..ooo.",
            "..ssssssss.",
        ],
        "rabbit/hop_1.png": [
            "....oo.oo..",
            "...opoopo..",
            "....owwwco.",
            "...oocceco.",
            "..otowccpo.",
            ".ootowccdo.",
            "..ooocddco.",
            "..oo....oo.",
            "...........",
            "...........",
            "....ssss...",
        ],
        "rabbit/hop_2.png": [
            "...........",
            ".....oo.oo.",
            ".....opoopo",
            "....owwwco.",
            "....occeco.",
            "...oowccpo.",
            "..otowccdo.",
            "...oocddco.",
            "...oo..ooo.",
            "....o...oo.",
            "...sssssss.",
        ],
        "rabbit/eat_0.png": [
            "...........",
            "...........",
            "....oo.oo..",
            "...opoopo..",
            "..oowwwco..",
            ".otowcccoo.",
            ".otowcccepo",
            "..oocdddcco",
            "...oocddoo.",
            "...oo..oo..",
            "..ssssssss.",
        ],
        "rabbit/eat_1.png": [
            "...........",
            "...........",
            ".....oo.oo.",
            "....opoopo.",
            "..oowwwco..",
            ".otowcccoo.",
            ".otowcccdpo",
            "..oocdddcco",
            "...oocddoo.",
            "...oo..oo..",
            "..ssssssss.",
        ],
        "rabbit/rest_0.png": [
            "...........",
            "...........",
            "...........",
            "...........",
            "....oooo...",
            "..oopoocoo.",
            ".otowwwccoo",
            ".otowccdcpo",
            "..oocddddoo",
            "..oooooooo.",
            ".sssssssss.",
        ],
        "rabbit/rest_1.png": [
            "...........",
            "...........",
            "...........",
            "....oooo...",
            "..oopoocoo.",
            ".otowwwccoo",
            ".otowccdcpo",
            ".otowccddoo",
            "..oocddddoo",
            "..oooooooo.",
            ".sssssssss.",
        ],
    }
    return {k: save_sprite(k, v, RABBIT_PAL) for k, v in sprites.items()}


def generate_bird() -> Dict[str, Tuple[int, int, List[List[RGBA]]]]:
    """9x8 canvas, facing RIGHT. Crisp wingbeat + cozy perched frames."""
    sprites = {
        "bird/perch_0.png": [
            ".........",
            "...ooo...",
            "..ohbbo..",
            ".oohbeoy.",
            "ooodbro..",
            ".oobrco..",
            "...o.o...",
            "...o.o...",
        ],
        "bird/perch_1.png": [
            ".........",
            ".........",
            "...ooo...",
            "..ohbbo..",
            "ooodbeoy.",
            ".oobrco..",
            "...o.o...",
            "...o.o...",
        ],
        "bird/perch_look.png": [
            ".........",
            "...ooo...",
            "..obhbo..",
            ".oobeboy.",
            "ooodbro..",
            ".oobrco..",
            "...o.o...",
            "...o.o...",
        ],
        "bird/takeoff.png": [
            "..oo.....",
            ".ohbooo..",
            ".odbbbeo.",
            "ooodbrroy",
            "..oobrco.",
            "....o.o..",
            ".........",
            ".........",
        ],
        "bird/fly_0.png": [
            "..oo.....",
            ".ohbo....",
            ".odbooo..",
            "oohbbbeoy",
            ".oodbrro.",
            "..ooocco.",
            ".........",
            ".........",
        ],
        "bird/fly_1.png": [
            ".........",
            ".........",
            ".ooooo...",
            "oohbbbeoy",
            ".oddbbro.",
            "..ooocco.",
            ".........",
            ".........",
        ],
        "bird/fly_2.png": [
            ".........",
            ".........",
            "...oooo..",
            "oohbbbeoy",
            ".oobbrro.",
            "..oodbo..",
            "...oho...",
            "...oo....",
        ],
        "bird/fly_3.png": [
            ".........",
            "..ooo....",
            ".ohbooo..",
            "oohbbbeoy",
            ".oodbrro.",
            "..ooocco.",
            ".........",
            ".........",
        ],
    }
    return {k: save_sprite(k, v, BIRD_PAL) for k, v in sprites.items()}


def generate_hedgehog() -> Dict[str, Tuple[int, int, List[List[RGBA]]]]:
    """10x8 canvas, facing RIGHT. Row 7 = shadow, Row 6 = tiny paws."""
    sprites = {
        "hedgehog/idle_0.png": [
            "..........",
            "..ooooo...",
            ".ohqhqoo..",
            "ohqdqdqfo.",
            "oqdqdqfeon",
            ".oqqdqmffo",
            "..oo..oo..",
            ".ssssssss.",
        ],
        "hedgehog/idle_1.png": [
            "..........",
            "..........",
            "..ooooo...",
            ".ohqhqoo..",
            "ohqdqdqfon",
            "oqdqdqmefo",
            "..oo..oo..",
            ".ssssssss.",
        ],
        "hedgehog/walk_0.png": [
            "..........",
            "..ooooo...",
            ".ohqhqoo..",
            "ohqdqdqfo.",
            "oqdqdqfeon",
            ".oqqdqmffo",
            ".oo....oo.",
            ".ssssssss.",
        ],
        "hedgehog/walk_1.png": [
            "..........",
            "..ooooo...",
            ".ohqhqoo..",
            "ohqdqdqfo.",
            "oqdqdqfeon",
            ".oqqdqmffo",
            "...oo.oo..",
            ".ssssssss.",
        ],
        "hedgehog/walk_2.png": [
            "..........",
            "..ooooo...",
            ".ohqhqoo..",
            "ohqdqdqfo.",
            "oqdqdqfeon",
            ".oqqdqmffo",
            "..oo..o...",
            ".ssssssss.",
        ],
        "hedgehog/sniff_0.png": [
            "..........",
            "..........",
            "..ooooo...",
            ".ohqhqoo..",
            "ohqdqdqfo.",
            "oqdqdqmefo",
            "..oo..ooon",
            ".ssssssss.",
        ],
        "hedgehog/sniff_1.png": [
            "..........",
            "..........",
            "..ooooo...",
            ".ohqhqoo..",
            "ohqdqdqfo.",
            "oqdqdqmefn",
            "..oo..ooo.",
            ".ssssssss.",
        ],
        "hedgehog/curl_0.png": [
            "..........",
            "..........",
            "..ooooo...",
            ".ohqhqho..",
            "ohqdqdqfo.",
            "oqdqdqmfo.",
            ".ooooooo..",
            ".ssssssss.",
        ],
        "hedgehog/curl_1.png": [
            "..........",
            "..........",
            "..ooooo...",
            ".ohqhqho..",
            "ohqdqdqdo.",
            "oqdqhqdqo.",
            ".ooooooo..",
            "..ssssss..",
        ],
    }
    return {k: save_sprite(k, v, HEDGEHOG_PAL) for k, v in sprites.items()}


def generate_fox() -> Dict[str, Tuple[int, int, List[List[RGBA]]]]:
    """16x12 canvas, facing RIGHT. Calm, friendly russet fox with fluffy white-tipped tail."""
    sprites = {
        "fox/idle_0.png": [
            "................",
            ".........kk..kk.",
            ".........opoopo.",
            "........ohrrrrko",
            ".ooo....orerrero",
            "occrooo.ohrcrco.",
            "occrrroohrrrrro.",
            ".ooodrrrrrrcco..",
            "...oorrrrrrcco..",
            "....okoo...oko..",
            "....kk.....kk...",
            "...sssssssssss..",
        ],
        "fox/idle_1.png": [
            "................",
            ".........kk..kk.",
            ".........opoopo.",
            ".ooo....ohrrrrko",
            "occro...orerrero",
            "occrrro.ohrcrco.",
            ".ooorroohrrrrro.",
            "...odrrrrrrcco..",
            "...oorrrrrrcco..",
            "....okoo...oko..",
            "....kk.....kk...",
            "...sssssssssss..",
        ],
        "fox/idle_blink.png": [
            "................",
            ".........kk..kk.",
            ".........opoopo.",
            "........ohrrrrko",
            ".ooo....ordrrdro",
            "occrooo.ohrcrco.",
            "occrrroohrrrrro.",
            ".ooodrrrrrrcco..",
            "...oorrrrrrcco..",
            "....okoo...oko..",
            "....kk.....kk...",
            "...sssssssssss..",
        ],
        "fox/sit_0.png": [
            "................",
            "......kk...kk...",
            "......opooopo...",
            ".....ohrrrrrho..",
            ".....orerrerro..",
            "......ohcccrco..",
            "..oo..odrrrcdo..",
            ".ocroohrrrcrro..",
            ".ocrrrorrrcrro..",
            "..oooorrrccrro..",
            ".....ookoookoo..",
            "...sssssssssss..",
        ],
        "fox/sit_tail.png": [
            "................",
            "......kk...kk...",
            "......opooopo...",
            ".....ohrrrrrho..",
            ".....orerrerro..",
            ".oo...ohcccrco..",
            "ocro..odrrrcdo..",
            "ocrrrohrrrcrro..",
            ".ooorrorrrcrro..",
            "....oorrrccrro..",
            ".....ookoookoo..",
            "...sssssssssss..",
        ],
        "fox/look_0.png": [
            "................",
            ".....kk...kk....",
            ".....opooopo....",
            "....ohrrrrrho...",
            "....oerrerrro...",
            ".....occchrco...",
            "..oo..odrrrcdo..",
            ".ocroohrrrcrro..",
            ".ocrrrorrrcrro..",
            "..oooorrrccrro..",
            ".....ookoookoo..",
            "...sssssssssss..",
        ],
        "fox/walk_0.png": [
            "................",
            ".........kk..kk.",
            ".........opoopo.",
            "........ohrrrrko",
            ".ooo....orerrero",
            "occrooo.ohrcrco.",
            "occrrroohrrrrro.",
            ".ooodrrrrrrcco..",
            "...oorrrrrrcco..",
            "...oko....oko...",
            "...kk......kk...",
            "...sssssssssss..",
        ],
        "fox/walk_1.png": [
            "................",
            ".........kk..kk.",
            ".ooo.....opoopo.",
            "occro...ohrrrrko",
            "occrrro.orerrero",
            ".ooorro.ohrcrco.",
            "...odroohrrrrro.",
            "...oorrrrrrcco..",
            "....oorrrrrcco..",
            ".....oko..oko...",
            ".....kk...kk....",
            "...sssssssssss..",
        ],
        "fox/walk_2.png": [
            "................",
            ".........kk..kk.",
            ".........opoopo.",
            "........ohrrrrko",
            ".ooo....orerrero",
            "occrooo.ohrcrco.",
            "occrrroohrrrrro.",
            ".ooodrrrrrrcco..",
            "...oorrrrrrcco..",
            "....oko..oko....",
            "....kk....kk....",
            "...sssssssssss..",
        ],
        "fox/walk_3.png": [
            "................",
            ".........kk..kk.",
            ".ooo.....opoopo.",
            "occro...ohrrrrko",
            "occrrro.orerrero",
            ".ooorro.ohrcrco.",
            "...odroohrrrrro.",
            "...oorrrrrrcco..",
            "....oorrrrrcco..",
            "...oko......oko.",
            "...kk.......kk..",
            "...sssssssssss..",
        ],
        "fox/sleep_0.png": [
            "................",
            "................",
            "................",
            "................",
            "................",
            "....oooooooo....",
            "..oohrrdrrrroo..",
            ".oorrrrrrrcccoo.",
            ".oodrrrorrcccco.",
            ".oohrrrrrccccoo.",
            "..oooooooooooo..",
            ".ssssssssssssss.",
        ],
        "fox/sleep_1.png": [
            "................",
            "................",
            "................",
            "................",
            "....oooooooo....",
            "..oohrrdrrrroo..",
            ".oorrrrrrrrccoo.",
            ".oohrrrrrrcccco.",
            ".oodrrrorrcccco.",
            ".oohrrrrrccccoo.",
            "..oooooooooooo..",
            ".ssssssssssssss.",
        ],
    }
    return {k: save_sprite(k, v, FOX_PAL) for k, v in sprites.items()}


def generate_fg_depth_grass() -> Dict[str, Tuple[int, int, List[List[RGBA]]]]:
    """Subtle 2-3px foreground grass tips that overlap animals' feet for depth."""
    sprites = {
        "village/fg_grass_0.png": [
            ".3...2..",
            "21.3.12.",
        ],
        "village/fg_grass_1.png": [
            "..3...2.",
            "21.3.12.",
        ],
    }
    return {k: save_sprite(k, v, FG_GRASS_PAL) for k, v in sprites.items()}


def render_lineup_preview(out_path: Path, all_new: Dict[str, Tuple[int, int, List[List[RGBA]]]]) -> None:
    """Render a crisp 6x zoomed character lineup sheet for visual pixel inspection."""
    keys = [
        # Row 1: Rabbit
        ["rabbit/idle_0.png", "rabbit/ear_1.png", "rabbit/hop_1.png", "rabbit/eat_0.png", "rabbit/rest_0.png"],
        # Row 2: Bird
        ["bird/perch_0.png", "bird/perch_look.png", "bird/takeoff.png", "bird/fly_0.png", "bird/fly_2.png"],
        # Row 3: Hedgehog
        ["hedgehog/idle_0.png", "hedgehog/walk_0.png", "hedgehog/sniff_0.png", "hedgehog/curl_0.png", "hedgehog/curl_1.png"],
        # Row 4: Fox
        ["fox/idle_0.png", "fox/sit_0.png", "fox/look_0.png", "fox/walk_0.png", "fox/sleep_0.png"],
    ]
    cell_w, cell_h = 22, 16
    cols, rows = 5, 4
    w, h = cols * cell_w, rows * cell_h
    bg = hex_rgba("#232B3A")
    ground = hex_rgba("#4C7E46")
    canvas = make_grid(w, h, bg)

    for r_idx, row_keys in enumerate(keys):
        # Draw subtle ground line in each row
        gy = (r_idx + 1) * cell_h - 2
        for x in range(w):
            canvas[gy][x] = ground
            canvas[gy + 1][x] = hex_rgba("#634633")
        for c_idx, key in enumerate(row_keys):
            sw, sh, grid = all_new[key]
            ox = c_idx * cell_w + (cell_w - sw) // 2
            oy = (r_idx + 1) * cell_h - 1 - sh
            if key.startswith("bird/fly") or key.startswith("bird/takeoff"):
                oy -= 3
            for sy in range(sh):
                for sx in range(sw):
                    sr, sg, sb, sa = grid[sy][sx]
                    if sa == 0:
                        continue
                    dy, dx = oy + sy, ox + sx
                    if 0 <= dy < h and 0 <= dx < w:
                        if sa == 255:
                            canvas[dy][dx] = (sr, sg, sb, 255)
                        else:
                            dr, dg, db, _ = canvas[dy][dx]
                            a = sa / 255.0
                            canvas[dy][dx] = (
                                int(sr * a + dr * (1 - a)),
                                int(sg * a + dg * (1 - a)),
                                int(sb * a + db * (1 - a)),
                                255,
                            )

    scale = 6
    up = make_grid(w * scale, h * scale)
    for y in range(h):
        for x in range(w):
            px = canvas[y][x]
            for dy in range(scale):
                row = up[y * scale + dy]
                for dx in range(scale):
                    row[x * scale + dx] = px
    write_png(out_path, w * scale, h * scale, up)


def main(argv: Optional[List[str]] = None) -> int:
    global ASSETS_ROOT
    parser = argparse.ArgumentParser(
        description="Generate deterministic 16-bit pixel-art sprites for Cozy Pixel World animals."
    )
    parser.add_argument(
        "--output-dir",
        type=Path,
        default=None,
        help="Destination directory for generated PNG assets (default: $COZY_WORLD_ASSETS_DIR or ../assets)",
    )
    parser.add_argument(
        "--preview",
        type=Path,
        default=None,
        help="Optional output path for a 6x animal lineup preview PNG",
    )
    parser.add_argument(
        "legacy_preview",
        nargs="?",
        type=Path,
        default=None,
        help=argparse.SUPPRESS,
    )
    args = parser.parse_args(argv)
    if args.output_dir is not None:
        ASSETS_ROOT = args.output_dir.expanduser()

    new_sprites: Dict[str, Tuple[int, int, List[List[RGBA]]]] = {}
    new_sprites.update(generate_rabbit())
    new_sprites.update(generate_bird())
    new_sprites.update(generate_hedgehog())
    new_sprites.update(generate_fox())
    new_sprites.update(generate_fg_depth_grass())
    print(f"Generated {len(new_sprites)} new animal + foreground depth sprites under {ASSETS_ROOT}")

    preview = args.preview or args.legacy_preview
    if preview is not None:
        render_lineup_preview(preview.expanduser(), new_sprites)
        print(f"Rendered 6x animal lineup preview -> {preview}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
