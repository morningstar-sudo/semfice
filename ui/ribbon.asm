; Immediate-mode ribbon: one pass both draws and hit-tests, so what is seen is
; exactly what can be clicked.
%include "inc/abi.inc"
%include "inc/ui.inc"
extern cmd_rect
extern cmd_text
extern cmd_line
extern cmd_font_size
extern text_measure
extern g_tokens
extern g_palette
extern g_fills

%define FONT_BUTTON  13
%define FONT_GROUP   11
%define BUTTON_Y     (TAB_H + 6)
%define BUTTON_H     28
%define PAD          11
%define ICON         16
%define QAT_W        24           ; one button of the quick access toolbar

%define R_END     0
%define R_BUTTON  1
%define R_GROUP   2               ; closes a group, label underneath
%define R_SWATCH  3               ; a colour square, command = CMD_COLOR + n
%define SWATCH_W  17

section .rodata
strings:
s_home:    db "Home", 0
s_filetab: db "File", 0
s_bold:    db "B", 0
s_italic:  db "I", 0
s_under:   db "U", 0
s_grow:    db "A+", 0
s_shrink:  db "A-", 0
g_font:    db "Font", 0
s_layout:  db "Layout", 0
s_left:    db "Left", 0
s_center:  db "Center", 0
s_right:   db "Right", 0
s_justify: db "Justify", 0
g_para:    db "Paragraph", 0
s_bullets: db "Bullets", 0
s_numbers: db "Numbers", 0
s_spacing: db "Spacing", 0
s_zoomin:  db "Zoom +", 0
s_zoomout: db "Zoom -", 0
g_list:    db "List", 0
g_colour:  db "Colour", 0
g_zoom:    db "Zoom", 0
s_none:    db 0
s_sum:      db "Sum", 0
s_sort_az:  db "Sort A-Z", 0
s_sort_za:  db "Sort Z-A", 0
g_sort:     db "Sort", 0
s_line:     db "Line", 0
s_bold_cell:   db "Bold", 0
s_italic_cell: db "Italic", 0
s_addrow:   db "Insert row", 0
s_delrow:   db "Delete row", 0
s_addcol:   db "Insert col", 0
s_delcol:   db "Delete col", 0
g_cells:    db "Cells", 0
s_indent:   db "Indent", 0
s_outdent:  db "Outdent", 0
s_pages:    db "Page view", 0
s_serif:    db "Serif", 0
s_mark:     db "Highlight", 0
s_freeze:   db "Freeze", 0
s_noline:   db "No outline", 0
s_next_font: db "Choose font", 0
s_orient:   db "Portrait / Landscape", 0
g_print:    db "Page", 0
s_insert_tab: db "Insert", 0
s_chart_col: db "Column chart", 0
s_chart_line: db "Line chart", 0
s_chart_pie: db "Pie chart", 0
s_filter:   db "Filter by cell", 0
s_pagenum:  db "Page numbers", 0
s_header_w: db "Header", 0
s_footer_w: db "Footer", 0
s_unfilter: db "Show all rows", 0
g_filter:   db "Rows", 0
s_chart_bigger: db "Larger", 0
s_chart_smaller: db "Smaller", 0
g_chart_size: db "Chosen chart", 0
g_charts:   db "Charts", 0
g_fontfam:  db "Font family", 0
g_background: db "Background", 0
s_layout_title: db "Title", 0
s_layout_body: db "Title + body", 0
g_layouts:  db "Layout", 0
g_family:   db "Font", 0
g_outline:  db "Outline", 0
s_merge:    db "Merge", 0
s_wrap:     db "Wrap text", 0
s_bigger:   db "Larger text", 0
s_smaller:  db "Smaller text", 0
s_vtop:     db "Align top", 0
s_vmid:     db "Align middle", 0
s_vbot:     db "Align bottom", 0
s_cell_serif: db "Serif text", 0
g_panes:    db "Panes", 0
s_sizes:    db "Size", 0
s_borders:  db "Borders", 0
s_picture_w: db "Picture", 0
s_table_w:   db "Table", 0
g_insert_w: db "Insert", 0
s_paper:    db "Paper", 0
s_fontmenu: db "Font", 0
s_addins:   db "Add-ins", 0
s_margins:  db "Margins", 0
g_page:     db "Page", 0
s_general:  db "Gen", 0
s_fixed:    db "0.00", 0
s_commas:   db "#,##0", 0
s_percent:  db "0%", 0
s_currency: db "$", 0
s_date:     db "Date", 0
s_dec_more: db ".0+", 0
s_dec_less: db ".0-", 0
g_number:   db "Number", 0
g_fill:     db "Fill", 0
g_font2:    db "Text", 0
s_format:   db "Format", 0
s_picture:  db "Picture", 0
s_arrow:    db "Arrow", 0
s_fill:     db "Fill down", 0
g_calc:     db "Calculate", 0
s_newslide: db "New", 0
s_duplicate: db "Duplicate", 0
s_delslide: db "Delete", 0
s_up:       db "Up", 0
s_down:     db "Down", 0
s_textbox:  db "Text", 0
s_rect:     db "Rect", 0
s_round:    db "Rounded", 0
s_ellipse:  db "Ellipse", 0
s_front:    db "Front", 0
s_backward: db "Back", 0
s_present:  db "Present", 0
g_slides:   db "Slides", 0
g_insert:   db "Insert", 0
g_order:    db "Order", 0
g_show:     db "Show", 0
s_view:    db "View", 0
s_paste:   db "Paste", 0
s_cut:     db "Cut", 0
s_copy:    db "Copy", 0
s_undo:    db "Undo", 0
s_redo:    db "Redo", 0
s_find:    db "Find", 0
s_replace: db "Replace", 0
s_save:    db "Save", 0
s_new:     db "New", 0
s_open:    db "Open", 0
s_saveas:  db "Save as", 0
s_export:  db "Export PDF", 0
s_theme:   db "Light / Dark", 0
s_ime:     db "Input method", 0
g_clip:    db "Clipboard", 0
g_search:  db "Search", 0
g_file:    db "File", 0
g_look:    db "Appearance", 0
g_typing:  db "Typing", 0

%macro ITEM 3                     ; type, command, label (offset: no relocation)
  db %1, %2
  dw %3 - strings
%endmacro

%include "ui/icons.inc"

quick: db CMD_SAVE, CMD_UNDO, CMD_REDO
quick_names: dw s_save - strings, s_undo - strings, s_redo - strings

tabs:
  dw s_home - strings, s_filetab - strings, s_view - strings, s_layout - strings
%define TAB_COUNT 4
slide_tabs:                       ; the presentation's fourth tab
  dw s_home - strings, s_filetab - strings, s_view - strings, s_format - strings
sheet_tabs:                       ; the spreadsheet's fourth tab, and a fifth
  dw s_home - strings, s_filetab - strings, s_view - strings, s_format - strings, s_insert_tab - strings
tab_items:
  dw home - items, filetab - items, view - items, layout - items
slide_tab_items:
  dw slide_home - items, deck_file - items, view_slides - items, slide_format - items
sheet_tab_items:
  dw sheet_home - items, deck_file - items, view_sheet - items, sheet_format - items, sheet_insert - items
items:
home:
  ITEM R_BUTTON, CMD_PASTE, s_paste
  ITEM R_BUTTON, CMD_CUT, s_cut
  ITEM R_BUTTON, CMD_COPY, s_copy
  ITEM R_GROUP, 0, g_clip
  ITEM R_BUTTON, CMD_BOLD, s_bold
  ITEM R_BUTTON, CMD_ITALIC, s_italic
  ITEM R_BUTTON, CMD_UNDERLINE, s_under
  ITEM R_BUTTON, CMD_GROW, s_grow
  ITEM R_BUTTON, CMD_SHRINK, s_shrink
  ITEM R_BUTTON, CMD_SIZEMENU, s_sizes
  ITEM R_BUTTON, CMD_MARK, s_mark
  ITEM R_BUTTON, CMD_SERIF, s_serif
  ITEM R_GROUP, 0, g_font
  ITEM R_BUTTON, CMD_FIND, s_find
  ITEM R_BUTTON, CMD_REPLACE, s_replace
  ITEM R_GROUP, 0, g_search
  ITEM R_BUTTON, CMD_PICTURE, s_picture_w
  ITEM R_BUTTON, CMD_TABLE, s_table_w
  ITEM R_GROUP, 0, g_insert_w
  ITEM R_END, 0, s_home
filetab:                          ; the File tab is the backstage panel
  ITEM R_END, 0, s_filetab
sheet_home:
  ITEM R_BUTTON, CMD_PASTE, s_paste
  ITEM R_BUTTON, CMD_CUT, s_cut
  ITEM R_BUTTON, CMD_COPY, s_copy
  ITEM R_GROUP, 0, g_clip
  ITEM R_BUTTON, CMD_SUM, s_sum
  ITEM R_BUTTON, CMD_FILL, s_fill
  ITEM R_GROUP, 0, g_calc
  ITEM R_BUTTON, CMD_SORT_AZ, s_sort_az
  ITEM R_BUTTON, CMD_SORT_ZA, s_sort_za
  ITEM R_GROUP, 0, g_sort
  ITEM R_BUTTON, CMD_ROW_INSERT, s_addrow
  ITEM R_BUTTON, CMD_ROW_DELETE, s_delrow
  ITEM R_BUTTON, CMD_COL_INSERT, s_addcol
  ITEM R_BUTTON, CMD_COL_DELETE, s_delcol
  ITEM R_BUTTON, CMD_MERGE, s_merge
  ITEM R_BUTTON, CMD_WRAP, s_wrap
  ITEM R_BUTTON, CMD_SIZE_UP, s_bigger
  ITEM R_BUTTON, CMD_SIZE_DOWN, s_smaller
  ITEM R_BUTTON, CMD_VTOP, s_vtop
  ITEM R_BUTTON, CMD_VMID, s_vmid
  ITEM R_BUTTON, CMD_VBOT, s_vbot
  ITEM R_BUTTON, CMD_CELL_SERIF, s_cell_serif
  ITEM R_BUTTON, CMD_XFIND, s_find
  ITEM R_BUTTON, CMD_XREPLACE, s_replace
  ITEM R_GROUP, 0, g_cells
  ITEM R_END, 0, s_home
sheet_format:
  ITEM R_BUTTON, CMD_BOLD, s_bold_cell
  ITEM R_BUTTON, CMD_ITALIC, s_italic_cell
  ITEM R_BUTTON, CMD_UNDERLINE, s_under
  ITEM R_BUTTON, CMD_BORDERS, s_borders
  ITEM R_BUTTON, CMD_LEFT, s_left
  ITEM R_BUTTON, CMD_CENTER, s_center
  ITEM R_BUTTON, CMD_RIGHT, s_right
  ITEM R_GROUP, 0, g_font2
  ITEM R_BUTTON, CMD_FMT, s_general
  ITEM R_BUTTON, CMD_FMT + 1, s_fixed
  ITEM R_BUTTON, CMD_FMT + 2, s_commas
  ITEM R_BUTTON, CMD_FMT + 3, s_percent
  ITEM R_BUTTON, CMD_CURRENCY, s_currency
  ITEM R_BUTTON, CMD_DATE_FMT, s_date
  ITEM R_BUTTON, CMD_DEC_MORE, s_dec_more
  ITEM R_BUTTON, CMD_DEC_LESS, s_dec_less
  ITEM R_GROUP, 0, g_number
%assign i 0
%rep 8
  ITEM R_SWATCH, CMD_COLOR + i, s_none
%assign i i + 1
%endrep
  ITEM R_GROUP, 0, g_colour
%assign i 0
%rep 8
  ITEM R_SWATCH, CMD_CELLFILL + i, s_none
%assign i i + 1
%endrep
  ITEM R_GROUP, 0, g_fill
  ITEM R_END, 0, s_format
slide_home:
  ITEM R_BUTTON, CMD_PASTE, s_paste
  ITEM R_BUTTON, CMD_CUT, s_cut
  ITEM R_BUTTON, CMD_COPY, s_copy
  ITEM R_GROUP, 0, g_clip
  ITEM R_BUTTON, CMD_SLIDE_NEW, s_newslide
  ITEM R_BUTTON, CMD_SLIDE_DUP, s_duplicate
  ITEM R_BUTTON, CMD_SLIDE_DEL, s_delslide
  ITEM R_BUTTON, CMD_SLIDE_UP, s_up
  ITEM R_BUTTON, CMD_SLIDE_DOWN, s_down
  ITEM R_GROUP, 0, g_slides
  ITEM R_BUTTON, CMD_LAYOUT_TITLE, s_layout_title
  ITEM R_BUTTON, CMD_LAYOUT_BODY, s_layout_body
  ITEM R_GROUP, 0, g_layouts
  ITEM R_BUTTON, CMD_ADD_TEXT, s_textbox
  ITEM R_BUTTON, CMD_ADD_RECT, s_rect
  ITEM R_BUTTON, CMD_ADD_ROUND, s_round
  ITEM R_BUTTON, CMD_ADD_ELLIPSE, s_ellipse
  ITEM R_BUTTON, CMD_ADD_LINE, s_line
  ITEM R_BUTTON, CMD_ADD_ARROW, s_arrow
  ITEM R_BUTTON, CMD_ADD_PICTURE, s_picture
  ITEM R_GROUP, 0, g_insert
  ITEM R_BUTTON, CMD_FRONT, s_front
  ITEM R_BUTTON, CMD_BACKWARD, s_backward
  ITEM R_GROUP, 0, g_order
%assign i 0
%rep 8
  ITEM R_SWATCH, CMD_COLOR + i, s_none
%assign i i + 1
%endrep
  ITEM R_GROUP, 0, g_colour
  ITEM R_BUTTON, CMD_PRESENT, s_present
  ITEM R_GROUP, 0, g_show
  ITEM R_END, 0, s_home
deck_file:
  ITEM R_END, 0, s_filetab
slide_format:                     ; the text of the selected shape
  ITEM R_BUTTON, CMD_BOLD, s_bold
  ITEM R_BUTTON, CMD_ITALIC, s_italic
  ITEM R_BUTTON, CMD_UNDERLINE, s_under
  ITEM R_BUTTON, CMD_GROW, s_grow
  ITEM R_BUTTON, CMD_SHRINK, s_shrink
  ITEM R_GROUP, 0, g_font
  ITEM R_BUTTON, CMD_LEFT, s_left
  ITEM R_BUTTON, CMD_CENTER, s_center
  ITEM R_BUTTON, CMD_RIGHT, s_right
  ITEM R_BUTTON, CMD_BULLETS, s_bullets
  ITEM R_GROUP, 0, g_para
  ITEM R_BUTTON, CMD_SERIF, s_serif
  ITEM R_GROUP, 0, g_family
  ITEM R_BUTTON, CMD_NOLINE, s_noline
%assign i 0
%rep 8
  ITEM R_SWATCH, CMD_LINECOL + i, s_none
%assign i i + 1
%endrep
  ITEM R_GROUP, 0, g_outline
  ITEM R_END, 0, s_format
sheet_insert:
  ITEM R_BUTTON, CMD_CHART_COLUMN, s_chart_col
  ITEM R_BUTTON, CMD_CHART_LINE, s_chart_line
  ITEM R_BUTTON, CMD_CHART_PIE, s_chart_pie
  ITEM R_GROUP, 0, g_charts
  ITEM R_BUTTON, CMD_CHART_BIGGER, s_chart_bigger
  ITEM R_BUTTON, CMD_CHART_SMALLER, s_chart_smaller
  ITEM R_GROUP, 0, g_chart_size
  ITEM R_BUTTON, CMD_FILTER, s_filter
  ITEM R_BUTTON, CMD_UNFILTER, s_unfilter
  ITEM R_GROUP, 0, g_filter
  ITEM R_END, 0, s_insert_tab
view_sheet:
  ITEM R_BUTTON, CMD_FREEZE, s_freeze
  ITEM R_GROUP, 0, g_panes
  ITEM R_BUTTON, CMD_ORIENT, s_orient
  ITEM R_GROUP, 0, g_print
  ITEM R_BUTTON, CMD_NEXT_FONT, s_next_font
  ITEM R_GROUP, 0, g_fontfam
  ITEM R_BUTTON, CMD_THEME, s_theme
  ITEM R_GROUP, 0, g_look
  ITEM R_BUTTON, CMD_IME, s_ime
  ITEM R_GROUP, 0, g_typing
  ITEM R_END, 0, s_view
view_slides:
  ITEM R_BUTTON, CMD_XFIND, s_find
  ITEM R_BUTTON, CMD_XREPLACE, s_replace
  ITEM R_GROUP, 0, g_search
  ITEM R_BUTTON, CMD_NEXT_FONT, s_next_font
  ITEM R_GROUP, 0, g_fontfam
%assign i 0
%rep 8
  ITEM R_SWATCH, CMD_CELLFILL + i, s_none
%assign i i + 1
%endrep
  ITEM R_GROUP, 0, g_background
  ITEM R_BUTTON, CMD_THEME, s_theme
  ITEM R_GROUP, 0, g_look
  ITEM R_BUTTON, CMD_IME, s_ime
  ITEM R_GROUP, 0, g_typing
  ITEM R_END, 0, s_view
layout:
  ITEM R_BUTTON, CMD_LEFT, s_left
  ITEM R_BUTTON, CMD_CENTER, s_center
  ITEM R_BUTTON, CMD_RIGHT, s_right
  ITEM R_BUTTON, CMD_JUSTIFY, s_justify
  ITEM R_GROUP, 0, g_para
  ITEM R_BUTTON, CMD_BULLETS, s_bullets
  ITEM R_BUTTON, CMD_NUMBERS, s_numbers
  ITEM R_BUTTON, CMD_SPACING, s_spacing
  ITEM R_BUTTON, CMD_OUTDENT, s_outdent
  ITEM R_BUTTON, CMD_INDENT, s_indent
  ITEM R_GROUP, 0, g_list
%assign i 0
%rep 8
  ITEM R_SWATCH, CMD_COLOR + i, s_none
%assign i i + 1
%endrep
  ITEM R_GROUP, 0, g_colour
  ITEM R_END, 0, s_layout
view:
  ITEM R_BUTTON, CMD_ZOOMOUT, s_zoomout
  ITEM R_BUTTON, CMD_ZOOMIN, s_zoomin
  ITEM R_BUTTON, CMD_PAGES, s_pages
  ITEM R_GROUP, 0, g_zoom
  ITEM R_BUTTON, CMD_PAPER, s_paper
  ITEM R_BUTTON, CMD_MARGINS, s_margins
  ITEM R_BUTTON, CMD_PAGENUM, s_pagenum
  ITEM R_BUTTON, CMD_HEADER, s_header_w
  ITEM R_BUTTON, CMD_FOOTER, s_footer_w
  ITEM R_BUTTON, CMD_FONT, s_fontmenu
  ITEM R_GROUP, 0, g_page
  ITEM R_BUTTON, CMD_ADDINS, s_addins
  ITEM R_BUTTON, CMD_THEME, s_theme
  ITEM R_GROUP, 0, g_look
  ITEM R_BUTTON, CMD_IME, s_ime
  ITEM R_GROUP, 0, g_typing
  ITEM R_END, 0, s_view

section .bss
active_tab: resd 1
profile:    resd 1                ; 0 word, 1 slides, 2 spreadsheet

section .text

; ui_profile() -> eax=0 word, 1 slides, 2 spreadsheet
LEAF ui_profile
  mov eax, [profile]
  ret

; ui_set_profile(edi=0 word, 1 slides, 2 spreadsheet)
LEAF ui_set_profile
  mov eax, 2
  cmp edi, eax
  cmova edi, eax
  mov [profile], edi
  mov dword [active_tab], 0
  ret

; tab_count() -> eax
LEAF tab_count
  mov eax, TAB_COUNT
  cmp dword [profile], 2
  jne .done
  inc eax                         ; the spreadsheet has an Insert tab
.done:
  ret

; ui_set_tab(edi=tab)
LEAF ui_set_tab
  call tab_count
  cmp edi, eax
  jae .done
  mov [active_tab], edi
.done:
  ret

; ui_tab() -> eax=the tab that is showing
LEAF ui_tab
  mov eax, [active_tab]
  ret

; ui_icon(edi=command) -> rax=its icon (the flags byte; 0 operations if none)
LEAF ui_icon
  lea rax, [icons]
  cmp edi, ICON_COMMANDS
  jae .done
  lea rcx, [icon_of]
  movzx ecx, word [rcx + rdi * 2]
  add rax, rcx
.done:
  ret

; measure(rdi=label, esi=size) -> eax=width, rdx=length
PROC measure
  mov rbx, rdi
  mov r12d, esi
  xor r13d, r13d
.length:
  cmp byte [rbx + r13], 0
  je .known
  inc r13
  jmp .length
.known:
  mov rdi, rbx
  mov rsi, r13
  mov edx, r12d
  call text_measure
  mov rdx, r13
  EPILOG
ENDPROC measure

; frame of ui_ribbon
%define U_CMDS  LOC
%define U_WIDTH LOC + 8
%define U_MX    LOC + 12
%define U_MY    LOC + 16
%define U_HIT   LOC + 20
%define U_X     LOC + 24
%define U_GROUP LOC + 28          ; x where the current group started
%define U_W     LOC + 32
%define U_LABEL LOC + 40
%define U_LEN   LOC + 48
%define U_ICON  LOC + 56          ; icon of the current item, or 0
%define U_TIP   LOC + 64          ; name to show: the pointer is on a bare icon
%define U_TIPX  LOC + 72
%define U_SEG   LOC + 80          ; 4 dwords for cmd_line
%define U_COL   LOC + 96

%macro RECT 5                     ; x, y, w, h, token
  mov rdi, [U_CMDS]
  mov esi, %1
  mov edx, %2
  mov ecx, %3
  mov r8d, %4
  mov r9d, [g_tokens + %5 * 4]
  call cmd_rect
%endmacro
%macro LABEL 3                    ; x, baseline, token
  mov rdi, [U_CMDS]
  mov esi, %1
  mov edx, %2
  mov rcx, [U_LABEL]
  mov r8, [U_LEN]
  mov r9d, [g_tokens + %3 * 4]
  call cmd_text
%endmacro
%macro SIZE 1
  mov rdi, [U_CMDS]
  mov esi, %1
  call cmd_font_size
%endmacro

; inside(edi=x, esi=y, edx=w, ecx=h) -> eax=1 if the pointer is there
; (uses r8d=pointer x, r9d=pointer y)
LEAF inside
  xor eax, eax
  cmp r8d, edi
  jl .no
  add edi, edx
  cmp r8d, edi
  jge .no
  cmp r9d, esi
  jl .no
  add esi, ecx
  cmp r9d, esi
  jge .no
  mov eax, 1
.no:
  ret

; draw_icon(rdi=command buffer, esi=x, edx=y, rcx=operations, r8d=ink)
PROC draw_icon, 32
  mov rbx, rdi
  mov r12d, esi
  mov r13d, edx
  mov r14, rcx
  mov r15d, r8d
.next:
  movzx eax, byte [r14]
  inc r14
  test eax, eax
  jz .done
  cmp eax, 3
  jne .not_accent
  mov r15d, [g_tokens + TK_ACCENT * 4]
  jmp .next
.not_accent:
  cmp eax, 5
  jne .shape
  mov r15d, 0xFFFFC800            ; marker yellow
  jmp .next
.shape:
  movzx ecx, byte [r14]
  add ecx, r12d
  mov [LOC], ecx
  movzx ecx, byte [r14 + 1]
  add ecx, r13d
  mov [LOC + 4], ecx
  movzx ecx, byte [r14 + 2]
  movzx edx, byte [r14 + 3]
  add r14, 4
  cmp eax, 2
  jne .line
  mov rdi, rbx
  mov r8d, edx
  mov esi, [LOC]
  mov edx, [LOC + 4]
  mov r9d, r15d
  call cmd_rect
  jmp .next
.line:
  add ecx, r12d
  add edx, r13d
  mov [LOC + 8], ecx
  mov [LOC + 12], edx
  mov ecx, 1
  cmp eax, 4
  jne .thin
  mov ecx, 2
.thin:
  mov rdi, rbx
  lea rsi, [LOC]
  mov edx, r15d
  call cmd_line
  jmp .next
.done:
  EPILOG
ENDPROC draw_icon

; ui_ribbon(rdi=command buffer or 0, esi=width, edx=pointer x, ecx=pointer y)
;   -> eax=command or UI_TAB_BASE+n under the pointer, 0 if none
PROC ui_ribbon, 112
  mov [U_CMDS], rdi
  mov [U_WIDTH], esi
  mov [U_MX], edx
  mov [U_MY], ecx
  mov dword [U_HIT], 0
  mov qword [U_TIP], 0
  cmp qword [U_CMDS], 0
  je .tabs
  RECT 0, 0, [U_WIDTH], TAB_H, TK_TABS
  RECT 0, TAB_H, [U_WIDTH], RIBBON_H - TAB_H, TK_RIBBON
  RECT 0, RIBBON_H - 1, [U_WIDTH], 1, TK_BORDER
  SIZE FONT_BUTTON

.tabs:
  mov dword [U_X], 8
  xor r12d, r12d                  ; tab
.tab:
  lea rax, [tabs]
  cmp dword [profile], 2
  jne .not_sheet
  lea rax, [sheet_tabs]
  jmp .names
.not_sheet:
  cmp dword [profile], 1
  jne .names
  lea rax, [slide_tabs]
.names:
  movzx eax, word [rax + r12 * 2]
  lea rdi, [strings]
  add rdi, rax
  mov [U_LABEL], rdi
  mov esi, FONT_BUTTON
  call measure
  mov [U_LEN], rdx
  add eax, PAD * 2
  mov [U_W], eax
  mov edi, [U_X]
  xor esi, esi
  mov edx, eax
  mov ecx, TAB_H
  mov r8d, [U_MX]
  mov r9d, [U_MY]
  call inside
  test eax, eax
  jz .tab_draw
  lea eax, [r12 + UI_TAB_BASE]
  mov [U_HIT], eax
.tab_draw:
  cmp qword [U_CMDS], 0
  je .tab_next
  mov ebx, TK_STATUS_INK
  cmp r12d, [active_tab]
  jne .tab_text
  RECT [U_X], 3, [U_W], TAB_H - 3, TK_RIBBON
  mov ebx, TK_RIBBON_INK
.tab_text:
  mov rdi, [U_CMDS]
  mov esi, [U_X]
  add esi, PAD
  mov edx, 18
  mov rcx, [U_LABEL]
  mov r8, [U_LEN]
  lea rax, [g_tokens]
  mov r9d, [rax + rbx * 4]
  call cmd_text
.tab_next:
  mov eax, [U_W]
  add [U_X], eax
  inc r12d
  call tab_count
  cmp r12d, eax
  jb .tab

  ; quick access toolbar at the right end of the tab row
  mov eax, [U_WIDTH]
  sub eax, 3 * QAT_W + 6
  mov [U_X], eax
  xor r12d, r12d
.quick:
  mov edi, [U_X]
  mov esi, 2
  mov edx, QAT_W
  mov ecx, TAB_H - 4
  mov r8d, [U_MX]
  mov r9d, [U_MY]
  call inside
  mov r14d, eax
  test eax, eax
  jz .quick_draw
  lea rcx, [quick]
  movzx eax, byte [rcx + r12]
  mov [U_HIT], eax
.quick_draw:
  cmp qword [U_CMDS], 0
  je .quick_next
  test r14d, r14d
  jz .quick_icon
  RECT [U_X], 2, QAT_W, TAB_H - 4, TK_HOVER
  lea rcx, [quick_names]          ; its name, left of the toolbar
  movzx eax, word [rcx + r12 * 2]
  lea rdi, [strings]
  add rdi, rax
  mov [U_LABEL], rdi
  mov esi, FONT_BUTTON
  call measure
  mov [U_LEN], rdx
  mov ecx, [U_WIDTH]
  sub ecx, 3 * QAT_W + 14
  sub ecx, eax
  mov r15d, ecx
  LABEL r15d, 18, TK_STATUS_INK
.quick_icon:
  lea rcx, [quick]
  movzx eax, byte [rcx + r12]
  lea rcx, [icon_of]
  movzx eax, word [rcx + rax * 2]
  lea rcx, [icons + 1]
  add rcx, rax
  mov r8d, [g_tokens + TK_STATUS_INK * 4]
  test r14d, r14d
  jz .quick_ink
  mov r8d, [g_tokens + TK_RIBBON_INK * 4]
.quick_ink:
  mov rdi, [U_CMDS]
  mov esi, [U_X]
  add esi, (QAT_W - ICON) / 2
  mov edx, 5
  call draw_icon
.quick_next:
  add dword [U_X], QAT_W
  inc r12d
  cmp r12d, 3
  jb .quick

  mov dword [U_X], 8
  mov dword [U_GROUP], 8
  mov eax, [active_tab]
  lea rcx, [tab_items]
  cmp dword [profile], 0
  je .items_of
  lea rcx, [slide_tab_items]
  cmp dword [profile], 1
  je .items_of
  lea rcx, [sheet_tab_items]
.items_of:
  movzx eax, word [rcx + rax * 2]
  lea r13, [items]
  add r13, rax                    ; current record
.item:
  cmp byte [r13], R_END
  je .done
  movzx eax, word [r13 + 2]
  lea rdi, [strings]
  add rdi, rax
  mov [U_LABEL], rdi
  mov esi, FONT_BUTTON
  cmp byte [r13], R_GROUP
  jne .measure
  mov esi, FONT_GROUP
.measure:
  call measure
  mov [U_W], eax
  mov [U_LEN], rdx
  cmp byte [r13], R_GROUP
  je .group
  cmp byte [r13], R_SWATCH
  je .swatch
  mov qword [U_ICON], 0
  movzx ecx, byte [r13 + 1]
  cmp ecx, ICON_COMMANDS
  jae .plain
  lea rdx, [icon_of]
  movzx ecx, word [rdx + rcx * 2]
  test ecx, ecx
  jz .plain
  lea rdx, [icons]
  add rdx, rcx
  mov [U_ICON], rdx
  add eax, ICON + 4 + 12          ; icon, gap, label, margins
  cmp byte [rdx], 0
  je .sized
  mov eax, ICON + 8
  jmp .sized
.plain:
  add eax, PAD * 2
.sized:
  mov [U_W], eax
  mov edi, [U_X]
  mov esi, BUTTON_Y
  mov edx, eax
  mov ecx, BUTTON_H
  mov r8d, [U_MX]
  mov r9d, [U_MY]
  call inside
  mov r14d, eax                   ; hovered
  test eax, eax
  jz .button_draw
  movzx eax, byte [r13 + 1]
  mov [U_HIT], eax
.button_draw:
  cmp qword [U_CMDS], 0
  je .button_next
  test r14d, r14d
  jz .button_text
  RECT [U_X], BUTTON_Y, [U_W], BUTTON_H, TK_HOVER
.button_text:
  SIZE FONT_BUTTON
  mov eax, [U_X]
  add eax, PAD
  mov r15d, eax
  mov rcx, [U_ICON]
  test rcx, rcx
  jz .label
  mov esi, [U_X]
  add esi, 6
  cmp byte [rcx], 0
  je .icon_at
  sub esi, 2
.icon_at:
  inc rcx
  mov rdi, [U_CMDS]
  mov edx, BUTTON_Y + (BUTTON_H - ICON) / 2
  mov r8d, [g_tokens + TK_RIBBON_INK * 4]
  call draw_icon
  mov rcx, [U_ICON]
  cmp byte [rcx], 0
  jne .bare
  mov eax, [U_X]
  add eax, 6 + ICON + 4
  mov r15d, eax
.label:
  cmp byte [r13 + 1], CMD_BOLD    ; B and I look like what they do
  jne .not_bold
  SIZE FONT_BUTTON | (1 << 16)
.not_bold:
  cmp byte [r13 + 1], CMD_ITALIC
  jne .not_italic
  SIZE FONT_BUTTON | (2 << 16)
.not_italic:
  LABEL r15d, BUTTON_Y + 19, TK_RIBBON_INK
  cmp byte [r13 + 1], CMD_UNDERLINE
  jne .button_next
  mov eax, [U_W]
  sub eax, PAD * 2
  mov [U_COL], eax
  RECT r15d, BUTTON_Y + 22, [U_COL], 1, TK_RIBBON_INK
.bare:
  test r14d, r14d
  jz .button_next
  mov rax, [U_LABEL]              ; named after the others are drawn
  mov [U_TIP], rax
  mov eax, [U_X]
  mov [U_TIPX], eax
.button_next:
  mov eax, [U_W]
  add eax, 2
  add [U_X], eax
  add r13, 4
  jmp .item

.swatch:
  mov edi, [U_X]
  mov esi, BUTTON_Y + 5
  mov edx, SWATCH_W
  mov ecx, SWATCH_W
  mov r8d, [U_MX]
  mov r9d, [U_MY]
  call inside
  mov r14d, eax
  test eax, eax
  jz .swatch_draw
  movzx eax, byte [r13 + 1]
  mov [U_HIT], eax
.swatch_draw:
  cmp qword [U_CMDS], 0
  je .swatch_next
  test r14d, r14d
  jz .swatch_fill
  mov eax, [U_X]
  sub eax, 2
  mov r15d, eax
  RECT r15d, BUTTON_Y + 3, SWATCH_W + 4, SWATCH_W + 4, TK_ACCENT
.swatch_fill:
  movzx eax, byte [r13 + 1]
  lea rcx, [g_fills]
  sub eax, CMD_CELLFILL
  js .swatch_low
  cmp eax, CMD_LINECOL - CMD_CELLFILL
  jb .swatch_colour               ; a cell background
  sub eax, CMD_LINECOL - CMD_CELLFILL
  lea rcx, [g_palette]            ; an outline colour
  jmp .swatch_colour
.swatch_low:
  add eax, CMD_CELLFILL - CMD_COLOR
  lea rcx, [g_palette]
.swatch_colour:
  mov r9d, [rcx + rax * 4]
  mov rdi, [U_CMDS]
  mov esi, [U_X]
  mov edx, BUTTON_Y + 5
  mov ecx, SWATCH_W
  mov r8d, SWATCH_W
  call cmd_rect
.swatch_next:
  add dword [U_X], SWATCH_W + 3
  add r13, 4
  jmp .item

.group:
  cmp qword [U_CMDS], 0
  je .group_next
  SIZE FONT_GROUP
  mov eax, [U_X]
  sub eax, [U_GROUP]
  sub eax, [U_W]
  sar eax, 1
  add eax, [U_GROUP]
  mov r15d, eax                   ; centred under the buttons
  LABEL r15d, RIBBON_H - 6, TK_MUTED
  mov eax, [U_X]
  add eax, 6
  mov r15d, eax
  RECT r15d, BUTTON_Y, 1, RIBBON_H - BUTTON_Y - 6, TK_BORDER
.group_next:
  add dword [U_X], 14
  mov eax, [U_X]
  mov [U_GROUP], eax
  add r13, 4
  jmp .item
.done:
  cmp qword [U_TIP], 0
  je .return
  mov rdi, [U_TIP]
  mov [U_LABEL], rdi
  mov esi, FONT_GROUP
  call measure
  mov [U_LEN], rdx
  add eax, 8
  mov [U_W], eax
  SIZE FONT_GROUP
  RECT [U_TIPX], RIBBON_H - 18, [U_W], 16, TK_HOVER
  mov eax, [U_TIPX]
  add eax, 4
  mov r15d, eax
  LABEL r15d, RIBBON_H - 6, TK_RIBBON_INK
.return:
  mov eax, [U_HIT]
  EPILOG
ENDPROC ui_ribbon

EXPORT of_ui_ribbon, ui_ribbon
EXPORT of_ui_set_tab, ui_set_tab
EXPORT of_ui_set_profile, ui_set_profile
