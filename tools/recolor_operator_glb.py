#!/usr/bin/env python3
"""Recolour the shipped operator GLB in place (Patrick 2026-12-21).

Why: the Mint CC0 source diffuse paints the boots pale yellow/tan;
the build script's olive lift made them brighter. The source GLBs
are not in the repo, so this patches the shipped derivative GLB
directly. tools/build_operator_cc0.py carries the identical pixel
rules for a future from-source rebuild.

Passes:
- Boot texels (pale warm yellow: R>100, G>B*1.28, R-G<45 -- the
  R-G gap excludes skin, whose R-G is ~50+) -> dark brown-olive
  ramp keyed to source luminance, so boot shading/laces survive.
- Kit texels -> slightly darker, greener olive (x0.90/0.94/0.88).
- AccentTab material: saturated orange -> muted rust, mesh shrunk
  to 80% about its centroid (reads as a patch, not a cartoon tab).
- Backpack mesh: narrower/shorter/deeper about its centroid
  (x0.88, y0.92, z1.08, y-0.02) so it stops reading as a slab;
  its near-black material lifted a touch toward olive so the
  shape reads. No re-rig: positions only, weights untouched.
- Body material roughness 1.0 (glTF default) -> 0.88 for a faint
  sun sheen variation across the kit.

Idempotent guard: refuses to run twice (asset.extras marker)
unless --force, since the kit darken would stack.
Usage: python3 tools/recolor_operator_glb.py [glb] [--force]
"""
import io, json, struct, sys
from PIL import Image

PATH = sys.argv[1] if len(sys.argv) > 1 and not sys.argv[1].startswith('-') \
    else 'assets/characters/operator-cc0/operator_body.glb'
FORCE = '--force' in sys.argv

BOOT_BASE = (52, 46, 34)  # dark brown-olive


def is_boot(r, g, b):
    return r > 100 and g > b * 1.28 and (r - g) < 45 and r >= g - 5


def recolor_pixel(r, g, b):
    if is_boot(r, g, b):
        lum = (0.299 * r + 0.587 * g + 0.114 * b) / 255.0
        k = 0.45 + 1.15 * lum
        return tuple(min(255, int(c * k)) for c in BOOT_BASE)
    return (int(r * 0.90), int(g * 0.94), int(b * 0.88))


d = open(PATH, 'rb').read()
assert d[:4] == b'glTF'
jlen = struct.unpack('<I', d[12:16])[0]
g = json.loads(d[20:20 + jlen])
off = 20 + jlen
blen = struct.unpack('<I', d[off:off + 4])[0]
bin_ = bytearray(d[off + 8:off + 8 + blen])

extras = g.setdefault('asset', {}).setdefault('extras', {})
if extras.get('visual2_recolor') and not FORCE:
    sys.exit('already recoloured (visual2_recolor marker); use --force')
extras['visual2_recolor'] = '2026-12-21 boots dark brown-olive, kit darker olive'

# --- diffuse recolour (image named 'diffuse', else baseColorTexture)
img_idx = next((i for i, im in enumerate(g['images'])
                if im.get('name') == 'diffuse'), None)
if img_idx is None:
    img_idx = g['textures'][g['materials'][-1]['pbrMetallicRoughness']
                            ['baseColorTexture']['index']]['source']
bv = g['bufferViews'][g['images'][img_idx]['bufferView']]
raw = bytes(bin_[bv['byteOffset']:bv['byteOffset'] + bv['byteLength']])
im = Image.open(io.BytesIO(raw)).convert('RGB')
assert im.size[0] <= 512 and im.size[1] <= 512, im.size
px = [recolor_pixel(*p) for p in im.getdata()]
boot_n = sum(1 for p in im.getdata() if is_boot(*p))
im.putdata(px)
buf = io.BytesIO()
im.save(buf, 'JPEG', quality=90)
new_raw = buf.getvalue()
print(f'diffuse {im.size} boot texels {boot_n} '
      f'({boot_n / (im.size[0] * im.size[1]):.1%}) '
      f'jpeg {len(raw)}->{len(new_raw)} bytes')
# append new image at end of BIN, repoint bufferView (old bytes orphaned)
while len(bin_) % 4:
    bin_.append(0)
bv['byteOffset'] = len(bin_)
bv['byteLength'] = len(new_raw)
bin_ += new_raw

# --- materials
for m in g['materials']:
    pbr = m.setdefault('pbrMetallicRoughness', {})
    if m.get('name') == 'AccentOrange':
        m['name'] = 'AccentRust'
        pbr['baseColorFactor'] = [0.18, 0.05, 0.015, 1.0]  # muted rust
        pbr['roughnessFactor'] = 0.85
    elif m.get('name') in ('cordura', 'polymerBlack'):  # backpack
        pbr['baseColorFactor'] = [0.020, 0.026, 0.016, 1.0]
        pbr['roughnessFactor'] = 0.92
    elif 'baseColorTexture' in pbr:  # body
        pbr['roughnessFactor'] = 0.88


# --- mesh position tweaks (tab shrink, backpack de-slab)
def tweak_mesh(node_name, scale, shift=(0.0, 0.0, 0.0)):
    node = next(n for n in g['nodes'] if n.get('name') == node_name)
    for prim in g['meshes'][node['mesh']]['primitives']:
        acc = g['accessors'][prim['attributes']['POSITION']]
        bv = g['bufferViews'][acc['bufferView']]
        start = bv.get('byteOffset', 0) + acc.get('byteOffset', 0)
        stride = bv.get('byteStride', 12)
        pts = [struct.unpack_from('<3f', bin_, start + i * stride)
               for i in range(acc['count'])]
        ctr = [sum(p[i] for p in pts) / len(pts) for i in range(3)]
        out = [tuple(ctr[i] + (p[i] - ctr[i]) * scale[i] + shift[i]
                     for i in range(3)) for p in pts]
        for i, p in enumerate(out):
            struct.pack_into('<3f', bin_, start + i * stride, *p)
        acc['min'] = [min(p[i] for p in out) for i in range(3)]
        acc['max'] = [max(p[i] for p in out) for i in range(3)]
        print(node_name, 'verts', acc['count'],
              'size', [round(acc['max'][i] - acc['min'][i], 3)
                       for i in range(3)])


tweak_mesh('AccentTab', (0.8, 0.8, 0.8))
tweak_mesh('Backpack', (0.88, 0.92, 1.08), shift=(0.0, -0.02, 0.0))


def taper_backpack():
    """Narrow the pack toward the top (x x0.82 at top -> x1.0 at
    bottom) so the silhouette stops reading as a rectangle slab."""
    node = next(n for n in g['nodes'] if n.get('name') == 'Backpack')
    for prim in g['meshes'][node['mesh']]['primitives']:
        acc = g['accessors'][prim['attributes']['POSITION']]
        bv = g['bufferViews'][acc['bufferView']]
        start = bv.get('byteOffset', 0) + acc.get('byteOffset', 0)
        stride = bv.get('byteStride', 12)
        pts = [struct.unpack_from('<3f', bin_, start + i * stride)
               for i in range(acc['count'])]
        cx = sum(p[0] for p in pts) / len(pts)
        ymin = min(p[1] for p in pts); ymax = max(p[1] for p in pts)
        out = []
        for p in pts:
            t = (p[1] - ymin) / max(1e-6, ymax - ymin)
            out.append((cx + (p[0] - cx) * (1.0 - 0.18 * t), p[1], p[2]))
        for i, p in enumerate(out):
            struct.pack_into('<3f', bin_, start + i * stride, *p)
        acc['min'] = [min(p[i] for p in out) for i in range(3)]
        acc['max'] = [max(p[i] for p in out) for i in range(3)]


taper_backpack()

# --- rewrite GLB
g['buffers'][0]['byteLength'] = len(bin_)
js = json.dumps(g, separators=(',', ':')).encode()
js += b' ' * (-len(js) % 4)
bin_ += b'\0' * (-len(bin_) % 4)
out = (b'glTF' + struct.pack('<II', 2, 12 + 8 + len(js) + 8 + len(bin_))
       + struct.pack('<I', len(js)) + b'JSON' + js
       + struct.pack('<I', len(bin_)) + b'BIN\0' + bytes(bin_))
open(PATH, 'wb').write(out)
print('wrote', PATH, len(out), 'bytes (was', len(d), ')')
