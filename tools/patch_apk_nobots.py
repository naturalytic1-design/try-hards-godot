#!/usr/bin/env python3
"""Patch assets/_cl_ in a Godot Android APK to append --no-bots.

Round 2 Stream B: the export preset option command_line/extra_args is
documented but Godot 4.7.2's PREBUILT export silently drops it — the
exported assets/_cl_ (PackedStringArray: int32 count, then int32 length
+ UTF-8 bytes per string) contains only the 6 default args, and the
running app printed cmdline args=[] user=[] no_bots=false. So the
capture build gets its --no-bots by patching _cl_ directly, then the
APK is zipaligned + re-signed with the debug keystore (same key Godot
uses, so install-over works and the cert is unchanged).

Usage: python3 tools/patch_apk_nobots.py <in.apk> <out.apk>
"""
import struct
import sys
import zipfile

DEFAULTS = ["--xr_mode_regular", "--xr-mode", "off",
            "--fullscreen", "--background_color", "#0a0a0a"]


def encode_cl(args):
    out = struct.pack("<i", len(args))
    for a in args:
        b = a.encode("utf-8")
        out += struct.pack("<i", len(b)) + b
    return out


def decode_cl(data):
    n = struct.unpack_from("<i", data, 0)[0]
    off = 4
    args = []
    for _ in range(n):
        ln = struct.unpack_from("<i", data, off)[0]
        off += 4
        args.append(data[off:off + ln].decode("utf-8"))
        off += ln
    return args


def main():
    src, dst = sys.argv[1], sys.argv[2]
    with zipfile.ZipFile(src, "r") as zin:
        old = zin.read("assets/_cl_")
        args = decode_cl(old)
        print("existing _cl_ args:", args)
        if "--no-bots" in args:
            print("--no-bots already present, no change")
            new_cl = old
        else:
            new_cl = encode_cl(args + ["--no-bots"])
            print("patched _cl_ args:", decode_cl(new_cl))
        infos = {i.filename: i for i in zin.infolist()}
        blobs = {name: zin.read(name) for name in infos}
    blobs["assets/_cl_"] = new_cl
    with zipfile.ZipFile(dst, "w", zipfile.ZIP_DEFLATED) as zout:
        for name, data in blobs.items():
            zout.writestr(infos[name], data)
    print("wrote", dst)


if __name__ == "__main__":
    main()
