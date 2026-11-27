"""Bake original pixel-art floors and perimeter masonry for the two battlefield samples."""

import argparse
import json
from math import hypot, sqrt
from pathlib import Path
from random import Random

from PIL import Image, ImageDraw


ROOT = Path(__file__).resolve().parents[1]
OUTPUT = ROOT / 'assets/demo/battlefields'
OFFSET = (49, 72)
RISERS = {'M05': 13}
Y_RATIO = 0.866
HEX = [(28, -14), (28, 14), (0, 28), (-28, 14), (-28, -14), (0, -28)]
NEIGHBORS = [(1, 0), (0, 1), (-1, 1), (-1, 0), (0, -1), (1, -1)]
PALETTES = {
    'M01': ((74, 66, 55), (110, 91, 65), (128, 78, 43), (62, 69, 49)),
    'M05': ((61, 69, 78), (83, 95, 108), (126, 80, 48), (45, 68, 73)),
}
FIT_PREVIEW = ((67, 52, 48), (100, 75, 64), (154, 83, 45), (74, 56, 47))
PRIMARY_STAIRS = {
    'M01': [(4, 2, 4, 1), (5, 2, 5, 1)],
    'M05': [(3, 2, 4, 2), (4, 2, 5, 2), (8, 2, 7, 2), (7, 2, 6, 2), (6, 2, 6, 1)],
}


def shade(color, amount):
    return tuple(max(0, min(255, int(channel + amount))) for channel in color)


def blend(a, b, weight):
    return tuple(round(x + (y - x) * weight) for x, y in zip(a, b))


def masonry_floor(size, base, rng):
    image = Image.new('RGB', size, shade(base, -14))
    paint = ImageDraw.Draw(image)
    for row in range(-5, size[1] // 20 + 8):
        for col in range(-4, size[0] // 39 + 5):
            u, v = col * 39 + (row % 2) * 17, row * 20
            x, y = u + v // 4, v - u // 7
            face = shade(base, rng.randint(-10, 10))
            points = [(x + 3, y), (x + 36, y - 5), (x + 42, y + 11),
                      (x + 39, y + 14), (x + 8, y + 19), (x + 4, y + 16), (x + 1, y + 3)]
            paint.polygon(points, face)
            paint.line(points[:2], shade(face, 13))
            paint.line(points[3:5], shade(face, -8))
            for _ in range(6):
                dx, dy = rng.randrange(8, 32), rng.randrange(2, 11)
                paint.line((x + dx, y + dy, x + dx + rng.randrange(1, 5), y + dy), shade(face, rng.choice((-7, 5))))
            if rng.randrange(6) == 0:
                paint.line([(x + 12, y + 17), (x + 14, y + 10), (x + 20, y + 7), (x + 18, y + 2)], shade(face, -19))
    return image


def light_room(image, bounds, lamps, light):
    left, north, right, south = bounds
    pixels = image.load()
    for y in range(max(0, north - 36), south + 1):
        for x in range(left - 4, right + 5):
            red, green, blue, alpha = pixels[x, y]
            if not alpha:
                continue
            side = min(abs(x - left), abs(right - x))
            end = min(abs(y - north), abs(south - y))
            corner = max(0, 1 - side / 110) * max(0, 1 - end / 82)
            contact = max(0, 1 - (y - north) / 12) * .15 if north <= y else 0
            if north < y < north + 94:
                contact = max(contact, max(0, 1 - side / 10) * .25)
            # The rear wall casts a low slanted shadow beneath the warmer pools.
            shadow_edge = north + 24 + (right - x) // 13
            cast = .13 if north < y < shadow_edge else 0
            ambient = 1 - corner * .24 - contact - cast
            glow = max(max(0, 1 - hypot(x - lx, (y - ly) * .95) / radius)
                       for lx, ly, radius in lamps)
            glow = round(glow ** 1.4 * 24) / 24
            base = tuple(round(channel * ambient) for channel in (red, green, blue))
            pixels[x, y] = (*blend(base, shade(light, 62), glow * .66), alpha)


def stair(paint, a, b, high, low, stone, primary):
    a, b = blend(a, b, .14), blend(b, a, .14)
    middle = blend(a, b, .5)
    upper = blend(middle, high, .55)
    lower = blend(middle, low, .48)

    def edge(depth):
        x, y = blend(upper, lower, depth)
        return ((a[0] + x - middle[0], a[1] + y - middle[1]),
                (b[0] + x - middle[0], b[1] + y - middle[1]))

    for step in range(4):
        top_a, top_b = edge(step / 4)
        end_a, end_b = edge((step + 1) / 4)
        face = blend(stone, (165, 142, 108), (.50 if primary else .12) - step * .03)
        paint.polygon([top_a, top_b, end_b, end_a], face)
        paint.line((top_a, top_b), shade(face, 42 if primary else 14), 1)
        paint.line((end_a, end_b), shade(face, -39), 1)
    for side in range(2):
        paint.line((edge(0)[side], edge(1)[side]), shade(stone, -25), 1)


def terrace_stair(paint, a, b, high, low, stone, riser):
    high_floor = high[0], high[1] + riser
    start = blend(low, high_floor, .10)
    end = blend(low, high_floor, .90)
    if low[1] == high_floor[1]:
        half_width = (5 if end[0] > start[0] else -5), 9
    else:
        back, front = sorted((a, b), key=lambda point: point[1])
        half_width = round((front[0] - back[0]) * .28), round((front[1] - back[1]) * .28)

    def cross_section(progress, height):
        x, y = blend(start, end, progress)
        dx, dy = half_width
        return ((x - dx, y - dy - height), (x + dx, y + dy - height))

    for step in range(4):
        progress = step / 4
        height = round(riser * (step + 1) / 4)
        previous = round(riser * step / 4)
        foot = cross_section(progress, previous)
        lip = cross_section(progress, height)
        tread_end = cross_section((step + 1) / 4, height)
        base_end = cross_section((step + 1) / 4, 0)
        base_start = cross_section(progress, 0)
        tread = blend(stone, (160, 139, 108), .40 + step * .06)
        paint.polygon([base_start[1], base_end[1], tread_end[1], lip[1]], shade(stone, -32))
        paint.polygon([foot[0], foot[1], lip[1], lip[0]], shade(stone, -43))
        paint.polygon([lip[0], lip[1], tread_end[1], tread_end[0]], tread)
        paint.line(lip, shade(tread, 28))
        paint.line((lip[1], tread_end[1]), shade(tread, -22))


def wall(paint, a, b, height, stone, rng):
    ax, ay = a
    bx, by = b
    length = round(hypot(bx - ax, by - ay))

    def point(u, v):
        return (round(ax + (bx - ax) * u / length), round(ay + (by - ay) * u / length - v))

    paint.polygon([a, b, point(length, height), point(0, height)], shade(stone, -29))
    for row in range(height // 8):
        y = row * 8 + 1
        for x in range(-(row % 2) * 10, length, 20):
            left, right = max(x + 1, 0), min(x + 19, length)
            block = shade(stone, rng.randint(-13, 7) - (2 - row) * 4)
            face = [point(left, y), point(right, y), point(right, y + 6), point(left, y + 6)]
            paint.polygon(face, block)
            paint.line(face[2:], shade(block, 16))
            paint.line([point(left + 3, y + 2), point(min(left + 7, right), y + 2)], shade(block, -8))
    for x in range(0, length, 16):
        left, right = max(0, x), min(length, x + 15)
        a, b = point(left, height), point(right, height)
        top = [(a[0] - 3, a[1] - 5), (b[0] - 3, b[1] - 5), b, a]
        paint.polygon(top, shade(stone, 12 + rng.randrange(9)))
        paint.line(top[:2], shade(stone, 30))


def arch(paint, x, y, stone):
    outline = [(-23, 0), (-23, -23), (-18, -32), (-9, -38), (9, -38), (18, -32), (23, -23), (23, 0)]
    paint.polygon([(x + dx, y + dy) for dx, dy in outline], shade(stone, 17))
    inset = [(-17, 0), (-17, -22), (-13, -28), (-6, -32), (6, -32), (13, -28), (17, -22), (17, 0)]
    paint.polygon([(x + dx, y + dy) for dx, dy in inset], (31, 27, 29))
    for dx in range(-14, 16, 5):
        top = y - 30 + abs(dx) // 2
        paint.line((x + dx, top, x + dx, y - 2), (94, 63, 44), 3)
        paint.line((x + dx, top + 2, x + dx, y - 2), (115, 78, 51))
    for dy in (-18, -7):
        paint.line((x - 17, y + dy, x + 17, y + dy), (35, 33, 35), 3)
        for dx in (-12, 12):
            paint.point((x + dx, y + dy - 1), shade(stone, 27))
    paint.rectangle((x - 2, y - 14, x + 2, y - 10), (184, 133, 67))
    paint.line((x - 22, y + 1, x + 22, y + 1), shade(stone, 24), 2)


def torch(paint, x, y):
    paint.line((x, y + 2, x, y + 11), (43, 34, 29), 3)
    paint.line((x - 4, y + 2, x + 4, y + 2), (126, 89, 55), 2)
    paint.polygon([(x - 4, y + 1), (x - 5, y - 4), (x - 1, y - 10),
                   (x + 1, y - 15), (x + 2, y - 7), (x + 5, y - 4), (x + 3, y + 1)], (213, 111, 48))
    paint.polygon([(x - 2, y), (x - 1, y - 6), (x + 1, y - 9), (x + 3, y - 2), (x + 1, y + 1)], (255, 202, 100))
    paint.point((x, y - 2), (255, 239, 169))


def pier(paint, x, y, stone):
    for left, top, right, bottom, tint in [(-8, -3, 9, 2, -29), (-6, -25, 7, -4, -12),
                                            (-8, -29, 10, -23, 3), (-7, -31, 9, -29, 25)]:
        paint.rectangle((x + left, y + top, x + right, y + bottom), shade(stone, tint))
    paint.line((x - 6, y - 27, x - 6, y - 5), shade(stone, 16))
    paint.line((x + 5, y - 23, x + 5, y - 4), shade(stone, -22))


def side_wall(paint, x, north, side, stone, rng):
    stop = north + 85
    for course in range(3):
        outer_x = x + side * (4 + course * 4)
        inner_x = outer_x + side * 4
        rise = 23 - course * 7
        paint.polygon([(outer_x, north - rise), (outer_x, stop - rise),
                       (inner_x, stop - rise + 6), (inner_x, north - rise + 6)],
                      shade(stone, -32 - course * 5))
        for y in range(north - rise + (course % 2) * 6, stop - rise - 3, 13):
            end = min(y + 12, stop - rise)
            block = shade(stone, -16 - course * 6 + rng.randint(-6, 6))
            paint.polygon([(outer_x, y), (outer_x, end), (inner_x, end + 6), (inner_x, y + 6)], block)
    paint.rectangle((min(x, x + side * 5), north - 26, max(x, x + side * 5), stop - 24),
                    shade(stone, 14))
    for y in range(north - 19, stop - 24, 12):
        paint.line((x, y, x + side * 5, y), shade(stone, -7))
    pier(paint, x + side * 4, stop - 3, stone)
    pier(paint, x + side * 4, north, stone)


def stone_scatter(paint, x, y, stone, rng):
    for _ in range(rng.randrange(4, 8)):
        dx, dy = rng.randrange(-15, 16), rng.randrange(-8, 8)
        size = rng.randrange(2, 7)
        x0, y0 = x + dx, y + dy
        paint.polygon([(x0, y0), (x0 + 2, y0 - 2), (x0 + size, y0 - 1),
                       (x0 + size + 1, y0 + 2), (x0 + 1, y0 + 2)], shade(stone, -20))
        paint.line((x0 + 2, y0 - 1, x0 + size, y0 - 1), shade(stone, rng.randrange(-6, 12)))


def make_field(map_id, definition, arena):
    floor, stone, light, moss = PALETTES.get(map_id, FIT_PREVIEW)
    rng = Random(map_id)
    width, height = arena['size']
    cuts = {tuple(at) for at in definition['cut']}
    levels = {(col, row): level for col, row, level in definition['level']}
    ramps = {tuple(at) for at in definition['ramps']}
    cells = {(col, row): levels.get((col, row), 0) for row in range(height) for col in range(width) if (col, row) not in cuts}

    riser = RISERS.get(map_id, 7)

    def center(at, level=0):
        col, row = at
        return (OFFSET[0] + round(32 * sqrt(3) * (col + (row % 2) / 2)),
                OFFSET[1] + round(48 * row * Y_RATIO - riser * level))

    def corners(at, level=0):
        x, y = center(at, level)
        return [(x + dx, y + dy) for dx, dy in HEX]

    anchors = [point for at, elevation in cells.items() for point in corners(at, elevation)]
    left = min(x for x, _ in anchors) - 10
    right = max(x for x, _ in anchors) + 10
    rear_y = min(y for _, y in anchors) - 4
    front_y = max(y for _, y in anchors) + 5
    span = right - left
    size = right + 10, front_y + 11
    image = Image.new('RGBA', size)
    paint = ImageDraw.Draw(image)
    mask = Image.new('L', size)
    bounds = left, rear_y, right, front_y
    ImageDraw.Draw(mask).rectangle(bounds, 255)
    image.paste(masonry_floor(size, floor, rng), (0, 0), mask)
    paint.line((left, rear_y, left, front_y), shade(stone, -12))
    paint.line((right, rear_y, right, front_y), shade(stone, -20))
    paint.rectangle((left, front_y, right, front_y + 8), shade(stone, -37))
    paint.line((left, front_y, right, front_y), shade(stone, 4))
    paint.line((left, front_y + 7, right, front_y + 7), shade(stone, -24))
    for x in range(left + 18, right, 34):
        paint.line((x, front_y + 1, x, front_y + 6), shade(stone, -49))

    for _ in range(160):
        x, y = rng.randrange(left + 1, right - 2), rng.randrange(rear_y + 1, front_y)
        if x < left + 24 or x > right - 24 or y > front_y - 34:
            paint.line((x, y, x + rng.randrange(1, 4), y), shade(moss, rng.randrange(-8, 12)))
    for x, y in [(left + 26, rear_y + 92), (right - 29, rear_y + 104),
                 (left + span * 3 // 4, front_y - 26), (left + span // 5, front_y - 35)]:
        stone_scatter(paint, x, y, stone, rng)
    if map_id == 'M01':
        # A worn inset joins the two halves of the courtyard, independent of playable cells.
        x, y = size[0] // 2, size[1] * 2 // 3
        for scale, tone in [(1, -14), (.88, 6)]:
            edge = [(x + round(dx * scale), y + round(dy * scale))
                    for dx, dy in [(-45, 1), (-2, -25), (45, -1), (3, 25), (-45, 1)]]
            paint.line(edge, shade(floor, tone), 2)
        for dx, dy in [(-31, 1), (30, 0), (0, -17), (2, 17)]:
            paint.rectangle((x + dx - 1, y + dy - 1, x + dx + 1, y + dy + 1), shade(stone, -17))

    # Elevation bands share a single pavement pattern. Only exposed height differences get faces.
    blocked = ({tuple(at) for at in arena['walls'] + definition.get('walls', [])}
               - {tuple(at) for at in definition.get('clear', [])})
    staircase = []
    primary = {frozenset((route[:2], route[2:])) for route in PRIMARY_STAIRS.get(map_id, [])}
    for level in range(1, max(cells.values()) + 1):
        tier = Image.new('L', size)
        tier_paint = ImageDraw.Draw(tier)
        for at, elevation in cells.items():
            if elevation < level:
                continue
            polygon = corners(at, level)
            tier_paint.polygon(polygon, 255)
            for edge, (dq, dr) in enumerate(NEIGHBORS):
                col, row = at
                neighbor = (col - row // 2 + dq + (row + dr) // 2, row + dr)
                if cells.get(neighbor, 0) >= level:
                    continue
                a, b = polygon[edge], polygon[(edge + 1) % 6]
                side = (8 if edge == 0 else -8) if map_id == 'M05' and edge in (0, 3) else 0
                drop = riser if side or edge in (1, 2) else 2
                sloped = (neighbor in cells and neighbor not in blocked and at not in blocked
                          and elevation == level and cells[neighbor] == level - 1
                          and (at in ramps or neighbor in ramps))
                color = shade(stone, -23 - edge * 4 + level * 6)
                if side:
                    outer_a, outer_b = (a[0] + side, a[1] + drop), (b[0] + side, b[1] + drop)
                    paint.polygon([a, b, outer_b, outer_a], shade(color, -8))
                    paint.line((outer_a, outer_b), shade(color, -18), 2)
                    for seam in (.20, .53, .84):
                        paint.line((blend(a, b, seam), blend(outer_a, outer_b, seam)), shade(color, -22))
                else:
                    paint.polygon([a, b, (b[0], b[1] + drop), (a[0], a[1] + drop)], color)
                    for seam in range(3, drop, 4):
                        paint.line(((a[0], a[1] + seam), (b[0], b[1] + seam)), shade(color, -18))
                        joint = blend(a, b, .37 if seam % 8 == 3 else .68)
                        paint.line((joint[0], joint[1] + seam - 3, joint[0], joint[1] + seam), shade(color, -16))
                if sloped and edge in (0, 1, 2, 3):
                    route = frozenset((at, neighbor))
                    staircase.append((a, b, center(at, level), center(neighbor, level - 1), route))
        image.paste(masonry_floor(size, shade(floor, level * 15), Random(map_id)), (0, 0), tier)
    for a, b, high, low, route in staircase:
        if map_id == 'M05' and route in primary:
            terrace_stair(paint, a, b, high, low, stone, riser)
        else:
            stair(paint, a, b, high, low, stone, route in primary)

    wall(paint, (left, rear_y), (right, rear_y), 32, stone, rng)
    side_wall(paint, left, rear_y, 1, stone, rng)
    side_wall(paint, right, rear_y, -1, stone, rng)

    gate_x = left + span * (42 if map_id == 'M01' else 64) // 100
    arch(paint, gate_x, rear_y + 1, stone)
    for fraction in (22, 78):
        x = left + span * fraction // 100
        y = rear_y - 25
        paint.line((x - 10, y, x + 10, y), shade(stone, 22), 2)
        fabric = (104, 49, 41) if map_id == 'M01' else (41, 76, 79)
        paint.polygon([(x - 8, y + 1), (x + 8, y + 1), (x + 8, y + 20), (x, y + 24), (x - 8, y + 20)], fabric)
        paint.line((x - 6, y + 2, x - 6, y + 19), shade(fabric, 20))
        paint.line([(x - 3, y + 10), (x, y + 7), (x + 3, y + 10), (x, y + 14), (x - 3, y + 10)], shade(stone, 25))
    sconces = [(left + span * fraction // 100, rear_y - 10) for fraction in (11, 56, 90)]
    sconces.extend(((left + 9, rear_y + 65), (right - 8, rear_y + 61)))
    lamps = [(x, y + 37, 139 if map_id == 'M01' else 112) for x, y in sconces]
    lamps.extend((x, y - 5, 53) for x, y in sconces)
    light_room(image, bounds, lamps, light)
    for x, y in sconces:
        torch(paint, x, y)
    return image


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--fit-preview', type=Path, help='Write an M08 fit fixture instead of publishing sample art.')
    args = parser.parse_args()
    maps = json.loads((ROOT / 'data/core_maps/maps.json').read_text(encoding='utf-8'))['maps']
    arenas = json.loads((ROOT / 'data/core_demo/arenas.json').read_text(encoding='utf-8'))['maps']
    if args.fit_preview:
        make_field('M08', maps['M08'], arenas['M08']).save(args.fit_preview)
        return
    OUTPUT.mkdir(parents=True, exist_ok=True)
    for map_id in PALETTES:
        make_field(map_id, maps[map_id], arenas[map_id]).save(OUTPUT / f'{map_id}.png')


if __name__ == '__main__':
    main()
