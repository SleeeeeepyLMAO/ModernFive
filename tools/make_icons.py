#!/usr/bin/env python3
"""ModernFive icon pack: original glassy gradient icons with white glyphs.
Writes <bundle id>.png (180x180) into the output folder, plus a contact sheet."""
import math, sys, os
import cairocffi as cairo

S = 180.0
OUT = sys.argv[1]
os.makedirs(OUT, exist_ok=True)

def hexrgb(h):
    h = h.lstrip('#'); return tuple(int(h[i:i+2], 16) / 255 for i in (0, 2, 4))

def rrect(c, x, y, w, h, r):
    c.new_sub_path()
    c.arc(x + w - r, y + r, r, -math.pi / 2, 0)
    c.arc(x + w - r, y + h - r, r, 0, math.pi / 2)
    c.arc(x + r, y + h - r, r, math.pi / 2, math.pi)
    c.arc(x + r, y + r, r, math.pi, 3 * math.pi / 2)
    c.close_path()

def background(c, top, bottom):
    g = cairo.LinearGradient(0, 0, 0, S)
    g.add_color_stop_rgb(0, *hexrgb(top)); g.add_color_stop_rgb(1, *hexrgb(bottom))
    rrect(c, 0, 0, S, S, 40); c.set_source(g); c.fill()
    # glass sheen: soft light from the top-left
    r = cairo.RadialGradient(S * 0.28, S * 0.12, 4, S * 0.28, S * 0.12, S * 0.85)
    r.add_color_stop_rgba(0, 1, 1, 1, 0.38); r.add_color_stop_rgba(1, 1, 1, 1, 0)
    rrect(c, 0, 0, S, S, 40); c.set_source(r); c.fill()
    # darker bottom edge for depth
    d = cairo.LinearGradient(0, S * 0.6, 0, S)
    d.add_color_stop_rgba(0, 0, 0, 0, 0); d.add_color_stop_rgba(1, 0, 0, 0, 0.16)
    rrect(c, 0, 0, S, S, 40); c.set_source(d); c.fill()
    # glass rim
    rrect(c, 2.5, 2.5, S - 5, S - 5, 38); c.set_line_width(3)
    c.set_source_rgba(1, 1, 1, 0.28); c.stroke()

def glyph(c, draw):
    """Draw a glyph twice: soft shadow, then white."""
    c.save(); c.translate(0, 3.5); c.set_source_rgba(0, 0, 0, 0.18); draw(c, True); c.restore()
    c.save(); c.set_source_rgb(1, 1, 1); draw(c, False); c.restore()

# ---------- glyphs (all centred on 90,90) ----------
def g_phone(c, sh):
    # classic handset: a thick quarter-ring with a bulb at each end
    cx, cy, r = 122, 58, 56
    c.set_line_width(22); c.set_line_cap(cairo.LINE_CAP_ROUND)
    c.arc(cx, cy, r, math.radians(100), math.radians(170)); c.stroke()
    for ang in (92, 178):
        a = math.radians(ang)
        px, py = cx + r * math.cos(a), cy + r * math.sin(a)
        c.save(); c.translate(px, py); c.rotate(a)
        rrect(c, -16, -20, 30, 40, 12); c.fill(); c.restore()

def g_bubble(c, sh):
    c.save(); c.translate(90, 86); c.scale(1.18, 1.0)
    c.arc(0, 0, 44, 0, 2 * math.pi); c.fill(); c.restore()
    c.move_to(58, 112); c.curve_to(54, 130, 44, 138, 36, 142); c.curve_to(58, 142, 74, 132, 82, 122); c.close_path(); c.fill()

def g_compass(c, sh):
    c.set_line_width(9); c.arc(90, 90, 52, 0, 2 * math.pi); c.stroke()
    for a in range(0, 360, 45):
        r1, r2 = (38, 46) if a % 90 else (34, 46)
        c.set_line_width(4); c.move_to(90 + r1 * math.cos(math.radians(a)), 90 + r1 * math.sin(math.radians(a)))
        c.line_to(90 + r2 * math.cos(math.radians(a)), 90 + r2 * math.sin(math.radians(a))); c.stroke()
    c.save(); c.translate(90, 90); c.rotate(math.radians(40))
    c.move_to(0, -38); c.line_to(10, 0); c.line_to(-10, 0); c.close_path(); c.fill()
    c.move_to(0, 38); c.line_to(10, 0); c.line_to(-10, 0); c.close_path()
    if not sh: c.set_source_rgba(1, 1, 1, 0.55)
    c.fill(); c.restore()

def g_camera(c, sh):
    rrect(c, 32, 58, 116, 76, 18); c.fill()
    rrect(c, 66, 46, 48, 20, 8); c.fill()
    c.set_operator(cairo.OPERATOR_CLEAR) if False else None
    c.save(); c.set_source_rgba(0, 0, 0, 0.0 if sh else 0.22); c.arc(90, 96, 26, 0, 2 * math.pi); c.fill(); c.restore()
    c.set_line_width(7); c.arc(90, 96, 26, 0, 2 * math.pi); c.stroke() if sh else None
    if not sh:
        c.set_source_rgba(1, 1, 1, 1); c.set_line_width(7); c.arc(90, 96, 23, 0, 2 * math.pi); c.stroke()
        c.arc(134, 72, 5, 0, 2 * math.pi); c.fill()

def g_picture(c, sh):
    c.set_line_width(8); rrect(c, 34, 44, 112, 92, 16); c.stroke()
    c.arc(118, 70, 11, 0, 2 * math.pi); c.fill()
    c.move_to(42, 128); c.line_to(76, 86); c.line_to(100, 112); c.line_to(114, 98); c.line_to(140, 128); c.close_path(); c.fill()

def g_gear(c, sh):
    c.save(); c.translate(90, 90)
    teeth = 10
    c.new_path()
    for i in range(teeth * 2):
        a0 = i * math.pi / teeth; r = 54 if i % 2 == 0 else 42
        a1 = (i + 1) * math.pi / teeth
        c.arc(0, 0, r, a0 - 0.06, a1 + 0.06) if i == 0 else c.arc(0, 0, r, a0, a1)
    c.close_path(); c.fill()
    c.set_source_rgba(0, 0, 0, 0.0 if sh else 0.25); c.arc(0, 0, 18, 0, 2 * math.pi); c.fill()
    c.restore()

def g_envelope(c, sh):
    rrect(c, 32, 52, 116, 78, 12); c.fill()
    if not sh:
        c.set_source_rgba(0, 0, 0, 0.18); c.set_line_width(6); c.set_line_join(cairo.LINE_JOIN_ROUND)
        c.move_to(38, 60); c.line_to(90, 98); c.line_to(142, 60); c.stroke()

def g_note(c, sh):
    c.arc(70, 128, 17, 0, 2 * math.pi); c.fill()
    c.arc(124, 116, 17, 0, 2 * math.pi); c.fill()
    c.rectangle(80, 50, 9, 80); c.fill(); c.rectangle(132, 38, 9, 80); c.fill()
    c.move_to(80, 50); c.line_to(141, 38); c.line_to(141, 54); c.line_to(80, 66); c.close_path(); c.fill()

def g_pin(c, sh):
    c.move_to(90, 150); c.curve_to(64, 118, 46, 98, 46, 76)
    c.arc(90, 76, 44, math.pi, 0); c.curve_to(134, 98, 116, 118, 90, 150); c.close_path(); c.fill()
    if not sh: c.set_source_rgba(0, 0, 0, 0.22); c.arc(90, 76, 16, 0, 2 * math.pi); c.fill()

def g_clock(c, sh):
    c.set_line_width(9); c.arc(90, 90, 52, 0, 2 * math.pi); c.stroke()
    c.set_line_cap(cairo.LINE_CAP_ROUND); c.set_line_width(8)
    c.move_to(90, 90); c.line_to(90, 56); c.stroke()
    c.set_line_width(6); c.move_to(90, 90); c.line_to(118, 104); c.stroke()
    c.arc(90, 90, 6, 0, 2 * math.pi); c.fill()

def g_calendar(c, sh):
    rrect(c, 36, 44, 108, 100, 14); c.fill()
    if not sh:
        c.set_source_rgba(0, 0, 0, 0.2); c.rectangle(36, 66, 108, 5); c.fill()
        for r in range(3):
            for col in range(4):
                c.arc(56 + col * 23, 88 + r * 19, 5, 0, 2 * math.pi); c.fill()
    c.set_source_rgb(1, 1, 1) if not sh else None
    rrect(c, 56, 34, 10, 22, 5); c.fill(); rrect(c, 114, 34, 10, 22, 5); c.fill()

def g_notes(c, sh):
    rrect(c, 44, 34, 92, 112, 12); c.fill()
    if not sh:
        c.set_source_rgba(0, 0, 0, 0.18)
        for i in range(4): rrect(c, 58, 60 + i * 20, 64 - (18 if i == 3 else 0), 6, 3); c.fill()

def g_calc(c, sh):
    c.set_line_cap(cairo.LINE_CAP_ROUND); c.set_line_width(11)
    c.move_to(54, 66); c.line_to(84, 66); c.stroke(); c.move_to(69, 51); c.line_to(69, 81); c.stroke()  # +
    c.move_to(98, 66); c.line_to(128, 66); c.stroke()  # -
    c.move_to(57, 103); c.line_to(81, 127); c.stroke(); c.move_to(81, 103); c.line_to(57, 127); c.stroke()  # x
    c.move_to(98, 108); c.line_to(128, 108); c.stroke(); c.move_to(98, 124); c.line_to(128, 124); c.stroke()  # =

def g_weather(c, sh):
    c.arc(72, 72, 24, 0, 2 * math.pi); c.fill()
    c.set_line_width(6); c.set_line_cap(cairo.LINE_CAP_ROUND)
    for a in range(0, 360, 45):
        c.move_to(72 + 32 * math.cos(math.radians(a)), 72 + 32 * math.sin(math.radians(a)))
        c.line_to(72 + 42 * math.cos(math.radians(a)), 72 + 42 * math.sin(math.radians(a))); c.stroke()
    c.arc(84, 118, 20, 0, 2 * math.pi); c.fill(); c.arc(112, 106, 26, 0, 2 * math.pi); c.fill()
    c.arc(138, 122, 16, 0, 2 * math.pi); c.fill(); rrect(c, 66, 118, 88, 22, 11); c.fill()

def g_bag(c, sh):
    c.move_to(46, 70); c.line_to(134, 70); c.line_to(126, 144); c.line_to(54, 144); c.close_path(); c.fill()
    c.set_line_width(8); c.arc(90, 70, 22, math.pi, 0); c.stroke()
    if not sh:
        c.set_source_rgba(0, 0, 0, 0.22); c.set_line_width(7); c.set_line_cap(cairo.LINE_CAP_ROUND)
        c.move_to(90, 88); c.line_to(90, 124); c.stroke()
        c.move_to(76, 110); c.line_to(90, 124); c.line_to(104, 110); c.stroke()

def g_person(c, sh):
    c.arc(90, 70, 24, 0, 2 * math.pi); c.fill()
    c.move_to(44, 142); c.curve_to(48, 110, 68, 100, 90, 100); c.curve_to(112, 100, 132, 110, 136, 142); c.close_path(); c.fill()

def g_checklist(c, sh):
    for i in range(3):
        y = 56 + i * 34
        c.set_line_width(5); c.arc(52, y, 10, 0, 2 * math.pi); c.stroke()
        rrect(c, 72, y - 5, 64 - i * 8, 10, 5); c.fill()
    c.set_line_width(5); c.set_line_cap(cairo.LINE_CAP_ROUND)
    c.move_to(46, 56); c.line_to(51, 61); c.line_to(59, 50); c.stroke()

def g_video(c, sh):
    rrect(c, 30, 58, 84, 64, 16); c.fill()
    c.move_to(120, 80); c.line_to(150, 62); c.line_to(150, 118); c.line_to(120, 100); c.close_path(); c.fill()

def g_box(c, sh):
    c.move_to(90, 36); c.line_to(140, 62); c.line_to(90, 88); c.line_to(40, 62); c.close_path(); c.fill()
    if not sh: c.set_source_rgba(1, 1, 1, 0.82)
    c.move_to(40, 70); c.line_to(86, 94); c.line_to(86, 146); c.line_to(40, 122); c.close_path(); c.fill()
    if not sh: c.set_source_rgba(1, 1, 1, 0.64)
    c.move_to(140, 70); c.line_to(94, 94); c.line_to(94, 146); c.line_to(140, 122); c.close_path(); c.fill()

def g_folder(c, sh):
    rrect(c, 34, 50, 52, 26, 8); c.fill()
    rrect(c, 34, 62, 112, 76, 12); c.fill()
    if not sh: c.set_source_rgba(0, 0, 0, 0.12); c.rectangle(34, 76, 112, 4); c.fill()

def g_heart(c, sh):
    c.move_to(90, 146)
    c.curve_to(40, 112, 30, 86, 38, 66); c.curve_to(46, 44, 78, 40, 90, 66)
    c.curve_to(102, 40, 134, 44, 142, 66); c.curve_to(150, 86, 140, 112, 90, 146); c.close_path(); c.fill()

def g_podcast(c, sh):
    c.set_line_width(8); c.set_line_cap(cairo.LINE_CAP_ROUND)
    c.arc(90, 80, 46, math.radians(150), math.radians(30)); c.stroke()
    c.arc(90, 80, 28, math.radians(150), math.radians(30)); c.stroke()
    c.arc(90, 80, 12, 0, 2 * math.pi); c.fill()
    rrect(c, 83, 96, 14, 48, 7); c.fill()

def g_radar(c, sh):
    c.set_line_width(6)
    for r in (52, 34): c.arc(90, 90, r, 0, 2 * math.pi); c.stroke()
    c.arc(90, 90, 14, 0, 2 * math.pi); c.fill()
    c.move_to(90, 90); c.arc(90, 90, 52, math.radians(-90), math.radians(-30)); c.close_path()
    if not sh: c.set_source_rgba(1, 1, 1, 0.45)
    c.fill()

ICONS = [
    ("com.apple.mobilephone",       "#63E58A", "#16A34A", g_phone),
    ("com.apple.MobileSMS",         "#5CE7C0", "#0E9F80", g_bubble),
    ("com.apple.mobilesafari",      "#62CFFF", "#1F63E0", g_compass),
    ("com.apple.camera",            "#98A3B8", "#353D4D", g_camera),
    ("com.apple.mobileslideshow",   "#FFC27A", "#FF5A7A", g_picture),
    ("com.apple.Preferences",       "#BCC4D1", "#5E6678", g_gear),
    ("com.apple.mobilemail",        "#76B6FF", "#2A62F5", g_envelope),
    ("com.apple.Music",             "#FF7A92", "#DB1F55", g_note),
    ("com.apple.Maps",              "#7FE79B", "#22A9C2", g_pin),
    ("com.apple.mobiletimer",       "#454B63", "#12141C", g_clock),
    ("com.apple.mobilecal",         "#FF936E", "#EE3B35", g_calendar),
    ("com.apple.mobilenotes",       "#FFE385", "#F2A92C", g_notes),
    ("com.apple.calculator",        "#FFAE55", "#EE5F05", g_calc),
    ("com.apple.weather",           "#7CC6FF", "#3451D1", g_weather),
    ("com.apple.AppStore",          "#55B2F8", "#1971C9", g_bag),
    ("com.apple.MobileAddressBook", "#D3D9DF", "#7C858E", g_person),
    ("com.apple.reminders",         "#B8A0FF", "#6741D9", g_checklist),
    ("com.apple.facetime",          "#72DD85", "#2A8138", g_video),
    ("com.saurik.Cydia",            "#EDB277", "#9A4E27", g_box),
    ("com.tigisoftware.Filza",      "#9AAEFF", "#3B5BDB", g_folder),
    ("com.apple.DocumentsApp",      "#6EDCEB", "#0C8599", g_folder),
    ("com.apple.Health",            "#FFB0CA", "#E8578B", g_heart),
    ("com.apple.podcasts",          "#DF82F5", "#9230B0", g_podcast),
    ("com.apple.mobileme.fmip1",    "#93EBA1", "#2B9142", g_radar),
    ("com.apple.findmy",            "#93EBA1", "#2B9142", g_radar),
]

surfaces = []
for bid, top, bottom, fn in ICONS:
    surf = cairo.ImageSurface(cairo.FORMAT_ARGB32, int(S), int(S))
    c = cairo.Context(surf)
    background(c, top, bottom)
    glyph(c, fn)
    surf.write_to_png(os.path.join(OUT, bid + ".png"))
    surfaces.append((bid, surf))

# contact sheet for checking
cols = 5; rows = math.ceil(len(surfaces) / cols); pad = 24
sheet = cairo.ImageSurface(cairo.FORMAT_ARGB32, int(cols * (S + pad) + pad), int(rows * (S + pad) + pad))
sc = cairo.Context(sheet); sc.set_source_rgb(0.12, 0.13, 0.16); sc.paint()
for i, (bid, surf) in enumerate(surfaces):
    x = pad + (i % cols) * (S + pad); y = pad + (i // cols) * (S + pad)
    sc.set_source_surface(surf, x, y); sc.paint()
sheet.write_to_png(sys.argv[2] if len(sys.argv) > 2 else "/tmp/sheet.png")
print(len(surfaces), "icons")
