%ifndef FONT_INC
%define FONT_INC
; Font
%define F_DATA      0
%define F_LEN       8
%define F_GLYF      16            ; pointers into the file
%define F_LOCA      24
%define F_HMTX      32
%define F_CMAP      40            ; chosen subtable
%define F_GLYFLEN   48
%define F_NGLYPHS   52
%define F_NHMETRICS 56
%define F_UPEM      60
%define F_LOCAFMT   64
%define F_CMAPFMT   68
%define F_ASCENT    72            ; font units, positive up
%define F_DESCENT   76            ; negative
%define F_LINEGAP   80
%define F_CMAPLEN   84
; OpenType with CFF outlines (F_CFF = 0 for TrueType)
%define F_CFF       88
%define F_CFFEND    96
%define F_CHARSTRINGS 104
%define F_GSUBRS    112
%define F_LSUBRS    120
%define F_SIZE      128

; Glyph bitmap: header then w*h coverage bytes
%define GB_W        0
%define GB_H        4
%define GB_LEFT     8             ; pen x offset of the first column
%define GB_TOP      12            ; rows above the baseline
%define GB_PIXELS   16
%endif
