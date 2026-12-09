%ifndef GFX_INC
%define GFX_INC
; Surface: 32-bit BGRX pixels (0x00RRGGBB as a dword), top-down
%define SF_PIXELS  0
%define SF_W       8
%define SF_H       12
%define SF_STRIDE  16             ; in pixels
%define SF_SIZE    24

%define CMD_RECT       1          ; colour is 0xAARRGGBB
%define CMD_CLIP_PUSH  2
%define CMD_CLIP_POP   3
%define CMD_TEXT       4          ; x, y=baseline, length, size, pointer
%define CMD_ELLIPSE    5          ; like CMD_RECT
%define CMD_LINE       6          ; x0 y0 x1 y1 at +8, width at +24
%define CMD_CURVE      8          ; width at +8, flattened points at +24
%define CMD_ROUND      9          ; x y w h at +8, corner radius at +24
%define CMD_IMAGE      7          ; x y w h at +8, image {pixels, w, h} at +24
%define CMD_SIZE       32         ; type, colour, x, y, w, h, 8 spare

%define EV_CLOSE      1
%define EV_EXPOSE     2
%define EV_MOUSEMOVE  3
%define EV_RESIZE     4           ; x=width, y=height
%define EV_KEY        5           ; data=OS key code
%define EV_MOUSEDOWN  6
%define EV_MOUSEUP    7
%define EV_CHAR       8           ; data=codepoint
%define EV_WHEEL      9           ; y=notches, positive away from the user
%define EV_TIMER      10          ; see win_set_timer
%define BLINK_MS      530
; Event: type, x, y, data (4 dwords)
%define EV_SIZE       16
%endif

%ifndef KEYS_INC
%define KEYS_INC
; EV_KEY: data = one of these or 'A'..'Z' (with MOD_CTRL), x = modifiers
%define K_LEFT    0x101
%define K_RIGHT   0x102
%define K_UP      0x103
%define K_DOWN    0x104
%define K_HOME    0x105
%define K_END     0x106
%define K_DELETE  0x107
%define K_BACK    0x108
%define K_ENTER   0x109
%define K_ESCAPE  0x10A
%define K_PGUP    0x10B
%define K_PGDN    0x10C
%define K_F5      0x10D
%define MOD_CTRL  1
%define MOD_SHIFT 2
%endif
