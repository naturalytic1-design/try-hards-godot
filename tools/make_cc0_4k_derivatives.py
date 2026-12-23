#!/usr/bin/env python3
"""CC0 4K master derivatives (cc0-4k-dec23).

Masters stay OUT of repo/APK in ~/workspace/cc0-4k-masters/
(Poly Haven CC0 1.0, see CREDITS.md). This bakes the shipped
derivatives only: tiered 1K/512/256 sets (concrete hero
2K/1K/512; export_presets excludes *_2k.jpg from the APK, so
phones resolve 1K/512 via TextureTiers) plus the 4x4 yard
prop atlas (2K/1K/512) whose tiles are the 4K model diffuses.
Run: python3 tools/make_cc0_4k_derivatives.py
"""
import os

import numpy as np
from PIL import Image, ImageEnhance

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
TEX = os.path.join(ROOT, "assets/textures")
MASTERS = os.path.expanduser("~/workspace/cc0-4k-masters")
T = os.path.join(MASTERS, "textures")
MODELS = os.path.join(MASTERS, "models/polyhaven")


def save(im, name, q=84):
    out = os.path.join(TEX, name)
    im.convert("RGB").save(out, quality=q)
    print(name, im.size, os.path.getsize(out) // 1024, "KB")


def tiers(im, base, sizes=(1024, 512, 256), q=84):
    for s in sizes:
        tag = {2048: "2k", 1024: "1k", 512: "512", 256: "256"}[s]
        save(im.resize((s, s), Image.LANCZOS), f"{base}_{tag}.jpg", q)


def load(name):
    return Image.open(os.path.join(T, name)).convert("RGB")


def arr(im, size=1024):
    return np.asarray(im.resize((size, size), Image.LANCZOS),
                      dtype=np.float64) / 255.0


def to_im(a):
    return Image.fromarray((np.clip(a, 0, 1) * 255).astype("uint8"))


def luminance(a):
    return a @ np.array([0.299, 0.587, 0.114])


def lift_to(a, target_mean, gamma=0.55):
    """Gamma-lift luminance so tinted panels keep old values."""
    lum = luminance(a)
    out = np.power(np.clip(lum, 0, 1), gamma)
    out *= target_mean / max(out.mean(), 1e-6)
    return np.repeat(out[..., None], 3, axis=2)


def desat_lift(a, desat, target_mean, gamma=0.7):
    lum = luminance(a)
    mixed = a * (1.0 - desat) + lum[..., None] * desat
    out = np.power(np.clip(mixed, 0, 1), gamma)
    out *= target_mean / max(out.mean(), 1e-6)
    return out


def pbr_set(master, base, diff_a, diff_sizes=(512, 256),
            nor_sizes=(512, 256)):
    # APK budget: ETC2 1K+mips ~0.67MB/map, 512 ~0.17, 256 ~0.04.
    # Hero close surfaces earn 1K diff; far cladding/roof/doors
    # cap at 512 (High) / 256 (Medium+Low via TextureTiers).
    tiers(to_im(diff_a), base + "_diff", diff_sizes)
    nor = load(master + "_nor_gl_4k.jpg")
    tiers(nor, base + "_nor", nor_sizes, q=88)


def main():
    # Steel-desat family skin: fine corrugation luminance, tint
    # carries livery colour (container_livery pattern, mean
    # matched so every existing tint keeps its value).
    pbr_set("corrugated_iron_02", "cc0_corrugated02",
            lift_to(arr(load("corrugated_iron_02_diff_4k.jpg")), 0.60),
            diff_sizes=(1024, 512))
    # Warehouse cladding: factory_wall green desaturated 65%
    # (vibrant ribbed read, no green cast over pale tint).
    pbr_set("factory_wall", "cc0_factory",
            desat_lift(arr(load("factory_wall_diff_4k.jpg")), 0.92, 0.56))
    # Roller doors: painted shutter, near-native grey.
    pbr_set("painted_metal_shutter", "cc0_shutter",
            desat_lift(arr(load("painted_metal_shutter_diff_4k.jpg")),
                       0.35, 0.56, gamma=0.85))
    # Warehouse roofs: box-profile luminance, slate tint in code
    # (native red at roof scale fought the muted liveries).
    pbr_set("box_profile_metal_sheet", "cc0_boxprofile",
            lift_to(arr(load("box_profile_metal_sheet_diff_4k.jpg")), 0.58))
    # Crates/pallets: weathered brown planks, colour kept.
    planks = arr(load("weathered_brown_planks_diff_4k.jpg"))
    pbr_set("weathered_brown_planks", "cc0_planks",
            np.power(planks, 0.82) * 1.12, diff_sizes=(1024, 512))
    # Barriers/perimeter concrete: hangar floor stains lifted to
    # the old weathered-concrete mean, hero tiers.
    hangar = desat_lift(
        arr(load("hangar_concrete_floor_diff_4k.jpg"), 2048),
        0.70, 0.56, gamma=0.5)
    hangar = 0.56 + (hangar - hangar.mean()) * 1.45  # stain contrast
    # Blend 45% shipped weathered concrete (Road Damaged CC0
    # derivative) so barriers keep crack/patch read; pure hangar
    # rendered as flat blue-grey panels in centre_lane.
    weathered = arr(Image.open(os.path.join(
        TEX, "concrete_weathered_2k.jpg")).convert("RGB"), 2048)
    hangar = hangar * 0.55 + weathered * 0.45
    pbr_set("hangar_concrete_floor", "cc0_hangar", hangar,
            diff_sizes=(2048, 1024, 512),
            nor_sizes=(2048, 1024, 512))
    # Ground detail layer: asphalt_02 as neutral multiply grain
    # (detail BLEND_MODE_MUL contract) + its normal.
    lum = luminance(arr(load("asphalt_02_diff_4k.jpg")))
    grain = np.clip(0.94 + (lum - lum.mean()) * 1.7, 0.52, 1.0)
    tiers(to_im(np.repeat(grain[..., None], 3, axis=2)),
          "cc0_asphalt_detail_diff", sizes=(512, 256))
    tiers(load("asphalt_02_nor_gl_4k.jpg"), "cc0_asphalt_detail_nor",
          sizes=(512, 256), q=88)
    build_atlas()


# Atlas tiles in order; tools/build_cc0_4k_props.py remaps each
# prop's UVs into the same tile index (4x4, tile row 0 = v 0).
ATLAS_TILES = [
    ("barrel-blue", f"{MODELS}/barrel_03/textures/barrel_03_diff_4k.jpg"),
    ("barrel-red",
     f"{MODELS}/Barrel_01/textures/Barrel_01_explosive_diff_4k.jpg"),
    ("cement-bag", f"{MODELS}/cement_bag/textures/cement_bag_diff_4k.jpg"),
    ("old-tyre", f"{MODELS}/old_tyre/textures/old_tyre_diff_4k.jpg"),
    ("trashbag", f"{MODELS}/trashbag/textures/trashbag_diff_4k.jpg"),
    ("slat-crate", None),  # tile lifted from the old 3x3 atlas
    ("pallet", os.path.expanduser(
        "~/workspace/yard-assets-dec22/props/oga-pallets-jameswhite"
        "/extracted/pallet_diffuse.png")),
    ("generator",
     f"{MODELS}/portable_generator/textures/portable_generator_diff_4k.jpg"),
    ("jerrycan",
     f"{MODELS}/metal_jerrycan/textures/metal_jerrycan_diff_4k.jpg"),
    ("military-crate",
     f"{MODELS}/wooden_military_crate/textures"
     "/wooden_military_crate_diff_4k.jpg"),
    ("barrier02",
     f"{MODELS}/concrete_road_barrier_02/textures"
     "/concrete_road_barrier_02_diff_4k.jpg"),
    ("propane",
     f"{MODELS}/propane_tank/textures/propane_tank_diff_4k.jpg"),
    ("ammo-box", f"{MODELS}/ammo_box/textures/ammo_box_diff_4k.jpg"),
    # Banked swatches for future props (same atlas bytes either way).
    ("bank-planks", f"{T}/weathered_brown_planks_diff_4k.jpg"),
    ("bank-green-metal", f"{T}/green_metal_rust_diff_4k.jpg"),
    ("bank-corrugated", f"{T}/corrugated_iron_02_diff_4k.jpg"),
]


def build_atlas():
    size, tiles = 2048, 4
    tile_px = size // tiles
    atlas = Image.new("RGB", (size, size), (96, 96, 96))
    for i, (name, path) in enumerate(ATLAS_TILES):
        if path is None:
            # Slat-crate diffuse source is gone; tile lifted from
            # the old shipped 3x3 atlas, desaturated/darkened
            # (it read saturated orange in centre_lane).
            im = Image.open(os.path.join(
                ROOT, "tools/cc0_slat_crate_tile.jpg")).convert("RGB")
        else:
            im = Image.open(path).convert("RGB")
        im = im.resize((tile_px, tile_px), Image.LANCZOS)
        tx, ty = i % tiles, i // tiles  # ty from bottom (UV v)
        atlas.paste(im, (tx * tile_px, size - (ty + 1) * tile_px))
        print("atlas tile", i, name)
    tiers(atlas, "yard_props_atlas", sizes=(2048, 1024, 512), q=86)


if __name__ == "__main__":
    main()
