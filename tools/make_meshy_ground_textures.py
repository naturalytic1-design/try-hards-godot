## Detail-layer maps from Patrick's Meshy ground tile.
##
## Source zip supplied 2026-12-22: dark worn asphalt slab with
## painted lines (33,716 tris). The slab itself does not tile
## (lines hit the edges), so instead of replacing the ground we
## crop the line-free centre of the top face (top-left quadrant
## of the UV atlas) and mirror-tile it into the ground material's
## detail layer -- finer aggregate grain than the previous
## self-mix, zero extra draws.
## Output: assets/textures/meshy_ground_detail_{diff,nor}_512.jpg
##
## Run: python3 tools/make_meshy_ground_textures.py <zip>
import glob
import os
import sys
import tempfile
import zipfile

from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
# Line-free centre of the top face in the 2048 atlas.
CROP = (220, 180, 700, 660)


def mirror_tile(im, size=512):
    half = im.resize((size // 2, size // 2), Image.LANCZOS)
    out = Image.new("RGB", (size, size))
    out.paste(half, (0, 0))
    out.paste(half.transpose(Image.FLIP_LEFT_RIGHT), (size // 2, 0))
    out.paste(half.transpose(Image.FLIP_TOP_BOTTOM), (0, size // 2))
    out.paste(half.transpose(Image.ROTATE_180), (size // 2, size // 2))
    return out


def main():
    with tempfile.TemporaryDirectory() as tmp:
        with zipfile.ZipFile(sys.argv[1]) as z:
            z.extractall(tmp)
        for f in glob.glob(os.path.join(tmp, "**", "*.png"),
                           recursive=True):
            name = os.path.basename(f)
            if "normal" in name:
                dst = "meshy_ground_detail_nor_512.jpg"
            elif "roughness" in name or "metallic" in name:
                continue
            else:
                dst = "meshy_ground_detail_diff_512.jpg"
            im = Image.open(f).convert("RGB").crop(CROP)
            out = os.path.join(ROOT, "assets/textures", dst)
            mirror_tile(im).save(out, quality=88)
            print(out, os.path.getsize(out))


main()
