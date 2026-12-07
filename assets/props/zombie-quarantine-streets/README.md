# Zombie Quarantine Streets — converted GLBs (Stream D, BUILD 12)

## Source

**"Zombie Quarantine Streets"** by 3DAssets.dev — CC0 (public domain).
Original files (untouched) live in `references/free-buildings/zombie-quarantine-streets/models/`
(52 GLB models + `starter-scene.glb` + `manifest.json`).

Used in the PvP arena as the military cover kit: sandbag walls, concrete
jersey barriers, checkpoint gate, guard booth, searchlight tower, chain
fence, shipping-container barricade, overturned bus shell, burned car
shell, vehicle chicane, decontamination frame, and more. See
`free-building-map-assets.md` (entries 10 and 10b) for the full list.

## Why these files are converted copies

Every source GLB lists `KHR_mesh_quantization` in `extensionsRequired`.
Godot 4.7 reads the quantized (normalized-integer) mesh data correctly but
REJECTS any file whose `extensionsRequired` names an unsupported extension
(parse error 43, `ERR_PARSE_ERROR`).

The conversion drops ONLY the `extensionsRequired` key from the JSON chunk
(keeps `extensionsUsed` as documentation) and re-pads to 4-byte alignment.
No geometry, materials, or node data is changed — the quantized data is
left exactly as the author shipped it, and Godot decodes it at load time
(verified: a stripped sandbag wall loads with the correct dequantized
AABB, 2.98 x 0.75 x 0.45 m).

## How to regenerate

```sh
python3 tools/convert_zombie_glb_d.py
```

Source: `references/free-buildings/zombie-quarantine-streets/models/*.glb`
(except `starter-scene.glb`, which is the whole checkpoint street placed
in one file and is not used). Output: this directory, 51 files.
The converter never touches the sources.

## Licence

CC0 — no attribution required. The conversion is a mechanical format fix
and does not create a new copyrighted work.
