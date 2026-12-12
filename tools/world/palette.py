"""
The one palette of every level of every place: colour number n is at x = n of palette.png.

Grown from the game's own colours: the pitch's two greens (render/ground.material, `grass`
and `mow`), the ground round the pitch (render/ground.fp, TRACK and OUTSIDE) and the
stadium's greys and kits (play/stadium.lua, M.COLOURS). Parks and gardens are the same
grass family a touch duller, so the pitch stays the brightest green on screen; the whole
world is a little quieter than the stadium and the players.

The same thing is the same colour at every level (water, grass, tarmac, roofs), so the zoom
reads as one world. Colour 0 is nothing: the game draws space there (only outside the globe).

SHADE maps a colour to the one it becomes in a hard shadow.
"""
import numpy as np


def _g(r, g, b):
    return tuple(int(round(c * 255)) for c in (r, g, b))


COLOURS = [
    # name, (r, g, b)
    ('space', (0, 0, 0)),
    # ---- grass, the pitch's family (the pitch itself is the game's grass and mow)
    ('pitch', _g(0.435, 0.58, 0.29)),
    ('pitch_mow', _g(0.402, 0.545, 0.267)),
    ('grass', (104, 134, 76)),        # parks, verges, gardens
    ('grass_mow', (97, 126, 71)),     # the park's mowing stripes, lawn speckle
    ('grass_shade', (74, 96, 58)),
    ('rough', (121, 136, 82)),        # meadow, rough grass, fields in grass
    ('rough_dark', (104, 118, 72)),
    ('field_wheat', (170, 157, 104)),
    ('field_barley', (158, 148, 96)),
    ('field_plough', (124, 101, 76)),
    ('field_rape', (178, 168, 92)),
    ('field_shade', (110, 104, 70)),
    # ---- trees and hedges
    ('tree_dark', (46, 74, 50)),
    ('tree', (66, 99, 60)),
    ('tree_light', (92, 126, 72)),
    ('hedge', (58, 86, 54)),
    ('shadow', (44, 58, 46)),         # under a tree on grass, darkest ground
    # ---- the ground round the pitch, roads, paving
    ('track', _g(0.33, 0.37, 0.31)),
    ('outside', _g(0.24, 0.26, 0.25)),
    ('tarmac', (84, 88, 92)),
    ('tarmac_shade', (64, 67, 72)),
    ('tarmac_light', (100, 104, 108)),  # car park surface, patched road
    ('paint', (220, 220, 210)),
    ('paint_yellow', (204, 176, 74)),
    ('pavement', (148, 146, 138)),
    ('pavement_shade', (114, 112, 108)),
    ('kerb', (176, 174, 166)),
    ('paving', (168, 162, 150)),        # the forecourt
    ('paving_dark', (152, 146, 136)),
    ('gravel', (164, 152, 126)),
    ('path', (178, 166, 136)),          # park paths, towpaths
    # ---- rail
    ('ballast', (122, 112, 100)),
    ('sleeper', (86, 72, 60)),
    ('rail', (176, 176, 178)),
    # ---- water
    ('water', (66, 110, 142)),
    ('water_light', (100, 142, 170)),
    ('water_shade', (52, 88, 116)),
    ('sea_deep', (48, 82, 116)),
    ('sea_shelf', (78, 122, 152)),
    ('surf', (196, 212, 214)),
    ('sand', (198, 186, 142)),
    ('mud', (118, 106, 84)),
    ('reed', (130, 138, 78)),
    # ---- roofs (lit side, shaded side)
    ('slate', (118, 124, 136)),
    ('slate_dark', (88, 94, 106)),
    ('tile', (170, 98, 74)),
    ('tile_dark', (132, 74, 58)),
    ('tile_brown', (136, 102, 82)),
    ('tile_brown_dark', (104, 78, 64)),
    ('flat', (150, 152, 150)),
    ('flat_dark', (126, 128, 128)),
    ('flat_light', (188, 190, 186)),    # white industrial sheds, parapets
    ('stone', (172, 164, 144)),         # churches
    ('stone_dark', (134, 126, 112)),
    ('brick', (150, 84, 64)),
    ('glass', (126, 166, 184)),
    ('wood', (134, 100, 68)),           # sheds, fences, boats' decks
    ('wood_dark', (96, 72, 52)),
    ('soil', (108, 84, 62)),
    # ---- small things
    ('white', (232, 232, 226)),
    ('black', (36, 38, 42)),
    ('red', (200, 58, 50)),
    ('blue', (60, 94, 176)),
    ('yellow', (230, 196, 70)),
    ('orange', (214, 128, 56)),
    ('pink', (214, 132, 150)),
    ('teal', (56, 146, 132)),
    ('skin', (222, 182, 148)),
    ('silver', (162, 164, 168)),
    ('home', _g(0.85, 0.15, 0.14)),     # the two sides' shirts, from the stadium
    ('away', _g(0.16, 0.36, 0.86)),
    # ---- the far levels
    ('town', (164, 128, 110)),          # a town's roofs when they are dots
    ('town_dark', (128, 100, 90)),
    ('ice', (232, 238, 242)),
    ('ice_shade', (190, 204, 216)),
    ('cloud', (240, 242, 244)),
    ('desert', (200, 180, 126)),
    ('desert_dark', (172, 150, 104)),
    ('steppe', (156, 150, 94)),
    ('jungle', (56, 98, 56)),
    ('land_night', (60, 72, 52)),       # the globe's land towards the limb
    ('sea_night', (30, 52, 80)),
    ('air', (150, 192, 232)),
    ('air_dark', (88, 130, 190)),
    ('marker', (255, 216, 60)),         # the pennant over the ground, far out
    ('marker_red', (226, 48, 40)),
]

INDEX = {name: i for i, (name, _) in enumerate(COLOURS)}
assert len(COLOURS) <= 256 and len(INDEX) == len(COLOURS)
RGB = np.array([c for _, c in COLOURS], dtype=np.int32)


def C(name):
    return INDEX[name]


# What a colour becomes in a hard shadow: the named pairs first, the rest by the nearest
# colour to 70% of it.
_SHADE_NAMED = {
    'pitch': 'grass_shade', 'pitch_mow': 'grass_shade', 'grass': 'grass_shade', 'grass_mow': 'grass_shade',
    'rough': 'rough_dark', 'rough_dark': 'grass_shade', 'grass_shade': 'shadow',
    'field_wheat': 'field_shade', 'field_barley': 'field_shade', 'field_rape': 'field_shade', 'field_plough': 'soil',
    'tarmac': 'tarmac_shade', 'tarmac_light': 'tarmac_shade', 'tarmac_shade': 'outside', 'paint': 'pavement',
    'paint_yellow': 'field_shade', 'pavement': 'pavement_shade', 'kerb': 'pavement_shade', 'paving': 'pavement_shade',
    'paving_dark': 'pavement_shade', 'gravel': 'pavement_shade', 'path': 'pavement_shade',
    'water': 'water_shade', 'water_light': 'water_shade', 'water_shade': 'sea_night', 'sand': 'mud', 'reed': 'hedge',
    'tree': 'tree_dark', 'tree_light': 'tree', 'tree_dark': 'shadow', 'hedge': 'shadow', 'soil': 'wood_dark',
    'ballast': 'sleeper', 'track': 'outside', 'mud': 'wood_dark',
    'slate': 'slate_dark', 'tile': 'tile_dark', 'flat': 'flat_dark', 'flat_light': 'flat', 'stone': 'stone_dark',
}


def _build_shade():
    out = np.zeros(256, dtype=np.uint8)
    for i, (name, rgb) in enumerate(COLOURS):
        if name in _SHADE_NAMED:
            out[i] = INDEX[_SHADE_NAMED[name]]
            continue
        target = np.array(rgb) * 0.7
        d = ((RGB[1:] - target) ** 2).sum(axis=1)
        out[i] = 1 + int(np.argmin(d))
    return out


SHADE = _build_shade()


def palette_image():
    from PIL import Image
    img = Image.new('RGBA', (256, 1), (0, 0, 0, 0))
    for i, (_, rgb) in enumerate(COLOURS):
        img.putpixel((i, 0), (*rgb, 0 if i == 0 else 255))
    return img


def to_rgb(arr):
    """A level (colour numbers) as an RGB array, for looking at."""
    lut = np.zeros((256, 3), dtype=np.uint8)
    lut[:len(COLOURS)] = RGB
    return lut[arr]
