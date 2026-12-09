#!/usr/bin/env python3
"""
Deterministic, palette-locked 16-bit pixel-art asset generator for Cozy Pixel World.
Zero external dependencies (writes crisp RGBA PNGs via Python stdlib zlib + struct).
Also renders 4x nearest-neighbor composite previews (Morning / Afternoon / Evening / Night).
"""

from __future__ import annotations

import argparse
import math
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
        raw.append(0)  # Filter type 0 (None)
        row = pixels[y]
        for x in range(width):
            r, g, b, a = row[x]
            raw.extend((r, g, b, a))

    def chunk(tag: bytes, data: bytes) -> bytes:
        crc = zlib.crc32(tag + data) & 0xFFFFFFFF
        return struct.pack("!I", len(data)) + tag + data + struct.pack("!I", crc)

    ihdr = struct.pack("!IIBBBBB", width, height, 8, 6, 0, 0, 0)
    idat = zlib.compress(bytes(raw), level=9)
    png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", ihdr) + chunk(b"IDAT", idat) + chunk(b"IEND", b"")
    path.write_bytes(png)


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
# COHESIVE 16-BIT COZY PALETTE
# ==============================================================================

CAT_PAL: Dict[str, RGBA] = {
    "o": hex_rgba("#3B2219"),  # Warm cocoa outline
    "g": hex_rgba("#E88B42"),  # Ginger mid fur
    "h": hex_rgba("#F7B872"),  # Sunlit ginger highlight
    "d": hex_rgba("#BD5F28"),  # Deep ginger stripe/shade
    "c": hex_rgba("#FCEBD4"),  # Cream belly / paws / muzzle / tail tip
    "p": hex_rgba("#E7939C"),  # Soft pink inner ear / nose
    "e": hex_rgba("#231817"),  # Dark expressive eye
    "s": (26, 20, 30, 88),     # Ground contact shadow
}

VILLAGE_PAL: Dict[str, RGBA] = {
    "k": hex_rgba("#2C1E1C"),  # Warm dark umber outline
    "w": hex_rgba("#F2DFC6"),  # Warm plaster wall
    "W": hex_rgba("#D6BC9C"),  # Shaded plaster wall
    "t": hex_rgba("#6E4832"),  # Timber beam / door
    "T": hex_rgba("#4E3222"),  # Deep timber shade
    "r": hex_rgba("#BA503C"),  # Terracotta roof mid
    "R": hex_rgba("#D66D52"),  # Terracotta roof sunlit
    "q": hex_rgba("#8A372B"),  # Terracotta roof shadow
    "m": hex_rgba("#4E735E"),  # Moss-green cottage roof mid
    "M": hex_rgba("#6A947B"),  # Moss-green roof highlight
    "n": hex_rgba("#355243"),  # Moss-green roof shadow
    "s": hex_rgba("#8D878A"),  # Stone chimney light
    "S": hex_rgba("#645F66"),  # Stone chimney dark
    "d": hex_rgba("#5A7896"),  # Day window glass
    "D": hex_rgba("#8AB0CC"),  # Day window highlight
    "y": hex_rgba("#FFCE5C"),  # Warm window glow
    "Y": hex_rgba("#FFF0A6"),  # Bright candle-core glow
    "a": hex_rgba("#E89B35"),  # Window warm edge
    "l": hex_rgba("#3E4352"),  # Iron lantern post
    "L": hex_rgba("#646B7D"),  # Iron highlight
    "1": hex_rgba("#244A36"),  # Foliage deep
    "2": hex_rgba("#3B6E47"),  # Foliage mid
    "3": hex_rgba("#629B59"),  # Foliage light
    "4": hex_rgba("#92C46C"),  # Foliage sunlit tip
    "f": hex_rgba("#9C704E"),  # Fence light wood
    "F": hex_rgba("#734E34"),  # Fence shadow wood
    "b": hex_rgba("#E06675"),  # Blossom pink/red
    "u": hex_rgba("#F7D469"),  # Blossom yellow
    "v": hex_rgba("#B499E6"),  # Blossom lavender
}

SKY_PAL: Dict[str, RGBA] = {
    "w": hex_rgba("#FFFFFF", 240),
    "l": hex_rgba("#EEF4FA", 225),
    "s": hex_rgba("#C8D7E8", 205),
    "S": hex_rgba("#A3B8D1", 175),
    "y": hex_rgba("#FFF5C2", 255),
    "Y": hex_rgba("#FFD972", 255),
    "g": hex_rgba("#FFBE55", 130),
    "m": hex_rgba("#F8F4DF", 255),
    "M": hex_rgba("#D9D4BE", 230),
    "h": hex_rgba("#FFF9E0", 90),
}

EFFECT_PAL: Dict[str, RGBA] = {
    "Y": hex_rgba("#FFF6B3", 255),
    "y": hex_rgba("#FFD45C", 180),
    "g": hex_rgba("#FFBA42", 80),
    "b": hex_rgba("#F5A962", 255),
    "B": hex_rgba("#FCE4A8", 255),
    "k": hex_rgba("#3A251D", 230),
    "l": hex_rgba("#7CB35B", 255),
    "L": hex_rgba("#D98C45", 255),
    "d": hex_rgba("#527D3E", 255),
    "s": hex_rgba("#E6EBF2", 145),
    "S": hex_rgba("#CFD8E6", 85),
    "z": hex_rgba("#F2F0E8", 225),
    "Z": hex_rgba("#B8C4D9", 150),
    "r": hex_rgba("#B8D4F2", 175),
    "n": hex_rgba("#FFFFFF", 225),
}


def generate_cat_sprites() -> Dict[str, Tuple[int, int, List[List[RGBA]]]]:
    """
    Consistent 14x12 sprite canvas for all 7 cat animation states.
    Row 11 (bottom row) is ground shadow; paws rest cleanly on Row 10!
    """
    sprites: Dict[str, List[str]] = {
        # 1. IDLE (sitting neat: distinct rounded head, 1px tapered neck, plump haunches, graceful curled tail)
        "cat/idle_0.png": [
            "..............",
            "...oo...oo....",
            "...opooopo....",
            "..ohgggggho...",
            "..ogeggeggo...",
            "...ohccgho....",
            "...odggcdo..o.",
            "..ogggcggo.co.",
            "..odggcggooo..",
            "..ogggcggoo...",
            "...oocoooco...",
            "..ssssssssss..",
        ],
        "cat/idle_1.png": [
            "..............",
            "..............",
            "...oo...oo....",
            "...opooopo....",
            "..ohgggggho...",
            "..ogeggeggo.o.",
            "...ohccgho..co",
            "..ogggcggo.oo.",
            "..odggcggooo..",
            "..ogggcggoo...",
            "...oocoooco...",
            "..ssssssssss..",
        ],
        "cat/idle_blink.png": [
            "..............",
            "...oo...oo....",
            "...opooopo....",
            "..ohgggggho...",
            "..ogdggdggo...",
            "...ohccgho....",
            "...odggcdo..o.",
            "..ogggcggo.co.",
            "..odggcggooo..",
            "..ogggcggoo...",
            "...oocoooco...",
            "..ssssssssss..",
        ],
        "cat/idle_tail.png": [
            "..............",
            "...oo...oo....",
            "...opooopo....",
            "..ohgggggho...",
            "..ogeggeggo...",
            "...ohccgho.oo.",
            "...odggcdo.co.",
            "..ogggcggooo..",
            "..odggcggoo...",
            "..ogggcggo....",
            "...oocoooco...",
            "..ssssssssss..",
        ],

        # 2. WALKING (4-frame smooth horizontal stride facing RIGHT; flipped in renderer for LEFT)
        "cat/walk_0.png": [
            "..............",
            "..............",
            "........oo.oo.",
            ".oo....opgopgo",
            ".co....ohggggo",
            "..oo...ogeggeo",
            "..ogoooohgccgo",
            "..ogdggdggcgo.",
            "..ohggggggcgo.",
            "...oocoo..ooc.",
            "...oo..o..oo..",
            "..sssssssssss.",
        ],
        "cat/walk_1.png": [
            "..............",
            "........oo.oo.",
            ".oo....opgopgo",
            ".co....ohggggo",
            "..oo...ogeggeo",
            "..ogoooohgccgo",
            "..ogdggdggcgo.",
            "..ohggggggcgo.",
            "...ooocooocoo.",
            "....oo...oo...",
            "....o.....o...",
            "..sssssssssss.",
        ],
        "cat/walk_2.png": [
            "..............",
            "..............",
            "........oo.oo.",
            "..oo...opgopgo",
            "..co...ohggggo",
            "..oo...ogeggeo",
            "..ogoooohgccgo",
            "..ogdggdggcgo.",
            "..ohggggggcgo.",
            "..ooc..oo.ooc.",
            "..oo...oo..o..",
            "..sssssssssss.",
        ],
        "cat/walk_3.png": [
            "..............",
            "........oo.oo.",
            "..oo...opgopgo",
            "..co...ohggggo",
            "..oo...ogeggeo",
            "..ogoooohgccgo",
            "..ogdggdggcgo.",
            "..ohggggggcgo.",
            "...ooocooocoo.",
            "...oo.....oo..",
            "...o.......o..",
            "..sssssssssss.",
        ],

        # 3. SLEEPING (curled cozy ball on grass, slow gentle breathing)
        "cat/sleep_0.png": [
            "..............",
            "..............",
            "..............",
            "..............",
            "..............",
            "....oooooo....",
            "..oohggdggoo..",
            ".oogdggggggco.",
            ".oogdggoggcco.",
            ".oohggggccooo.",
            "..oooooooooo..",
            ".ssssssssssss.",
        ],
        "cat/sleep_1.png": [
            "..............",
            "..............",
            "..............",
            "..............",
            "....oooooo....",
            "..oohggdggoo..",
            ".oogdggggggoo.",
            ".oohgggggggco.",
            ".oogdggoggcco.",
            ".oohggggccooo.",
            "..oooooooooo..",
            ".ssssssssssss.",
        ],

        # 4. STRETCHING (adorable wake-up stretch, front paws forward & rear high)
        "cat/stretch_0.png": [
            "..............",
            "..............",
            ".oo...........",
            ".co.oooo......",
            "..oogdggoo....",
            "..ohggggggo...",
            "..ogdggggggo..",
            "...ooogggopgo.",
            "...oo..oohggo.",
            "...o...ooccco.",
            ".......oooooo.",
            "..sssssssssss.",
        ],
        "cat/stretch_1.png": [
            "..............",
            ".oo...........",
            ".co.oooo......",
            "..oogdggoo....",
            "..ohggggggo...",
            "..ogdggggggo..",
            "...ooogggopgo.",
            "...oo..oohggo.",
            "...o..ooogcco.",
            "......oocccoo.",
            "......ooooooo.",
            "..sssssssssss.",
        ],

        # 5. LOOKING_AROUND (left, right, and upward at sky/butterfly/firefly)
        "cat/look_left.png": [
            "..............",
            "..oo...oo.....",
            "..opooopo.....",
            ".ohgggggho....",
            ".oeggegggo....",
            "..ogccgho.....",
            "...odggcdo..o.",
            "..ogggcggo.co.",
            "..odggcggooo..",
            "..ogggcggoo...",
            "...oocoooco...",
            "..ssssssssss..",
        ],
        "cat/look_right.png": [
            "..............",
            "....oo...oo...",
            "....opooopo...",
            "...ohgggggho..",
            "...oggeggeo...",
            "....ohccgho...",
            "...odggcdo..o.",
            "..ogggcggo.co.",
            "..odggcggooo..",
            "..ogggcggoo...",
            "...oocoooco...",
            "..ssssssssss..",
        ],
        "cat/look_up.png": [
            "...oo...oo....",
            "...opooopo....",
            "..ohgegegho...",
            "..ogggpgggo...",
            "...ohccgho....",
            "...odggcdo..o.",
            "..ogggcggo.co.",
            "..odggcggooo..",
            "..ogggcggoo...",
            "..ogggcggo....",
            "...oocoooco...",
            "..ssssssssss..",
        ],

        # 6. PLAYING (playful paw bat / tiny joyful hop)
        "cat/play_0.png": [
            "..............",
            "....oo...oo...",
            "....opooopo...",
            "...ohgggggho..",
            "...ogeggeggo..",
            "....ohccgho...",
            "...odggcggooo.",
            "..ogggcggo.co.",
            "..odggcggooo..",
            "...oocoo..oc..",
            "...oo.........",
            "...ssssssss...",
        ],
        "cat/play_1.png": [
            "....oo...oo...",
            "....opooopo...",
            "...ohgggggho..",
            "...ogeggeggo..",
            "....ohccghoo..",
            "...odggcggoco.",
            "..ogggcggooo..",
            "..odggcggo....",
            "...oocoooc....",
            "....oo..oo....",
            "..............",
            "....ssssss....",
        ],

        # 7. RANDOM_IDLE (cozy paw groom & ear twitch)
        "cat/groom_0.png": [
            "..............",
            "...oo...oo....",
            "...opooopo....",
            "..ohgggggho...",
            "..ogdggdggo...",
            "...ohccgho....",
            "...odcocdo..o.",
            "..oggccggo.co.",
            "..odggcggooo..",
            "..ogggcggoo...",
            "...oocoooco...",
            "..ssssssssss..",
        ],
        "cat/groom_1.png": [
            "..............",
            "...oo....oo...",
            "...opo..opo...",
            "..ohgggggho...",
            "..ogdggdggo...",
            "...ohccgho....",
            "...odgccdo..o.",
            "..ogggcggo.co.",
            "..odggcggooo..",
            "..ogggcggoo...",
            "...oocoooco...",
            "..ssssssssss..",
        ],
    }
    out = {}
    for rel, rows in sprites.items():
        out[rel] = save_sprite(rel, rows, CAT_PAL)
    return out


def generate_village_sprites() -> Dict[str, Tuple[int, int, List[List[RGBA]]]]:
    out = {}

    # Cottage A (26x18): Terracotta roof, stone chimney, timber framing, warm glowing window
    cottage_a_base = [
        "..................kkk.....",
        "..................ksk.....",
        "..................kSk.....",
        "........kkkkkkkkkkkSk.....",
        ".......kRRRRRRRRRRqk......",
        "......kRRrRRrRRrRRrqk.....",
        ".....kRrrRrrRrrRrrRrqk....",
        "....krrrrrrrrrrrrrrrqqk...",
        "...kqqqqqqqqqqqqqqqqqqqk..",
        "....kktwwwwwwwwwwwwwtkk...",
        "....kktwWwwwwwwwwWwWtk....",
        "....kktwWkkkkwkkkkwWtk....",
        "....kktwWk11kwk22kwWtk....",
        "....kktwWk11kwk22kwWtk....",
        "....kktwWkkkkwkkkkwWtk....",
        "....kktwWwwktttkwwWWtk....",
        "....kktWWwwktTtkwwWWtk....",
        "....kkkkkkkkkkkkkkkkkk....",
    ]
    for variant, w1, w2 in [
        ("village/cottage_a_day.png", "D", "d"),
        ("village/cottage_a_glow0.png", "y", "a"),
        ("village/cottage_a_glow1.png", "Y", "y"),
    ]:
        rows = [r.replace("1", w1).replace("2", w2) for r in cottage_a_base]
        out[variant] = save_sprite(variant, rows, VILLAGE_PAL)

    # Cottage B (22x16): Moss-green roof cottage with cozy chimney & glowing window
    cottage_b_base = [
        "....kkk...............",
        "....ksk...............",
        "....kSkkkkkkkk........",
        "...kSkMMMMMMMMk.......",
        "..kMMmMMmMMmMMnk......",
        ".kMmmMmmMmmMmmnnk.....",
        "kmmmmmmmmmmmmmmnnk....",
        "knnnnnnnnnnnnnnnnnk...",
        ".kktwwwwwwwwwwwtkk....",
        ".kktwWwwkkkkwwWtk.....",
        ".kktwWwwk12kwwWtk.....",
        ".kktwWwwk21kwwWtk.....",
        ".kktwWwwkkkkwwWtk.....",
        ".kktwWktttkwwWWtk.....",
        ".kktWWktTtkwwWWtk.....",
        ".kkkkkkkkkkkkkkkk.....",
    ]
    for variant, w1, w2 in [
        ("village/cottage_b_day.png", "D", "d"),
        ("village/cottage_b_glow0.png", "y", "a"),
        ("village/cottage_b_glow1.png", "Y", "y"),
    ]:
        rows = [r.replace("1", w1).replace("2", w2) for r in cottage_b_base]
        out[variant] = save_sprite(variant, rows, VILLAGE_PAL)

    # Oak Tree (16x19, 2 staggered sway frames)
    out["village/oak_0.png"] = save_sprite("village/oak_0.png", [
        ".....kkkkkk.....",
        "...kk443332kk...",
        "..k4443332221k..",
        ".k443333222211k.",
        ".k433322222111k.",
        "k33332222111111k",
        "k33222221111111k",
        "k22222211111111k",
        ".k222111111111k.",
        ".k111111111111k.",
        "..kkk111111kkk..",
        ".....kktTkk.....",
        "......ktTk......",
        "......ktTk......",
        "......ktTk......",
        "......ktTk......",
        ".....kktTkk.....",
        ".....ktTTtk.....",
        "....kkkkkkkk....",
    ], VILLAGE_PAL)

    out["village/oak_1.png"] = save_sprite("village/oak_1.png", [
        "......kkkkkk....",
        "....kk443332kk..",
        "...k4443332221k.",
        "..k443333222211k",
        ".k4333222221111k",
        "k33332222111111k",
        "k33222221111111k",
        ".k222221111111k.",
        ".k222111111111k.",
        "..k1111111111k..",
        "..kkk111111kkk..",
        ".....kktTkk.....",
        "......ktTk......",
        "......ktTk......",
        "......ktTk......",
        "......ktTk......",
        ".....kktTkk.....",
        ".....ktTTtk.....",
        "....kkkkkkkk....",
    ], VILLAGE_PAL)

    # Pine Tree (11x17, 2 sway frames)
    out["village/pine_0.png"] = save_sprite("village/pine_0.png", [
        ".....k.....",
        "....k3k....",
        "....k32k...",
        "...k3221k..",
        "...k2211k..",
        "..k322111k.",
        "..k221111k.",
        ".k32221111k",
        ".k22111111k",
        "k322111111k",
        "k211111111k",
        ".kk11111kk.",
        "....ktTk...",
        "....ktTk...",
        "....ktTk...",
        "....ktTk...",
        "...kkkkkk..",
    ], VILLAGE_PAL)

    out["village/pine_1.png"] = save_sprite("village/pine_1.png", [
        "......k....",
        ".....k3k...",
        "....k32k...",
        "....k321k..",
        "...k2211k..",
        "..k322111k.",
        "..k221111k.",
        ".k32221111k",
        ".k22111111k",
        "k322111111k",
        "k211111111k",
        ".kk11111kk.",
        "....ktTk...",
        "....ktTk...",
        "....ktTk...",
        "....ktTk...",
        "...kkkkkk..",
    ], VILLAGE_PAL)

    # Wooden Fence (16x6)
    out["village/fence.png"] = save_sprite("village/fence.png", [
        ".kk...kk...kk...",
        "kfk..kfk..kfk...",
        "kfFkkkfFkkkfFkk.",
        "kFFFFFFFFFFFFFFk",
        "kfk..kfk..kfk...",
        "kFk..kFk..kFk...",
    ], VILLAGE_PAL)

    # Village Street Lantern (6x15: day / glow0 / glow1)
    lamp_base = [
        "..kk..",
        ".kLLk.",
        ".k12k.",
        ".k21k.",
        "..kk..",
        "..kl..",
        "..kl..",
        "..kl..",
        "..kl..",
        "..kl..",
        "..kl..",
        "..kl..",
        "..kl..",
        ".kllk.",
        "kkkkkk",
    ]
    for variant, w1, w2 in [
        ("village/lamp_day.png", "D", "d"),
        ("village/lamp_glow0.png", "y", "a"),
        ("village/lamp_glow1.png", "Y", "y"),
    ]:
        rows = [r.replace("1", w1).replace("2", w2) for r in lamp_base]
        out[variant] = save_sprite(variant, rows, VILLAGE_PAL)

    # Bushes, Grass Tufts & Flowers (2 frames each for subtle breeze sway)
    out["village/bush_0.png"] = save_sprite("village/bush_0.png", [
        "..kkkkk..",
        ".k43322k.",
        "k3322211k",
        "k2211111k",
        ".kkkkkkk.",
    ], VILLAGE_PAL)
    out["village/bush_1.png"] = save_sprite("village/bush_1.png", [
        "...kkkkk.",
        ".k343222k",
        "k3322211k",
        "k2211111k",
        ".kkkkkkk.",
    ], VILLAGE_PAL)

    out["village/flower_0.png"] = save_sprite("village/flower_0.png", [
        ".b..u.",
        ".3..3.",
        "232232",
    ], VILLAGE_PAL)
    out["village/flower_1.png"] = save_sprite("village/flower_1.png", [
        "..b..u",
        ".3..3.",
        "232232",
    ], VILLAGE_PAL)

    out["village/flower_b_0.png"] = save_sprite("village/flower_b_0.png", [
        ".v..b.",
        ".3..3.",
        "232232",
    ], VILLAGE_PAL)
    out["village/flower_b_1.png"] = save_sprite("village/flower_b_1.png", [
        "v..b..",
        ".3..3.",
        "232232",
    ], VILLAGE_PAL)

    out["village/grass_0.png"] = save_sprite("village/grass_0.png", [
        "4..3.",
        "3.232",
        "22121",
    ], VILLAGE_PAL)
    out["village/grass_1.png"] = save_sprite("village/grass_1.png", [
        ".4..3",
        "3.232",
        "22121",
    ], VILLAGE_PAL)

    return out


def generate_sky_and_effects() -> Dict[str, Tuple[int, int, List[List[RGBA]]]]:
    out = {}

    # Sun & Crescent Moon (9x9)
    out["sky/sun.png"] = save_sprite("sky/sun.png", [
        "...ggg...",
        "..gYYYg..",
        ".gYyyyYg.",
        "gYyyyyyYg",
        "gYyyyyyYg",
        "gYyyyyyYg",
        ".gYyyyYg.",
        "..gYYYg..",
        "...ggg...",
    ], SKY_PAL)

    out["sky/moon.png"] = save_sprite("sky/moon.png", [
        "..hhh....",
        ".hmmhh...",
        "hmmM.....",
        "hmm......",
        "hmm......",
        "hmmM.....",
        ".hmmMh...",
        "..hMMh...",
        ".........",
    ], SKY_PAL)

    out["sky/star_0.png"] = save_sprite("sky/star_0.png", [
        "...",
        ".m.",
        "...",
    ], SKY_PAL)
    out["sky/star_1.png"] = save_sprite("sky/star_1.png", [
        ".h.",
        "hmh",
        ".h.",
    ], SKY_PAL)

    # 3 Cloud sizes (soft layered pixel shading)
    out["sky/cloud_s.png"] = save_sprite("sky/cloud_s.png", [
        "....wwww........",
        "..wwwwwwww......",
        ".wwwllllllww....",
        "wwllllllllllw...",
        ".ssllllllllss...",
        "..SSSSSSSSSS....",
    ], SKY_PAL)

    out["sky/cloud_m.png"] = save_sprite("sky/cloud_m.png", [
        ".......wwwww............",
        ".....wwwwwwwww..........",
        "..wwwwwwwwwwwwwww.......",
        ".wwwllllllllllllwww.....",
        "wwllllllllllllllllww....",
        "wllllllllllllllllllw....",
        ".ssllllllllllllllss.....",
        "..SSSSSSSSSSSSSSSS......",
    ], SKY_PAL)

    out["sky/cloud_l.png"] = save_sprite("sky/cloud_l.png", [
        "..........wwwwww..............",
        ".......wwwwwwwwwwww...........",
        "....wwwwwwwwwwwwwwwww.........",
        "..wwwwlllllllllllllwwww.......",
        ".wwwllllllllllllllllllwww.....",
        "wwllllllllllllllllllllllww....",
        ".ssllllllllllllllllllllss.....",
        "..SSSSSSSSSSSSSSSSSSSSSS......",
    ], SKY_PAL)

    # Seamless 140x16 distant hill silhouette strip (white/alpha mask tinted dynamically by time-of-day!)
    hill_w, hill_h = 140, 16
    far_grid = make_grid(hill_w, hill_h)
    near_grid = make_grid(hill_w, hill_h)
    for x in range(hill_w):
        # Far rolling mountain/hill silhouette
        t = (x / hill_w) * 2.0 * math.pi
        far_top = int(round(5.5 + 3.2 * math.sin(t) + 1.8 * math.cos(2 * t + 0.7)))
        far_top = max(1, min(hill_h - 3, far_top))
        for y in range(far_top, hill_h):
            shade = 235 if y == far_top else 210
            far_grid[y][x] = (shade, shade, shade, 255)

        # Mid-distant gentle village hills + tiny distant trees
        near_top = int(round(8.5 + 2.4 * math.sin(t + 1.9) + 1.3 * math.sin(3 * t)))
        near_top = max(3, min(hill_h - 2, near_top))
        for y in range(near_top, hill_h):
            shade = 245 if y == near_top else 220
            near_grid[y][x] = (shade, shade, shade, 255)

    # Tiny distant pine silhouettes on near hill
    for tx in (18, 22, 64, 67, 112, 116):
        t = (tx / hill_w) * 2.0 * math.pi
        base_y = int(round(8.5 + 2.4 * math.sin(t + 1.9) + 1.3 * math.sin(3 * t)))
        for dy, half in [(1, 1), (2, 1), (3, 0)]:
            yy = base_y - dy
            if 0 <= yy < hill_h:
                for dx in range(-half, half + 1):
                    xx = (tx + dx) % hill_w
                    near_grid[yy][xx] = (205, 205, 205, 255)

    write_png(ASSETS_ROOT / "hills/far_hills.png", hill_w, hill_h, far_grid)
    write_png(ASSETS_ROOT / "hills/near_hills.png", hill_w, hill_h, near_grid)
    out["hills/far_hills.png"] = (hill_w, hill_h, far_grid)
    out["hills/near_hills.png"] = (hill_w, hill_h, near_grid)

    # Seamless 40x6 Foreground Ground Platform (grass rim + warm cobblestone/earth)
    ground_pal = {
        "g": hex_rgba("#6BA35B"),  # Top grass highlight
        "G": hex_rgba("#4C7E46"),  # Top grass mid
        "d": hex_rgba("#355B36"),  # Grass overhang shadow
        "e": hex_rgba("#7D5C43"),  # Warm village path earth
        "E": hex_rgba("#634633"),  # Mid earth
        "s": hex_rgba("#493226"),  # Deep earth bottom
        "p": hex_rgba("#9B8672"),  # Warm pebble stone
        "P": hex_rgba("#806B5A"),  # Shaded pebble
    }
    out["ground/ground_tile.png"] = save_sprite("ground/ground_tile.png", [
        "gGGgGGggGGgGGgGGggGGgGGgGGggGGgGGgGGggGG",
        "GGdGGGgGGGddGGgGGGgGGdGGGgGGGddGGgGGGgGG",
        "eEeePpeEEeeeEepeEEeeEeePpeEEeeeEepeEEeeE",
        "EEeEEeEEeEEpeEEEeEEeEEeEEeEEpeEEEeEEeEEe",
        "sEsEEsEsEsEEsEEsEsEssEsEEsEsEsEEsEEsEsEs",
        "ssssssssssssssssssssssssssssssssssssssss",
    ], ground_pal)

    # Ambient Effects
    out["effects/firefly_0.png"] = save_sprite("effects/firefly_0.png", [
        ".....",
        "..g..",
        ".gYg.",
        "..g..",
        ".....",
    ], EFFECT_PAL)
    out["effects/firefly_1.png"] = save_sprite("effects/firefly_1.png", [
        "..g..",
        ".gyg.",
        "gyYyg",
        ".gyg.",
        "..g..",
    ], EFFECT_PAL)

    out["effects/butterfly_0.png"] = save_sprite("effects/butterfly_0.png", [
        "b...b",
        "BbkBb",
        ".bkb.",
        ".....",
    ], EFFECT_PAL)
    out["effects/butterfly_1.png"] = save_sprite("effects/butterfly_1.png", [
        ".....",
        ".bkb.",
        "bBkBb",
        ".....",
    ], EFFECT_PAL)

    out["effects/leaf_0.png"] = save_sprite("effects/leaf_0.png", [
        ".lL.",
        "dLl.",
        "..d.",
    ], EFFECT_PAL)
    out["effects/leaf_1.png"] = save_sprite("effects/leaf_1.png", [
        "..d.",
        ".lL.",
        "dL..",
    ], EFFECT_PAL)

    out["effects/smoke_0.png"] = save_sprite("effects/smoke_0.png", [
        ".ss.",
        "ssss",
        ".SS.",
        "....",
    ], EFFECT_PAL)
    out["effects/smoke_1.png"] = save_sprite("effects/smoke_1.png", [
        ".SS.",
        "SssS",
        ".SS.",
        "....",
    ], EFFECT_PAL)

    out["effects/sleep_z.png"] = save_sprite("effects/sleep_z.png", [
        "zzz.",
        "..z.",
        ".z..",
        "zzz.",
    ], EFFECT_PAL)

    out["effects/rain.png"] = save_sprite("effects/rain.png", [
        ".r",
        ".r",
        "r.",
        "r.",
    ], EFFECT_PAL)

    out["effects/snow.png"] = save_sprite("effects/snow.png", [
        "n.",
        ".n",
    ], EFFECT_PAL)

    return out


# ==============================================================================
# PREVIEW COMPOSITOR (4x nearest-neighbor visual verification strips)
# ==============================================================================

def lerp_rgb(a: Tuple[int, int, int], b: Tuple[int, int, int], t: float) -> Tuple[int, int, int]:
    return (
        int(round(a[0] + (b[0] - a[0]) * t)),
        int(round(a[1] + (b[1] - a[1]) * t)),
        int(round(a[2] + (b[2] - a[2]) * t)),
    )


def blend_over(dst: RGBA, src: RGBA, tint: Optional[Tuple[float, float, float]] = None) -> RGBA:
    sr, sg, sb, sa = src
    if sa == 0:
        return dst
    if tint is not None:
        sr = min(255, int(sr * tint[0]))
        sg = min(255, int(sg * tint[1]))
        sb = min(255, int(sb * tint[2]))
    if sa == 255:
        return (sr, sg, sb, 255)
    alpha = sa / 255.0
    inv = 1.0 - alpha
    return (
        int(sr * alpha + dst[0] * inv),
        int(sg * alpha + dst[1] * inv),
        int(sb * alpha + dst[2] * inv),
        255,
    )


def blit(canvas: List[List[RGBA]], sprite: Tuple[int, int, List[List[RGBA]]], ox: int, oy: int,
         tint: Optional[Tuple[float, float, float]] = None, flip_x: bool = False) -> None:
    sw, sh, grid = sprite
    ch = len(canvas)
    cw = len(canvas[0])
    for sy in range(sh):
        dy = oy + sy
        if dy < 0 or dy >= ch:
            continue
        for sx in range(sw):
            dx = ox + (sw - 1 - sx if flip_x else sx)
            if dx < 0 or dx >= cw:
                continue
            canvas[dy][dx] = blend_over(canvas[dy][dx], grid[sy][sx], tint)


def render_preview(out_path: Path, sprites: Dict[str, Tuple[int, int, List[List[RGBA]]]]) -> None:
    W, H = 280, 30
    SCALE = 4
    MODES = [
        ("morning",   (112, 168, 226), (250, 214, 168), (0.48, 0.62, 0.78), (0.34, 0.52, 0.56), (1.02, 1.00, 0.96), False, "cat/walk_1.png",  126),
        ("afternoon", (74, 146, 224),  (164, 214, 244), (0.40, 0.60, 0.76), (0.28, 0.50, 0.44), (1.00, 1.00, 1.00), False, "cat/play_1.png",  152),
        ("evening",   (64, 48, 96),    (240, 134, 88),  (0.42, 0.28, 0.44), (0.28, 0.22, 0.34), (0.94, 0.78, 0.74), True,  "cat/idle_0.png",  138),
        ("night",     (14, 20, 44),    (32, 46, 84),    (0.14, 0.19, 0.32), (0.10, 0.16, 0.24), (0.58, 0.64, 0.80), True,  "cat/sleep_0.png", 142),
    ]

    gap = 6
    total_h = len(MODES) * H + (len(MODES) - 1) * gap
    sheet = make_grid(W, total_h, hex_rgba("#111318"))

    for idx, (name, sky_top, sky_bot, far_c, near_c, world_tint, warm_lights, cat_key, cat_x) in enumerate(MODES):
        frame = make_grid(W, H)
        for y in range(H):
            rgb = lerp_rgb(sky_top, sky_bot, min(1.0, y / 23.0))
            for x in range(W):
                frame[y][x] = (rgb[0], rgb[1], rgb[2], 255)

        if name == "night":
            for sx, sy, st in [(22, 3, 1), (56, 5, 0), (95, 2, 1), (144, 4, 0), (192, 3, 1), (242, 5, 0), (266, 2, 1)]:
                blit(frame, sprites[f"sky/star_{st}.png"], sx, sy)
            blit(frame, sprites["sky/moon.png"], 234, 2)
        else:
            sun_x = 42 if name == "morning" else (142 if name == "afternoon" else 224)
            sun_y = 4 if name == "morning" else (2 if name == "afternoon" else 7)
            blit(frame, sprites["sky/sun.png"], sun_x, sun_y)

        cloud_tint = (1.0, 0.82, 0.75) if name == "evening" else ((0.42, 0.48, 0.66) if name == "night" else (1.0, 1.0, 1.0))
        blit(frame, sprites["sky/cloud_m.png"], 68, 2, cloud_tint)
        blit(frame, sprites["sky/cloud_s.png"], 178, 4, cloud_tint)
        blit(frame, sprites["sky/cloud_l.png"], 248, 1, cloud_tint)

        for x0 in (0, 140):
            blit(frame, sprites["hills/far_hills.png"], x0, 9, far_c)
            blit(frame, sprites["hills/near_hills.png"], x0, 10, near_c)

        # Village layer
        blit(frame, sprites["village/pine_0.png"], 6, 8, world_tint)
        blit(frame, sprites["village/oak_0.png"], 20, 6, world_tint)
        cottage_a = "village/cottage_a_glow1.png" if warm_lights else "village/cottage_a_day.png"
        cottage_b = "village/cottage_b_glow0.png" if warm_lights else "village/cottage_b_day.png"
        lamp = "village/lamp_glow1.png" if warm_lights else "village/lamp_day.png"
        blit(frame, sprites[cottage_a], 48, 7, world_tint if not warm_lights else (0.90, 0.86, 0.90))
        blit(frame, sprites["effects/smoke_0.png"], 67, 2, cloud_tint)
        blit(frame, sprites["village/fence.png"], 76, 19, world_tint)
        blit(frame, sprites["village/bush_0.png"], 94, 20, world_tint)
        blit(frame, sprites[lamp], 108, 10, world_tint if not warm_lights else (0.92, 0.90, 0.92))
        blit(frame, sprites["village/flower_0.png"], 117, 22, world_tint)
        blit(frame, sprites["village/oak_1.png"], 174, 6, world_tint)
        blit(frame, sprites["village/flower_b_0.png"], 164, 22, world_tint)
        blit(frame, sprites[cottage_b], 196, 9, world_tint if not warm_lights else (0.90, 0.86, 0.90))
        blit(frame, sprites["village/fence.png"], 220, 19, world_tint)
        blit(frame, sprites["village/pine_1.png"], 240, 8, world_tint)
        blit(frame, sprites["village/oak_0.png"], 256, 6, world_tint)
        blit(frame, sprites["village/grass_0.png"], 130, 22, world_tint)
        blit(frame, sprites["village/grass_1.png"], 234, 22, world_tint)

        # Ground
        for gx in range(0, W, 40):
            blit(frame, sprites["ground/ground_tile.png"], gx, 24, world_tint)

        # Cat
        cat_tint = (0.82, 0.84, 0.94) if name == "night" else world_tint
        blit(frame, sprites[cat_key], cat_x, 14, cat_tint)

        # Contextual ambient effects
        if name == "night":
            for fx, fy, ff in [(92, 14, 1), (128, 11, 0), (166, 15, 1), (218, 13, 0)]:
                blit(frame, sprites[f"effects/firefly_{ff}.png"], fx, fy)
            blit(frame, sprites["effects/sleep_z.png"], cat_x + 11, 12)
        elif name == "afternoon":
            blit(frame, sprites["effects/butterfly_0.png"], cat_x + 14, 12)
            blit(frame, sprites["effects/leaf_0.png"], 184, 14)

        y_off = idx * (H + gap)
        for y in range(H):
            sheet[y_off + y] = frame[y]

    # Nearest-neighbor 4x upscale for visual inspection
    up_w, up_h = W * SCALE, total_h * SCALE
    up = make_grid(up_w, up_h)
    for y in range(total_h):
        for x in range(W):
            px = sheet[y][x]
            for dy in range(SCALE):
                row = up[y * SCALE + dy]
                for dx in range(SCALE):
                    row[x * SCALE + dx] = px
    write_png(out_path, up_w, up_h, up)


def main(argv: Optional[List[str]] = None) -> int:
    global ASSETS_ROOT
    parser = argparse.ArgumentParser(
        description="Generate deterministic 16-bit pixel-art sprites for Cozy Pixel World."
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
        help="Optional output path for a 4x composite preview PNG",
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

    sprites: Dict[str, Tuple[int, int, List[List[RGBA]]]] = {}
    sprites.update(generate_cat_sprites())
    sprites.update(generate_village_sprites())
    sprites.update(generate_sky_and_effects())
    print(f"Generated {len(sprites)} pixel-art sprites under {ASSETS_ROOT}")

    preview_out = args.preview or args.legacy_preview
    if preview_out is not None:
        render_preview(preview_out.expanduser(), sprites)
        print(f"Rendered 4x preview sheet -> {preview_out}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
