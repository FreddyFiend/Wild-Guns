"""
Generates the static art/scene assets the procedural map generator (map_generator.gd) uses:
  * assets/terrain/roads.png + tile_maps/roads_tileset.tres  (asphalt, markings, sidewalk edges)
  * assets/lamps/lamp.png
  * houses/variants/h_<layout>_<door>_<palette>.png/_roof.png/.tscn   (3 layouts x 4 doors x 4 palettes)
Run from the project root:  python tools/generate_assets.py     (needs Pillow)
"""
import os, random, zlib
from PIL import Image

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..')
def P(*a): return os.path.join(ROOT, *a)

# ---------------------------------------------------------------- road atlas
ASPHALT = (84, 88, 96, 255); ASPHALT2 = (78, 82, 90, 255); ASPHALT3 = (92, 96, 104, 255)
CURB = (120, 120, 126, 255); WALK = (180, 180, 174, 255); WALK2 = (166, 166, 160, 255)
LINE = (232, 212, 110, 255); ZEBRA = (224, 224, 218, 255)
CLEAR = (0, 0, 0, 0)

def asphalt(variant):
    im = Image.new('RGBA', (16, 16), ASPHALT)
    r = random.Random(variant * 7 + 1)
    for _ in range(10 + variant * 4):
        im.putpixel((r.randrange(16), r.randrange(16)), r.choice([ASPHALT2, ASPHALT3]))
    return im

def marks(kind):
    im = Image.new('RGBA', (16, 16), CLEAR); px = im.putpixel
    if kind == 'hdash':
        for xx in range(2, 14): px((xx, 7), LINE); px((xx, 8), LINE)
    elif kind == 'vdash':
        for yy in range(2, 14): px((7, yy), LINE); px((8, yy), LINE)
    elif kind == 'crossh':
        for yy in (1, 2, 5, 6, 9, 10, 13, 14):
            for xx in range(3, 13): px((xx, yy), ZEBRA)
    elif kind == 'crossv':
        for xx in (1, 2, 5, 6, 9, 10, 13, 14):
            for yy in range(3, 13): px((xx, yy), ZEBRA)
    return im

def edges(idx):
    """idx = sidewalk edges (bit0 N, bit1 E, bit2 S, bit3 W) + 16 * poking-grass corners (bit0 NW, bit1 NE, bit2 SW, bit3 SE)."""
    edge, corner = idx % 16, idx // 16
    im = Image.new('RGBA', (16, 16), CLEAR); px = im.putpixel
    def walk(x0, y0, x1, y1):
        for yy in range(y0, y1 + 1):
            for xx in range(x0, x1 + 1):
                px((xx, yy), WALK if (xx + yy) % 7 else WALK2)
    if edge & 1: walk(0, 0, 15, 2); [px((xx, 3), CURB) for xx in range(16)]
    if edge & 4: walk(0, 13, 15, 15); [px((xx, 12), CURB) for xx in range(16)]
    if edge & 8: walk(0, 0, 2, 15); [px((3, yy), CURB) for yy in range(16)]
    if edge & 2: walk(13, 0, 15, 15); [px((12, yy), CURB) for yy in range(16)]
    def corner_at(cx, cy):
        x0 = 0 if cx == 0 else 13; y0 = 0 if cy == 0 else 13
        walk(x0, y0, x0 + 2, y0 + 2)
        ix = 3 if cx == 0 else 12; iy = 3 if cy == 0 else 12
        for k in range(0, 4):
            px(((3 - k) if cx == 0 else (12 + k), iy), CURB)
            px((ix, (3 - k) if cy == 0 else (12 + k)), CURB)
    if corner & 1: corner_at(0, 0)
    if corner & 2: corner_at(1, 0)
    if corner & 4: corner_at(0, 1)
    if corner & 8: corner_at(1, 1)
    return im

atlas = Image.new('RGBA', (16 * 16, 17 * 16), CLEAR)
for v in range(3): atlas.paste(asphalt(v), (v * 16, 0))
for i, k in enumerate(('hdash', 'vdash', 'crossh', 'crossv')): atlas.paste(marks(k), ((3 + i) * 16, 0))
for idx in range(256): atlas.paste(edges(idx), ((idx % 16) * 16, (1 + idx // 16) * 16))
atlas.save(P('assets', 'terrain', 'roads.png'))
tiles = [(v, 0) for v in range(3)] + [(3 + i, 0) for i in range(4)] + [(idx % 16, 1 + idx // 16) for idx in range(256)]
with open(P('tile_maps', 'roads_tileset.tres'), 'w', newline='\n') as f:
    f.write('[gd_resource type="TileSet" load_steps=3 format=3]\n\n')
    f.write('[ext_resource type="Texture2D" path="res://assets/terrain/roads.png" id="1_roads"]\n\n')
    f.write('[sub_resource type="TileSetAtlasSource" id="TileSetAtlasSource_roads"]\ntexture = ExtResource("1_roads")\n')
    for x, y in tiles: f.write(f'{x}:{y}/0 = 0\n')
    f.write('\n[resource]\nsources/0 = SubResource("TileSetAtlasSource_roads")\n')

# ---------------------------------------------------------------- street lamp
os.makedirs(P('assets', 'lamps'), exist_ok=True)
lamp = Image.new('RGBA', (16, 16), CLEAR)
for y in range(16):
    for x in range(16):
        d = ((x - 7.5) ** 2 + (y - 7.5) ** 2) ** 0.5
        if d <= 3.2: lamp.putpixel((x, y), (52, 52, 60, 255))
        if d <= 2.4: lamp.putpixel((x, y), (96, 98, 108, 255))
        if d <= 1.6: lamp.putpixel((x, y), (255, 238, 170, 255))
lamp.save(P('assets', 'lamps', 'lamp.png'))

# ---------------------------------------------------------------- houses
LAYOUT_S = [
    "###DD####",
    "#BB..LSS#",
    "#BB.....#",
    "#L....TT#",
    "#.L...TT#",
    "#KK.Z..L#",
    "#########"]
LAYOUT_L = [
    "###DD######",
    "#BB..#KKK.#",
    "#BB.L#...L#",
    "#....#..FF#",
    "#L...D..TT#",
    "#.Z..#..TT#",
    "#CCC.#.L..#",
    "###########"]
LAYOUT_M = [
    "###DD###",
    "#L...SS#",
    "#..Z..L#",
    "#TT...F#",
    "#TT.L..#",
    "########"]
LAYOUTS = {'S': LAYOUT_S, 'L': LAYOUT_L, 'M': LAYOUT_M}
def rot_cw(g): return [''.join(g[len(g) - 1 - r][c] for r in range(len(g))) for c in range(len(g[0]))]
def orient(g, door):
    if door == 'N': return g
    if door == 'E': return rot_cw(g)
    if door == 'S': return rot_cw(rot_cw(g))
    if door == 'W': return rot_cw(rot_cw(rot_cw(g)))

PALETTES = [
    dict(wall=(226, 214, 190), wall_d=(150, 138, 118), roof=(150, 60, 52), floor=(178, 134, 88)),
    dict(wall=(170, 190, 205), wall_d=(100, 120, 138), roof=(70, 82, 108), floor=(190, 150, 104)),
    dict(wall=(176, 96, 84),  wall_d=(110, 56, 48),   roof=(84, 78, 74),  floor=(160, 120, 80)),
    dict(wall=(204, 206, 196), wall_d=(124, 128, 118), roof=(96, 108, 72), floor=(184, 140, 94)),
]
def shade(c, d): return tuple(max(0, min(255, v + d)) for v in c[:3]) + (255,)

def furniture_rects(g):
    seen = set(); rects = []
    for r in range(len(g)):
        for c in range(len(g[0])):
            ch = g[r][c]
            if ch in 'BTCKFS' and (r, c) not in seen:
                c2 = c
                while c2 + 1 < len(g[0]) and g[r][c2 + 1] == ch and (r, c2 + 1) not in seen: c2 += 1
                r2 = r
                while r2 + 1 < len(g) and all(g[r2 + 1][k] == ch and (r2 + 1, k) not in seen for k in range(c, c2 + 1)): r2 += 1
                for rr in range(r, r2 + 1):
                    for cc in range(c, c2 + 1): seen.add((rr, cc))
                rects.append((ch, c, r, c2 - c + 1, r2 - r + 1))
    return rects

def draw_furniture(im, ch, x, y, w, h, pal, rnd):
    px = im.putpixel; X, Y, WW, HH = x * 16, y * 16, w * 16, h * 16
    def box(x0, y0, x1, y1, col):
        for yy in range(y0, y1):
            for xx in range(x0, x1):
                if 0 <= xx < im.width and 0 <= yy < im.height: px((xx, yy), col)
    dark = (50, 38, 32, 255)
    if ch == 'B':
        blanket = rnd.choice([(70, 100, 160, 255), (160, 70, 70, 255), (80, 130, 90, 255)])
        box(X + 1, Y + 1, X + WW - 1, Y + HH - 1, (120, 80, 50, 255))
        box(X + 3, Y + 3, X + WW - 3, Y + HH - 3, (236, 232, 220, 255))
        box(X + 3, Y + 9, X + WW - 3, Y + HH - 3, blanket)
        box(X + 5, Y + 4, X + WW - 5, Y + 8, (250, 250, 245, 255))
    elif ch == 'T':
        box(X + 1, Y + 1, X + WW - 1, Y + HH - 1, (126, 86, 52, 255))
        box(X + 2, Y + 2, X + WW - 2, Y + HH - 2, (160, 112, 68, 255))
        box(X + 6, Y + 6, X + 10, Y + 10, (236, 236, 230, 255))
    elif ch == 'C':
        col = rnd.choice([(84, 110, 140, 255), (140, 90, 70, 255), (90, 120, 90, 255)])
        box(X + 1, Y + 1, X + WW - 1, Y + HH - 1, shade(col, -30))
        box(X + 3, Y + 5, X + WW - 3, Y + HH - 2, col)
        box(X + 1, Y + 1, X + WW - 1, Y + 5, shade(col, -50))
    elif ch == 'K':
        box(X + 1, Y + 1, X + WW - 1, Y + HH - 1, (150, 150, 156, 255))
        box(X + 2, Y + 2, X + WW - 2, Y + HH - 2, (205, 205, 210, 255))
        box(X + 3, Y + 4, X + 9, Y + 11, (110, 150, 190, 255))
        for cx in (WW - 11, WW - 5):
            box(X + cx, Y + 5, X + cx + 3, Y + 8, (60, 60, 66, 255))
    elif ch == 'F':
        box(X + 1, Y + 1, X + WW - 1, Y + HH - 1, (180, 184, 190, 255))
        box(X + 2, Y + 2, X + WW - 2, Y + HH - 2, (238, 240, 244, 255))
        box(X + WW // 2, Y + 3, X + WW // 2 + 1, Y + HH - 3, (150, 154, 160, 255))
    elif ch == 'S':
        box(X + 1, Y + 1, X + WW - 1, Y + HH - 1, (96, 66, 42, 255))
        box(X + 2, Y + 2, X + WW - 2, Y + HH - 2, (150, 108, 70, 255))
        for k in range(3, WW - 3, 4):
            box(X + k, Y + 4, X + k + 2, Y + 8, rnd.choice([(200, 70, 60, 255), (70, 130, 190, 255), (220, 190, 80, 255)]))
    for xx in range(X, X + WW):          # outline
        px((xx, Y), dark); px((xx, Y + HH - 1), dark)
    for yy in range(Y, Y + HH):
        px((X, yy), dark); px((X + WW - 1, yy), dark)

def build_house(name, kind, door, pal_idx):
    pal = PALETTES[pal_idx]
    g = orient(LAYOUTS[kind], door)
    gh, gw = len(g), len(g[0])
    rnd = random.Random(zlib.crc32(name.encode()))
    im = Image.new('RGBA', (gw * 16, gh * 16), (0, 0, 0, 0))
    px = im.putpixel
    # floor everywhere that isn't a wall
    for r in range(gh):
        for c in range(gw):
            ch = g[r][c]
            if ch == '#': continue
            for yy in range(16):
                for xx in range(16):
                    col = pal['floor']
                    if yy % 4 == 3: col = shade(col, -26)
                    elif (xx + (yy // 4) * 5 + c * 3) % 16 == 0: col = shade(col, -14)
                    px((c * 16 + xx, r * 16 + yy), col)
    # walls
    wall_cells = {(c, r) for r in range(gh) for c in range(gw) if g[r][c] == '#'}
    for (c, r) in wall_cells:
        for yy in range(16):
            for xx in range(16):
                col = pal['wall']
                if (xx + yy) % 8 == 0: col = shade(col, -10)
                px((c * 16 + xx, r * 16 + yy), col)
        for dc, dr, edge in ((0, -1, 'n'), (0, 1, 's'), (-1, 0, 'w'), (1, 0, 'e')):
            if (c + dc, r + dr) in wall_cells: continue
            outside = not (0 <= c + dc < gw and 0 <= r + dr < gh)
            thick = 2 if outside else 1
            for k in range(16):
                for t in range(thick):
                    pos = {'n': (k, t), 's': (k, 15 - t), 'w': (t, k), 'e': (15 - t, k)}[edge]
                    px((c * 16 + pos[0], r * 16 + pos[1]), pal['wall_d'])
    # furniture
    rects = furniture_rects(g)
    for ch, c, r, w, h in rects:
        draw_furniture(im, ch, c, r, w, h, pal, rnd)
    im.save(P('houses', 'variants', f'{name}.png'))
    # roof (slightly bigger than the house)
    rw, rh = gw * 16 + 8, gh * 16 + 8
    roof = Image.new('RGBA', (rw, rh), (0, 0, 0, 0))
    rp = roof.putpixel
    base = pal['roof']
    for yy in range(rh):
        for xx in range(rw):
            col = base
            if yy % 5 == 4: col = shade(base, -28)
            elif (xx + (yy // 5) * 7) % 11 == 0: col = shade(base, -12)
            if xx < 2 or yy < 2 or xx >= rw - 2 or yy >= rh - 2: col = shade(base, -50)
            rp((xx, yy), col)
    if gw >= gh:
        for xx in range(2, rw - 2):
            for yy in range(rh // 2 - 1, rh // 2 + 1): rp((xx, yy), shade(base, 38))
    else:
        for yy in range(2, rh - 2):
            for xx in range(rw // 2 - 1, rw // 2 + 1): rp((xx, yy), shade(base, 38))
    roof.save(P('houses', 'variants', f'{name}_roof.png'))
    # collisions: wall runs per row + furniture rects
    wall_rects = []
    for r in range(gh):
        c = 0
        while c < gw:
            if g[r][c] == '#':
                c2 = c
                while c2 + 1 < gw and g[r][c2 + 1] == '#': c2 += 1
                wall_rects.append((c * 16, r * 16, (c2 - c + 1) * 16, 16)); c = c2 + 1
            else: c += 1
    furn = [(c * 16 + 1, r * 16 + 1, w * 16 - 2, h * 16 - 2) for ch, c, r, w, h in rects]
    loot = [(c * 16 + 8, r * 16 + 8) for r in range(gh) for c in range(gw) if g[r][c] == 'L']
    zspots = [(c * 16 + 8, r * 16 + 8) for r in range(gh) for c in range(gw) if g[r][c] == 'Z']
    write_house_scene(name, gw, gh, wall_rects, furn, loot, zspots)

def write_house_scene(name, gw, gh, wall_rects, furn, loot, zspots):
    items = [('apple', 'uid://dk8e0ctu8yoml', 1), ('bread', None, 1), ('canned_beans', None, 1), ('chocolate', None, 1),
             ('apple', 'uid://dk8e0ctu8yoml', 1), ('canned_beans', None, 1), ('bullets', None, 8)]
    ext = ['[gd_scene load_steps=1 format=3]', '',
           '[ext_resource type="Script" path="res://houses/house.gd" id="1_house"]',
           f'[ext_resource type="Texture2D" path="res://houses/variants/{name}.png" id="2_floor"]',
           f'[ext_resource type="Texture2D" path="res://houses/variants/{name}_roof.png" id="3_roof"]',
           '[ext_resource type="PackedScene" path="res://pickups/pickup.tscn" id="4_pickup"]',
           '[ext_resource type="PackedScene" uid="uid://8whe0f1xtwn" path="res://enemies/enemy.tscn" id="5_zombie"]',
           '[ext_resource type="Script" uid="uid://cnhq0o0vgtcum" path="res://inventory/inventory_item.gd" id="6_itemscript"]']
    names = {}
    for n, uid, _ in items:
        if n in names: continue
        names[n] = f'item_{n}'
        u = f' uid="{uid}"' if uid else ''
        ext.append(f'[ext_resource type="Resource"{u} path="res://inventory/items/{n}.tres" id="{names[n]}"]')
    subs = []; nodes = []
    for i, (x, y, w, h) in enumerate(wall_rects + furn):
        subs.append(f'[sub_resource type="RectangleShape2D" id="RectangleShape2D_c{i}"]\nsize = Vector2({w}, {h})')
    for i, (x, y, w, h) in enumerate(wall_rects):
        subs.append(f'[sub_resource type="OccluderPolygon2D" id="OccluderPolygon2D_o{i}"]\npolygon = PackedVector2Array({x}, {y}, {x + w}, {y}, {x + w}, {y + h}, {x}, {y + h})')
    subs.append(f'[sub_resource type="RectangleShape2D" id="RectangleShape2D_interior"]\nsize = Vector2({gw * 16}, {gh * 16})')
    loot_items = ', '.join(f'ExtResource("{names[n]}")' for n, _, _ in items)
    amounts = ', '.join(str(a) for _, _, a in items)
    nodes.append('[node name="House" type="Node2D"]\nscript = ExtResource("1_house")\n'
                 f'loot_items = Array[ExtResource("6_itemscript")]([{loot_items}])\n'
                 f'loot_amounts = PackedInt32Array({amounts})\n'
                 'pickup_scene = ExtResource("4_pickup")\nzombie_scene = ExtResource("5_zombie")')
    nodes.append('[node name="Floor" type="Sprite2D" parent="."]\nz_index = -1\ntexture = ExtResource("2_floor")\ncentered = false')
    nodes.append('[node name="Walls" type="StaticBody2D" parent="."]')
    for i, (x, y, w, h) in enumerate(wall_rects + furn):
        nodes.append(f'[node name="Col{i}" type="CollisionShape2D" parent="Walls"]\nposition = Vector2({x + w / 2}, {y + h / 2})\nshape = SubResource("RectangleShape2D_c{i}")')
    nodes.append('[node name="Occluders" type="Node2D" parent="."]')
    for i in range(len(wall_rects)):
        nodes.append(f'[node name="Occ{i}" type="LightOccluder2D" parent="Occluders"]\noccluder = SubResource("OccluderPolygon2D_o{i}")')
    nodes.append('[node name="LootSpots" type="Node2D" parent="."]')
    for i, (x, y) in enumerate(loot):
        nodes.append(f'[node name="Spot{i}" type="Marker2D" parent="LootSpots"]\nposition = Vector2({x}, {y})')
    nodes.append('[node name="ZombieSpots" type="Node2D" parent="."]')
    for i, (x, y) in enumerate(zspots):
        nodes.append(f'[node name="Spot{i}" type="Marker2D" parent="ZombieSpots"]\nposition = Vector2({x}, {y})')
    nodes.append('[node name="Interior" type="Area2D" parent="."]')
    nodes.append(f'[node name="CollisionShape2D" type="CollisionShape2D" parent="Interior"]\nposition = Vector2({gw * 8}, {gh * 8})\nshape = SubResource("RectangleShape2D_interior")')
    nodes.append('[node name="Roof" type="Sprite2D" parent="."]\nz_index = 2\nposition = Vector2(-4, -4)\ntexture = ExtResource("3_roof")\ncentered = false')
    conns = ['[connection signal="body_entered" from="Interior" to="." method="_on_interior_body_entered"]',
             '[connection signal="body_exited" from="Interior" to="." method="_on_interior_body_exited"]']
    text = '\n'.join(ext) + '\n\n' + '\n\n'.join(subs) + '\n\n' + '\n\n'.join(nodes) + '\n\n' + '\n'.join(conns) + '\n'
    text = text.replace('load_steps=1 ', '')
    with open(P('houses', 'variants', f'{name}.tscn'), 'w', newline='\n') as f: f.write(text)


# ---------------------------------------------------------------- house variants
os.makedirs(P('houses', 'variants'), exist_ok=True)
for kind in LAYOUTS:
    for door in 'NESW':
        for pal in range(len(PALETTES)):
            build_house(f'h_{kind}_{door}_{pal}', kind, door, pal)
print('assets generated')
