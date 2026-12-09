# generate ui/icons.inc from a compact drawing description
CMD = dict(SAVE=1, EXPORT=2, UNDO=3, REDO=4, CUT=5, COPY=6, PASTE=7, FIND=8, REPLACE=9, THEME=10, IME=11,
           NEW=17, OPEN=18, SAVEAS=19, LEFT=20, CENTER=21, RIGHT=22, JUSTIFY=23, BULLETS=24, NUMBERS=25,
           SPACING=26, ZOOMIN=27, ZOOMOUT=28, INDENT=29, OUTDENT=30, PAGES=31, SLIDE_NEW=40, SLIDE_DEL=41,
           SLIDE_UP=42, SLIDE_DOWN=43, ADD_TEXT=44, ADD_RECT=45, ADD_ELLIPSE=46, FRONT=47, BACKWARD=48,
           PRESENT=49, SUM=50, FILL=51, ADD_LINE=52, ADD_ARROW=53, ADD_PICTURE=54, ROW_INSERT=55,
           ROW_DELETE=56, COL_INSERT=57, COL_DELETE=58, PAPER=72, MARGINS=73, FONT=74, ADDINS=75, MARK=77, SLIDE_DUP=78, SORT_AZ=79, SORT_ZA=80, PICTURE=81, CANCEL_EDIT=82, ACCEPT_EDIT=83, ADD_ROUND=88, BORDERS=89, FREEZE=91, MERGE=92, WRAP=93, SIZE_UP=94, SIZE_DOWN=95, VTOP=106, VMID=107, VBOT=108, TABLE=109, CELL_SERIF=110, LAYOUT_TITLE=111, LAYOUT_BODY=112, XFIND=114, XREPLACE=115, FILTER=122, UNFILTER=123, PAGENUM=124, HEADER=125, FOOTER=126, CHART_COLUMN=116, CHART_LINE=117, CHART_PIE=118)
L = lambda x0, y0, x1, y1: [(1, x0, y0, x1, y1)]
R = lambda x, y, w, h: [(2, x, y, w, h)]
F = lambda x, y, w, h: R(x, y, w, 1) + R(x, y + h - 1, w, 1) + R(x, y + 1, 1, h - 2) + R(x + w - 1, y + 1, 1, h - 2)
T = lambda x0, y0, x1, y1: [(4, x0, y0, x1, y1)]          # two pixels wide
A = [(3,)]                                                  # accent colour from here
Y = [(5,)]                                                  # marker yellow from here
def P(*pts):
    out = []
    for a, b in zip(pts, pts[1:]):
        out += L(*a, *b)
    return out
ring = lambda cx, cy: P((cx-2, cy-4), (cx+2, cy-4), (cx+4, cy-2), (cx+4, cy+2), (cx+2, cy+4), (cx-2, cy+4),
                        (cx-4, cy+2), (cx-4, cy-2), (cx-2, cy-4))
bars = lambda spec: sum((R(x, y, w, 1) for x, y, w in spec), [])
plus = lambda x, y: R(x, y + 2, 5, 1) + R(x + 2, y, 1, 5)
page = F(3, 1, 10, 14)
floppy = F(2, 2, 12, 12) + R(5, 3, 6, 3) + F(4, 8, 8, 6)
grid = F(1, 3, 11, 11) + R(2, 8, 9, 1) + R(6, 4, 1, 9)
ALONE = {"THEME", "IME", "HEADER", "FOOTER", "PAGENUM", "ROW_INSERT", "ROW_DELETE", "COL_INSERT", "COL_DELETE", "XFIND", "XREPLACE", "SLIDE_NEW", "PASTE", "LAYOUT_TITLE", "LAYOUT_BODY", "CELL_SERIF", "TABLE", "VTOP", "VMID", "VBOT", "SIZE_UP", "SIZE_DOWN", "WRAP", "MERGE", "BORDERS", "ADD_ROUND", "PICTURE", "SORT_AZ", "SORT_ZA", "MARK", "SLIDE_DUP", "CUT", "COPY", "LEFT", "CENTER", "RIGHT", "JUSTIFY", "BULLETS", "NUMBERS", "INDENT", "OUTDENT",
         "ZOOMIN", "ZOOMOUT", "SLIDE_DEL", "SLIDE_UP", "SLIDE_DOWN", "ADD_TEXT", "ADD_RECT", "ADD_ELLIPSE",
         "ADD_LINE", "ADD_ARROW", "ADD_PICTURE", "FRONT", "BACKWARD"}
ICONS = {
    "MARK": T(5, 8, 11, 2) + P((11, 1), (14, 4), (8, 10), (5, 7), (11, 1)) + L(5, 8, 4, 11) + Y + R(1, 12, 14, 4),
    "CANCEL_EDIT": T(3, 3, 12, 12) + T(12, 3, 3, 12),
    "ACCEPT_EDIT": T(2, 8, 6, 12) + T(6, 12, 13, 3),
    "PASTE": F(2, 2, 11, 13) + R(5, 1, 5, 3) + A + F(7, 7, 8, 8),
    "CUT": L(4, 1, 11, 11) + L(11, 1, 4, 11) + A + F(2, 10, 4, 5) + F(10, 10, 4, 5),
    "COPY": F(2, 1, 9, 11) + A + F(6, 5, 9, 10),
    "UNDO": P((6, 2), (2, 6), (6, 10)) + R(2, 6, 9, 1) + P((10, 6), (13, 8), (13, 11), (10, 14)),
    "REDO": P((10, 2), (14, 6), (10, 10)) + R(5, 6, 10, 1) + P((6, 6), (3, 8), (3, 11), (6, 14)),
    "SAVE": floppy,
    "SAVEAS": floppy + A + T(8, 12, 14, 6),
    "NEW": page + A + plus(6, 6),
    "OPEN": P((1, 13), (1, 3), (6, 3), (8, 5), (13, 5), (13, 7)) + A + P((1, 13), (4, 7), (15, 7), (12, 13), (1, 13)),
    "EXPORT": F(2, 1, 9, 14) + A + R(7, 8, 8, 1) + P((12, 5), (15, 8), (12, 11)),
    "FIND": ring(7, 6) + T(10, 9, 14, 13),
    "REPLACE": A + R(2, 4, 10, 1) + P((9, 1), (12, 4), (9, 7)) + R(4, 11, 10, 1) + P((7, 8), (4, 11), (7, 14)),
    "THEME": ring(8, 8) + A + R(8, 5, 3, 7),
    "IME": F(1, 4, 14, 9) + R(3, 6, 2, 1) + R(7, 6, 2, 1) + R(11, 6, 2, 1) + A + R(4, 10, 8, 1),
    "LAYOUT_TITLE": F(1, 2, 14, 12) + A + R(4, 5, 8, 3),
    "LAYOUT_BODY": F(1, 2, 14, 12) + A + R(4, 4, 8, 2) + R(4, 8, 1, 1) + R(6, 8, 6, 1) + R(4, 10, 1, 1) + R(6, 10, 6, 1),
    "CELL_SERIF": R(3, 3, 10, 2) + R(2, 3, 1, 4) + R(13, 3, 1, 4) + A + R(7, 5, 2, 8) + R(5, 12, 6, 1),
    "TABLE": F(1, 2, 14, 12) + R(1, 6, 14, 1) + R(1, 10, 14, 1) + A + R(6, 2, 1, 12) + R(10, 2, 1, 12),
    "VTOP": F(1, 2, 14, 12) + R(4, 4, 8, 1) + A + R(4, 6, 8, 1),
    "VMID": F(1, 2, 14, 12) + R(4, 6, 8, 1) + A + R(4, 8, 8, 1),
    "VBOT": F(1, 2, 14, 12) + R(4, 9, 8, 1) + A + R(4, 11, 8, 1),
    "LEFT": bars([(1, 3, 14), (1, 6, 9), (1, 9, 14), (1, 12, 9)]),
    "CENTER": bars([(1, 3, 14), (4, 6, 8), (1, 9, 14), (4, 12, 8)]),
    "RIGHT": bars([(1, 3, 14), (6, 6, 9), (1, 9, 14), (6, 12, 9)]),
    "JUSTIFY": bars([(1, 3, 14), (1, 6, 14), (1, 9, 14), (1, 12, 14)]),
    "BULLETS": bars([(6, 3, 9), (6, 8, 9), (6, 13, 9)]) + A + R(1, 2, 3, 3) + R(1, 7, 3, 3) + R(1, 12, 3, 3),
    "NUMBERS": bars([(6, 3, 9), (6, 8, 9), (6, 13, 9)]) + A + R(2, 1, 1, 5) + R(1, 7, 3, 1) + R(3, 8, 1, 1)
               + R(1, 9, 3, 1) + R(1, 10, 1, 1) + R(1, 11, 3, 1),
    "INDENT": bars([(1, 2, 14), (8, 6, 7), (8, 9, 7), (1, 13, 14)]) + A + R(1, 8, 4, 1) + P((3, 5), (6, 8), (3, 11)),
    "OUTDENT": bars([(1, 2, 14), (8, 6, 7), (8, 9, 7), (1, 13, 14)]) + A + R(2, 8, 4, 1) + P((4, 5), (1, 8), (4, 11)),
    "SPACING": bars([(7, 3, 8), (7, 8, 8), (7, 13, 8)]) + A + R(3, 3, 1, 11) + P((1, 4), (3, 2), (5, 4)) + P((1, 12), (3, 14), (5, 12)),
    "ZOOMIN": ring(7, 6) + T(10, 9, 14, 13) + A + plus(5, 4),
    "ZOOMOUT": ring(7, 6) + T(10, 9, 14, 13) + A + R(5, 6, 5, 1),
    "PAGES": F(1, 2, 7, 11) + F(9, 2, 6, 11),
    "PAPER": page + A + bars([(5, 5, 6), (5, 8, 6), (5, 11, 6)]),
    "MARGINS": page + A + R(5, 2, 1, 12) + R(10, 2, 1, 12),
    "FONT": P((2, 14), (7, 1), (12, 14)) + R(5, 9, 5, 1),
    "ADDINS": F(1, 6, 6, 6) + F(8, 6, 6, 6) + F(8, 0, 6, 6) + A + plus(1, 0),
    "SLIDE_NEW": F(1, 3, 12, 9) + A + R(10, 12, 5, 1) + R(12, 10, 1, 5),
    "SLIDE_DUP": F(1, 1, 11, 8) + A + F(4, 6, 11, 8),
    "SLIDE_DEL": F(1, 3, 12, 9) + A + L(9, 9, 15, 15) + L(15, 9, 9, 15),
    "SLIDE_UP": R(8, 3, 1, 12) + P((3, 7), (8, 2), (13, 7)),
    "SLIDE_DOWN": R(8, 1, 1, 12) + P((3, 9), (8, 14), (13, 9)),
    "ADD_TEXT": F(1, 2, 14, 12) + A + R(4, 5, 8, 1) + R(7, 6, 2, 6),
    "SIZE_UP": R(3, 4, 2, 9) + R(8, 4, 2, 9) + R(3, 4, 7, 2) + R(3, 8, 7, 2) + A + R(12, 3, 1, 5) + R(10, 5, 5, 1),
    "SIZE_DOWN": R(3, 4, 2, 9) + R(8, 4, 2, 9) + R(3, 4, 7, 2) + R(3, 8, 7, 2) + A + R(10, 5, 5, 1),
    "WRAP": R(2, 3, 12, 1) + R(2, 7, 9, 1) + A + R(11, 7, 1, 4) + R(2, 11, 10, 1),
    "MERGE": F(1, 3, 14, 10) + R(3, 7, 4, 2) + R(9, 7, 4, 2) + A,
    "FREEZE": F(1, 2, 14, 12) + R(5, 2, 2, 12) + R(1, 6, 14, 2) + A + R(1, 2, 14, 2),
    "BORDERS": F(1, 2, 14, 12) + R(8, 3, 1, 10) + R(2, 7, 12, 1),
    "ADD_RECT": F(1, 3, 14, 10),
    "ADD_ROUND": R(4, 3, 8, 1) + R(4, 12, 8, 1) + R(1, 6, 1, 4) + R(14, 6, 1, 4) + L(2, 6, 4, 3) + L(13, 6, 11, 3) + L(2, 10, 4, 13) + L(13, 10, 11, 13),
    "ADD_ELLIPSE": P((5, 3), (11, 3), (14, 6), (14, 10), (11, 13), (5, 13), (2, 10), (2, 6), (5, 3)),
    "ADD_LINE": T(2, 13, 13, 2),
    "ADD_ARROW": L(2, 13, 13, 2) + P((7, 2), (13, 2), (13, 8)),
    "PICTURE": F(1, 2, 14, 12) + A + P((3, 12), (7, 7), (9, 10), (11, 8), (13, 12)) + R(10, 4, 2, 2),
    "ADD_PICTURE": F(1, 2, 14, 12) + A + P((3, 12), (7, 7), (9, 10), (11, 8), (13, 12)) + R(10, 4, 2, 2),
    "FRONT": F(1, 1, 9, 9) + A + R(6, 6, 9, 9),
    "BACKWARD": R(1, 1, 9, 9) + A + F(6, 6, 9, 9),
    "PRESENT": F(1, 1, 14, 11) + R(7, 12, 2, 3) + A + P((6, 3), (11, 6), (6, 9), (6, 3)),
    "SORT_AZ": P((1, 6), (3, 1), (6, 6)) + R(2, 4, 3, 1) + R(1, 9, 6, 1) + L(6, 9, 1, 14) + R(1, 14, 6, 1)
               + A + R(11, 2, 1, 12) + P((8, 11), (11, 14), (14, 11)),
    "SORT_ZA": R(1, 1, 6, 1) + L(6, 1, 1, 6) + R(1, 6, 6, 1) + P((1, 14), (3, 9), (6, 14)) + R(2, 12, 3, 1)
               + A + R(11, 2, 1, 12) + P((8, 11), (11, 14), (14, 11)),
    "SUM": P((12, 4), (12, 2), (3, 2), (8, 8), (3, 14), (12, 14), (12, 12)),
    "FILL": F(2, 1, 12, 5) + A + R(8, 7, 1, 8) + P((4, 11), (8, 15), (12, 11)),
    "ROW_INSERT": grid + A + plus(11, 11),
    "ROW_DELETE": grid + A + R(11, 13, 5, 1),
    "COL_INSERT": grid + A + plus(11, 0),
    "COL_DELETE": grid + A + R(11, 2, 5, 1),
}
ICONS["CHART_COLUMN"] = R(1, 14, 14, 1) + R(2, 8, 3, 6) + A + R(6, 4, 3, 10) + R(10, 10, 3, 4)
ICONS["CHART_PIE"] = ring(8, 8) + L(8, 8, 8, 3) + A + L(8, 8, 13, 10)
ICONS["CHART_LINE"] = R(1, 14, 14, 1) + R(1, 1, 1, 14) + A + P((3, 11), (6, 6), (9, 9), (13, 3))
ICONS["HEADER"] = page + A + R(5, 3, 6, 2)
ICONS["FOOTER"] = page + A + R(5, 11, 6, 2)
ICONS["PAGENUM"] = page + R(5, 4, 6, 1) + R(5, 6, 6, 1) + A + R(6, 11, 4, 2)
ICONS["FILTER"] = P((1, 2), (14, 2), (9, 8), (9, 14), (6, 12), (6, 8), (1, 2))
ICONS["UNFILTER"] = P((1, 2), (14, 2), (9, 8), (9, 14), (6, 12), (6, 8), (1, 2)) + A + L(2, 14, 14, 3)
ICONS["XFIND"] = ICONS["FIND"]
ICONS["XREPLACE"] = ICONS["REPLACE"]
out = ["; Ribbon icons on a 16 x 16 grid. Generated by build/gen_icons.py: do not edit.",
       "; flags byte (1: no label beside it), then operations: 0 end, 1 line,",
       "; 2 rectangle, 3 accent colour from here, 4 line two pixels wide, 5 yellow.", "",
       "icons:", "  db 0                            ; offset 0 means no icon"]
for name, ops in ICONS.items():
    data = [1 if name in ALONE else 0]
    for op in ops:
        data += list(op)
    data.append(0)
    assert all(0 <= v <= 255 for v in data), name
    out.append("ic_%s:" % name.lower())
    for i in range(0, len(data), 20):
        out.append("  db " + ", ".join(map(str, data[i:i + 20])))
by_cmd = {CMD[n]: n.lower() for n in ICONS}
out += ["", "%define ICON_COMMANDS " + str(max(CMD.values()) + 1), "icon_of:                          ; by command"]
for c in range(max(CMD.values()) + 1):
    out.append("  dw " + ("ic_%s - icons" % by_cmd[c] if c in by_cmd else "0"))
open("ui/icons.inc", "w", encoding="utf-8", newline="\n").write("\n".join(out) + "\n")
