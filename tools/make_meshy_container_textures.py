## Downscale + tone-normalise Patrick's Meshy container PBR maps.
##
## Source zip supplied 2026-12-22 (see build_meshy_container.py).
## The raw albedo's white "tex" side (~0.90) vs grey back/blank
## end (~0.55) made tinted backs read black in Godot while sides
## blew out. A highlight-compressing curve (out = in^0.45 * 0.92)
## brings both into tintable range; lettering stays readable.
## Output: assets/textures/meshy_container_{diff,nor}_1k.jpg,
## meshy_container_rough_512.jpg (ETC2 via .import).
##
## Run: python3 tools/make_meshy_container_textures.py <zip>
import glob
import os
import sys
import tempfile
import zipfile

from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


def curve(v):
    return int(255 * 0.92 * (v / 255.0) ** 0.45)


def main():
    with tempfile.TemporaryDirectory() as tmp:
        with zipfile.ZipFile(sys.argv[1]) as z:
            z.extractall(tmp)
        for f in glob.glob(os.path.join(tmp, "**", "*.png"),
                           recursive=True):
            name = os.path.basename(f)
            if "metallic" in name:
                continue  # painted steel: constant metallic in code
            if "normal" in name:
                dst, size = "meshy_container_nor_1k.jpg", 1024
            elif "roughness" in name:
                dst, size = "meshy_container_rough_512.jpg", 512
            else:
                dst, size = "meshy_container_diff_1k.jpg", 1024
            im = Image.open(f).convert("RGB").resize(
                (size, size), Image.LANCZOS)
            if dst.startswith("meshy_container_diff"):
                im = im.point(curve)
            out = os.path.join(ROOT, "assets/textures", dst)
            im.save(out, quality=88)
            print(out, os.path.getsize(out))


main()
