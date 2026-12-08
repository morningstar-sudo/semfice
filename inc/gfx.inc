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
%define CMD_SIZE       32         ; type, colour, x, y, w, h, 8 spare

%define EV_CLOSE      1
%define EV_EXPOSE     2
%define EV_MOUSEMOVE  3
%define EV_RESIZE     4           ; x=width, y=height
%define EV_KEY        5           ; data=OS key code
%define EV_MOUSEDOWN  6
%define EV_MOUSEUP    7
%define EV_CHAR       8           ; data=UTF-16 unit / codepoint
; Event: type, x, y, data (4 dwords)
%define EV_SIZE       16
%endif
