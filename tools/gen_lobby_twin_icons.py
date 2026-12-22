#!/usr/bin/env python3
"""Lobby-twin icon set (Patrick 2026-12-22: every element, icons
included). Original stroke glyphs matching the reference lobby:
coin, gem, ticket, mail, menu, edit, plus, chevron, chat, mic,
speaker, wrench, refresh, skull, crate, rank-wings, map-pin.
White/orange on transparent, 128 viewBox like the existing set."""
import os
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "assets/ui/icons")
W, O = "#ffffff", "#ff6a1a"

def svg(body):
    return ('<svg xmlns="http://www.w3.org/2000/svg" width="128" height="128" '
            'viewBox="0 0 128 128">\n  ' + body + '\n</svg>\n')

ICONS = {
"coin": f'<circle cx="64" cy="64" r="46" fill="none" stroke="{O}" stroke-width="10"/><circle cx="64" cy="64" r="30" fill="none" stroke="{O}" stroke-width="6"/><path d="M64 44v40M52 54c0-6 24-6 24 2 0 10-24 6-24 14 0 8 24 8 24 0" fill="none" stroke="{W}" stroke-width="7"/>',
"gem": f'<polygon points="34,38 94,38 112,62 64,112 16,62" fill="none" stroke="#9fd8ff" stroke-width="8"/><path d="M16 62h96M34 38l14 24 16-24 16 24 14-24M48 62l16 50 16-50" fill="none" stroke="#9fd8ff" stroke-width="5"/>',
"ticket": f'<path d="M18 44h92v18a12 12 0 0 0 0 24v18H18V86a12 12 0 0 0 0-24z" fill="none" stroke="{W}" stroke-width="8"/><path d="M84 52v44" stroke="{O}" stroke-width="6" stroke-dasharray="8 8"/>',
"mail": f'<rect x="14" y="32" width="100" height="66" fill="none" stroke="{W}" stroke-width="8"/><path d="M16 36l48 38 48-38" fill="none" stroke="{W}" stroke-width="8"/><circle cx="104" cy="30" r="12" fill="{O}"/>',
"menu": f'<path d="M26 34h76M26 64h76M26 94h76" stroke="{W}" stroke-width="10"/><rect x="14" y="26" width="10" height="16" fill="{O}"/><rect x="14" y="56" width="10" height="16" fill="{W}"/><rect x="14" y="86" width="10" height="16" fill="{W}"/>',
"edit": f'<path d="M84 18l26 26L52 102l-34 8 8-34z" fill="none" stroke="{W}" stroke-width="8"/><path d="M72 30l26 26" stroke="{O}" stroke-width="8"/>',
"plus": f'<path d="M64 24v80M24 64h80" stroke="{O}" stroke-width="14"/>',
"chevron": f'<path d="M44 22l44 42-44 42" fill="none" stroke="{O}" stroke-width="13"/>',
"chat": f'<path d="M18 24h92v62H58L34 110v-24H18z" fill="none" stroke="{W}" stroke-width="8"/><path d="M36 46h56M36 66h38" stroke="{W}" stroke-width="7"/>',
"mic": f'<rect x="50" y="14" width="28" height="56" rx="14" fill="none" stroke="{W}" stroke-width="8"/><path d="M32 58a32 32 0 0 0 64 0M64 92v22M44 114h40" fill="none" stroke="{W}" stroke-width="8"/>',
"speaker": f'<polygon points="18,50 44,50 78,24 78,104 44,78 18,78" fill="{W}"/><path d="M92 44a28 28 0 0 1 0 40M104 32a44 44 0 0 1 0 64" fill="none" stroke="{W}" stroke-width="8"/>',
"wrench": f'<path d="M84 16a30 30 0 1 0 28 40L66 102a14 14 0 0 1-20-20l46-46a30 30 0 0 0-8-20z" fill="none" stroke="{W}" stroke-width="8"/>',
"refresh": f'<path d="M104 64a40 40 0 1 1-12-28" fill="none" stroke="{W}" stroke-width="9"/><polygon points="96,12 112,44 78,40" fill="{O}"/>',
"skull": f'<path d="M34 96V58a30 30 0 1 1 60 0v38H82v16H46V96z" fill="none" stroke="{W}" stroke-width="8"/><circle cx="50" cy="66" r="8" fill="{O}"/><circle cx="78" cy="66" r="8" fill="{O}"/><path d="M64 78l-6 12h12z" fill="{W}"/>',
"crate": f'<rect x="20" y="34" width="88" height="74" fill="none" stroke="{O}" stroke-width="8"/><path d="M20 58h88M64 34v74M20 34l44 24 44-24" fill="none" stroke="{O}" stroke-width="6"/>',
"rank-wings": f'<polygon points="64,14 78,40 64,34 50,40" fill="{O}"/><path d="M58 44L14 30l10 22-14 2 34 18zM70 44l44-14-10 22 14 2-34 18z" fill="{W}"/><polygon points="64,52 82,86 64,76 46,86" fill="{O}"/><path d="M40 104h48" stroke="{W}" stroke-width="8"/>',
"map-pin": f'<path d="M64 116S24 76 24 48a40 40 0 1 1 80 0c0 28-40 68-40 68z" fill="none" stroke="{W}" stroke-width="8"/><circle cx="64" cy="48" r="14" fill="{O}"/>',
"check": f'<path d="M22 68l28 28L106 32" fill="none" stroke="{O}" stroke-width="14"/>',
}
for name, body in ICONS.items():
    with open(os.path.join(OUT, "twin-%s.svg" % name), "w") as f:
        f.write(svg(body))
    print("twin-%s.svg" % name)
