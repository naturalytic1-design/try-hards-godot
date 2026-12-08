#!/usr/bin/env python3
"""Fill round 3, case C1: mean frame brightness of a menu screenshot.

Usage: check_round3_brightness.py <png> [threshold]
Prints the mean brightness (0-255) and exits 0 when it is at or above
the threshold (default 40). A near-black first screen (the round-2 F2
void) measures < 25; a good menu shot over the arena is far above 40.
"""
import sys

import numpy as np
from PIL import Image


def main() -> int:
    if len(sys.argv) < 2:
        print("usage: check_round3_brightness.py <png> [threshold]")
        return 2
    threshold = float(sys.argv[2]) if len(sys.argv) > 2 else 40.0
    img = Image.open(sys.argv[1]).convert("L")
    mean = float(np.asarray(img, dtype=np.float64).mean())
    status = "PASS" if mean >= threshold else "FAIL"
    print("C1 brightness: %s mean=%.1f threshold=%.1f file=%s" % (status, mean, threshold, sys.argv[1]))
    return 0 if mean >= threshold else 1


if __name__ == "__main__":
    raise SystemExit(main())
