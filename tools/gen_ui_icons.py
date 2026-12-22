#!/usr/bin/env python3
"""Try Hards flagship icon set generator (2026-12-22).
Design language "CUT PLATE": white silhouette, ONE hot-orange diagonal
wedge/cut per icon, chamfered angular plates, chunky shapes that read
at 48px, 128x128 viewBox everywhere. Original shapes drawn in code;
reference sheet: ~/workspace/ui-icons-dec22/refs/.
Run: python3 gen_icons.py <outdir>   (writes <name>.svg per icon)
"""
import math, os, sys

W = "#ffffff"; O = "#ff4d00"
def P(pts, fill=W, extra=""):
    s = " ".join(f"{x:.1f},{y:.1f}" for x, y in pts)
    return f'<polygon points="{s}" fill="{fill}" {extra}/>'
def R(x, y, w, h, fill=W, rx=0, extra=""):
    return f'<rect x="{x:.1f}" y="{y:.1f}" width="{w:.1f}" height="{h:.1f}" rx="{rx}" fill="{fill}" {extra}/>'
def C(cx, cy, r, fill=W, extra=""):
    return f'<circle cx="{cx}" cy="{cy}" r="{r}" fill="{fill}" {extra}/>'
def ring(cx, cy, r, sw, fill=W):
    return f'<circle cx="{cx}" cy="{cy}" r="{r}" fill="none" stroke="{fill}" stroke-width="{sw}"/>'
def arc(cx, cy, r, a1, a2, sw, col=W):
    x1, y1 = cx + r*math.cos(math.radians(a1)), cy + r*math.sin(math.radians(a1))
    x2, y2 = cx + r*math.cos(math.radians(a2)), cy + r*math.sin(math.radians(a2))
    large = 1 if (a2-a1) % 360 > 180 else 0
    return (f'<path d="M{x1:.1f} {y1:.1f} A{r} {r} 0 {large} 1 {x2:.1f} {y2:.1f}" '
            f'fill="none" stroke="{col}" stroke-width="{sw}"/>')
def limb(x1, y1, x2, y2, w1, w2=None, fill=W):
    w2 = w1*0.72 if w2 is None else w2
    dx, dy = x2-x1, y2-y1; L = max(math.hypot(dx, dy), 0.01)
    nx, ny = -dy/L, dx/L
    return P([(x1+nx*w1/2, y1+ny*w1/2), (x2+nx*w2/2, y2+ny*w2/2),
              (x2-nx*w2/2, y2-ny*w2/2), (x1-nx*w1/2, y1-ny*w1/2)], fill)
def chev(cx, cy, w, h, t, fill=W, flip=False):
    s = -1 if flip else 1
    t = min(t, h*0.44)
    return P([(cx-w/2, cy+s*h/2), (cx, cy-s*h/2), (cx+w/2, cy+s*h/2),
              (cx+w/2, cy+s*(h/2-t)), (cx, cy-s*(h/2-t)), (cx-w/2, cy+s*(h/2-t))], fill)
def diamond(cx, cy, w, h, fill=W):
    return P([(cx, cy-h/2), (cx+w/2, cy), (cx, cy+h/2), (cx-w/2, cy)], fill)
def plate(x, y, w, h, cut=14, fill=W):
    return P([(x+cut, y), (x+w, y), (x+w, y+h-cut), (x+w-cut, y+h), (x, y+h), (x, y+cut)], fill)
def plate_o(x, y, w, h, cut=14, col=W, sw=8):
    pts=[(x+cut,y),(x+w,y),(x+w,y+h-cut),(x+w-cut,y+h),(x,y+h),(x,y+cut)]
    return P(pts, "none", f'stroke="{col}" stroke-width="{sw}"')
def head(cx, cy, r=12):
    # helmet: dome + brim, visor slit left as gap between dome and jaw
    return (f'<path d="M{cx-r} {cy+3} A{r} {r} 0 0 1 {cx+r} {cy+3} L{cx+r} {cy+6} '
            f'L{cx-r} {cy+6} Z" fill="{W}"/>'
            + R(cx-r+2, cy+8, 2*r-4, max(3, r//3), O)
            + P([(cx-r+5, cy+11+r//3), (cx+r-5, cy+11+r//3),
                 (cx+r-8, cy+r+5), (cx-r+8, cy+r+5)]))
def torso(x, y, w, h, lean=0):
    return P([(x, y), (x+w, y+lean), (x+w-4, y+h), (x+5, y+h)])
def wedge(cx, cy, s=16):
    return P([(cx, cy-s/2), (cx+s/2, cy+s/2), (cx-s/2, cy+s/2)], O)

def rifle(x=8, y=52, barrel=34, thick=9, mag="curve", stock="solid", sight="post",
          pump=False, box=False, bipod=False, suppressor=False, grip=True):
    """Side-profile gun glyph, muzzle right. Receiver x+30..x+72."""
    g = []
    if stock == "solid":
        g.append(P([(x, y-2), (x+32, y), (x+32, y+13), (x+10, y+16), (x, y+22)]))
    elif stock == "fold":
        g.append(P([(x+2, y+1), (x+30, y+1), (x+30, y+7), (x+12, y+7), (x+12, y+20), (x+2, y+20)]))
    elif stock == "thumb":
        g.append(P([(x, y-3), (x+34, y), (x+34, y+15), (x+16, y+18), (x+4, y+24), (x, y+14)]))
    g.append(R(x+30, y-3, 44, thick+5))                      # receiver
    bx = x+74
    g.append(R(bx, y+1, barrel, thick-2))                    # barrel
    if suppressor:
        g.append(R(bx+barrel-14, y-1, 16, thick+2)); g.append(R(bx+barrel-6, y-1, 4, thick+2, O))
    else:
        g.append(R(bx+barrel-3, y-3, 5, thick+4))            # muzzle brake
    if pump:
        g.append(R(bx+2, y+thick+2, 24, 8, O))                 # pump grip
        g.append(R(bx, y+thick+3, barrel-4, 4))             # mag tube
    if sight == "post":
        g.append(P([(x+58, y-3), (x+66, y-3), (x+62, y-13)]))
    elif sight == "handle":
        g.append(P([(x+40, y-3), (x+68, y-3), (x+64, y-12), (x+44, y-12)]))
    elif sight == "scope":
        g.append(R(x+38, y-16, 34, 10, rx=4)); g.append(R(x+50, y-8, 6, 6))
        g.append(C(x+72, y-11, 4, O))
    elif sight == "scope_big":
        g.append(R(x+34, y-19, 42, 12, rx=5)); g.append(R(x+48, y-9, 7, 7))
        g.append(R(x+52, y-26, 9, 8)); g.append(C(x+76, y-13, 5, O))
    if mag == "curve":
        g.append(P([(x+52, y+thick+2), (x+64, y+thick+2), (x+60, y+thick+30), (x+47, y+thick+27)]))
        g.append(P([(x+50, y+thick+12), (x+62, y+thick+12), (x+61, y+thick+18), (x+49, y+thick+18)], O))
    elif mag == "straight":
        g.append(P([(x+50, y+thick+2), (x+61, y+thick+2), (x+58, y+thick+28), (x+47, y+thick+25)]))
    elif mag == "box":
        g.append(plate(x+44, y+thick+2, 28, 26, 7))
        g.append(P([(x+44, y+thick+20), (x+58, y+thick+2), (x+66, y+thick+2), (x+52, y+thick+20)], O))
    if grip:
        g.append(P([(x+34, y+thick+2), (x+44, y+thick+2), (x+40, y+thick+22), (x+31, y+thick+19)]))
    if bipod:
        g.append(limb(bx+16, y+thick+4, bx+6, y+thick+30, 6))
        g.append(limb(bx+20, y+thick+4, bx+32, y+thick+30, 6))
    return "".join(g)

ICONS = {}
def icon(name, body, note):
    ICONS[name] = (body, note)

# ---------------- HUD actions ----------------
icon("fire",
     "".join(arc(64, 64, 40, a+14, a+76, 11) for a in (0, 90, 180, 270))
     + diamond(64, 64, 26, 26, O)
     + P([(64, 6), (72, 24), (56, 24)]) + P([(64, 122), (72, 104), (56, 104)])
     + P([(6, 64), (24, 56), (24, 72)]) + P([(122, 64), (104, 56), (104, 72)]),
     "FIRE: broken 4-arc ring, inward wedges, orange diamond core")
icon("ads",
     R(56, 4, 16, 14) + R(60, 18, 8, 8) + ring(64, 68, 42, 10)
     + R(61, 34, 6, 24) + R(61, 78, 6, 24) + R(30, 65, 24, 6) + R(74, 65, 24, 6)
     + C(64, 68, 5, O) + R(104, 60, 16, 16) + R(108, 64, 8, 8, O),
     "ADS: full scope tube, turrets, mil-dot centre (not FIRE ring)")
icon("jump",
     head(60, 26, 12) + torso(46, 42, 30, 34, -6) + wedge(61, 58, 18)
     + limb(50, 48, 28, 22, 11) + limb(74, 44, 96, 18, 11)
     + limb(54, 76, 38, 98, 13) + limb(38, 98, 56, 106, 10)
     + limb(70, 76, 88, 94, 13) + limb(88, 94, 74, 108, 10)
     + chev(64, 118, 44, 14, 7, O),
     "JUMP: armoured figure airborne, arms up, orange ground chevron")
icon("crouch",
     head(84, 40, 12) + torso(58, 50, 30, 36, 8) + wedge(74, 66, 16)
     + limb(82, 60, 106, 66, 10) + R(92, 60, 30, 7) + R(118, 57, 6, 12)
     + limb(64, 84, 44, 100, 14) + limb(44, 100, 44, 114, 11) + R(36, 112, 26, 8)
     + limb(76, 86, 96, 96, 14) + limb(96, 96, 94, 114, 11) + R(86, 112, 28, 8),
     "CROUCH: kneeling operator, rifle levelled right")
icon("slide",
     head(38, 44, 12) + P([(28, 58), (58, 66), (64, 84), (36, 88), (24, 72)])
     + wedge(44, 72, 15)
     + limb(60, 80, 98, 92, 14) + limb(98, 92, 116, 86, 11) + R(110, 76, 10, 20)
     + limb(56, 88, 86, 104, 13) + R(82, 100, 22, 9)
     + limb(34, 66, 14, 84, 10)
     + P([(6, 104), (34, 104), (24, 112), (6, 112)], O)
     + R(10, 116, 108, 6),
     "SLIDE: reclined feet-first, dust wedge, ground slash")
icon("sprint",
     head(88, 24, 12) + torso(62, 36, 30, 38, 10) + wedge(78, 54, 17)
     + limb(68, 48, 44, 66, 11) + limb(86, 50, 104, 38, 11)
     + limb(70, 74, 46, 96, 14) + limb(46, 96, 26, 104, 11)
     + limb(82, 76, 100, 94, 14) + limb(100, 94, 112, 112, 11)
     + P([(4, 44), (36, 44), (28, 52), (4, 52)], O) + R(2, 64, 30, 7) + R(8, 82, 24, 7),
     "SPRINT: forward-lean stride, speed slashes")
icon("knife",
     P([(52, 76), (104, 24), (122, 10), (116, 34), (74, 84)])          # blade
     + P([(66, 70), (104, 32), (108, 36), (72, 76)], O)               # fuller wedge
     + P([(44, 66), (58, 80), (48, 92), (34, 78)])                    # guard
     + limb(40, 82, 14, 108, 15, 13)
     + P([(30, 88), (38, 96), (34, 102), (26, 94)], O)
     + diamond(12, 114, 14, 14),
     "MELEE knife: upswept blade, orange fuller, wrapped grip")
icon("nades",
     P([(40, 52), (88, 52), (96, 70), (96, 104), (84, 118), (44, 118), (32, 104), (32, 70)])
     + R(32, 72, 64, 5, O) + R(32, 92, 64, 5, O)
     + R(58, 52, 12, 66, O)
     + R(50, 36, 28, 16) + limb(76, 40, 92, 66, 9)
     + ring(96, 28, 13, 7, O),
     "GRENADE: segmented body, lever, orange pin ring")
# fix grenade cuts: orange grid reads as accent segmentation (kept)
icon("reload",
     arc(64, 64, 46, -70, 200, 10) + P([(96, 96), (116, 88), (104, 110)], O)
     + P([(52, 34), (78, 40), (70, 96), (44, 90)])
     + R(48, 26, 34, 12, O) + R(52, 52, 20, 5, O) + R(50, 68, 20, 5, O),
     "RELOAD: curved mag inside segmented circular arrow")
icon("swap",
     rifle(x=8, y=24, barrel=26, thick=8, mag="straight", sight="post")
     + P([(20, 84), (84, 84), (84, 98), (70, 98), (64, 118), (42, 114), (48, 98), (20, 98)])
     + R(12, 88, 12, 8, O) + diamond(104, 58, 20, 20, O),
     "SWAP: two opposed rifles, orange exchange diamond")
icon("avatar",
     head(64, 38, 20) + P([(28, 118), (36, 78), (52, 66), (76, 66), (92, 78), (100, 118)])
     + wedge(64, 94, 26) + R(36, 104, 56, 6, O),
     "OPERATOR bust: helmet + plate carrier, orange rank wedge")
icon("gear",
     "".join(P([(58, 6), (70, 6), (74, 26), (54, 26)],
               O if i == 0 else W, f'transform="rotate({i*60} 64 64)"') for i in range(6))
     + ring(64, 64, 34, 15) + diamond(64, 64, 22, 22),
     "SETTINGS: chunky 6-tooth gear, one orange tooth, diamond hub")
icon("loadout",
     rifle(x=6, y=40, barrel=30, thick=9, mag="curve", sight="handle")
     + plate_o(16, 88, 96, 30, 10) + R(28, 99, 40, 8, O) + diamond(92, 103, 16, 16),
     "LOADOUT: rifle over kit plate with orange tag bar")
icon("play",
     plate(18, 18, 92, 92, 20) + P([(38, 38), (78, 64), (38, 90)], O)
     + P([(74, 38), (104, 64), (74, 90)]),
     "DEPLOY: double chevron-play in cut plate")
icon("target",
     P([(64, 8), (120, 64), (64, 120), (8, 64)], W)
     + P([(64, 26), (102, 64), (64, 102), (26, 64)], O)
     + diamond(64, 64, 30, 30) + C(64, 64, 6, O),
     "TARGET: diamond plate bullseye (not concentric circles)")
icon("wifi",
     plate_o(12, 52, 32, 62, 8) + plate_o(84, 52, 32, 62, 8)
     + R(22, 66, 12, 30, O) + R(94, 66, 12, 30, O)
     + chev(64, 44, 44, 20, 9) + chev(64, 24, 62, 22, 9, O)
     + diamond(64, 86, 18, 18),
     "LAN: two handsets linked, angular signal chevrons")

# ---------------- weapon classes ----------------
icon("class_ar", '<g transform="translate(0 -22) scale(1 1.45)">' + rifle(y=54, barrel=32, mag="curve", sight="handle") + "</g>",
     "AR: carry handle, curved mag")
icon("class_smg", '<g transform="translate(0 -22) scale(1 1.45)">' + rifle(x=12, y=54, barrel=22, mag="straight", stock="fold", sight="post", suppressor=True) + "</g>",
     "SMG: short, folding stock, suppressor, straight mag")
icon("class_shotgun", '<g transform="translate(0 -18) scale(1 1.4)">' + rifle(y=50, barrel=34, thick=12, mag="none", sight="post", pump=True, grip=True) + "</g>",
     "SHOTGUN: fat barrel, pump + tube, no mag")
icon("class_sniper", '<g transform="translate(0 -16) scale(1 1.3)">' + rifle(x=2, y=56, barrel=44, thick=8, mag="straight", stock="thumb", sight="scope_big", bipod=True) + "</g>",
     "SNIPER: longest barrel, big scope, bipod, thumbhole stock")
icon("class_marksman", '<g transform="translate(0 -20) scale(1 1.4)">' + rifle(x=6, y=54, barrel=36, thick=8, mag="curve", stock="thumb", sight="scope") + "</g>",
     "MARKSMAN: scoped, medium barrel, curved mag, no bipod")
icon("class_lmg", '<g transform="translate(0 -14) scale(1 1.3)">' + rifle(x=4, y=48, barrel=36, thick=10, mag="box", sight="handle", bipod=True) + "</g>",
     "LMG: belt box with orange slash, carry handle, bipod")
icon("class_pistol",
     R(26, 34, 76, 16) + R(94, 38, 14, 10) + R(30, 26, 10, 8)
     + P([(34, 50), (58, 50), (52, 104), (30, 100)])
     + P([(58, 50), (76, 50), (74, 68), (60, 68)]) + R(62, 54, 6, 12, O)
     + R(38, 60, 14, 5, O) + R(36, 74, 14, 5, O),
     "PISTOL: chunky slide, raked grip, trigger guard block")

# ---------------- modes ----------------
icon("mode_ffa",
     "".join(arc(64, 64, 46, a+18, a+72, 9) for a in (0, 90, 180, 270))
     + head(64, 46, 14) + P([(40, 104), (48, 68), (80, 68), (88, 104)]) + wedge(64, 86, 20),
     "FFA: lone operator in broken ring")
icon("mode_tdm",
     plate(8, 30, 44, 68, 12) + plate(76, 30, 44, 68, 12, O)
     + P([(20, 48), (40, 64), (20, 80)], O) + P([(108, 48), (88, 64), (108, 80)], W)
     + diamond(64, 64, 16, 28),
     "TDM: two opposing plates, white vs orange")
icon("mode_hardpoint",
     R(60, 14, 8, 76) + P([(68, 16), (112, 28), (68, 44)], O)
     + P([(64, 84), (116, 104), (64, 120), (12, 104)])
     + P([(64, 94), (92, 104), (64, 112), (36, 104)]),
     "HARDPOINT: flag planted in diamond hill zone")
icon("mode_domination",
     diamond(64, 30, 44, 44, O) + diamond(30, 92, 44, 44) + diamond(98, 92, 44, 44)
     + C(64, 30, 7) + C(30, 92, 7, O) + C(98, 92, 7, O),
     "DOMINATION: three capture diamonds A/B/C")
icon("mode_kill_confirmed",
     P([(44, 30), (92, 30), (104, 42), (104, 96), (92, 110), (44, 110), (32, 96), (32, 42)])
     + C(68, 46, 8, O)
     + P([(46, 78), (60, 92), (92, 58), (100, 66), (60, 106), (38, 86)], O),
     "KILL CONFIRMED: dog tag, orange check")
icon("mode_gun_game",
     R(8, 104, 30, 12) + R(36, 84, 30, 12) + R(64, 64, 30, 12) + R(92, 44, 30, 12, O)
     + rifle(x=22, y=14, barrel=18, thick=7, mag="straight", sight="post"),
     "GUN GAME: ladder steps up to the rifle")
icon("mode_training",
     head(64, 52, 22) + P([(34, 112), (44, 82), (84, 82), (94, 112)])
     + "".join(P([(x, y), (x+dx*26, y), (x+dx*26, y+dy*8), (x+dx*8, y+dy*8),
                   (x+dx*8, y+dy*26), (x, y+dy*26)], O if dx < 0 else W)
               for x, y, dx, dy in [(8, 8, 1, 1), (120, 8, -1, 1), (8, 120, 1, -1), (120, 120, -1, -1)]),
     "TRAINING: bot operator in corner brackets")
icon("mode_lan", ICONS["wifi"][0], "LAN: handsets + signal chevrons")

# ---------------- settings pages ----------------
def slider_row(y, knob_x, col=W):
    return R(14, y, 100, 8) + plate(knob_x, y-9, 22, 26, 6, col)
icon("set_sens",
     ring(38, 38, 24, 8) + C(38, 38, 6, O) + R(35, 6, 6, 14) + R(35, 56, 6, 14)
     + slider_row(92, 66, O) + slider_row(114, 30),
     "SENS: reticle over sliders")
icon("set_gyro",
     f'<g transform="rotate(18 64 64)">{plate(42, 16, 44, 96, 10)}'
     + R(52, 30, 24, 56, O) + C(64, 98, 5) + '</g>'
     + arc(64, 64, 52, 150, 212, 8, O) + P([(20, 88), (38, 84), (28, 102)], O),
     "GYRO: tilted handset, rotation arc")
icon("set_gfx",
     plate_o(10, 22, 108, 84, 14) + P([(20, 98), (52, 50), (74, 76), (88, 58), (108, 98)], O)
     + C(92, 40, 9),
     "GFX: framed peak + sun")
icon("set_controls",
     plate_o(10, 34, 108, 60, 16) + ring(40, 64, 15, 8) + C(40, 64, 6, O)
     + C(88, 52, 7) + C(102, 66, 7, O) + C(88, 80, 7) + C(74, 66, 7),
     "CONTROLS: pad plate, stick + button cluster")
icon("set_profiles",
     plate(26, 32, 84, 84, 12, O) + plate_o(14, 14, 84, 84, 12)
     + head(56, 52, 15) + P([(32, 96), (40, 74), (72, 74), (80, 96)]) + wedge(56, 86, 16),
     "PROFILES: stacked operator cards")
icon("set_hud",
     "".join(P([(x, y), (x+dx*34, y), (x+dx*34, y+dy*9), (x+dx*9, y+dy*9),
                   (x+dx*9, y+dy*34), (x, y+dy*34)])
               for x, y, dx, dy in [(10, 10, 1, 1), (118, 10, -1, 1), (10, 118, 1, -1), (118, 118, -1, -1)])
     + R(34, 52, 60, 9) + R(34, 70, 38, 9, O) + diamond(64, 36, 16, 16),
     "HUD: corner brackets + readout bars")
icon("set_audio",
     P([(16, 50), (40, 50), (66, 26), (66, 102), (40, 78), (16, 78)])
     + R(80, 44, 10, 40) + R(98, 32, 10, 64, O) + R(112, 52, 8, 24),
     "AUDIO: speaker wedge + level bars")
icon("set_log",
     plate_o(28, 12, 72, 104, 12) + R(42, 32, 44, 8) + R(42, 50, 44, 8)
     + R(42, 68, 28, 8, O) + wedge(80, 92, 22),
     "LOG: report plate, orange flag wedge")

# ---------------- status ----------------
icon("armour",
     P([(36, 14), (52, 14), (64, 30), (76, 14), (92, 14), (102, 40), (90, 52),
        (94, 114), (34, 114), (38, 52), (26, 40)])
     + R(40, 58, 48, 7, O) + R(40, 76, 48, 7, O) + wedge(64, 100, 20),
     "ARMOUR: plate carrier, orange centre plate")
def bullet(cx, col=W, h=78):
    return (P([(cx-9, 34), (cx, 12), (cx+9, 34), (cx+9, 44), (cx-9, 44)], col)
            + R(cx-10, 48, 20, h-48, col) + R(cx-12, 48+h-48, 24, 8, col))
icon("ammo", bullet(34) + bullet(64, O) + bullet(94),
     "AMMO: three rounds, centre orange")
def drone(advanced=False):
    g = [limb(64, 64, 30, 30, 10), limb(64, 64, 98, 30, 10),
         limb(64, 64, 30, 98, 10), limb(64, 64, 98, 98, 10)]
    for cx, cy in [(26, 26), (102, 26), (26, 102), (102, 102)]:
        g.append(arc(cx, cy, 15, 200, 340, 7))
        g.append(C(cx, cy, 5))
    g.append(plate(46, 46, 36, 36, 9))
    g.append(C(64, 64, 9, O))
    g.append(P([(64, 64), (112, 88), (96, 116)], O))
    if advanced:
        g.append(arc(64, 64, 58, 20, 80, 7, O))
        g.append(arc(64, 64, 58, 200, 260, 7, O))
    return "".join(g)
icon("uav", drone(), "UAV: quad drone top-down, orange sweep wedge")
icon("uav_advanced", drone(True), "ADV UAV: drone + double sweep arcs")
icon("health",
     plate(24, 14, 80, 100, 16) + P([(56, 34), (72, 34), (72, 56), (94, 56),
                                    (94, 72), (72, 72), (72, 94), (56, 94),
                                    (56, 72), (34, 72), (34, 56), (56, 56)], O),
     "HEALTH: cut plate, orange cross")
icon("xp", chev(64, 32, 68, 34, 18, O) + chev(64, 64, 68, 34, 18) + chev(64, 96, 68, 34, 18),
     "XP: triple chevron stack")

# ---------------- medals (RewardLayer.MEDALS ids) ----------------
def pips(n):
    xs = [64 + (i-(n-1)/2)*26 for i in range(n)]
    return "".join(bullet(int(x), O if i == n-1 else W, 70) for i, x in enumerate(xs)) \
        + chev(64, 108, 76, 24, 12)
for name, n in [("medal_double_kill", 2), ("medal_triple_kill", 3),
                ("medal_quad_kill", 4), ("medal_fury_kill", 5)]:
    icon(name, pips(n), f"{name}: {n} rounds over chevron")
def streak_tier(n):
    return "".join(chev(64, 106-i*22, 78-i*5, 32, 17, O if i == n-1 else W)
                   for i in range(n))
for name, n in [("medal_bloodthirsty", 2), ("medal_merciless", 3),
                ("medal_ruthless", 4), ("medal_relentless", 5), ("medal_brutal", 6)]:
    icon(name, streak_tier(n), f"{name}: {n}-chevron streak stack")
icon("medal_first_blood",
     P([(64, 8), (92, 52), (96, 80), (82, 108), (46, 108), (32, 80), (36, 52)], O)
     + P([(50, 84), (78, 56), (86, 64), (58, 92)]),
     "FIRST BLOOD: orange drop, white slash")
icon("medal_headshot",
     head(64, 54, 30) + P([(34, 116), (44, 92), (84, 92), (94, 116)])
     + ring(64, 52, 40, 7, O) + C(64, 52, 6, O),
     "HEADSHOT: helmet in orange reticle")
icon("medal_nuclear",
     C(64, 64, 11, O)
     + "".join(f'<ellipse cx="64" cy="64" rx="52" ry="20" fill="none" '
               f'stroke="{W}" stroke-width="7" transform="rotate({a} 64 64)"/>'
               for a in (0, 60, 120)),
     "NUCLEAR: atom rings, orange core")
icon("medal_long_shot",
     arc(20, 104, 92, -88, -20, 8, O) + diamond(98, 34, 30, 30)
     + C(98, 34, 5, O) + '<g transform="translate(0 -34) scale(1 1.3)">' + rifle(x=2, y=96, barrel=24, thick=7, mag="straight", sight="scope") + "</g>",
     "LONG SHOT: trajectory arc to distant diamond")
icon("medal_point_blank",
     "".join(P([(64, 64), (64+54*math.cos(math.radians(a+15)), 64+54*math.sin(math.radians(a+15))),
                 (64+24*math.cos(math.radians(a)), 64+24*math.sin(math.radians(a)))],
                O if i % 2 else W) for i, a in enumerate(range(0, 360, 36)))
     + C(64, 64, 13),
     "POINT BLANK: muzzle starburst")
icon("medal_revenge",
     arc(64, 64, 44, -60, 250, 11) + P([(30, 22), (52, 14), (44, 38)], O)
     + head(64, 58, 16) + P([(42, 102), (50, 82), (78, 82), (86, 102)]),
     "REVENGE: return arrow around operator")
icon("medal_comeback",
     P([(14, 104), (52, 104), (44, 118), (14, 118)]) + P([(58, 104), (96, 104), (96, 118), (66, 118)])
     + limb(28, 96, 84, 40, 13, 11, O) + P([(66, 26), (100, 26), (100, 60), (86, 46), (80, 60)]),
     "COMEBACK: rising arrow off broken plate")
icon("medal_buzzkill",
     chev(64, 42, 72, 30, 13) + chev(64, 74, 72, 30, 13)
     + limb(28, 20, 100, 108, 13, 13, O),
     "BUZZKILL: streak chevrons slashed out")
icon("medal_kill_confirmed", ICONS["mode_kill_confirmed"][0],
     "CONFIRMED medal: dog tag check")
icon("medal_tag_denied",
     P([(44, 30), (92, 30), (104, 42), (104, 96), (92, 110), (44, 110), (32, 96), (32, 42)])
     + C(68, 46, 8, O) + limb(44, 62, 92, 98, 12, 12, O),
     "DENIED medal: dog tag slashed")

if __name__ == "__main__":
    out = sys.argv[1] if len(sys.argv) > 1 else "."
    os.makedirs(out, exist_ok=True)
    for name, (body, note) in sorted(ICONS.items()):
        svg = (f'<svg xmlns="http://www.w3.org/2000/svg" width="128" height="128" '
               f'viewBox="0 0 128 128">\n  <!-- {note}. Original cut-plate set, '
               f'Try Hards 2026-12-22. -->\n  {body}\n</svg>\n')
        with open(os.path.join(out, name + ".svg"), "w") as f:
            f.write(svg)
    print(f"{len(ICONS)} icons -> {out}")
