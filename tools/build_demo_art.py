"""Render 群犬无梦 / The Dreamless Pack's original, hard-edged pixel artwork. Requires Pillow."""

import argparse
import csv
import hashlib
import json
import random
from pathlib import Path

from PIL import Image, ImageChops, ImageDraw, ImageFilter

from demo_art_details import ENEMY_DETAILS, SKILL_SYMBOLS, SYMBOL_PATHS, draw_paths


ROOT = Path(__file__).resolve().parents[1]
ART = ROOT / 'assets' / 'demo'
INK = '#18151b'
PALETTES = {
    'gold': ('#634330', '#a16642', '#d4955d', '#f2bb77', '#ffe6b2'),
    'russet': ('#573331', '#944a3d', '#c67451', '#eca475', '#ffd4a2'),
    'ash': ('#393238', '#685356', '#a3847f', '#d7b1a0', '#f4d9b6'),
    'blue': ('#2c3c46', '#405863', '#69808a', '#a5abb1', '#d1e1cf'),
    'moss': ('#313831', '#4d573c', '#768258', '#a6a66c', '#e5cf90'),
    'plum': ('#3e313f', '#634356', '#90657a', '#c88e9b', '#f4c5a2'),
    'bone': ('#53413e', '#856655', '#bd9a71', '#e1c298', '#ffe5b2'),
    'ember': ('#653735', '#984939', '#cc6442', '#eea059', '#ffe090'),
}


def stable(value):
    return int.from_bytes(hashlib.sha256(value.encode('utf-8')).digest()[:4], 'big')


def canvas(size=64):
    return Image.new('RGBA', (size, size))


def save(image, group, name):
    path = ART / group / f'{name}.png'
    path.parent.mkdir(parents=True, exist_ok=True)
    image.save(path, optimize=True)


def outline(image):
    result = Image.new('RGBA', image.size, INK)
    result.putalpha(image.getchannel('A').filter(ImageFilter.MaxFilter(3)))
    result.alpha_composite(image)
    return result


class Pixels:
    def __init__(self, image, palette, origin=(32, 50)):
        self.draw = ImageDraw.Draw(image)
        self.palette = palette
        self.x, self.y = origin

    def color(self, value):
        return self.palette[value] if isinstance(value, int) else value

    def poly(self, coords, color):
        self.draw.polygon([(self.x + x, self.y + y) for x, y in coords], self.color(color))

    def rect(self, box, color):
        x, y, X, Y = box
        self.draw.rectangle((self.x + x, self.y + y, self.x + X, self.y + Y), self.color(color))

    def line(self, coords, color, width=1):
        self.draw.line([(self.x + x, self.y + y) for x, y in coords], self.color(color), width)

    def dot(self, x, y, color):
        self.draw.point((self.x + x, self.y + y), self.color(color))


def dog(direction, coat, gait, breed):
    if breed == 'retriever':
        return retriever(direction, coat, gait)
    image = canvas()
    side = direction in ('left', 'right')
    p = Pixels(image, PALETTES[coat])
    step = (0, -2, 0, 2)[gait]
    if side:
        p.poly([(8,-17),(14,-22),(18,-24),(20,-23),(19,-19),(13,-13),(8,-11)], 2)
        p.poly([(13,-20),(18,-24),(20,-23),(18,-20),(15,-18)], 4)
        p.poly([(-14,-19),(3,-20),(11,-17),(13,-12),(10,-4),(5,-4),(2,-8),(-7,-7),(-12,-5),(-16,-11)], 1)
        p.rect((5+step,-9,8+step,-2), 0)
        p.rect((-12+step,-10,-9+step,-2), 1)
        p.poly([(-13,-17),(0,-18),(7,-16),(9,-13),(7,-8),(-7,-8),(-14,-10)], 2)
        p.line([(-4,-17),(3,-16),(6,-14)], 3, 2)
        p.rect((6-step,-9,10-step,0), 2)
        p.rect((-12-step,-10,-8-step,0), 2)
        p.rect((6-step,-2,10-step,0), 4)
        p.rect((-12-step,-2,-8-step,0), 4)
        ear = -33
        p.poly([(-19,-18),(-18,-24),(-16,ear),(-13,ear+2),(-8,-26),(-4,-26),(1,-25),(5,-20),(3,-14),(-3,-11),(-10,-11),(-13,-14),(-19,-14),(-22,-16)], 2)
        p.poly([(-16,ear+3),(-13,ear+5),(-11,-25),(-15,-23)], 1)
        p.poly([(-18,-20),(-16,-23),(-11,-25),(-7,-25),(-4,-22),(-9,-21),(-12,-17),(-12,-13),(-18,-14),(-22,-16)], 4)
        p.poly([(-4,-25),(0,-25),(4,-21),(4,-17),(1,-16),(-2,-19)], 1)
        p.rect((-13,-22,-11,-19), INK)
        p.dot(-13,-22, '#fff2c9')
        p.rect((-22,-18,-19,-17), INK)
        p.line([(-18,-15),(-15,-15),(-14,-16)], 0)
    else:
        back = direction == 'back'
        ear = -33
        p.poly([(-10,-18),(10,-18),(13,-13),(12,-6),(7,-4),(-7,-4),(-12,-7),(-13,-13)], 1)
        for sign in (-1, 1):
            x = sign * 8 + sign * step
            p.rect((x-2,-8,x+2,0), 2)
            p.rect((x-2,-2,x+2,0), 3 if back else 4)
        p.poly([(-11,-23),(-12,ear),(-9,ear+1),(-3,-26),(3,-26),(9,ear+1),(12,ear),(11,-23),(13,-18),(9,-13),(-9,-13),(-13,-18)], 2)
        p.poly([(-10,ear+3),(-7,ear+5),(-5,-25),(-10,-24)], 1)
        p.poly([(10,ear+3),(7,ear+5),(5,-25),(10,-24)], 1)
        p.line([(-7,-25),(-4,-27),(2,-27),(7,-25)], 3, 2)
        if back:
            p.poly([(-6,-14),(6,-14),(8,-10),(5,-5),(-5,-5),(-8,-10)], 2)
            p.poly([(-2,-6),(0,-13),(5,-17),(8,-17),(8,-14),(4,-8),(1,-5)], 4)
            p.line([(1,-6),(4,-10),(7,-14)], 2)
        else:
            p.poly([(-2,-25),(2,-25),(4,-19),(9,-17),(7,-13),(3,-11),(-3,-11),(-7,-13),(-9,-17),(-4,-19)], 4)
            p.rect((-8,-22,-6,-19), INK)
            p.rect((6,-22,8,-19), INK)
            p.dot(-8,-22, '#fff2c9')
            p.dot(6,-22, '#fff2c9')
            p.rect((-2,-17,2,-15), INK)
            p.line([(-4,-13),(0,-12),(4,-13)], 0)
    image = outline(image)
    return image.transpose(Image.Transpose.FLIP_LEFT_RIGHT) if direction == 'right' else image


def retriever(direction, coat, gait):
    image = canvas()
    p = Pixels(image, PALETTES[coat])
    step = (0, -2, 0, 2)[gait]
    if direction in ('left', 'right'):
        p.poly([(10,-21),(17,-23),(23,-29),(27,-29),(26,-24),(21,-18),(15,-14),(10,-14)], 3)
        p.line([(17,-22),(23,-27),(26,-28)], 4)
        p.poly([(-15,-25),(-5,-24),(2,-22),(12,-23),(17,-19),(17,-13),(13,-8),(3,-10),(-6,-10),(-12,-7),(-17,-13)], 2)
        p.poly([(-13,-14),(-11,-11),(-12+step,-1),(-16+step,-1),(-16,-12)], 0)
        p.poly([(10,-14),(15,-13),(13+step,-6),(15+step,-1),(11+step,-1),(9,-7)], 1)
        p.poly([(-11,-24),(-5,-23),(0,-20),(12,-21),(14,-17),(7,-15),(-5,-16),(-12,-17)], 3)
        p.poly([(-13,-18),(-7,-16),(-7-step,-6),(-8-step,0),(-13-step,0),(-13,-9)], 2)
        p.poly([(9,-16),(14,-15),(14,-9),(11-step,-5),(12-step,0),(7-step,0),(7-step,-6),(9,-9)], 2)
        p.rect((-13-step,-2,-9-step,0), 4)
        p.rect((7-step,-2,11-step,0), 4)
        p.poly([(-19,-30),(-14,-34),(-8,-34),(-3,-31),(-2,-26),(-4,-20),(-11,-18),(-17,-20),(-24,-21),(-26,-24),(-23,-27),(-20,-27)], 2)
        p.poly([(-25,-24),(-20,-27),(-17,-26),(-17,-22),(-13,-19),(-18,-20),(-24,-21)], 4)
        p.poly([(-10,-32),(-4,-32),(-1,-28),(-2,-21),(-6,-18),(-10,-21)], 1)
        p.line([(-6,-30),(-4,-27),(-5,-22)], 3)
        p.rect((-18,-29,-16,-27), INK)
        p.dot(-18,-29, '#fff2c9')
        p.rect((-26,-25,-23,-24), INK)
    else:
        back = direction == 'back'
        p.poly([(-8,-23),(8,-23),(12,-18),(12,-10),(8,-7),(-8,-7),(-12,-10),(-12,-18)], 2)
        for sign in (-1, 1):
            x = sign * (7 + step)
            p.rect((x-2,-13,x+2,0), 2)
            p.rect((x-2,-2,x+2,0), 3 if back else 4)
            p.poly([(sign*x,y) for x,y in [(6,-32),(11,-33),(15,-29),(16,-24),(15,-19),(12,-17),(9,-19),(8,-25)]], 1)
            p.line([(sign*13,-27),(sign*14,-22),(sign*12,-20)], 3)
        p.poly([(-10,-29),(-6,-34),(5,-34),(10,-30),(11,-25),(9,-19),(4,-16),(-4,-16),(-9,-19),(-11,-25)], 2)
        p.line([(-7,-31),(-4,-33),(3,-33)], 3, 2)
        if back:
            p.poly([(0,-9),(4,-14),(9,-19),(12,-24),(17,-25),(19,-22),(16,-19),(12,-15),(8,-10),(3,-7)], 3)
            p.line([(11,-19),(15,-22),(18,-23)], 4)
        else:
            p.poly([(-3,-29),(3,-29),(4,-25),(8,-21),(6,-18),(3,-16),(-3,-16),(-6,-18),(-8,-21),(-4,-25)], 4)
            for x in (-7, 5):
                p.rect((x,-28,x+2,-25), INK)
                p.dot(x,-28, '#fff2c9')
            p.rect((-2,-23,2,-21), INK)
            p.line([(-4,-19),(0,-18),(4,-19)], 1)
    image = outline(image)
    return image.transpose(Image.Transpose.FLIP_LEFT_RIGHT) if direction == 'right' else image


# Crown, shoulder and neck positions. The right view mirrors the left.
DOG_ANCHORS = {
    'corgi': {
        'front': ((32, 24), (32, 38), (32, 40)),
        'back': ((32, 24), (32, 40), (32, 36)),
        'left': ((22, 24), (39, 33), (28, 40)),
    },
    'retriever': {
        'front': ((32, 18), (32, 33), (32, 35)),
        'back': ((32, 18), (31, 37), (32, 31)),
        'left': ((20, 18), (40, 29), (22, 33)),
    },
}
PARTS = ('lantern', 'hood', 'pack', 'collar')


def equipment(direction, item, breed):
    image = canvas()
    view = 'left' if direction == 'right' else direction
    crown, shoulder, neck = DOG_ANCHORS[breed][view]
    if item == 'pack' and view == 'front':
        p = Pixels(image, PALETTES['moss'], shoulder)
        for sign in (-1, 1):
            p.line([(sign*9,-1),(sign*7,3),(sign*6,6)], 1, 2)
            p.line([(sign*8,1),(sign*7,3)], 3)
        p.line([(-6,6),(6,6)], 1)
        p.rect((-1,5,1,7), '#a98e60')
    elif item == 'pack':
        p = Pixels(image, PALETTES['moss'], shoulder)
        p.poly([(-6,-5),(4,-5),(7,-2),(7,5),(3,8),(-5,7),(-7,3),(-7,-2)], 1)
        p.poly([(-6,-4),(4,-4),(6,-2),(4,1),(-5,2),(-6,0)], 2)
        p.line([(-5,-3),(-3,-4),(2,-4)], 3)
        p.rect((-1,0,1,4), 0)
        p.rect((-1,1,1,2), '#e6ad59')
    elif item == 'collar':
        p = Pixels(image, PALETTES['blue'], neck)
        if view == 'left':
            p.line([(-5,-1),(-2,1),(2,1),(5,-1)], '#658681', 2)
            p.line([(-4,-1),(-2,0),(1,0)], '#9bc1ad')
            p.rect((-3,1,-1,3), '#e6ad59')
        elif view == 'front':
            p.line([(-8,-2),(-5,0),(5,0),(8,-2)], '#658681', 2)
            p.line([(-5,0),(5,0)], '#9bc1ad')
            p.rect((-1,1,1,3), '#e6ad59')
        else:
            p.line([(-8,-1),(-5,0),(5,0),(8,-1)], '#658681', 2)
            p.rect((-1,-1,1,0), '#9bc1ad')
    elif item == 'hood':
        p = Pixels(image, PALETTES['blue'], crown)
        # A fitted leather cap leaves both the upright and the drooping ears visible.
        p.poly([(-6,1),(-6,-3),(-3,-7),(1,-8),(5,-5),(6,-1),(5,1)], 1)
        p.line([(-5,-3),(-3,-6),(0,-7),(3,-6)], 3, 2)
        p.line([(-5,0),(4,0)], 2, 2)
    else:
        p = Pixels(image, PALETTES['gold'], crown)
        brim = -9 if view == 'left' else -7
        p.poly([(brim,1),(brim,-1),(-6,-2),(-5,-5),(-2,-7),(3,-7),(6,-4),(7,-1),(7,0),(3,2),(-4,2)], 2)
        p.line([(-5,-4),(-2,-6),(2,-6),(4,-5)], 4, 2)
        p.line([(brim,0),(-2,0),(3,0),(6,-1)], 0, 2)
        if view != 'back':
            lens = -4 if view == 'left' else 0
            p.rect((lens-2,-5,lens+2,-2), 0)
            p.rect((lens-1,-5,lens+1,-3), '#ffc86b')
            p.dot(lens-1,-5, '#fff6d0')
    image = outline(image)
    return image.transpose(Image.Transpose.FLIP_LEFT_RIGHT) if direction == 'right' else image


# Each entry ties an encounter ID to a silhouette and material. All shapes are drawn on the pixel grid.
LEGACY = '''EN01 hound bone EN02 bug bone EN03 spider plum EN04 fungus moss EN05 egg ash EN06 beast bone
EN07 moth plum EN08 knight ash EN09 beast ember EN10 beetle blue EN11 spider gold EN12 scribe plum
EN13 egg plum EN14 scribe ember EN15 eel plum EN16 knight ember B01 clock gold B02 furnace ember BROOD bug ash'''
ECOLOGY = '''hound bone beast russet knight ash hound gold hound ash beast moss eel plum bug ash rodent bone rodent gold
moth blue bird plum bug gold rodent moss hound blue snail gold clock plum worm blue knight plum fish blue
lizard moss moth moss bird bone bird gold frog gold beast moss snail ash hound ember lizard plum knight gold
egg plum snail blue rodent russet spider ember crab ember eel blue crab gold moth ember fish bone furnace ember'''


def enemy(kind, material, key, size=64):
    image = canvas(size)
    origin = (size//2, size-14)
    p = Pixels(image, PALETTES[material], origin)
    variation = stable(key)
    if kind in ('hound', 'rodent', 'beast', 'lizard'):
        tall = {'hound': 0, 'rodent': -5, 'beast': 5, 'lizard': -2}[kind]
        p.poly([(5,-14),(14,-17),(22,-23 if kind != 'beast' else -15),(24,-21),(21,-15),(13,-11),(7,-9)], 1)
        p.poly([(-12,-22-tall),(1,-22-tall),(11,-18),(15,-12),(13,-5),(10,-2),(6,-2),(6,-7),(-4,-7),(-7,0),(-13,0),(-12,-10)], 2)
        p.poly([(-16,-15),(-20,-17),(-22,-13),(-18,-10),(-10,-10),(-4,-14),(-5,-24-tall),(-11,-26-tall),(-13,-32-tall),(-17,-30-tall),(-16,-22-tall),(-19,-20)], 3)
        p.poly([(-12,-21-tall),(-5,-22-tall),(0,-17-tall),(-2,-11),(-8,-10),(-11,-13)], 1)
        p.line([(0,-21-tall),(6,-18),(10,-17)], 3, 2)
        p.rect((-21,-15,-19,-14), INK)
        p.rect((-15,-20-tall,-13,-18-tall), '#ffe096')
        p.rect((-10,-2,-7,0), 4)
        p.rect((10,-3,13,-2), 4)
        if kind == 'beast':
            p.poly([(-13,-23-tall),(-9,-29-tall),(-5,-25-tall),(0,-28-tall),(3,-24-tall),(8,-25-tall),(10,-21),(3,-16),(-3,-19)], 0)
        elif kind == 'lizard':
            for x in (0, 5, 10):
                p.poly([(x-2,-18),(x,-25),(x+3,-18)], 4)
        elif kind == 'rodent':
            p.poly([(-14,-23),(-14,-29),(-10,-30),(-7,-26),(-10,-22)], 1)
            p.rect((-15,-10,-13,-8), 4)
    elif kind in ('knight','scribe','clock','furnace'):
        huge = kind in ('clock','furnace')
        wing = 8 if huge else 0
        p.poly([(-11-wing,-6),(-13-wing,-23),(-8,-31),(-8,-40 if huge else -34),(0,-44 if huge else -37),(8,-40 if huge else -34),(8,-31),(13+wing,-23),(11+wing,-6),(6,-3),(-6,-3)], 1)
        p.poly([(-9-wing,-21),(-10-wing,-26),(-4,-30),(6,-30),(11+wing,-25),(9+wing,-20),(8,-18),(-9,-18)], 3)
        p.poly([(-8,-34),(-5,-39 if huge else -35),(4,-39 if huge else -35),(8,-33),(7,-26),(-6,-26)], 2)
        p.rect((-6,-32,5,-30), INK)
        p.rect((-5,-32,-2,-31), '#ffc868')
        p.rect((2,-32,5,-31), '#ffc868')
        p.poly([(-9,-20),(-9,-9),(-14,-1),(-5,0),(-2,-13),(2,-13),(5,0),(14,-1),(9,-9),(9,-20)], 2)
        p.line([(-8,-19),(-8,-13),(8,-13),(8,-19)], 0, 3)
        p.rect((-2,-16,2,-13), 4)
        if kind == 'clock':
            p.poly([(-9,-24),(-5,-28),(5,-28),(9,-24),(9,-17),(5,-13),(-5,-13),(-9,-17)], 0)
            p.poly([(-7,-23),(-4,-26),(4,-26),(7,-23),(7,-18),(4,-15),(-4,-15),(-7,-18)], 4)
            p.line([(0,-24),(0,-20),(4,-19)], INK, 2)
            p.line([(13,-4),(21,-40)], 4, 3)
        elif kind == 'furnace':
            p.rect((-11,-26,11,-12), 0)
            p.rect((-9,-24,9,-14), '#742e2a')
            p.poly([(-8,-15),(-7,-21),(-3,-19),(0,-25),(2,-19),(7,-21),(8,-15)], '#f2a254')
            for x in (-6,0,6): p.rect((x,-23,x+1,-14), INK)
            p.rect((-15,-36,-10,-22), 2)
            p.rect((9,-39,14,-22), 2)
        elif kind == 'scribe':
            p.poly([(5,-21),(10,-23),(17,-20),(17,-12),(11,-13),(5,-11)], '#e0bf8d')
            p.line([(10,-21),(10,-14)], '#835a4c')
        else:
            p.line([(13,-7),(18,-25),(17,-32)], 4, 3)
    elif kind in ('moth','bird','bug','beetle'):
        stretch = 5 if kind == 'moth' else 0
        if kind in ('moth','bird'):
            for sign in (-1,1):
                wing = [(2,-20),(9,-26),(17+stretch,-32),(20+stretch,-27),(18+stretch,-22),(13,-17),(17,-12),(10,-10),(4,-14)]
                p.poly([(sign*x,y) for x,y in wing], 1)
                p.poly([(sign*x,y) for x,y in [(3,-20),(11,-24),(17+stretch,-29),(17,-23),(10,-19),(7,-15)]], 2)
                p.line([(sign*7,-19),(sign*12,-22),(sign*(16+stretch),-27)], 3, 2)
                p.rect((sign*10-1,-21,sign*10+1,-19), 4)
        else:
            for sign in (-1,1):
                for i in range(3):
                    p.line([(sign*4,-18+i*4),(sign*(11+i*2),-19+i*5),(sign*(14+i*2),-13+i*5)], 1, 2)
        p.poly([(-6,-18),(-5,-23),(0,-26),(6,-23),(7,-18),(6,-9),(0,-4),(-6,-9)], 2)
        p.poly([(-3,-20),(-1,-23),(4,-21),(4,-14),(1,-10),(-3,-13)], 3)
        p.line([(-5,-23),(-9,-27),(-9,-30)], 2, 2)
        p.line([(5,-23),(8,-27),(8,-30)], 2, 2)
        p.rect((-5,-21,-3,-19), '#ffe092')
        p.rect((3,-21,5,-19), '#ffe092')
        if kind == 'bird': p.poly([(-7,-19),(-14,-17),(-8,-15),(-4,-17)], 4)
    elif kind in ('crab','spider'):
        for sign in (-1,1):
            for i in range(3):
                p.line([(sign*7,-15+i*3),(sign*(14+i*3),-18+i*4),(sign*(16+i*3),-8+i*3)], 1, 3)
            if kind == 'crab':
                p.poly([(sign*x,y) for x,y in [(12,-15),(17,-25),(23,-29),(24,-22),(20,-20),(26,-21),(26,-15),(21,-12)]], 2)
        p.poly([(-13,-15),(-8,-23),(0,-25),(10,-23),(14,-16),(9,-7),(-8,-7)], 2)
        p.line([(-10,-16),(-7,-21),(0,-22),(6,-21)], 3, 2)
        p.rect((-5,-13,-3,-11), '#ffd889')
        p.rect((3,-13,5,-11), '#ffd889')
        p.line([(-4,-8),(0,-5),(4,-8)], 0, 2)
        if kind == 'spider': p.line([(8,-22),(12,-29),(15,-33),(18,-31)], 3, 2)
    elif kind in ('egg','fungus','snail','frog'):
        top = -23 if kind == 'frog' else -31 if kind != 'snail' else -27
        p.poly([(-17,-6),(-18,-12),(-12,-15),(-11,top+7),(-5,top),(5,top),(12,top+6),(14,-13),(18,-9),(17,-5),(-7,-3)], 2)
        p.poly([(-12,-14),(-10,top+7),(-5,top+2),(4,top+2),(8,top+7),(5,-14),(-5,-11)], 3)
        p.line([(-15,-9),(-10,-6),(8,-6),(16,-8)], 1, 2)
        if kind == 'fungus':
            p.poly([(-16,-17),(-15,-24),(-7,-30),(5,-31),(12,-27),(16,-20),(13,-17)], 1)
            for x,y in [(-8,-24),(-1,-27),(5,-23),(10,-21)]: p.rect((x,y,x+2,y+1), 4)
        elif kind == 'snail':
            p.line([(-7,-21),(4,-22),(8,-17),(6,-12),(-2,-12),(-4,-17),(1,-18),(3,-16)], 1, 2)
            p.line([(12,-11),(17,-20)], 3, 2)
            p.dot(17,-20, 4)
        elif kind == 'frog':
            p.rect((-10,-25,-5,-20), 3)
            p.rect((5,-25,10,-20), 2)
            p.rect((-8,-23,-6,-21), INK)
            p.rect((6,-23,8,-21), INK)
            p.rect((-6,-14,7,-13), 1)
        else:
            p.line([(-1,-27),(1,-22),(-3,-19),(2,-14),(1,-10)], 0, 2)
            p.rect((-4,-19,-2,-17), '#ffca70')
    else:
        p.poly([(-18,-13),(-14,-22),(-5,-25),(2,-22),(7,-15),(14,-14),(18,-21),(21,-22),(21,-10),(16,-7),(5,-9),(-1,-12),(-7,-10),(-14,-9)], 2)
        p.poly([(-16,-15),(-13,-21),(-5,-23),(1,-20),(5,-15),(2,-13),(-5,-16),(-14,-13)], 3)
        p.rect((-13,-20,-11,-18), '#ffe09d')
        p.rect((-18,-15,-15,-14), INK)
        if kind == 'fish':
            p.poly([(2,-20),(1,-31),(8,-26),(10,-18)], 1)
            p.poly([(14,-15),(22,-25),(23,-19),(20,-14),(23,-8),(21,-5)], 3)
        else:
            for x in range(-4,14,5): p.rect((x,-16,x+1,-12), 1)
    draw_paths(p, ENEMY_DETAILS.get(key, ()))
    # A small material accent distinguishes the common materials.
    for offset in range(variation % 3 + 1):
        x = origin[0] + 1 + offset * 3
        y = origin[1] - 12 + (variation >> (offset + 4)) % 3
        if image.getpixel((x,y))[3]: p.dot(x-origin[0],y-origin[1],4)
    return outline(image)


GLYPHS = {
    'sword': [(-6,6),(-4,4),(-6,2),(-4,0),(-2,2),(3,-5),(7,-7),(6,-2),(-1,5),(1,7),(-1,8),(-3,6),(-5,8)],
    'shield': [(-7,-6),(0,-8),(7,-6),(7,0),(4,5),(0,8),(-4,5),(-7,0)],
    'skull': [(-7,-4),(-4,-7),(4,-7),(7,-4),(7,2),(4,4),(4,7),(-4,7),(-4,4),(-7,2)],
    'flask': [(-3,-7),(3,-7),(3,-3),(6,1),(6,5),(3,7),(-3,7),(-6,5),(-6,1),(-3,-3)],
    'flame': [(-6,4),(-6,0),(-3,-3),(-2,0),(1,-8),(5,-4),(5,0),(7,2),(6,6),(2,8),(-3,7)],
    'diamond': [(0,-8),(6,-4),(7,1),(0,8),(-7,1),(-6,-4)],
    'bell': [(-7,5),(-5,1),(-4,-4),(-1,-6),(-1,-8),(1,-8),(1,-6),(4,-4),(5,1),(7,5),(3,5),(1,8),(-1,8),(-3,5)],
    'pack': [(-6,-6),(-3,-6),(-2,-8),(2,-8),(3,-6),(6,-6),(7,-3),(7,7),(-7,7),(-7,-3)],
    'book': [(-8,-5),(-3,-7),(0,-5),(3,-7),(8,-5),(8,6),(3,5),(0,7),(-3,5),(-8,6)],
    'coin': [(-4,-7),(4,-7),(7,-4),(7,4),(4,7),(-4,7),(-7,4),(-7,-4)],
    'bones': [(-7,4),(-6,1),(-3,1),(2,-3),(2,-6),(5,-7),(7,-5),(7,-2),(4,0),(-1,4),(-1,7),(-4,8)],
    'eye': [(-8,-1),(-5,-5),(0,-7),(5,-5),(8,-1),(5,3),(0,5),(-5,3)],
    'bread': [(-8,4),(-8,-1),(-5,-5),(0,-7),(6,-6),(8,-3),(8,2),(5,5),(-4,6)],
    'bandage': [(-7,0),(-1,-7),(3,-7),(7,-3),(7,1),(1,7),(-3,7),(-7,3)],
    'chest': [(-9,6),(-9,-3),(-6,-6),(6,-6),(9,-3),(9,6)],
    'door': [(-7,7),(-7,-3),(-4,-7),(4,-7),(7,-3),(7,7)],
    'spark': [(-2,-8),(1,-8),(2,-3),(7,-5),(8,-1),(4,2),(6,6),(2,8),(0,4),(-4,7),(-7,4),(-4,0),(-7,-3),(-5,-6)],
}


def icon(kind, material, id):
    image = canvas(24)
    p = Pixels(image, PALETTES[material], (11,11))
    points = GLYPHS[kind]
    p.poly(points, 1)
    p.poly([(int(x*.81)-1,int(y*.82)-1) for x,y in points], 3)
    p.line([(int(x*.8)-1,int(y*.8)-1) for x,y in points[:3]], 4)
    if kind == 'skull':
        p.rect((-4,-3,-2,-1), INK)
        p.rect((2,-3,4,-1), INK)
        p.rect((-1,1,0,2), INK)
        p.line([(-3,5),(3,5)], 0)
    elif kind == 'bandage':
        p.rect((-1,-4,1,4), '#b66854')
        p.rect((-4,-1,4,1), '#b66854')
    elif kind in ('eye','coin','diamond'):
        p.poly([(-4,0),(0,-4),(4,0),(0,4)], 0)
        p.rect((-1,-2,0,1), 4)
    elif kind == 'flask':
        p.rect((-3,0,3,4), 2)
        p.rect((-2,-7,2,-5), '#dbc6a0')
    elif kind == 'flame':
        p.poly([(-3,5),(0,-1),(4,4),(2,6),(-1,6)], '#ffe491')
    elif kind == 'chest':
        p.line([(-8,0),(8,0)], 0)
        p.rect((-2,-1,1,3), 4)
        p.dot(0,2,0)
    elif kind == 'door':
        p.poly([(-4,6),(-4,-3),(-2,-5),(2,-5),(4,-3),(4,6)], 0)
        p.dot(2,1,4)
    elif kind in ('bread','shield','book','pack','bell'):
        p.line([(-4,-2),(0,-3),(4,-2)], 0)
        p.line([(0,-3),(0,3)], 0)
    if id and stable(id) % 3 == 0:
        p.dot(3, 3, 4)
    return outline(image)


def skill_icon(material, symbol, accent, dx, dy):
    image = canvas(24)
    palette = PALETTES[material]
    draw_paths(Pixels(image, palette, (11, 11)), [(2, path) for path in SYMBOL_PATHS[symbol]])
    mask = image.getchannel('A')
    lower = Image.new('L', image.size)
    lower.paste(mask, (1, 2))
    image.paste(palette[3], (0, 0, 24, 24), ImageChops.subtract(mask, lower))
    p = Pixels(image, palette, (11, 11))
    if symbol in ('ring', 'signet', 'target'):
        p.poly([(-3,-2),(-2,-3),(2,-3),(3,-2),(3,2),(2,3),(-2,3),(-3,2)], INK)
    if symbol in ('skull', 'ghost', 'open_eye'):
        p.rect((-4,-3,-3,-2), INK)
        p.rect((3,-3,4,-2), INK)
    if symbol == 'howl':
        p.dot(1, -3, INK)
    if symbol == 'wall':
        p.line([(-7,1),(7,1)], 0)
        p.line([(-2,1),(-2,5)], 0)
    overlay = Pixels(image, palette, (11 + dx, 11 + dy))
    for path in SYMBOL_PATHS[accent]:
        overlay.poly([tuple(round(int(n) * .55) for n in point.split(',')) for point in path.split()], 4)
    return outline(image)


def backdrop():
    """Empty, unlit corridor: one-point perspective, no characters, no gate illustration."""
    width, height = 576, 324
    image = Image.new('RGBA', (width, height), '#0a090c')
    d = ImageDraw.Draw(image)
    rng = random.Random(1324)
    far_l, far_r, far_t, far_b = 252, 324, 104, 210
    vx = 288

    def edge_x(side, t):
        return (far_l if side < 0 else far_r) * (1 - t) + (0 if side < 0 else width) * t

    def edge_y(t, h):
        top = far_t * (1 - t)
        bottom = far_b * (1 - t) + height * t
        return top + h * (bottom - top)

    # The far end of the passage: a dark arch with a cold rim of distant air.
    d.rectangle((far_l, far_t, far_r, far_b), '#131015')
    d.polygon([(264,206),(264,150),(269,138),(279,131),(288,129),(297,131),(307,138),(312,150),(312,206)], '#080a0e')
    d.line([(264,150),(269,138),(279,131),(288,129),(297,131),(307,138),(312,150)], fill='#2d3940', width=2)
    d.line([(264,206),(312,206)], fill='#1b2429', width=2)
    d.polygon([(268,206),(308,206),(342,258),(234,258)], '#11161b')
    d.polygon([(278,206),(298,206),(318,246),(258,246)], '#0c1015')

    # Vaulted ceiling, side walls and flagstone floor.
    d.polygon([(0,0),(width,0),(far_r,far_t),(far_l,far_t)], '#181317')
    d.polygon([(0,0),(far_l,far_t),(far_l,far_b),(0,height)], '#211a1e')
    d.polygon([(width,0),(far_r,far_t),(far_r,far_b),(width,height)], '#1c161a')
    d.polygon([(0,height),(far_l,far_b),(far_r,far_b),(width,height)], '#191418')

    # Receding masonry blocks: bigger and darker as they come toward the viewer.
    ts = [0.0, 0.07, 0.15, 0.25, 0.38, 0.54, 0.73, 0.88, 1.0]
    courses = [0.0, 0.2, 0.4, 0.6, 0.8, 1.0]
    for side, palette in [(-1, ('#241d21','#201a1e','#281f23','#1c171b')),
                          (1, ('#1f191d','#1b1619','#231b1f','#181316'))]:
        for ti in range(len(ts) - 1):
            t0, t1 = ts[ti], ts[ti + 1]
            for ci in range(len(courses) - 1):
                h0, h1 = courses[ci], courses[ci + 1]
                quad = [(edge_x(side,t0),edge_y(t0,h0)), (edge_x(side,t1),edge_y(t1,h0)),
                        (edge_x(side,t1),edge_y(t1,h1)), (edge_x(side,t0),edge_y(t0,h1))]
                d.polygon(quad, rng.choice(palette))
        for t in ts[1:-1]:
            d.line((edge_x(side,t),edge_y(t,0),edge_x(side,t),edge_y(t,1)), fill='#141014')
        for ci in range(len(courses) - 1):
            h0, h1 = courses[ci], courses[ci + 1]
            for ti in range(ci % 2, len(ts) - 1, 2):
                t = (ts[ti] + ts[ti + 1]) / 2
                d.line((edge_x(side,t),edge_y(t,h0),edge_x(side,t),edge_y(t,h1)), fill='#171116')
        for h in courses[1:-1]:
            d.line((edge_x(side,0.0),edge_y(0.0,h),edge_x(side,1.0),edge_y(1.0,h)), fill='#120e12')

    # Ribbed vault: every rib is a shallow arch that tightens with distance.
    for t in [0.04, 0.12, 0.23, 0.37, 0.54, 0.74, 0.92]:
        xl, xr = edge_x(-1,t), edge_x(1,t)
        y = far_t * (1 - t)
        peak = y - 27 * (1 - t)
        points = []
        for step in range(25):
            s = step / 24.0
            points.append((xl + (xr - xl) * s,
                           (1-s)*(1-s)*y + 2*(1-s)*s*peak + s*s*y))
        d.line(points, fill='#0f0c10', width=4)
        d.line(points, fill='#2a2026', width=2)
    for x_far, x_near in [(266, 54), (310, 522)]:
        d.line((x_far, far_t, x_near, 0), fill='#231b20', width=2)

    # Floor joints converge on the passage mouth; cross joints widen toward the viewer.
    for bx in [0, 78, 166, 252, 324, 410, 498, 576]:
        d.line((vx, far_b, bx, height), fill='#110e11', width=2)
    for t in [0.08, 0.17, 0.29, 0.45, 0.64, 0.84]:
        y = far_b * (1 - t) + height * t
        xl, xr = far_l * (1 - t), width - far_l * (1 - t)
        d.line((xl, y, xr, y), fill='#100d10', width=2)
        d.line((xl + 2, y + 2, xr - 2, y + 2), fill='#241c20')

    # Two guttering wall torches: small warm pools, everything else falls away.
    for x, y, reach in [(121, 133, 34), (392, 122, 18)]:
        glow = Image.new('RGBA', (width,height), (0,0,0,0))
        gd = ImageDraw.Draw(glow)
        for step in range(5, 0, -1):
            radius = reach * step // 5
            gd.ellipse((x-radius, y-radius, x+radius, y+radius), fill=(150,86,48,max(2, 13-step*2)))
        image.alpha_composite(glow)
        d = ImageDraw.Draw(image)
        d.rectangle((x-3, y+2, x+3, y+10), fill='#211a1e')
        d.rectangle((x-4, y+8, x+4, y+11), fill='#3a2a26')
        d.polygon([(x-3,y+2),(x-5,y-1),(x-2,y-5),(x,y-9),(x+2,y-4),(x+4,y-1),(x+3,y+2)], fill='#8f5233')
        d.polygon([(x-2,y+1),(x,y-4),(x+1,y-1),(x+2,y+2)], fill='#d98b4d')
        d.line((x, y-3, x, y-5), fill='#f0bd78')
        d.line((x-1,y+11, x-1,y+15), fill='#171216')
        pool = Image.new('RGBA', (width,height), (0,0,0,0))
        ImageDraw.Draw(pool).ellipse((x-13, y+20, x+13, y+30), fill=(126,74,46,54))
        image.alpha_composite(pool)
        d = ImageDraw.Draw(image)

    # Sparse grit and damp patches keep the stone from banding.
    for _ in range(180):
        x = rng.randint(0, width-1)
        y = rng.randint(0, height-1)
        if y > 250 or (far_l < x < far_r and far_t < y < far_b):
            continue
        d.point((x,y), rng.choice(('#2d2428','#171216','#33282c')))

    # Vignette: the corners go to near black, the centre keeps just enough light.
    pixels = image.load()
    for y in range(height):
        for x in range(width):
            r, g, b, a = pixels[x, y]
            dx = (x - 288) / (width * 0.58)
            dy = (y - 168) / (height * 0.62)
            dist = (dx*dx + dy*dy) ** 0.5
            shade = 1.0 - 0.70 * max(0.0, dist - 0.25)
            shade *= 0.86 + 0.14 * (1.0 - abs(y - 165) / 165.0)
            noise = rng.choice((-2, -1, 0, 0, 1, 2))
            pixels[x, y] = (max(0, min(255, int(r * shade) + noise)),
                            max(0, min(255, int(g * shade) + noise)),
                            max(0, min(255, int(b * shade) + noise)), a)
    return image

def camp_art():
    image = Image.new('RGBA',(550,55),'#302528')
    d = ImageDraw.Draw(image)
    rng = random.Random(711)
    for y in range(image.height):
        for x in range(image.width):
            glow = max(0, 1-((x-273)**2/145**2+(y-39)**2/41**2)**0.5)
            shade = int(glow*20) + rng.randint(0,1)
            d.point((x,y),(36+shade*2,30+shade,35+shade//3))
    for y in range(36,55,7):
        d.line((0,y,550,y),fill='#262028')
    d.polygon([(151,45),(175,13),(184,14),(211,46)],fill='#1c191f')
    d.polygon([(155,43),(176,16),(186,17),(207,43)],fill='#67534b')
    d.polygon([(163,43),(180,19),(184,43)],fill='#403538')
    d.line((177,16,190,40),fill='#b48760',width=2)
    d.ellipse((232,41,316,53),fill='#38282b')
    for dx,w in [(-20,8),(-12,10),(0,9),(9,10),(16,8)]:
        d.rectangle((273+dx,46,273+dx+w,50),fill=rng.choice(('#564446','#7e6253','#67574d')))
    d.polygon([(248,43),(259,38),(266,40),(277,37),(294,44),(288,46),(258,46)],fill='#4a352d')
    d.polygon([(261,41),(260,34),(264,29),(267,32),(270,22),(275,13),(277,25),(280,29),(283,25),(287,34),(286,41),(279,45),(269,45)],fill='#c07148')
    d.polygon([(266,41),(267,35),(271,32),(274,24),(279,33),(281,40),(277,43),(271,44)],fill='#ffbc70')
    d.polygon([(270,41),(274,35),(277,38),(278,42),(273,43)],fill='#fff0ae')
    for _ in range(45):
        x,y = rng.randint(224,318),rng.randint(4,44)
        d.point((x,y),rng.choice(('#a06249','#87513c','#4b3534')))
    for x,y in [(317,41),(335,46),(204,47)]:
        d.rectangle((x,y-12,x+16,y+2),fill='#231d22')
        d.rectangle((x+1,y-11,x+15,y+1),fill='#624737')
        d.line((x+2,y-10,x+14,y),fill='#795844')
        d.line((x+2,y+1,x+14,y-10),fill='#795844')
    return image


def read(path):
    return json.loads((ROOT / 'data' / path).read_text(encoding='utf-8-sig'))


def main():
    for direction in ('front','back','left','right'):
        for breed in DOG_ANCHORS:
            for coat in ('gold','russet','ash','bone'):
                for gait in range(4):
                    save(dog(direction,coat,gait,breed),'dogs',f'{breed}_{coat}_{direction}_{gait}')
            for part in PARTS:
                suffix = '' if breed == 'corgi' else f'_{breed}'
                save(equipment(direction,part,breed),'parts',f'{part}_{direction}{suffix}')
    ecology = read('core_ecology/ecology.json')
    entries = LEGACY.split()
    guides = {entries[i]: tuple(entries[i+1:i+3]) for i in range(0,len(entries),3)}
    words = ECOLOGY.split()
    guides.update({f'EC{i//2+1:02d}':tuple(words[i:i+2]) for i in range(0,len(words),2)})
    guides.update({'EC_WISP': ('bug','ash'), 'EC_SHELL': ('snail','blue'), 'rock': ('beast','moss'), 'bone': ('knight','bone')})
    for id, (kind, material) in guides.items():
        size = ecology['enemies'].get(id, {}).get('size', 3 if id.startswith('B0') else 1)
        save(enemy(kind,material,id,32+32*size),'enemies',id)
    fixed = {
        'ration': ('bread','gold'), 'cleanser': ('flask','blue'), 'bandage': ('bandage','bone'), 'sedative': ('flask','plum'),
        'needle_score': ('book','bone'), 'well_imprint': ('coin','moss'), 'reverse_eye': ('eye','plum'),
        'battle': ('sword','ember'), 'elite': ('shield','ember'), 'boss': ('skull','plum'), 'shop': ('coin','gold'),
        'event': ('eye','blue'), 'camp': ('flame','ember'), 'boundary': ('door','moss'), 'start': ('pack','moss'),
        'chest': ('chest','gold'), 'book': ('book','bone'), 'campfire': ('flame','gold'),
    }
    for i,kind in enumerate(('diamond','coin','spark','eye','shield','coin','bell','pack','bones','shield','bandage','diamond'),1):
        fixed[f'R{i:02d}'] = (kind,('plum','gold','bone','blue','moss','gold','gold','russet','bone','blue','russet','moss')[i-1])
    for i,kind in enumerate(('bread','bandage','flask','sword','shield','book','coin','spark','shield','diamond','bell','eye'),1):
        fixed[f'S{i:02d}'] = (kind,('gold','bone','plum','ember','blue','moss')[i % 6])
    for i,(kind,material) in enumerate((('eye','moss'),('coin','gold'),('book','bone'),('diamond','blue'),('bones','ember'),('bell','plum')),1):
        fixed[f'E{i:02d}'] = (kind,material)
    status = 'bleeding rooted vulnerable weak disrupted panicked braced guard enraged inspired virtue affliction'.split()
    for i,id in enumerate(status):
        fixed[id] = (('bones','pack','eye','sword','spark','skull','door','shield','shield','flask','bell','diamond')[i],('plum','ember','gold','blue')[i % 4])
    skills = read('core_specials/roster.json')['skills'].keys() | {p.stem for p in (ROOT/'skills/data').glob('*.tres')}
    missing = skills.difference(SKILL_SYMBOLS)
    if missing:
        raise ValueError(f'Skills missing an authored symbol: {sorted(missing)}')
    for id, (kind, material) in fixed.items():
        if id not in SKILL_SYMBOLS:
            save(icon(kind,material,id),'icons',id)
    for id, design in SKILL_SYMBOLS.items():
        save(skill_icon(*design),'icons',id)
    save(backdrop(),'scenery','gate')
    save(camp_art(),'scenery','camp')
    write_registry()
    print(f'{len(guides)} encounter sprites, {len(skills)} skill icons, 128 dog frames, {8 * len(PARTS)} equipment layers, 2 backdrops')


def write_registry():
    references = [
        ('Flare', 'Flare contributors', 'https://github.com/flareteam/flare-game',
         'CC BY-SA 3.0（美术与数据）', '石墙和地砖'),
        ('DCSS Tiles', 'Dungeon Crawl Stone Soup contributors', 'https://github.com/crawl/tiles',
         'CC0（明确标注的图块）', '像素素材辨识度'),
        ('Godot 2D Lights and Shadows', 'Godot Engine contributors',
         'https://github.com/godotengine/godot-demo-projects/tree/master/2d/lights_and_shadows',
         'MIT（示例代码）', '石室局部照明'),
        ('GDQuest Tactical RPG Movement', 'GDQuest',
         'https://github.com/gdquest-demos/godot-2d-tactical-rpg-movement',
         'MIT（代码）；CC BY-NC-SA 4.0（美术）', '按需显示行动范围'),
        ('Hex Strategy Map Free', 'Javier Islas',
         'https://github.com/JavierIslas/hex-strategy-map-free', 'MIT（代码）', '坐标与显示分层'),
    ]
    with (ART / 'ASSET_LICENSE_REGISTRY.csv').open('w', encoding='utf-8-sig', newline='') as registry:
        rows = csv.writer(registry)
        rows.writerow(('素材ID','作者','源文件','许可证','商业使用','署名要求','本地路径','修改记录'))
        for path in sorted(ART.rglob('*.png')):
            relative = path.relative_to(ROOT).as_posix()
            id = path.relative_to(ART).with_suffix('').as_posix()
            source = 'tools/build_demo_art.py'
            if path.parent.name == 'battlefields':
                source = 'tools/build_battlefield_art.py'
            elif path.stem in SKILL_SYMBOLS or path.stem in ENEMY_DETAILS:
                source += ' / tools/demo_art_details.py'
            rows.writerow((id,'群犬无梦 / The Dreamless Pack 项目',source,'项目原创素材',
                           '项目方授权范围内','无第三方署名',relative,'纯 2D 像素绘制'))
        for id in ('地砖、台阶和墙体','木箱、法阵和机关','伤害、治疗和威胁反馈','UI主题'):
            rows.writerow((id,'群犬无梦 / The Dreamless Pack 项目','presentation/demo_art.gd / presentation/unit_visual.gd',
                           '项目原创素材','项目方授权范围内','无第三方署名','presentation/','Godot 2D 绘制'))
        for title, author, url, license_name, purpose in references:
            rows.writerow((f'参考/{title}', author, url, license_name, '参考，未引入',
                           '不适用', '', purpose))


if __name__ == '__main__':
    parser = argparse.ArgumentParser()
    parser.add_argument('--registry-only', action='store_true')
    if parser.parse_args().registry_only:
        write_registry()
    else:
        main()
