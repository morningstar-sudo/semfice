; semfice excel - first slice of the spreadsheet.
;   excel [file]                       edit (.excf, .csv, .tsv)
;   excel eval FILE [--set A1=VALUE]... [--get A1]...
;                                      apply, recalculate, print (no save)
;   excel query FILE [A1:C10] [--json]  values as CSV or JSON (first sheet)
;   excel convert IN OUT               by the extension of OUT
;   excel render FILE OUT.bmp          picture of the window
;   excel --script KEYS FILE           apply a key script, save
; Keys: typing replaces a cell, Ctrl+U or double click edits it, Enter/Tab
; commit and move, arrows (with Shift to select), Delete clears, Ctrl+C/X/V,
; Ctrl+D fill down, Ctrl+A select all, Ctrl+Z/Y, Ctrl+N/O/S/Shift+S.
; Script bytes are those of slides.
%include "inc/abi.inc"
%include "inc/gfx.inc"
%include "inc/ui.inc"
%include "inc/sheet.inc"
extern recovery_data_path
extern recovery_note
extern recovery_clear
extern recovery_pending
extern popup_open
extern popup_is_open
extern popup_close
extern popup_click
extern popup_draw
extern recent_watch
extern recent_copy
extern heap_alloc
extern heap_free
extern heap_realloc
extern utf8_next
extern utf8_encode
extern fmt_dec
extern number_format
extern ime_compose
extern grapheme_set_table
extern grapheme_next
extern grapheme_prev
extern asset_map
extern nfc_set_table
extern json_flush
extern json_text
extern json_string
extern json_cstring
extern json_int
extern json_bool
extern json_null
extern addin_command
extern text_set_font
extern text_measure
extern cmd_new
extern cmd_reset
extern cmd_rect
extern cmd_text
extern cmd_font_size
extern cmd_clip_push
extern cmd_clip_pop
extern cmd_line
extern g_palette
extern sheet_chart_add
extern sheet_chart_remove
extern gfx_execute
extern gfx_bmp_encode
extern pal_read_file
extern pal_write_file
extern pal_print
extern pal_eprint
extern pal_arg
extern pal_ticks
extern sheet_new
extern sheet_free
extern sheet_set
extern sheet_typed
extern sheet_display
extern sheet_copy
extern sort_rows
extern ui_icon
extern extent
extern draw_icon
extern load_cell
extern shift_formula
extern sheet_recalc
extern sheet_range_total
extern sheet_serialize
extern sheet_deserialize
extern csv_import
extern csv_export
extern used_bounds
extern cell_get
extern put_column
extern sheet_link
extern sheet_name
extern sheet_set_name
extern sheet_rename_refs
extern sheet_adjust_scope
extern sheet_merge_at
extern sheet_merge_add
extern sheet_merge_remove
extern sheet_style
extern sheet_set_style
extern sheet_value
extern number_styled
extern text_set_face
extern fonts_scan
extern fonts_name
extern fonts_find
extern fonts_apply
extern fontmenu_open
extern fontmenu_is_open
extern fontmenu_close
extern fontmenu_wheel
extern fontmenu_click
extern fontmenu_draw
extern sheet_font
extern sheet_flags
extern sheet_row_hidden
extern sheet_set_hidden
extern sheet_unhide_all
extern sheet_hidden_count
extern sheet_hidden_run
extern g_palette
extern g_fills
extern sheet_keys
extern sheet_adjust
extern sheet_shift_widths
extern sheet_height
extern sheet_set_height
extern sheet_shift_heights
extern sheet_width
extern sheet_set_width
extern export_pages
extern pdf_beside
extern win_open
extern win_surface
extern win_present
extern win_wait_event
extern win_set_title
extern win_set_timer
extern win_close
extern clip_set
extern clip_get
extern ui_ribbon
extern ui_backstage_click
extern ui_backstage_draw
extern ui_backstage_key
extern ui_backstage_open
extern ui_pointer
extern ui_pointer_at
extern ui_status
extern ui_set_tab
extern ui_set_profile
extern ui_set_theme
extern ui_theme
extern dlg_open
extern dlg_native
extern dlg_active
extern dlg_path
extern dlg_char
extern dlg_key
extern dlg_click
extern dlg_wheel
extern dlg_draw
extern dlg_set_view
extern dlg_set_extension
extern g_tokens

%define BAR_H     28              ; formula bar
%define HEAD_H    22              ; column letters
%define GRID_Y    (RIBBON_H + BAR_H + HEAD_H)
%define HEAD_W    64              ; row numbers
%define FIELD_X   150             ; where the formula's text starts, after the buttons
%define BAR_BTN   24

; The screen has "slots" of rows and of columns. The first frozen_rows slots
; show rows 0, 1, ...; the rest show the rows from top_row on. Likewise columns.
%macro SROW 2                     ; dst, slot register: dst = the row shown there
  mov %1, %2
  cmp %1, [frozen_rows]
  jb %%frozen
  add %1, [top_row]
  sub %1, [frozen_rows]
%%frozen:
%endmacro
%macro SCOL 2
  mov %1, %2
  cmp %1, [frozen_cols]
  jb %%frozen
  add %1, [left_col]
  sub %1, [frozen_cols]
%%frozen:
%endmacro
%define MAX_FROZEN_ROWS 40
%define MAX_FROZEN_COLS 12
%define IME_BUTTON_W 84           ; the input method button of the status bar
%define SB        12              ; width of a scrollbar
%define SB_SPARE  20              ; rows or columns beyond the last used one
%define PAGE_LONG  842             ; A4, one point per pixel
%define PAGE_SHORT 595
%define MARGIN    36
%define MAX_PAGES 2000
%define MAX_SHEETS 32             ; in one workbook
%define SHEET_TAB_W 72
%define TABS_SHOWN  8
%define ROW_H     22
%define STATUS_H  24
%define FONT      14
%define TEXT_MAX  8192
%define MAX_ROW   0xFFFFFFFE
%define MAX_KEYS  32
%define CLIP_CELLS 100000         ; most cells moved by one clipboard action

; undo record: row, column, old text, old length, new text, new length
%define U_ROW     0
%define U_COL     4
%define U_OLD     8
%define U_OLDLEN  16
%define U_NEW     24
%define U_NEWLEN  32
%define U_KIND    40              ; what the record changed:
%define U_SIZE    48
%define KIND_CELL   0
%define KIND_SHIFT  1             ; widths moved: column U_COL, U_NEWLEN lines
%define KIND_WIDTH  2             ; column U_COL had width U_NEWLEN
%define KIND_STYLE  3             ; style U_OLDLEN -> U_NEWLEN
%define KIND_HSHIFT 4             ; heights moved: row U_COL, U_NEWLEN lines
%define KIND_HEIGHT 5             ; row U_COL had height U_NEWLEN
%define KIND_SHEET  6             ; sheet U_COL added (U_NEWLEN 1) or removed
%define KIND_NAME   7             ; sheet U_COL renamed from U_OLD to U_NEW
%define KIND_HIDDEN 8             ; rows U_COL .. U_NEWLEN: hidden (U_OLDLEN 1) or shown (0) by the action
%define U_SHEET     (U_KIND + 4)  ; which sheet the other kinds belong to
%define ACTIONS   1000

%define ACT_NONE   0
%define ACT_NEW    1
%define ACT_OPEN   2
%define ACT_CLOSE  3
%define ACT_RECENT 4              ; open the file in recent_path

section .rodata
menu_cut:    db "Cut", 0
menu_copy:   db "Copy", 0
menu_paste:  db "Paste", 0
menu_row_in: db "Insert row", 0
menu_row_out: db "Delete row", 0
menu_col_in: db "Insert column", 0
menu_col_out: db "Delete column", 0
menu_merge:  db "Merge or split cells", 0
menu_filter: db "Filter by this cell", 0
align 8
cell_menu:
  dd CMD_CUT, 0
  dq menu_cut
  dd CMD_COPY, 0
  dq menu_copy
  dd CMD_PASTE, 0
  dq menu_paste
  dd 0, 0
  dq 0
  dd CMD_ROW_INSERT, 0
  dq menu_row_in
  dd CMD_ROW_DELETE, 0
  dq menu_row_out
  dd CMD_COL_INSERT, 0
  dq menu_col_in
  dd CMD_COL_DELETE, 0
  dq menu_col_out
  dd 0, 0
  dq 0
  dd CMD_MERGE, 0
  dq menu_merge
  dd CMD_FILTER, 0
  dq menu_filter
%define CELL_MENU_ITEMS 11
rec_tag:    db "excel", 0
rec_ext:    db ".excf", 0
s_restored: db "Restored the work that was not saved", 0
s_find_label: db "Find: ", 0
s_repl_label: db "Replace with: ", 0
s_not_found: db "Not found", 0
s_filter_head: db "Select a cell under the first row of the table", 0
s_rows_hidden: db " rows hidden", 0
s_rows_shown: db "All rows are shown", 0
s_chart_select: db "Select the cells of the chart first: labels in the first column, numbers after", 0
s_chart_many: db "No more charts fit on this sheet", 0
s_changed:  db " cells changed", 0
zoom_steps:  dd 75, 100, 125, 150, 200
size_px:     dd 14, 11, 18, 24      ; text sizes by CS_SIZE
size_order:  dd 1, 0, 2, 3          ; small, usual, large, huge: value <-> place
app_suffix:  db " - semfice excel", 0
s_untitled:  db "Untitled", 0
s_saved:     db "Saved", 0
s_savedcsv:  db "Saved as CSV: only the shown values are kept", 0
s_failed:    db "Could not save the file", 0
s_cannot:    db "Cannot open that file (damaged, or not UTF-8)", 0
s_toomuch:   db "Too many cells for one operation", 0
s_fx:        db "fx", 0
s_sum:       db "Sum: ", 0
s_count:     db "   Count: ", 0
s_average:   db "Average: ", 0
s_gap:       db "   ", 0
s_empty:     db 0
s_sumopen:   db "=SUM(", 0
ext_asht:    db ".excf", 0              ; (files called .asht before 0.62 open as before)
font_path:   db "assets/fonts/NotoSans-Regular.ttf", 0
face_bold:   db "assets/fonts/NotoSans-Bold.ttf", 0
face_italic: db "assets/fonts/NotoSans-Italic.ttf", 0
face_both:   db "assets/fonts/NotoSans-BoldItalic.ttf", 0
serif_regular: db "assets/fonts/NotoSerif-Regular.ttf", 0
serif_bold:  db "assets/fonts/NotoSerif-Bold.ttf", 0
serif_italic: db "assets/fonts/NotoSerif-Italic.ttf", 0
serif_both:  db "assets/fonts/NotoSerif-BoldItalic.ttf", 0
graph_path:  db "assets/unicode/grapheme.bin", 0
c_eval:      db "eval", 0
nfc_path:    db "assets/unicode/nfc.bin", 0
c_json:      db "--json", 0
j_rows:      db '{"rows":[', 0
j_error:     db '{"error":', 0
j_row:       db '[', 0
j_row_end:   db ']', 0
j_comma:     db ',', 0
j_brace:     db '}', 0
j_close:     db ']}', 10, 0
e_toobig:    db "excel: too many cells for JSON; give a smaller range", 10, 0
c_plugin:    db "plugin", 0
c_sheet:     db "--sheet", 0
book_magic:  db "SFBOOK1", 0
s_badname:   db "That name cannot be used for a sheet", 0
s_plus:      db "+", 0
s_minus:     db "-", 0
c_export:    db "export", 0
s_exported:  db "Exported the PDF next to the file", 0
s_savefirst: db "Save the sheet first", 0
s_pages:     db "Too large for a PDF (more than 2000 pages)", 0
s_nofont:   db "This font is not on this computer: showing Noto Sans", 0
s_noembed:  db "This font may not be embedded: the PDF uses Noto Sans", 0
c_query:     db "query", 0
c_convert:   db "convert", 0
c_render:    db "render", 0
c_script:    db "--script", 0
c_set:       db "--set", 0
c_get:       db "--get", 0
e_open:      db "excel: cannot read that file", 10, 0
e_write:     db "excel: cannot write the file", 10, 0
e_ref:       db "excel: not a cell reference", 10, 0
e_usage:     db "usage: excel eval FILE [--set A1=V]... [--get A1]... | query FILE [A1:C3] | convert IN OUT", 10, 0
newline:     db 10, 0

section .bss
alignb 16
sheet:       resq 1
cur_row:     resd 1
cur_col:     resd 1
anc_row:     resd 1               ; other corner of the selection
anc_col:     resd 1
top_row:     resd 1
merge_box:   resd 4
find_bar:    resd 1               ; 0 closed, 1 find, 2 find and replace
find_field:  resd 1               ; 0 the text to find, 1 its replacement
find_len:    resd 1
find_tmp:    resq 2
flt_start:   resd 1               ; the run of rows being hidden, and whether an undo step is begun
flt_end:     resd 1
flt_active:  resd 1
flt_began:   resd 1
repl_len:    resd 1
find_text:   resb 64
repl_text:   resb 64
find_msg:    resb 64
find_src:    resb TEXT_MAX + 64
find_dst:    resb TEXT_MAX + 64
page_w:      resd 1               ; the pages of the PDF: landscape or portrait
page_h:      resd 1
zoom_index:  resd 1               ; -1..3: 75% .. 200%, 0 is 100%
frozen_rows: resd 1               ; see SROW
frozen_cols: resd 1
left_col:    resd 1
editing:     resd 1
dirty:       resd 1
quitting:    resd 1
pending:     resd 1
view_w:      resd 1
view_h:      resd 1
recent_path: resb 4200            ; the file to open from the recent list
orig_path:  resb 4200             ; the name a recovered document had
autosave_ticks: resd 1
rec_active: resd 1                ; a copy of the document has been written and may be out of date
offscreen:   resd 1
caret_off:   resd 1
dragging:    resd 1
hdr_drag:    resd 1               ; selecting by the headers: 1 columns, 2 rows
scroll_drag: resd 1               ; 1 dragging the vertical bar, 2 the horizontal
printing:    resd 1               ; drawing for paper: no selection
print_pct:   resd 1               ; paper: the scale that fits the columns across a page
sizing_row:  resd 1               ; row being resized + 1
sizing:      resd 1               ; column being resized + 1
size_left:   resd 1               ; its left edge
ime:         resd 1
nkeys:       resd 1
copied:      resd 1               ; a copy (not a cut) is on the clipboard
copy_range:  resd 4
canvas:      resb 24
alignb 8
book:        resq MAX_SHEETS      ; `sheet` is book[cur_sheet]
views:       resd MAX_SHEETS * 6  ; cursor, anchor and scroll of each
staged:      resq MAX_SHEETS      ; sheets just read from a file
book_count:  resd 1
cur_sheet:   resd 1
staged_count: resd 1
copy_sheet:  resd 1
next_id:     resd 1               ; for the next new sheet
renaming:    resd 1               ; typing a new name into the current tab
tab_time:    resq 1               ; last click on a tab, and which
tab_last:    resd 1
alignb 8
rename_len:  resq 1
rename_buf:  resb 64
old_name:    resb 40
new_name:    resb 40
alignb 8
face_files:  resq 16              ; {pointer, length} of the faces
noto_files:  resq 8               ; the built-in four, to go back to
sys_data:    resq 4               ; the document's family, loaded
page_ends:   resd MAX_PAGES
page_count:  resd 1
pdf_name:    resb 4200
alignb 8
cmds:        resq 1
filename:    resq 1
message:     resq 1
edit_len:    resq 1
caret:       resq 1
syl_start:   resq 1
syl_len:     resq 1
click_time:  resq 1
click_cell:  resq 1
edge_time:   resq 1               ; a column border was clicked at this time ...
edge_col:    resd 1               ; ... this one
copy_text:   resq 1
copy_len:    resq 1
changes:     resq 1               ; undo records
change_cap:  resq 1
change_len:  resq 1               ; records in use (done and undone)
action_at:   resq ACTIONS + 1     ; first record of each action
action_n:    resq 1               ; actions done
action_top:  resq 1               ; actions that can be redone up to
keys:        resb MAX_KEYS
composed:    resb MAX_KEYS * 4 + 8
number:      resb 128
name_buf:    resb 4200
title_now:   resb 512
title_new:   resb 512
edit_buf:    resb TEXT_MAX + 64
cell_buf:    resb TEXT_MAX + 64
out_buf:     resb TEXT_MAX + 64

section .text

; ------------------------------------------------------------------ strings
LEAF cstr_len
  xor eax, eax
.loop:
  cmp byte [rdi + rax], 0
  je .done
  inc rax
  jmp .loop
.done:
  ret

LEAF str_eq
.loop:
  mov al, [rdi]
  cmp al, [rsi]
  jne .no
  inc rdi
  inc rsi
  test al, al
  jnz .loop
  mov eax, 1
  ret
.no:
  xor eax, eax
  ret

LEAF str_append                   ; rdi=cursor, rsi=cstr -> rax
.loop:
  mov al, [rsi]
  test al, al
  jz .done
  mov [rdi], al
  inc rdi
  inc rsi
  jmp .loop
.done:
  mov rax, rdi
  ret

PROC print_str                    ; rdi=cstr to stdout
  mov rbx, rdi
  call cstr_len
  mov rdi, rbx
  mov rsi, rax
  call pal_print
  EPILOG
ENDPROC print_str

PROC fail_with                    ; rdi=cstr to stderr -> eax=1
  mov rbx, rdi
  call cstr_len
  mov rdi, rbx
  mov rsi, rax
  call pal_eprint
  mov eax, 1
  EPILOG
ENDPROC fail_with

; parse_ref(rdi=text) -> rax=end of "A1" or 0; edx=row, ecx=column
LEAF parse_ref
  xor r8d, r8d                    ; column, 1-based
  xor r9d, r9d                    ; row
  xor r10d, r10d
.letter:
  movzx eax, byte [rdi]
  cmp eax, '$'
  jne .l2
  inc rdi
  jmp .letter
.l2:
  or eax, 32
  sub eax, 'a'
  cmp eax, 25
  ja .digits
  imul r8, r8, 26
  lea r8, [r8 + rax + 1]
  inc rdi
  inc r10d
  cmp r10d, 6
  ja .bad
  jmp .letter
.digits:
  test r10d, r10d
  jz .bad
  xor r10d, r10d
.digit:
  movzx eax, byte [rdi]
  cmp eax, '$'
  jne .d2
  inc rdi
  jmp .digit
.d2:
  sub eax, '0'
  cmp eax, 9
  ja .end
  imul r9, r9, 10
  add r9, rax
  inc rdi
  inc r10d
  cmp r10d, 10
  ja .bad
  jmp .digit
.end:
  test r9, r9
  jz .bad
  mov eax, MAX_ROW
  cmp r9, rax
  ja .bad
  lea edx, [r9 - 1]
  lea ecx, [r8 - 1]
  mov rax, rdi
  ret
.bad:
  xor eax, eax
  ret

; ref_name(rdi=out, esi=row, edx=column) -> rax=end
PROC ref_name
  mov r12d, esi
  mov esi, edx
  call put_column
  mov rdi, rax
  mov eax, r12d
  inc rax
  mov rsi, rax
  call fmt_dec
  EPILOG
ENDPROC ref_name

; select_range(rdi="A1" or "A1:B3") -> eax=1 and it is selected
PROC select_range
  call parse_ref
  test rax, rax
  jz .bad
  mov [anc_row], edx
  mov [anc_col], ecx
  mov [cur_row], edx
  mov [cur_col], ecx
  cmp byte [rax], 0
  je .good
  cmp byte [rax], ':'
  jne .bad
  lea rdi, [rax + 1]
  call parse_ref
  test rax, rax
  jz .bad
  cmp byte [rax], 0
  jne .bad
  mov [cur_row], edx
  mov [cur_col], ecx
.good:
  mov eax, 1
  EPILOG
.bad:
  xor eax, eax
  EPILOG
ENDPROC select_range

; ---------------------------------------------------------------- selection
; selection() -> fills copy of {row0, col0, row1, col1} at rdi
LEAF selection
  mov eax, [cur_row]
  mov ecx, [anc_row]
  mov edx, eax
  cmp eax, ecx
  cmova eax, ecx
  cmovb edx, ecx
  mov [rdi], eax
  mov [rdi + 8], edx
  mov eax, [cur_col]
  mov ecx, [anc_col]
  mov edx, eax
  cmp eax, ecx
  cmova eax, ecx
  cmovb edx, ecx
  mov [rdi + 4], eax
  mov [rdi + 12], edx
  ret

; cells_in(rdi=range) -> rax, capped well above CLIP_CELLS
LEAF cells_in
  mov eax, [rdi + 8]
  sub eax, [rdi]
  inc rax
  mov ecx, [rdi + 12]
  sub ecx, [rdi + 4]
  inc rcx
  mul rcx
  test rdx, rdx
  jz .done
  mov rax, -1
.done:
  ret

; visible(): grid size in whole cells
PROC grid_rows                    ; -> eax: slots of rows that fit, whole (>= 1)
  xor r12d, r12d
  mov ebx, GRID_Y
  xor r13d, r13d
.next:
  SROW edi, r12d
  call height_of
  add ebx, eax
  mov eax, [view_h]
  sub eax, STATUS_H
  cmp ebx, eax
  jg .done
  inc r12d
  inc r13d
  jmp .next
.done:
  mov eax, 1
  cmp r13d, eax
  cmovg eax, r13d
  EPILOG
ENDPROC grid_rows

PROC grid_cols                    ; -> eax: slots of columns that fit, whole (>= 1)
  xor r12d, r12d
  mov ebx, HEAD_W
  xor r13d, r13d
.next:
  SCOL edi, r12d
  call width_of
  add ebx, eax
  cmp ebx, [view_w]
  jg .done
  inc r12d
  inc r13d
  jmp .next
.done:
  mov eax, 1
  cmp r13d, eax
  cmovg eax, r13d
  EPILOG
ENDPROC grid_cols

; The zoom changes what is on the screen, never what the sheet holds: width_raw and
; height_raw are the sheet's own numbers, width_of and height_of what is drawn.
%macro ZOOM_PCT 0                 ; -> ecx=percent (print_pct when printing); clobbers rdx
  mov ecx, [print_pct]
  cmp dword [printing], 0
  jne %%done
  movsxd rdx, dword [zoom_index]
  lea rcx, [zoom_steps]
  mov ecx, [rcx + rdx * 4 + 4]
%%done:
%endmacro
%macro ZOOMED 0                   ; eax = eax * percent / 100
  ZOOM_PCT
  imul eax, ecx
  add eax, 50
  mov ecx, 100
  xor edx, edx
  div ecx
%endmacro
PROC height_raw
  mov r12d, edi
  mov rdi, [sheet]
  mov esi, r12d
  call sheet_row_hidden           ; a row a filter hides has no height
  test eax, eax
  jz .shown
  xor eax, eax
  EPILOG
.shown:
  mov rdi, [sheet]
  mov esi, r12d
  call sheet_height
  EPILOG
ENDPROC height_raw

; height_of(edi=row) -> eax, as drawn
PROC height_of
  call height_raw
  ZOOMED
  EPILOG
ENDPROC height_of

; unzoom_px(edi=pixels on the screen) -> eax=the same in the sheet's own numbers
PROC unzoom_px
  ZOOM_PCT
  mov eax, edi
  imul eax, eax, 100
  cdq
  idiv ecx
  EPILOG
ENDPROC unzoom_px

; row_y(edi=row >= top_row) -> eax=its top edge on screen; stops once past the
; window
PROC row_y
  mov r12d, edi
  xor r13d, r13d                  ; slot
  mov ebx, GRID_Y
.next:
  SROW r14d, r13d
  cmp r14d, r12d
  je .done
  cmp ebx, [view_h]
  jg .done
  mov edi, r14d
  call height_of
  add ebx, eax
  inc r13d
  jmp .next
.done:
  mov eax, ebx
  EPILOG
ENDPROC row_y

PROC width_raw
  mov esi, edi
  mov rdi, [sheet]
  call sheet_width
  EPILOG
ENDPROC width_raw

; width_of(edi=column) -> eax, as drawn
PROC width_of
  call width_raw
  ZOOMED
  EPILOG
ENDPROC width_of

; column_x(edi=column >= left_col) -> eax=its left edge on screen; stops once
; past the window
PROC column_x
  mov r12d, edi
  xor r13d, r13d
  mov ebx, HEAD_W
.next:
  SCOL r14d, r13d
  cmp r14d, r12d
  je .done
  cmp ebx, [view_w]
  jg .done
  mov edi, r14d
  call width_of
  add ebx, eax
  inc r13d
  jmp .next
.done:
  mov eax, ebx
  EPILOG
ENDPROC column_x

; show_cursor(): scroll so the current cell is visible
PROC show_cursor
  mov eax, [cur_row]
  cmp eax, [frozen_rows]
  jb .across                      ; a frozen row is always there
  cmp eax, [top_row]
  jae .down
  mov [top_row], eax
.down:
  mov eax, [cur_row]              ; far away: jump close first
  sub eax, [top_row]
  cmp eax, 200
  jb .fit_row
  mov eax, [cur_row]
  sub eax, 4
  mov [top_row], eax
.fit_row:
  mov eax, [top_row]
  cmp eax, [cur_row]
  jae .across
  mov edi, [cur_row]
  call row_y
  mov ebx, eax
  mov edi, [cur_row]
  call height_of
  add eax, ebx
  mov ecx, [view_h]
  sub ecx, STATUS_H
  cmp eax, ecx
  jle .across
  inc dword [top_row]
  jmp .fit_row
.across:
  mov eax, [cur_col]
  cmp eax, [frozen_cols]
  jb .done
  cmp eax, [left_col]
  jae .right
  mov [left_col], eax
.right:
  mov eax, [cur_col]              ; far away: jump close first
  sub eax, [left_col]
  cmp eax, 200
  jb .fit
  mov eax, [cur_col]
  sub eax, 4
  mov [left_col], eax
.fit:
  mov eax, [left_col]
  cmp eax, [cur_col]
  jae .done
  mov edi, [cur_col]
  call column_x
  mov ebx, eax
  mov edi, [cur_col]
  call width_of
  add eax, ebx
  cmp eax, [view_w]
  jle .done
  inc dword [left_col]
  jmp .fit
.done:
  EPILOG
ENDPROC show_cursor

; sel_extent() -> eax=last row, edx=last column that a whole row or column covers:
; the used part of the sheet, or what is on the screen if that is more
PROC sel_extent
  mov rdi, [sheet]
  call extent                     ; -1 for an empty sheet
  mov r12d, eax
  mov r13d, edx
  call grid_rows
  add eax, [top_row]
  cmp r12d, eax
  cmovl r12d, eax
  call grid_cols
  add eax, [left_col]
  cmp r13d, eax
  cmovl r13d, eax
  mov eax, r12d
  mov edx, r13d
  EPILOG
ENDPROC sel_extent

; move_to(edi=row, esi=column, edx=extend the selection)
PROC move_to
  mov [cur_row], edi
  mov [cur_col], esi
  test edx, edx
  jnz .done
  mov [anc_row], edi
  mov [anc_col], esi
.done:
  call show_cursor
  EPILOG
ENDPROC move_to

; step_by(edi=rows, esi=columns, edx=extend): clamped to the sheet; rows a filter hides
; are passed over
PROC step_by
  mov r13d, edi                   ; which way it goes
  mov r15d, esi
  mov r14d, edx
  movsxd rax, edi
  mov ecx, [cur_row]
  add rax, rcx
  xor ecx, ecx
  test rax, rax
  cmovs rax, rcx
  mov ecx, MAX_ROW
  cmp rax, rcx
  cmova rax, rcx
  mov r12d, eax                   ; the row it would be
  test r13d, r13d
  jz .row_known
.hidden:
  mov rdi, [sheet]
  mov esi, r12d
  call sheet_row_hidden
  test eax, eax
  jz .row_known
  test r13d, r13d
  js .upwards
  inc r12d
  cmp r12d, MAX_HIDDEN_ROW
  jb .hidden
  jmp .stay
.upwards:
  test r12d, r12d
  jz .stay
  dec r12d
  jmp .hidden
.stay:
  mov r12d, [cur_row]
.row_known:
  movsxd rax, r15d
  mov ecx, [cur_col]
  add rax, rcx
  xor ecx, ecx
  test rax, rax
  cmovs rax, rcx
  mov ecx, MAX_ROW
  cmp rax, rcx
  cmova rax, rcx
  mov esi, eax
  mov edi, r12d
  mov edx, r14d
  call move_to
  EPILOG
ENDPROC step_by

; ------------------------------------------------------------------- history
; typed(edi=row, esi=column, rdx=out) -> rax=length of what would recreate it
PROC typed
  mov rcx, rdx
  mov edx, esi
  mov esi, edi
  mov rdi, [sheet]
  mov r8d, TEXT_MAX
  call sheet_typed
  EPILOG
ENDPROC typed

; keep(rdi=bytes, rsi=length) -> rax=heap copy
PROC keep
  mov r12, rdi
  mov r13, rsi
  lea rdi, [rsi + 1]
  call heap_alloc
  test rax, rax
  jz .oom
  mov rbx, rax
  mov rdi, rax
  mov rsi, r12
  mov rcx, r13
  rep movsb
  mov rax, rbx
  EPILOG
.oom:
  ud2
ENDPROC keep

; forget_from(rdi=record): free records from there to the end
PROC forget_from
  mov rbx, rdi
.next:
  cmp rbx, [change_len]
  jae .done
  imul r12, rbx, U_SIZE
  add r12, [changes]
  mov rdi, [r12 + U_OLD]
  cmp dword [r12 + U_KIND], KIND_SHEET
  jne .text
  test rdi, rdi                   ; a sheet the record still owns
  jz .new
  call sheet_free
  jmp .new
.text:
  call heap_free
.new:
  mov rdi, [r12 + U_NEW]
  call heap_free
  inc rbx
  jmp .next
.done:
  EPILOG
ENDPROC forget_from

; begin_action(): everything changed until the next one is a single step
PROC begin_action
  mov rax, [action_n]
  lea rcx, [action_at]
  mov rdi, [change_len]
  cmp rax, [action_top]
  jae .no_redo
  mov rdi, [rcx + rax * 8]        ; drop what could be redone
.no_redo:
  mov rbx, rdi
  call forget_from
  mov [change_len], rbx
  mov rax, [action_n]
  cmp rax, ACTIONS
  jb .room
  lea rdi, [action_at]            ; forget the oldest action's index
  lea rsi, [action_at + 8]
  mov ecx, ACTIONS
  rep movsq
  dec rax
  mov [action_n], rax
.room:
  lea rcx, [action_at]
  mov [rcx + rax * 8], rbx
  mov [rcx + rax * 8 + 8], rbx
  inc rax
  mov [action_n], rax
  mov [action_top], rax
  EPILOG
ENDPROC begin_action

; record(edi=row, esi=column) -> rax=new record with the current content as old
PROC record
  mov r12d, edi
  mov r13d, esi
  mov rax, [change_len]
  cmp rax, [change_cap]
  jb .room
  lea r14, [rax * 2 + 64]
  mov rdi, [changes]
  imul rsi, r14, U_SIZE
  call heap_realloc
  test rax, rax
  jz .oom
  mov [changes], rax
  mov [change_cap], r14
.room:
  imul rbx, [change_len], U_SIZE
  add rbx, [changes]
  mov [rbx + U_ROW], r12d
  mov [rbx + U_COL], r13d
  mov edi, r12d
  mov esi, r13d
  lea rdx, [cell_buf]
  call typed
  mov r14, rax
  lea rdi, [cell_buf]
  mov rsi, rax
  call keep
  mov [rbx + U_OLD], rax
  mov [rbx + U_OLDLEN], r14
  mov dword [rbx + U_KIND], KIND_CELL
  mov eax, [cur_sheet]
  mov [rbx + U_SHEET], eax
  xor eax, eax
  mov [rbx + U_NEW], rax
  mov [rbx + U_NEWLEN], rax
  inc qword [change_len]
  mov rax, [action_n]
  lea rcx, [action_at]
  mov rdx, [change_len]
  mov [rcx + rax * 8], rdx        ; end of the current action
  mov rax, rbx
  EPILOG
.oom:
  ud2
ENDPROC record

; record_sheet(edi=index, esi=1 added / -1 removed, rdx=sheet owned or 0)
PROC record_sheet
  mov r12d, edi
  mov r13d, esi
  mov r14, rdx
  xor edi, edi
  xor esi, esi
  call record
  mov rbx, rax
  mov rdi, [rbx + U_OLD]
  call heap_free
  mov [rbx + U_OLD], r14
  mov dword [rbx + U_KIND], KIND_SHEET
  mov [rbx + U_COL], r12d
  movsxd rax, r13d
  mov [rbx + U_NEWLEN], rax
  EPILOG
ENDPROC record_sheet

; recorded(rdi=record): note what the cell holds now
PROC recorded
  mov rbx, rdi
  mov edi, [rbx + U_ROW]
  mov esi, [rbx + U_COL]
  lea rdx, [cell_buf]
  call typed
  mov r12, rax
  lea rdi, [cell_buf]
  mov rsi, rax
  call keep
  mov [rbx + U_NEW], rax
  mov [rbx + U_NEWLEN], r12
  mov dword [dirty], 1
  EPILOG
ENDPROC recorded

; set_cell(edi=row, esi=column, rdx=text, rcx=length) inside an action
PROC set_cell
  mov r12d, edi
  mov r13d, esi
  mov r14, rdx
  mov r15, rcx
  call record
  mov rbx, rax
  mov rdi, [sheet]
  mov esi, r12d
  mov edx, r13d
  mov rcx, r14
  mov r8, r15
  call sheet_set
  mov rdi, rbx
  call recorded
  EPILOG
ENDPROC set_cell

; replay(rdi=record, esi=1 new / 0 old)
PROC replay
  mov rbx, rdi
  mov r12d, esi
  mov eax, [rbx + U_KIND]
  cmp eax, KIND_NAME
  jne .not_name
  mov r13, [rbx + U_OLD]
  test r12d, r12d
  jz .have_name
  mov r13, [rbx + U_NEW]
.have_name:
  mov rdi, r13
  call cstr_len
  mov rdx, rax
  mov eax, [rbx + U_COL]
  lea rcx, [book]
  mov rdi, [rcx + rax * 8]
  mov rsi, r13
  call sheet_set_name
  call book_link
  jmp .handled
.not_name:
  cmp eax, KIND_SHEET
  jne .of_a_sheet
  mov eax, [rbx + U_NEWLEN]       ; +1 added, -1 removed
  test r12d, r12d
  jnz .direction
  neg eax
.direction:
  test eax, eax
  js .take_out
  mov edi, [rbx + U_COL]
  mov rsi, [rbx + U_OLD]
  mov qword [rbx + U_OLD], 0
  call book_insert
  jmp .handled
.take_out:
  mov edi, [rbx + U_COL]
  call book_remove
  mov [rbx + U_OLD], rax
  jmp .handled
.of_a_sheet:
  mov edi, [rbx + U_SHEET]
  cmp edi, [cur_sheet]
  je .there
  call show_sheet
.there:
  mov eax, [rbx + U_KIND]
  cmp eax, KIND_WIDTH
  jne .not_width
  test r12d, r12d                 ; redo: the shift that follows drops it
  jnz .handled
  mov rdi, [sheet]
  mov esi, [rbx + U_COL]
  mov edx, [rbx + U_NEWLEN]
  call sheet_set_width
  jmp .handled
.not_width:
  cmp eax, KIND_SHIFT
  jne .not_shift
  mov edx, [rbx + U_NEWLEN]       ; columns were moved: move the widths too
  test r12d, r12d
  jnz .shift
  neg edx
.shift:
  mov rdi, [sheet]
  mov esi, [rbx + U_COL]
  call sheet_shift_widths
  jmp .handled
.not_shift:
  cmp eax, KIND_HEIGHT
  jne .not_height
  test r12d, r12d
  jnz .handled
  mov rdi, [sheet]
  mov esi, [rbx + U_COL]
  mov edx, [rbx + U_NEWLEN]
  call sheet_set_height
  jmp .handled
.not_height:
  cmp eax, KIND_HSHIFT
  jne .not_hshift
  mov edx, [rbx + U_NEWLEN]
  test r12d, r12d
  jnz .hshift
  neg edx
.hshift:
  mov rdi, [sheet]
  mov esi, [rbx + U_COL]
  call sheet_shift_heights
  jmp .handled
.not_hshift:
  cmp eax, KIND_HIDDEN
  jne .not_hidden
  mov r13d, [rbx + U_COL]         ; a filter: its rows are hidden or shown again
  mov r14d, [rbx + U_NEWLEN]
  mov r15d, [rbx + U_OLDLEN]
  test r12d, r12d
  jnz .hide_rows
  xor r15d, 1
.hide_rows:
  cmp r13d, r14d
  ja .handled
  mov rdi, [sheet]
  mov esi, r13d
  mov edx, r15d
  call sheet_set_hidden
  inc r13d
  jmp .hide_rows
.not_hidden:
  cmp eax, KIND_STYLE
  jne .cell
  mov ecx, [rbx + U_OLDLEN]
  test r12d, r12d
  jz .style
  mov ecx, [rbx + U_NEWLEN]
.style:
  mov rdi, [sheet]
  mov esi, [rbx + U_ROW]
  mov edx, [rbx + U_COL]
  call sheet_set_style
.handled:
  mov dword [dirty], 1
  EPILOG
.cell:
  mov rcx, [rbx + U_OLD]
  mov r8, [rbx + U_OLDLEN]
  test r12d, r12d
  jz .set
  mov rcx, [rbx + U_NEW]
  mov r8, [rbx + U_NEWLEN]
.set:
  mov rdi, [sheet]
  mov esi, [rbx + U_ROW]
  mov edx, [rbx + U_COL]
  call sheet_set
  mov edi, [rbx + U_ROW]
  mov esi, [rbx + U_COL]
  xor edx, edx
  call move_to
  mov dword [dirty], 1
  EPILOG
ENDPROC replay

PROC undo
  cmp qword [action_n], 0
  je .done
  mov rax, [action_n]
  lea rcx, [action_at]
  mov r12, [rcx + rax * 8]        ; end
  mov r13, [rcx + rax * 8 - 8]    ; start
  dec qword [action_n]
.back:
  cmp r12, r13
  jbe .done
  dec r12
  imul rdi, r12, U_SIZE
  add rdi, [changes]
  xor esi, esi
  call replay
  jmp .back
.done:
  EPILOG
ENDPROC undo

PROC redo
  mov rax, [action_n]
  cmp rax, [action_top]
  jae .done
  lea rcx, [action_at]
  mov r12, [rcx + rax * 8]        ; start
  mov r13, [rcx + rax * 8 + 8]    ; end
  inc qword [action_n]
.next:
  cmp r12, r13
  jae .done
  imul rdi, r12, U_SIZE
  add rdi, [changes]
  mov esi, 1
  call replay
  inc r12
  jmp .next
.done:
  EPILOG
ENDPROC redo

PROC history_clear
  xor edi, edi
  call forget_from
  xor eax, eax
  mov [change_len], rax
  mov [action_n], rax
  mov [action_top], rax
  mov [action_at], rax
  EPILOG
ENDPROC history_clear

; ------------------------------------------------------------------- editing
; start_edit(edi=1 keep the content, 0 start empty)
PROC start_edit
  mov ebx, edi
  mov qword [edit_len], 0
  test ebx, ebx
  jz .ready
  mov edi, [cur_row]
  mov esi, [cur_col]
  lea rdx, [edit_buf]
  call typed
  mov [edit_len], rax
.ready:
  mov rax, [edit_len]
  mov [caret], rax
  mov dword [editing], 1
  mov dword [nkeys], 0
  mov eax, [cur_row]
  mov [anc_row], eax
  mov eax, [cur_col]
  mov [anc_col], eax
  EPILOG
ENDPROC start_edit

PROC commit
  cmp dword [editing], 0
  je .done
  mov dword [editing], 0
  mov dword [nkeys], 0
  mov edi, [cur_row]
  mov esi, [cur_col]
  lea rdx, [cell_buf]
  call typed
  cmp rax, [edit_len]
  jne .changed
  lea rsi, [cell_buf]
  lea rdi, [edit_buf]
  mov rcx, rax
  test rcx, rcx
  jz .done
  repe cmpsb
  je .done                        ; nothing changed: no undo step
.changed:
  call begin_action
  mov edi, [cur_row]
  mov esi, [cur_col]
  lea rdx, [edit_buf]
  mov rcx, [edit_len]
  call set_cell
.done:
  EPILOG
ENDPROC commit

; edit_replace(rdi=at, rsi=remove, rdx=bytes, rcx=insert) in the edit buffer
PROC edit_replace
  mov r12, rdi
  mov r13, rsi
  mov r14, rdx
  mov r15, rcx
  mov rax, [edit_len]
  sub rax, r13
  add rax, r15
  cmp rax, TEXT_MAX - 8
  ja .done
  mov rbx, [edit_len]
  sub rbx, r12
  sub rbx, r13                    ; bytes after the removed part
  lea rsi, [edit_buf]
  add rsi, r12
  add rsi, r13
  lea rdi, [edit_buf]
  add rdi, r12
  add rdi, r15
  mov rcx, rbx
  cmp rdi, rsi
  jbe .forward
  lea rsi, [rsi + rcx - 1]
  lea rdi, [rdi + rcx - 1]
  std
  rep movsb
  cld
  jmp .insert
.forward:
  rep movsb
.insert:
  lea rdi, [edit_buf]
  add rdi, r12
  mov rsi, r14
  mov rcx, r15
  rep movsb
  mov rax, [edit_len]
  sub rax, r13
  add rax, r15
  mov [edit_len], rax
  lea rax, [r12 + r15]
  mov [caret], rax
.done:
  EPILOG
ENDPROC edit_replace

; clear_selection(): Delete
PROC clear_selection, 32
  lea rdi, [LOC]
  call selection
  lea rdi, [LOC]
  call cells_in
  cmp rax, CLIP_CELLS
  ja .too_big
  call begin_action
  mov r12d, [LOC]
.row:
  mov r13d, [LOC + 4]
.column:
  mov edi, r12d
  mov esi, r13d
  lea rdx, [cell_buf]
  call typed
  test rax, rax
  jz .next
  mov edi, r12d
  mov esi, r13d
  lea rdx, [s_empty]
  xor ecx, ecx
  call set_cell
.next:
  inc r13d
  cmp r13d, [LOC + 12]
  jbe .column
  inc r12d
  cmp r12d, [LOC + 8]
  jbe .row
  EPILOG
.too_big:
  lea rax, [s_toomuch]
  mov [message], rax
  EPILOG
ENDPROC clear_selection

; type_char(edi=code point)
PROC type_char, 16
  mov r12d, edi
  call fontmenu_close
  call popup_close
  cmp dword [find_bar], 0
  je .no_find_bar
  mov edi, r12d
  call find_char
  EPILOG
.no_find_bar:
  call dlg_active
  test eax, eax
  jz .no_dialog
  mov edi, r12d
  call dlg_char
  EPILOG
.no_dialog:
  call ui_backstage_open
  test eax, eax
  jnz .done
  mov qword [message], 0
  cmp dword [renaming], 0
  je .not_renaming
  cmp r12d, 32
  jb .done
  mov edi, r12d
  lea rsi, [LOC]
  call utf8_encode
  mov ecx, eax
  mov rdx, [rename_len]
  lea rax, [rdx + rcx]
  cmp rax, SHEET_NAME_MAX
  ja .done
  lea rdi, [rename_buf]
  add rdi, rdx
  lea rsi, [LOC]
  mov [rename_len], rax
  rep movsb
  EPILOG
.not_renaming:
  cmp r12d, 9
  jne .not_tab
  call commit
  xor edi, edi
  mov esi, 1
  xor edx, edx
  call step_by
  EPILOG
.not_tab:
  cmp dword [editing], 0
  jne .editing
  xor edi, edi                    ; typing replaces the cell
  call start_edit
.editing:
  cmp dword [ime], 0
  je .plain
  mov eax, r12d
  or eax, 32
  sub eax, 'a'
  cmp eax, 25
  ja .digit
  cmp r12d, 0x80
  jb .compose
.digit:
  cmp dword [ime], 2
  jne .plain
  cmp dword [nkeys], 0
  je .plain
  mov eax, r12d
  sub eax, '0'
  cmp eax, 9
  ja .plain
.compose:
  cmp byte [edit_buf], '='        ; formulas are typed as they are
  jne .syllable
  cmp qword [edit_len], 0
  jne .plain
.syllable:
  cmp dword [nkeys], MAX_KEYS
  jae .plain
  cmp dword [nkeys], 0
  jne .extend
  mov rax, [caret]
  mov [syl_start], rax
  mov qword [syl_len], 0
.extend:
  mov eax, [nkeys]
  lea rcx, [keys]
  mov [rcx + rax], r12b
  inc dword [nkeys]
  lea rdi, [keys]
  mov esi, [nkeys]
  mov edx, [ime]
  lea rcx, [composed]
  call ime_compose
  mov rbx, rax
  mov rdi, [syl_start]
  mov rsi, [syl_len]
  lea rdx, [composed]
  mov rcx, rbx
  call edit_replace
  mov [syl_len], rbx
  EPILOG
.plain:
  mov dword [nkeys], 0
  mov edi, r12d
  lea rsi, [LOC]
  call utf8_encode
  test eax, eax
  jz .done
  mov rdi, [caret]
  xor esi, esi
  lea rdx, [LOC]
  mov ecx, eax
  call edit_replace
.done:
  EPILOG
ENDPROC type_char

; ------------------------------------------------------------- the workbook
; keep_view / take_view: the cursor and scrolling belong to each sheet
LEAF keep_view
  imul eax, dword [cur_sheet], 24
  lea rcx, [views]
  movups xmm0, [cur_row]          ; cursor and anchor
  movups [rcx + rax], xmm0
  mov rdx, [top_row]              ; top row, left column
  mov [rcx + rax + 16], rdx
  ret

LEAF take_view
  mov dword [chart_sel], 0
  imul eax, dword [cur_sheet], 24
  lea rcx, [views]
  movups xmm0, [rcx + rax]
  movups [cur_row], xmm0
  mov rdx, [rcx + rax + 16]
  mov [top_row], rdx
  mov eax, [cur_sheet]
  lea rcx, [book]
  mov rax, [rcx + rax * 8]
  mov [sheet], rax
  mov ecx, [rax + SH_FROZEN]
  movzx edx, cx
  mov [frozen_rows], edx
  shr ecx, 16
  mov [frozen_cols], ecx
  mov eax, [frozen_rows]          ; what scrolls starts after what is frozen
  cmp [top_row], eax
  jae .rows_ok
  mov [top_row], eax
.rows_ok:
  mov eax, [frozen_cols]
  cmp [left_col], eax
  jae .cols_ok
  mov [left_col], eax
.cols_ok:
  ret

; show_sheet(edi=index < book_count)
PROC show_sheet
  cmp edi, [book_count]
  jae .done
  mov ebx, edi
  call keep_view
  mov [cur_sheet], ebx
  call take_view
.done:
  EPILOG
ENDPROC show_sheet

; book_insert(edi=index, rsi=sheet): and show it
PROC book_insert
  mov r12d, edi
  mov r13, rsi
  call keep_view
  mov eax, [book_count]
.up:
  cmp eax, r12d
  jle .place
  lea rcx, [book]
  mov rdx, [rcx + rax * 8 - 8]
  mov [rcx + rax * 8], rdx
  imul ecx, eax, 24
  lea rdx, [views]
  movups xmm0, [rdx + rcx - 24]
  movups [rdx + rcx], xmm0
  mov r8, [rdx + rcx - 8]
  mov [rdx + rcx + 16], r8
  dec eax
  jmp .up
.place:
  lea rcx, [book]
  mov [rcx + r12 * 8], r13
  imul eax, r12d, 24
  lea rcx, [views]
  xor edx, edx
  mov [rcx + rax], rdx
  mov [rcx + rax + 8], rdx
  mov [rcx + rax + 16], rdx
  inc dword [book_count]
  mov [cur_sheet], r12d
  call take_view
  call book_link
  EPILOG
ENDPROC book_insert

PROC book_link                    ; formulas see the sheets now in the book
  lea rdi, [book]
  mov esi, [book_count]
  call sheet_link
  EPILOG
ENDPROC book_link

; book_remove(edi=index) -> rax=the sheet taken out (now the caller's)
PROC book_remove
  mov r12d, edi
  call keep_view
  lea rcx, [book]
  mov r13, [rcx + r12 * 8]
  mov eax, r12d
.down:
  lea edx, [rax + 1]
  cmp edx, [book_count]
  jae .removed
  lea rcx, [book]
  mov r8, [rcx + rdx * 8]
  mov [rcx + rax * 8], r8
  imul ecx, eax, 24
  lea r8, [views]
  movups xmm0, [r8 + rcx + 24]
  movups [r8 + rcx], xmm0
  mov r9, [r8 + rcx + 40]
  mov [r8 + rcx + 16], r9
  mov eax, edx
  jmp .down
.removed:
  dec dword [book_count]
  mov eax, r12d                   ; show the one that took its place
  mov ecx, [book_count]
  dec ecx
  cmp eax, ecx
  cmova eax, ecx
  mov [cur_sheet], eax
  call take_view
  call book_link
  mov dword [r13 + SH_NPEERS], 0  ; it is on its own now
  mov qword [r13 + SH_PEERS], 0
  mov rax, r13
  EPILOG
ENDPROC book_remove

; sheet_command(edi=1 add after the current one, -1 remove the current one)
PROC sheet_command
  mov ebx, edi
  call commit
  test ebx, ebx
  js .remove
  cmp dword [book_count], MAX_SHEETS
  jae .done
  call sheet_new
  test rax, rax
  jz .done
  mov r12, rax
  mov eax, [next_id]
  mov [r12 + SH_ID], eax
  inc dword [next_id]
  call begin_action
  mov edi, [cur_sheet]
  inc edi
  mov esi, 1
  xor edx, edx
  call record_sheet
  mov edi, [cur_sheet]
  inc edi
  mov rsi, r12
  call book_insert
  mov dword [dirty], 1
  EPILOG
.remove:
  cmp dword [book_count], 2
  jb .done
  call begin_action
  mov r12d, [cur_sheet]
  mov edi, r12d
  call book_remove
  mov edi, r12d
  mov esi, -1
  mov rdx, rax
  call record_sheet
  mov dword [copied], 0
  mov dword [dirty], 1
.done:
  EPILOG
ENDPROC sheet_command

; book_free(): every sheet of the open workbook
PROC book_free
.next:
  mov eax, [book_count]
  test eax, eax
  jz .done
  dec eax
  mov [book_count], eax
  lea rcx, [book]
  mov rdi, [rcx + rax * 8]
  call sheet_free
  jmp .next
.done:
  mov qword [sheet], 0
  EPILOG
ENDPROC book_free

; install_staged(): the sheets just read become the workbook
PROC install_staged
  call book_free
  lea rdi, [book]
  lea rsi, [staged]
  mov ecx, [staged_count]
  mov [book_count], ecx
  rep movsq
  lea rdi, [views]
  mov ecx, MAX_SHEETS * 6
  xor eax, eax
  rep stosd
  mov dword [cur_sheet], 0
  mov rax, [book]
  mov [sheet], rax
  ; numbers must differ (old workbooks did not store them)
  xor r12d, r12d                  ; the largest so far
  xor r13d, r13d                  ; sheet
.number:
  cmp r13d, [book_count]
  jae .numbered
  lea rcx, [book]
  mov r14, [rcx + r13 * 8]
  mov eax, [r14 + SH_ID]
  xor r15d, r15d
.clash:
  cmp r15d, r13d
  jae .unique
  lea rcx, [book]
  mov rdx, [rcx + r15 * 8]
  inc r15d
  cmp [rdx + SH_ID], eax
  jne .clash
  lea eax, [r12 + 1]
  mov [r14 + SH_ID], eax
.unique:
  cmp eax, r12d
  cmova r12d, eax
  inc r13d
  jmp .number
.numbered:
  inc r12d
  mov [next_id], r12d
  call book_link
  EPILOG
ENDPROC install_staged

; read_book(rdi=data, rsi=length) -> rax=first sheet or 0 ; fills `staged`
; "SFBOOK1\0", u32 sheets, then per sheet u64 length and a one-sheet image
PROC read_book, 16
  cmp rsi, 12
  jb .bad
  mov r12, rdi
  lea r13, [rdi + rsi]
  mov r14d, [r12 + 8]
  test r14d, r14d
  jz .bad
  cmp r14d, MAX_SHEETS
  ja .bad
  add r12, 12
  xor r15d, r15d                  ; sheets read
.next:
  cmp r15d, r14d
  jae .done
  lea rax, [r12 + 8]
  cmp rax, r13
  ja .undo
  mov rbx, [r12]
  mov r12, rax
  mov rax, r13
  sub rax, r12
  cmp rbx, rax
  ja .undo
  mov rdi, r12
  mov rsi, rbx
  call sheet_deserialize
  test rax, rax
  jz .undo
  lea rcx, [staged]
  mov [rcx + r15 * 8], rax
  inc r15d
  add r12, rbx
  jmp .next
.done:
  cmp r12, r13
  jne .undo
  mov [staged_count], r15d
  mov rax, [staged]
  EPILOG
.undo:
  test r15d, r15d
  jz .bad
  dec r15d
  lea rcx, [staged]
  mov rdi, [rcx + r15 * 8]
  call sheet_free
  jmp .undo
.bad:
  xor eax, eax
  EPILOG
ENDPROC read_book

; write_book(rdi=path) -> eax=1: one sheet keeps the plain format
PROC write_book, 48
  mov r12, rdi
  cmp dword [book_count], 1
  jne .many
  mov rsi, rdi
  mov rdi, [sheet]
  call write_sheet
  EPILOG
.many:
  mov edi, 12
  call heap_alloc
  test rax, rax
  jz .fail
  mov r13, rax                    ; the file so far
  mov r14d, 12                    ; its length
  lea rcx, [book_magic]
  mov rcx, [rcx]
  mov [rax], rcx
  mov ecx, [book_count]
  mov [rax + 8], ecx
  xor r15d, r15d
.sheet:
  cmp r15d, [book_count]
  jae .write
  lea rcx, [book]
  mov rdi, [rcx + r15 * 8]
  call sheet_serialize
  test rax, rax
  jz .drop
  mov rbx, rax                    ; image
  mov [LOC], rdx                  ; its length
  mov rdi, r13
  lea rsi, [r14 + rdx + 8]
  call heap_realloc
  test rax, rax
  jz .drop_image
  mov r13, rax
  mov rcx, [LOC]
  mov [r13 + r14], rcx
  lea rdi, [r13 + r14 + 8]
  mov rsi, rbx
  rep movsb
  mov rax, [LOC]
  lea r14, [r14 + rax + 8]
  mov rdi, rbx
  call heap_free
  inc r15d
  jmp .sheet
.write:
  mov rdi, r12
  mov rsi, r13
  mov rdx, r14
  call pal_write_file
  mov ebx, eax
  mov rdi, r13
  call heap_free
  mov eax, ebx
  EPILOG
.drop_image:
  mov rdi, rbx
  call heap_free
.drop:
  mov rdi, r13
  call heap_free
.fail:
  xor eax, eax
  EPILOG
ENDPROC write_book

; ------------------------------------------------------- rows and columns
; one cell as it will be: {u32 old row, old column, new row (-1 deleted),
; new column, text pointer, length}
%define M_ROW    0
%define M_COL    4
%define M_NROW   8
%define M_NCOL   12
%define M_TEXT   16
%define M_LEN    24
%define M_SIZE   32

; restyle_cell(edi=row, esi=column, edx=new style): inside an action
PROC restyle_cell
  mov r12d, edi
  mov r13d, esi
  mov r14d, edx
  mov rdi, [sheet]
  mov esi, r12d
  mov edx, r13d
  call sheet_style
  cmp eax, r14d
  je .done
  mov r15d, eax
  mov edi, r12d
  mov esi, r13d
  call record
  mov dword [rax + U_KIND], KIND_STYLE
  mov [rax + U_OLDLEN], r15
  mov [rax + U_NEWLEN], r14
  mov rdi, [sheet]
  mov esi, r12d
  mov edx, r13d
  mov ecx, r14d
  call sheet_set_style
  mov dword [dirty], 1
.done:
  EPILOG
ENDPROC restyle_cell

; apply_style(edi=bits to replace, esi=their new value): to the selection
PROC apply_style, 48
  mov [LOC + 16], edi
  mov [LOC + 20], esi
  call commit
  lea rdi, [LOC]
  call selection
  lea rdi, [LOC]
  call cells_in
  cmp rax, CLIP_CELLS
  ja .too_big
  call begin_action
  mov r12d, [LOC]
.row:
  mov r13d, [LOC + 4]
.column:
  mov rdi, [sheet]
  mov esi, r12d
  mov edx, r13d
  call sheet_style
  mov ecx, [LOC + 16]
  not ecx
  and eax, ecx
  or eax, [LOC + 20]
  mov edx, eax
  mov edi, r12d
  mov esi, r13d
  call restyle_cell
  inc r13d
  cmp r13d, [LOC + 12]
  jbe .column
  inc r12d
  cmp r12d, [LOC + 8]
  jbe .row
  EPILOG
.too_big:
  lea rax, [s_toomuch]
  mov [message], rax
  EPILOG
ENDPROC apply_style

; toggle_style(edi=bit): off if the current cell has it, on otherwise
PROC toggle_style
  mov ebx, edi
  mov rdi, [sheet]
  mov esi, [cur_row]
  mov edx, [cur_col]
  call sheet_style
  and eax, ebx
  xor eax, ebx
  mov edi, ebx
  mov esi, eax
  call apply_style
  EPILOG
ENDPROC toggle_style

; move_styles(edi=0 rows / 1 columns, esi=where, edx=inserted or deleted):
; styles follow their cells, inside the current action
PROC move_styles, 48
  mov [LOC], edi
  mov [LOC + 4], esi
  mov [LOC + 8], edx
  mov rax, [sheet]
  mov rdi, [rax + SH_STYLES]
  test rdi, rdi
  jz .done
  call sheet_keys
  test rax, rax
  jz .done
  test rdx, rdx
  jz .done
  cmp rdx, CLIP_CELLS
  ja .done
  mov [LOC + 16], rdx             ; count
  mov r15, rax                    ; keys
  lea rdi, [rdx * 8]
  lea rdi, [rdi + rdx * 4]        ; {row, column, style} = 12 bytes
  call heap_alloc
  test rax, rax
  jz .done
  mov [LOC + 24], rax
  xor r14d, r14d
.note:
  cmp r14, [LOC + 16]
  jae .clear
  mov rax, [r15 + r14 * 8]
  imul rbx, r14, 12
  add rbx, [LOC + 24]
  mov [rbx + 4], eax
  shr rax, 32
  mov [rbx], eax
  mov rdi, [sheet]
  mov esi, eax
  mov edx, [rbx + 4]
  call sheet_style
  mov [rbx + 8], eax
  inc r14
  jmp .note
.clear:                           ; first take away every style that moves
  xor r14d, r14d
.take:
  cmp r14, [LOC + 16]
  jae .put
  imul rbx, r14, 12
  add rbx, [LOC + 24]
  inc r14
  mov eax, [LOC]
  mov eax, [rbx + rax * 4]        ; its row or column
  cmp eax, [LOC + 4]
  jb .take
  mov edi, [rbx]
  mov esi, [rbx + 4]
  xor edx, edx
  call restyle_cell
  jmp .take
.put:
  xor r14d, r14d
.give:
  cmp r14, [LOC + 16]
  jae .free
  imul rbx, r14, 12
  add rbx, [LOC + 24]
  inc r14
  mov eax, [LOC]
  mov ecx, [rbx + rax * 4]
  cmp ecx, [LOC + 4]
  jb .give
  mov edx, [LOC + 8]
  test edx, edx
  jns .moved
  mov eax, [LOC + 4]
  sub eax, edx
  cmp ecx, eax
  jb .give                        ; deleted with its line
.moved:
  add ecx, edx
  mov edi, [rbx]
  mov esi, [rbx + 4]
  cmp dword [LOC], 0
  jne .column
  mov edi, ecx
  jmp .set
.column:
  mov esi, ecx
.set:
  mov edx, [rbx + 8]
  call restyle_cell
  jmp .give
.free:
  mov rdi, [LOC + 24]
  call heap_free
.done:
  EPILOG
ENDPROC move_styles

; scope_current(edi=0 formulas of this sheet, 1 of others): references to the
; current sheet are the ones that move
PROC scope_current, 48
  mov ebx, edi
  mov rdi, [sheet]
  lea rsi, [LOC]
  call sheet_name
  mov edi, ebx
  lea rsi, [LOC]
  mov rdx, rax
  call sheet_adjust_scope
  EPILOG
ENDPROC scope_current

; ----------------------------------------------------------------- renaming
PROC start_rename
  call commit
  mov rdi, [sheet]
  lea rsi, [rename_buf]
  call sheet_name
  mov [rename_len], rax
  mov dword [renaming], 1
  mov dword [nkeys], 0
  EPILOG
ENDPROC start_rename

; commit_rename(): rename the current sheet and every reference to it
PROC commit_rename, 48
  cmp dword [renaming], 0
  je .done
  mov dword [renaming], 0
  mov rdi, [sheet]
  lea rsi, [old_name]
  call sheet_name
  mov r12, rax                    ; old length
  mov rax, [rename_len]
  test rax, rax
  jz .done
  cmp rax, r12
  jne .differs
  lea rsi, [rename_buf]
  lea rdi, [old_name]
  mov rcx, rax
  repe cmpsb
  je .done
.differs:
  mov rdi, [sheet]
  lea rsi, [rename_buf]
  mov rdx, [rename_len]
  call sheet_set_name
  test eax, eax
  jz .refused
  mov rdi, [sheet]
  lea rsi, [new_name]
  call sheet_name
  mov r13, rax                    ; new length
  call begin_action
  xor edi, edi
  xor esi, esi
  call record
  mov rbx, rax
  mov rdi, [rbx + U_OLD]
  call heap_free
  lea rdi, [old_name]
  lea rsi, [r12 + 1]
  call keep
  mov [rbx + U_OLD], rax
  lea rdi, [new_name]
  lea rsi, [r13 + 1]
  call keep
  mov [rbx + U_NEW], rax
  mov dword [rbx + U_KIND], KIND_NAME
  mov eax, [cur_sheet]
  mov [rbx + U_COL], eax
  call rename_in_formulas
  call book_link
  mov dword [dirty], 1
  EPILOG
.refused:
  lea rax, [s_badname]
  mov [message], rax
.done:
  EPILOG
ENDPROC commit_rename

; rename_in_formulas(): old_name -> new_name in every sheet, inside the action
PROC rename_in_formulas, 64
  mov eax, [cur_sheet]
  mov [LOC], eax                  ; to come back to
  mov dword [LOC + 4], 0          ; sheet
.sheet:
  mov eax, [LOC + 4]
  cmp eax, [book_count]
  jae .back
  inc dword [LOC + 4]
  mov [cur_sheet], eax
  lea rcx, [book]
  mov rax, [rcx + rax * 8]
  mov [sheet], rax
  mov rdi, rax
  call sheet_keys
  test rax, rax
  jz .sheet
  mov r15, rax
  mov r14, rdx
.cell:
  test r14, r14
  jz .sheet
  dec r14
  mov rax, [r15 + r14 * 8]
  mov r13d, eax                   ; column
  shr rax, 32
  mov r12d, eax                   ; row
  mov rdi, [sheet]
  mov esi, r12d
  mov edx, r13d
  lea rcx, [LOC + 32]
  call cell_get
  cmp byte [LOC + 32 + C_TYPE], T_FORMULA
  jne .cell
  mov edi, r12d
  mov esi, r13d
  lea rdx, [cell_buf]
  call typed
  mov rbx, rax
  lea rdi, [cell_buf]
  mov rsi, rax
  lea rdx, [old_name]
  lea rcx, [new_name]
  lea r8, [out_buf]
  call sheet_rename_refs
  cmp rax, rbx
  jne .changed
  lea rsi, [cell_buf]
  lea rdi, [out_buf]
  mov rcx, rax
  repe cmpsb
  je .cell
.changed:
  mov edi, r12d
  mov esi, r13d
  lea rdx, [out_buf]
  mov rcx, rax
  call set_cell
  jmp .cell
.back:
  mov eax, [LOC]
  mov [cur_sheet], eax
  lea rcx, [book]
  mov rax, [rcx + rax * 8]
  mov [sheet], rax
  EPILOG
ENDPROC rename_in_formulas

; rename_key(edi=key) while typing a name -> eax=1 if used up
PROC rename_key
  mov ebx, edi
  cmp ebx, K_ESCAPE
  jne .not_escape
  mov dword [renaming], 0
  jmp .used
.not_escape:
  cmp ebx, K_ENTER
  jne .not_enter
  call commit_rename
  jmp .used
.not_enter:
  cmp ebx, K_BACK
  jne .other
  lea rdi, [rename_buf]
  mov rsi, [rename_len]
  mov rdx, rsi
  call grapheme_prev
  mov [rename_len], rax
  jmp .used
.other:
  call commit_rename
  xor eax, eax
  EPILOG
.used:
  mov eax, 1
  EPILOG
ENDPROC rename_key

; adjust_other_sheets(edi=0 rows / 1 columns, esi=where, edx=lines): formulas
; elsewhere that name this sheet, inside the current action
PROC adjust_other_sheets, 64
  mov [LOC], edi
  mov [LOC + 4], esi
  mov [LOC + 8], edx
  mov eax, [cur_sheet]
  mov [LOC + 12], eax             ; to come back to
  mov edi, 1
  call scope_current
  mov dword [LOC + 16], 0         ; sheet
.sheet:
  mov eax, [LOC + 16]
  cmp eax, [book_count]
  jae .back
  inc dword [LOC + 16]
  cmp eax, [LOC + 12]
  je .sheet
  mov [cur_sheet], eax
  lea rcx, [book]
  mov rax, [rcx + rax * 8]
  mov [sheet], rax
  mov rdi, rax
  call sheet_keys
  test rax, rax
  jz .sheet
  mov r15, rax                    ; keys
  mov r14, rdx                    ; how many
.cell:
  test r14, r14
  jz .sheet
  dec r14
  mov rax, [r15 + r14 * 8]
  mov r13d, eax                   ; column
  shr rax, 32
  mov r12d, eax                   ; row
  mov rdi, [sheet]
  mov esi, r12d
  mov edx, r13d
  lea rcx, [LOC + 32]
  call cell_get
  cmp byte [LOC + 32 + C_TYPE], T_FORMULA
  jne .cell
  mov edi, r12d
  mov esi, r13d
  lea rdx, [cell_buf]
  call typed
  mov rbx, rax
  lea rdi, [cell_buf]
  mov rsi, rax
  mov edx, [LOC]
  mov ecx, [LOC + 4]
  mov r8d, [LOC + 8]
  lea r9, [out_buf]
  call sheet_adjust
  cmp rax, rbx
  jne .changed
  lea rsi, [cell_buf]
  lea rdi, [out_buf]
  mov rcx, rax
  repe cmpsb
  je .cell
.changed:
  mov edi, r12d
  mov esi, r13d
  lea rdx, [out_buf]
  mov rcx, rax
  call set_cell
  jmp .cell
.back:
  mov eax, [LOC + 12]
  mov [cur_sheet], eax
  lea rcx, [book]
  mov rax, [rcx + rax * 8]
  mov [sheet], rax
  EPILOG
ENDPROC adjust_other_sheets

; restructure(edi=0 rows / 1 columns, esi=where, edx=inserted (> 0) or
;             deleted (< 0))
PROC restructure, 96
  %define S_AXIS  LOC
  %define S_AT    LOC + 4
  %define S_DELTA LOC + 8
  %define S_N     LOC + 16
  %define S_LIST  LOC + 24
  %define S_KEYS  LOC + 32
  %define S_I     LOC + 40
  %define S_CELL  LOC + 48
  mov [S_AXIS], edi
  mov [S_AT], esi
  mov [S_DELTA], edx
  xor edi, edi                    ; formulas here: own and named references
  call scope_current
  mov rdi, [sheet]
  call sheet_keys
  test rax, rax
  jz .done
  cmp rdx, CLIP_CELLS
  ja .too_big
  mov [S_N], rdx
  mov [S_KEYS], rax
  imul rdi, rdx, M_SIZE
  add rdi, M_SIZE
  call heap_alloc
  test rax, rax
  jz .too_big
  mov [S_LIST], rax
  mov r15, rax                    ; next entry
  ; what every cell becomes, before anything changes
  mov qword [S_I], 0
.plan:
  mov rax, [S_I]
  cmp rax, [S_N]
  jae .planned
  inc qword [S_I]
  mov rcx, [S_KEYS]
  mov rax, [rcx + rax * 8]
  mov r12d, eax                   ; column
  shr rax, 32
  mov r13d, eax                   ; row
  mov [r15 + M_ROW], r13d
  mov [r15 + M_COL], r12d
  mov [r15 + M_NROW], r13d
  mov [r15 + M_NCOL], r12d
  mov edi, r13d
  mov esi, r12d
  lea rdx, [cell_buf]
  call typed
  mov r14, rax                    ; length
  lea rbx, [cell_buf]
  mov rdi, [sheet]
  mov esi, r13d
  mov edx, r12d
  lea rcx, [S_CELL]
  call cell_get
  cmp byte [S_CELL + C_TYPE], T_FORMULA
  jne .position
  mov rdi, rbx
  mov rsi, r14
  mov edx, [S_AXIS]
  mov ecx, [S_AT]
  mov r8d, [S_DELTA]
  lea r9, [out_buf]
  call sheet_adjust
  mov r14, rax
  lea rbx, [out_buf]
.position:
  mov ecx, r13d                   ; the coordinate that moves
  cmp dword [S_AXIS], 0
  je .coordinate
  mov ecx, r12d
.coordinate:
  cmp ecx, [S_AT]
  jb .keep_place
  mov eax, [S_DELTA]
  test eax, eax
  jns .shift
  mov edx, [S_AT]
  sub edx, eax                    ; first line that survives
  cmp ecx, edx
  jae .shift
  mov dword [r15 + M_NROW], -1
  jmp .keep_place
.shift:
  add ecx, [S_DELTA]
  cmp dword [S_AXIS], 0
  jne .new_column
  mov [r15 + M_NROW], ecx
  jmp .keep_place
.new_column:
  mov [r15 + M_NCOL], ecx
.keep_place:
  mov rdi, rbx
  mov rsi, r14
  call keep
  mov [r15 + M_TEXT], rax
  mov [r15 + M_LEN], r14
  add r15, M_SIZE
  jmp .plan
.planned:
  call begin_action
  ; first empty the places that cells leave ...
  mov r15, [S_LIST]
  mov r14, [S_N]
.leave:
  test r14, r14
  jz .write
  mov eax, [r15 + M_ROW]
  cmp eax, [r15 + M_NROW]
  jne .empty
  mov eax, [r15 + M_COL]
  cmp eax, [r15 + M_NCOL]
  je .stays
.empty:
  mov edi, [r15 + M_ROW]
  mov esi, [r15 + M_COL]
  lea rdx, [s_empty]
  xor ecx, ecx
  call set_cell
.stays:
  add r15, M_SIZE
  dec r14
  jmp .leave
  ; ... then write them where they belong
.write:
  mov r15, [S_LIST]
  mov r14, [S_N]
.place:
  test r14, r14
  jz .widths
  cmp dword [r15 + M_NROW], -1
  je .placed
  mov edi, [r15 + M_NROW]
  mov esi, [r15 + M_NCOL]
  lea rdx, [cell_buf]
  call typed
  cmp rax, [r15 + M_LEN]
  jne .differs
  test rax, rax
  jz .placed
  lea rsi, [cell_buf]
  mov rdi, [r15 + M_TEXT]
  mov rcx, rax
  repe cmpsb
  je .placed
.differs:
  mov edi, [r15 + M_NROW]
  mov esi, [r15 + M_NCOL]
  mov rdx, [r15 + M_TEXT]
  mov rcx, [r15 + M_LEN]
  call set_cell
.placed:
  mov rdi, [r15 + M_TEXT]
  call heap_free
  add r15, M_SIZE
  dec r14
  jmp .place
.widths:
  mov edi, [S_AXIS]
  mov esi, [S_AT]
  mov edx, [S_DELTA]
  call adjust_other_sheets
  mov edi, [S_AXIS]
  mov esi, [S_AT]
  mov edx, [S_DELTA]
  call move_styles
  cmp dword [S_AXIS], 0
  jne .columns_moved
  ; rows: remember the heights of deleted ones, then move the rest
  cmp dword [S_DELTA], 0
  jg .rows_shift
  mov r14d, [S_AT]
.lost_row:
  mov eax, [S_AT]
  sub eax, [S_DELTA]
  cmp r14d, eax
  jae .rows_shift
  mov edi, r14d
  call height_of
  cmp eax, DEFAULT_HEIGHT
  je .next_row
  mov r15d, eax
  xor edi, edi
  xor esi, esi
  call record
  mov dword [rax + U_KIND], KIND_HEIGHT
  mov [rax + U_COL], r14d
  mov [rax + U_NEWLEN], r15
.next_row:
  inc r14d
  jmp .lost_row
.rows_shift:
  xor edi, edi
  xor esi, esi
  call record
  mov dword [rax + U_KIND], KIND_HSHIFT
  mov ecx, [S_AT]
  mov [rax + U_COL], ecx
  movsxd rcx, dword [S_DELTA]
  mov [rax + U_NEWLEN], rcx
  mov rdi, [sheet]
  mov esi, [S_AT]
  mov edx, [S_DELTA]
  call sheet_shift_heights
  jmp .free
.columns_moved:
  ; the widths of deleted columns, so that undo can give them back
  cmp dword [S_DELTA], 0
  jg .shifted
  mov r14d, [S_AT]
.lost:
  mov eax, [S_AT]
  sub eax, [S_DELTA]
  cmp r14d, eax
  jae .shifted
  mov edi, r14d
  call width_of
  cmp eax, DEFAULT_WIDTH
  je .next_lost
  mov r15d, eax
  xor edi, edi
  xor esi, esi
  call record
  mov dword [rax + U_KIND], KIND_WIDTH
  mov [rax + U_COL], r14d
  mov [rax + U_NEWLEN], r15
.next_lost:
  inc r14d
  jmp .lost
.shifted:
  ; remembered in the history, so that undo moves the widths back
  xor edi, edi
  xor esi, esi
  call record
  mov dword [rax + U_KIND], KIND_SHIFT
  mov ecx, [S_AT]
  mov [rax + U_COL], ecx
  movsxd rcx, dword [S_DELTA]
  mov [rax + U_NEWLEN], rcx
  mov rdi, [sheet]
  mov esi, [S_AT]
  mov edx, [S_DELTA]
  call sheet_shift_widths
.free:
  mov rdi, [S_LIST]
  call heap_free
  mov dword [dirty], 1
.done:
  EPILOG
.too_big:
  lea rax, [s_toomuch]
  mov [message], rax
  EPILOG
ENDPROC restructure

; lines_command(edi=0 rows / 1 columns, esi=1 insert / -1 delete): as many as
; are selected
PROC lines_command, 32
  mov r12d, edi
  mov r13d, esi
  call commit
  lea rdi, [LOC]
  call selection
  mov eax, r12d
  shl eax, 2
  mov r14d, [LOC + rax]           ; first selected
  mov r15d, [LOC + rax + 8]
  sub r15d, r14d
  inc r15d                        ; how many
  cmp r15d, 10000
  ja .done
  imul r15d, r13d
  mov edi, r12d
  mov esi, r14d
  mov edx, r15d
  call restructure
.done:
  EPILOG
ENDPROC lines_command

; ----------------------------------------------------------------- clipboard
; copy_selection(edi=1 cut): shown values (copy) or typed text (cut), TSV
PROC copy_selection, 64
  mov [LOC + 32], edi
  lea rdi, [LOC]
  call selection
  lea rdi, [LOC]
  call cells_in
  cmp rax, CLIP_CELLS
  ja .too_big
  mov rdi, [copy_text]
  call heap_free
  mov qword [copy_text], 0
  mov qword [copy_len], 0
  mov qword [LOC + 40], 0         ; capacity
  mov rdi, [sheet]
  call sheet_recalc
  mov r12d, [LOC]
.row:
  mov r13d, [LOC + 4]
.column:
  cmp dword [LOC + 32], 0
  jne .typed
  mov rdi, [sheet]
  mov esi, r12d
  mov edx, r13d
  lea rcx, [cell_buf]
  mov r8d, TEXT_MAX
  call sheet_display
  jmp .got
.typed:
  mov edi, r12d
  mov esi, r13d
  lea rdx, [cell_buf]
  call typed
.got:
  mov r14, rax                    ; length
  mov rax, [copy_len]
  lea rax, [rax + r14 + 2]
  cmp rax, [LOC + 40]
  jbe .fits
  lea r15, [rax * 2 + 1024]
  mov rdi, [copy_text]
  mov rsi, r15
  call heap_realloc
  test rax, rax
  jz .too_big
  mov [copy_text], rax
  mov [LOC + 40], r15
.fits:
  mov rdi, [copy_text]
  add rdi, [copy_len]
  lea rsi, [cell_buf]
  mov rcx, r14
  rep movsb
  add [copy_len], r14
  cmp r13d, [LOC + 12]
  jae .row_end
  mov byte [rdi], 9
  inc qword [copy_len]
  inc r13d
  jmp .column
.row_end:
  cmp r12d, [LOC + 8]
  jae .store
  mov byte [rdi], 10
  inc qword [copy_len]
  inc r12d
  jmp .row
.store:
  cmp dword [offscreen], 0
  jne .remember
  mov rdi, [copy_text]
  mov rsi, [copy_len]
  call clip_set
.remember:
  mov dword [copied], 0
  cmp dword [LOC + 32], 0
  jne .cut
  mov eax, [cur_sheet]
  mov [copy_sheet], eax
  mov dword [copied], 1           ; paste moves the references along
  movups xmm0, [LOC]
  movups [copy_range], xmm0
  EPILOG
.cut:
  call clear_selection
  EPILOG
.too_big:
  lea rax, [s_toomuch]
  mov [message], rax
  EPILOG
ENDPROC copy_selection

; paste_cells(): relative copy of what we copied
PROC paste_cells, 64
  lea rdi, [LOC]
  call selection                  ; target
  mov eax, [copy_range + 8]
  sub eax, [copy_range]
  mov [LOC + 32], eax             ; source height - 1
  mov eax, [copy_range + 12]
  sub eax, [copy_range + 4]
  mov [LOC + 36], eax             ; source width - 1
  ; a single copied cell fills the whole selection
  mov eax, [LOC + 32]
  or eax, [LOC + 36]
  jz .sized
  mov eax, [LOC]
  add eax, [LOC + 32]
  mov [LOC + 8], eax
  mov eax, [LOC + 4]
  add eax, [LOC + 36]
  mov [LOC + 12], eax
.sized:
  lea rdi, [LOC]
  call cells_in
  cmp rax, CLIP_CELLS
  ja .too_big
  call begin_action
  mov r12d, [LOC]
.row:
  mov r13d, [LOC + 4]
.column:
  mov edi, r12d
  mov esi, r13d
  call record
  mov rbx, rax
  ; the source cell for this position
  mov eax, r12d
  sub eax, [LOC]
  xor edx, edx
  mov ecx, [LOC + 32]
  inc ecx
  div ecx
  add edx, [copy_range]
  mov r14d, edx
  mov eax, r13d
  sub eax, [LOC + 4]
  xor edx, edx
  mov ecx, [LOC + 36]
  inc ecx
  div ecx
  add edx, [copy_range + 4]
  mov rdi, [sheet]
  mov esi, r14d
  mov ecx, r12d
  mov r8d, r13d
  mov [LOC + 40], esi
  mov [LOC + 44], edx
  call sheet_copy
  mov rdi, rbx
  call recorded
  mov rdi, [sheet]
  mov esi, [LOC + 40]
  mov edx, [LOC + 44]
  call sheet_style
  mov edx, eax
  mov edi, r12d
  mov esi, r13d
  call restyle_cell
  inc r13d
  cmp r13d, [LOC + 12]
  jbe .column
  inc r12d
  cmp r12d, [LOC + 8]
  jbe .row
  mov eax, [LOC + 8]              ; show what was filled
  mov [anc_row], eax
  mov eax, [LOC + 12]
  mov [anc_col], eax
  EPILOG
.too_big:
  lea rax, [s_toomuch]
  mov [message], rax
  EPILOG
ENDPROC paste_cells

; paste_text(rdi=tab separated text, rsi=length): verbatim, from the cursor
PROC paste_text, 48
  mov r12, rdi
  lea r13, [rdi + rsi]
  call begin_action
  mov eax, [cur_row]
  mov [LOC], eax                  ; row
  mov eax, [cur_col]
  mov [LOC + 4], eax              ; column
  mov dword [LOC + 8], 0          ; cells done
.cell:
  cmp r12, r13
  jae .done
  mov r14, r12
.find:
  cmp r14, r13
  jae .found
  cmp byte [r14], 9
  je .found
  cmp byte [r14], 10
  je .found
  inc r14
  jmp .find
.found:
  mov r15, r14
  sub r15, r12
  test r15, r15
  jz .set
  cmp byte [r14 - 1], 13          ; CRLF from Windows
  jne .set
  dec r15
.set:
  cmp r15, TEXT_MAX
  ja .done
  inc dword [LOC + 8]
  cmp dword [LOC + 8], CLIP_CELLS
  ja .done
  mov edi, [LOC]
  mov esi, [LOC + 4]
  mov rdx, r12
  mov rcx, r15
  call set_cell
  cmp r14, r13
  jae .done
  lea r12, [r14 + 1]
  cmp byte [r14], 9
  jne .next_row
  inc dword [LOC + 4]
  jmp .cell
.next_row:
  inc dword [LOC]
  mov eax, [cur_col]
  mov [LOC + 4], eax
  jmp .cell
.done:
  EPILOG
ENDPROC paste_text

PROC paste
  call commit
  cmp dword [offscreen], 0
  jne .headless
  call clip_get
  mov r12, rax
  mov r13, rdx
  test r12, r12
  jz .done
  ; is it still what we copied, on this sheet?
  cmp dword [copied], 0
  je .foreign
  mov eax, [copy_sheet]
  cmp eax, [cur_sheet]
  jne .foreign
  cmp r13, [copy_len]
  jne .foreign
  mov rsi, [copy_text]
  mov rdi, r12
  mov rcx, r13
  repe cmpsb
  jne .foreign
  mov rdi, r12
  call heap_free
  call paste_cells
  EPILOG
.foreign:
  mov rdi, r12
  mov rsi, r13
  call paste_text
  mov rdi, r12
  call heap_free
  EPILOG
.headless:
  cmp dword [copied], 0
  je .own_text
  mov eax, [copy_sheet]
  cmp eax, [cur_sheet]
  jne .own_text
  call paste_cells
  EPILOG
.own_text:
  mov rdi, [copy_text]
  test rdi, rdi
  jz .done
  mov rsi, [copy_len]
  call paste_text
.done:
  EPILOG
ENDPROC paste

; fill_down(): the first selected row into the rows below it
%include "apps/excel/sort.inc"

; toggle_merge(): merge the selected cells into one; the same range again, or one
; cell inside a range, splits it
PROC toggle_merge
  lea rdi, [merge_box]
  call selection
  mov rdi, [sheet]
  mov esi, [merge_box]
  mov edx, [merge_box + 4]
  call sheet_merge_at
  test rax, rax
  jz .merge
  mov ecx, [rax]
  cmp ecx, [merge_box]
  jne .merge
  mov ecx, [rax + 4]
  cmp ecx, [merge_box + 4]
  jne .merge
  mov ecx, [rax + 8]
  cmp ecx, [merge_box + 8]
  jne .merge
  mov ecx, [rax + 12]
  cmp ecx, [merge_box + 12]
  jne .merge
  jmp .split
.merge:
  mov rdi, [sheet]
  mov esi, [merge_box]
  mov edx, [merge_box + 4]
  mov ecx, [merge_box + 8]
  mov r8d, [merge_box + 12]
  call sheet_merge_add
  test eax, eax
  jz .one_cell
  mov eax, [merge_box]
  mov [cur_row], eax
  mov [anc_row], eax
  mov eax, [merge_box + 4]
  mov [cur_col], eax
  mov [anc_col], eax
  jmp .done
.one_cell:
  mov rdi, [sheet]
  mov esi, [cur_row]
  mov edx, [cur_col]
  call sheet_merge_remove
  jmp .done
.split:
  mov rdi, [sheet]
  mov esi, [merge_box]
  mov edx, [merge_box + 4]
  call sheet_merge_remove
.done:
  mov dword [dirty], 1
  EPILOG
ENDPROC toggle_merge

; toggle_freeze(): freeze the rows above and the columns left of the cursor,
; or let go of what is frozen
PROC toggle_freeze
  mov eax, [frozen_rows]
  or eax, [frozen_cols]
  jnz .let_go
  mov eax, [cur_row]
  cmp eax, MAX_FROZEN_ROWS
  jbe .rows_ok
  mov eax, MAX_FROZEN_ROWS
.rows_ok:
  mov [frozen_rows], eax
  mov eax, [cur_col]
  cmp eax, MAX_FROZEN_COLS
  jbe .cols_ok
  mov eax, MAX_FROZEN_COLS
.cols_ok:
  mov [frozen_cols], eax
  mov eax, [frozen_rows]
  cmp [top_row], eax
  jae .top_ok
  mov [top_row], eax
.top_ok:
  mov eax, [frozen_cols]
  cmp [left_col], eax
  jae .stored
  mov [left_col], eax
  jmp .stored
.let_go:
  mov dword [frozen_rows], 0
  mov dword [frozen_cols], 0
.stored:
  mov ecx, [frozen_cols]
  shl ecx, 16
  or ecx, [frozen_rows]
  mov rax, [sheet]
  mov [rax + SH_FROZEN], ecx
  mov dword [dirty], 1
  EPILOG
ENDPROC toggle_freeze

PROC draw_ime_button
  mov rdi, [cmds]
  mov esi, [view_w]
  mov edx, [view_h]
  mov ecx, [ime]
  mov r8d, [zoom_index]
  inc r8d
  mov r9d, 6
  call ui_status
  EPILOG
ENDPROC draw_ime_button

; status_hit(edi=x, esi=y) -> eax=what the status bar has there (see ui_status)
PROC status_hit
  mov edx, [view_w]
  mov ecx, [view_h]
  call ui_pointer
  xor edi, edi
  mov esi, [view_w]
  mov edx, [view_h]
  mov ecx, [ime]
  mov r8d, [zoom_index]
  inc r8d
  mov r9d, 6
  call ui_status
  EPILOG
ENDPROC status_hit

; fit_column(edi=column): as wide as its widest text (of the first 5000 rows)
PROC fit_column, 16
  mov r12d, edi
  call commit
  mov rdi, [sheet]
  call extent                     ; eax=last row
  inc eax                         ; -1: no cells
  cmp eax, 5000
  jbe .rows
  mov eax, 5000
.rows:
  mov r13d, eax
  mov r15d, MIN_WIDTH             ; the widest so far
  xor r14d, r14d
.row:
  cmp r14d, r13d
  jae .done_rows
  mov rdi, [sheet]
  mov esi, r14d
  mov edx, r12d
  lea rcx, [out_buf]
  mov r8d, 400
  call sheet_display
  test rax, rax
  jz .next
  lea rdi, [out_buf]
  mov rsi, rax
  mov edx, FONT | (8 << 16)
  call text_measure
  add eax, 14                     ; a margin each side
  cmp eax, r15d
  cmova r15d, eax
.next:
  inc r14d
  jmp .row
.done_rows:
  cmp r15d, MAX_WIDTH_PX
  jbe .set
  mov r15d, MAX_WIDTH_PX
.set:
  mov rdi, [sheet]
  mov esi, r12d
  mov edx, r15d
  call sheet_set_width
  mov dword [dirty], 1
  EPILOG
ENDPROC fit_column

; ----------------------------------------------------------------- scrollbars
; scroll_metrics(edi=0 rows, 1 columns) -> eax=how many there are (the used
; ones and some spare), edx=how many show, ecx=the first shown
PROC scroll_metrics
  mov ebx, edi
  mov rdi, [sheet]
  call extent                     ; eax=last row, edx=last column, -1 if empty
  mov r12d, eax
  test ebx, ebx
  jz .rows
  mov r12d, edx
  call grid_cols
  mov r13d, eax
  mov r14d, [left_col]
  mov r15d, [frozen_cols]
  jmp .sum
.rows:
  call grid_rows
  mov r13d, eax
  mov r14d, [top_row]
  mov r15d, [frozen_rows]
.sum:
  sub r13d, r15d                  ; the bar covers what scrolls, after the frozen ones
  cmp r13d, 1
  jge .shown
  mov r13d, 1
.shown:
  sub r14d, r15d
  mov eax, r12d
  inc eax                         ; -1 becomes 0
  sub eax, r15d
  jns .have
  xor eax, eax
.have:
  lea ecx, [r14 + r13]
  cmp eax, ecx
  cmovb eax, ecx
  add eax, SB_SPARE
  mov edx, r13d
  mov ecx, r14d
  EPILOG
ENDPROC scroll_metrics

; scroll_track(edi=0 vertical, 1 horizontal) -> eax=start, edx=length
LEAF scroll_track
  test edi, edi
  jnz .across
  mov eax, GRID_Y
  mov edx, [view_h]
  sub edx, STATUS_H + SB + GRID_Y
  ret
.across:
  mov eax, HEAD_W
  mov edx, [view_w]
  sub edx, SB + HEAD_W
  ret

; thumb(edi=axis) -> eax=start, edx=length of the thumb on screen
PROC thumb
  mov ebx, edi
  call scroll_metrics             ; eax=total, edx=visible, ecx=first
  mov r12d, eax
  mov r13d, edx
  mov r14d, ecx
  mov edi, ebx
  call scroll_track
  mov r15d, eax                   ; start
  mov ecx, edx                    ; length of the track
  mov eax, r13d
  imul rax, rcx
  xor edx, edx
  div r12                         ; thumb length
  cmp eax, 24
  jae .long
  mov eax, 24
.long:
  cmp eax, ecx
  cmova eax, ecx
  mov r13d, eax
  mov eax, r14d
  imul rax, rcx
  xor edx, edx
  div r12
  mov edx, ecx
  sub edx, r13d
  cmp eax, edx
  cmova eax, edx
  add eax, r15d
  mov edx, r13d
  EPILOG
ENDPROC thumb

PROC draw_scrollbars, 16
  xor r12d, r12d                  ; vertical, then horizontal
.bar:
  mov edi, r12d
  call scroll_track
  mov r13d, eax
  mov r14d, edx
  test r12d, r12d
  jnz .horizontal
  mov esi, [view_w]
  sub esi, SB
  mov edx, r13d
  mov ecx, SB
  mov r8d, r14d
  jmp .track
.horizontal:
  mov esi, r13d
  mov edx, [view_h]
  sub edx, STATUS_H + SB
  mov ecx, r14d
  mov r8d, SB
.track:
  mov [LOC], esi
  mov [LOC + 4], edx
  mov rdi, [cmds]
  mov r9d, [g_tokens + TK_RIBBON * 4]
  call cmd_rect
  mov edi, r12d
  call thumb
  mov r13d, eax
  mov r14d, edx
  test r12d, r12d
  jnz .thumb_across
  mov esi, [LOC]
  add esi, 2
  mov edx, r13d
  mov ecx, SB - 4
  mov r8d, r14d
  jmp .thumb
.thumb_across:
  mov esi, r13d
  mov edx, [LOC + 4]
  add edx, 2
  mov ecx, r14d
  mov r8d, SB - 4
.thumb:
  mov rdi, [cmds]
  mov r9d, [g_tokens + TK_BORDER * 4]
  call cmd_rect
  inc r12d
  cmp r12d, 2
  jb .bar
  mov rdi, [cmds]                 ; the corner where they meet
  mov esi, [view_w]
  sub esi, SB
  mov edx, [view_h]
  sub edx, STATUS_H + SB
  mov ecx, SB
  mov r8d, SB
  mov r9d, [g_tokens + TK_RIBBON * 4]
  call cmd_rect
  EPILOG
ENDPROC draw_scrollbars

; scroll_hit(edi=x, esi=y) -> eax=1 on the vertical bar, 2 on the horizontal
PROC scroll_hit
  mov r12d, edi
  mov r13d, esi
  mov eax, [view_w]
  sub eax, SB
  cmp r12d, eax
  jl .not_vertical
  xor edi, edi
  call scroll_track
  cmp r13d, eax
  jl .none
  add eax, edx
  cmp r13d, eax
  jge .none
  mov eax, 1
  EPILOG
.not_vertical:
  mov eax, [view_h]
  sub eax, STATUS_H + SB
  cmp r13d, eax
  jl .none
  mov edi, 1
  call scroll_track
  cmp r12d, eax
  jl .none
  add eax, edx
  cmp r12d, eax
  jge .none
  mov eax, 2
  EPILOG
.none:
  xor eax, eax
  EPILOG
ENDPROC scroll_hit

; scroll_to(edi=0 vertical / 1 horizontal, esi=pointer position): the thumb's
; middle goes to the pointer
PROC scroll_to
  mov ebx, edi
  mov r12d, esi
  call scroll_metrics
  mov r13d, eax                   ; total
  mov edi, ebx
  call thumb
  mov r14d, edx                   ; thumb length
  mov edi, ebx
  call scroll_track
  mov ecx, r12d
  sub ecx, eax
  mov eax, r14d
  shr eax, 1
  sub ecx, eax                    ; where the thumb's start would be
  jns .positive
  xor ecx, ecx
.positive:
  mov eax, ecx
  imul rax, r13
  mov edi, ebx
  push rax
  call scroll_track
  pop rax
  sub edx, 1
  jns .track
  mov edx, 1
.track:
  mov r8, rdx
  xor edx, edx
  div r8                          ; first row or column
  mov ecx, 0x7FFFFFFF
  cmp rax, rcx
  cmova eax, ecx
  test ebx, ebx
  jnz .column
  add eax, [frozen_rows]
  mov [top_row], eax
  EPILOG
.column:
  add eax, [frozen_cols]
  mov [left_col], eax
  EPILOG
ENDPROC scroll_to

; more_decimals(edi=+1 or -1): one digit more or fewer after the point in the
; format of the cursor's cell, for the whole selection
PROC more_decimals
  mov r12d, edi
  mov rdi, [sheet]
  mov esi, [cur_row]
  mov edx, [cur_col]
  call sheet_style
  and eax, CS_FORMAT
  shr eax, 10
  mov ecx, eax
  and ecx, 15                     ; kind
  cmp ecx, 5
  jae .done                       ; dates have no digits to change
  test ecx, ecx
  jnz .have_kind
  mov ecx, 1                      ; general numbers become fixed ones
  mov edx, 1                      ; (a digit more than none, from 0 digits)
  jmp .digits
.have_kind:
  mov edx, eax
  shr edx, 4
  and edx, 15                     ; digits + 1, or 0 for the usual
  jnz .digits
  mov edx, 1                      ; the usual digits
  cmp ecx, 1
  je .usual_two
  cmp ecx, 4
  jne .digits
.usual_two:
  mov edx, 3
.digits:
  add edx, r12d
  cmp edx, 1
  jge .least_ok
  mov edx, 1                      ; no digits is the least
.least_ok:
  cmp edx, 9
  jle .most_ok
  mov edx, 9                      ; eight is the most
.most_ok:
  shl edx, 4
  or edx, ecx
  shl edx, 10
  mov esi, edx
  mov edi, CS_FORMAT
  call apply_style
.done:
  EPILOG
ENDPROC more_decimals

PROC fill_down, 32
  lea rdi, [LOC]
  call selection
  lea rdi, [LOC]
  call cells_in
  cmp rax, CLIP_CELLS
  ja .done
  mov eax, [LOC]
  cmp eax, [LOC + 8]
  je .done
  call begin_action
  mov r13d, [LOC + 4]
.column:
  mov r12d, [LOC]
.row:
  inc r12d
  cmp r12d, [LOC + 8]
  ja .next_column
  mov edi, r12d
  mov esi, r13d
  call record
  mov rbx, rax
  mov rdi, [sheet]
  mov esi, [LOC]
  mov edx, r13d
  mov ecx, r12d
  mov r8d, r13d
  call sheet_copy
  mov rdi, rbx
  call recorded
  mov rdi, [sheet]
  mov esi, [LOC]
  mov edx, r13d
  call sheet_style
  mov edx, eax
  mov edi, r12d
  mov esi, r13d
  call restyle_cell
  jmp .row
.next_column:
  inc r13d
  cmp r13d, [LOC + 12]
  jbe .column
.done:
  EPILOG
ENDPROC fill_down

; auto_sum(): a selected column gets its total underneath, else "=SUM("
PROC auto_sum, 32
  call commit
  lea rdi, [LOC]
  call selection
  mov eax, [LOC]
  cmp eax, [LOC + 8]
  je .type
  mov eax, [LOC + 4]
  cmp eax, [LOC + 12]
  jne .type
  lea rdi, [number]
  lea rsi, [s_sumopen]
  call str_append
  mov rdi, rax
  mov esi, [LOC]
  mov edx, [LOC + 4]
  call ref_name
  mov byte [rax], ':'
  lea rdi, [rax + 1]
  mov esi, [LOC + 8]
  mov edx, [LOC + 4]
  call ref_name
  mov byte [rax], ')'
  lea rbx, [rax + 1]
  mov edi, [LOC + 8]
  inc edi
  mov esi, [LOC + 4]
  xor edx, edx
  call move_to
  call begin_action
  mov edi, [cur_row]
  mov esi, [cur_col]
  lea rdx, [number]
  mov rcx, rbx
  sub rcx, rdx
  call set_cell
  EPILOG
.type:
  xor edi, edi
  call start_edit
  mov rdi, [caret]
  xor esi, esi
  lea rdx, [s_sumopen]
  mov ecx, 5
  call edit_replace
  EPILOG
ENDPROC auto_sum

; --------------------------------------------------------------------- files
LEAF set_filename
  lea rdx, [name_buf]
  mov [filename], rdx
  mov ecx, 4199
.copy:
  mov al, [rdi]
  test al, al
  jz .done
  mov [rdx], al
  inc rdi
  inc rdx
  dec ecx
  jnz .copy
.done:
  mov byte [rdx], 0
  ret

; separator_for(rdi=path) -> eax=',' for .csv, 9 for .tsv, 0 otherwise
PROC separator_for
  mov rbx, rdi
  call cstr_len
  cmp rax, 4
  jb .none
  mov eax, [rbx + rax - 4]
  or eax, 0x20202000
  cmp eax, ".csv"
  je .comma
  cmp eax, ".tsv"
  je .tab
.none:
  xor eax, eax
  EPILOG
.comma:
  mov eax, ','
  EPILOG
.tab:
  mov eax, 9
  EPILOG
ENDPROC separator_for

; read_sheet(rdi=path) -> rax=sheet, or 0 with rdx=0 for a missing file and
; rdx=1 for one that cannot be read or is damaged
PROC read_sheet
  call sheet_font
  mov byte [rax], 0              ; until the file says otherwise
  call sheet_flags
  mov dword [rax], 0
  mov r12, rdi
  call pal_read_file
  test rax, rax
  jnz .read
  EPILOG
.read:
  mov r13, rax
  mov r14, rdx
  cmp r14, 8
  jb .csv
  cmp dword [r13], "SFBO"
  jne .single
  mov rdi, r13
  mov rsi, r14
  call read_book
  mov rbx, rax
  mov rdi, r13
  call heap_free
  mov rax, rbx
  mov edx, 1
  EPILOG
.single:
  cmp dword [r13], "SFSH"
  jne .csv
  mov rdi, r13
  mov rsi, r14
  call sheet_deserialize
  mov rbx, rax
  jmp .release
.csv:
  mov rdi, r12
  call separator_for
  mov r15d, eax
  test eax, eax
  jnz .import
  mov r15d, ','
  test r14, r14
  jz .import                      ; an empty file is an empty sheet
  xor ebx, ebx                    ; not a name we import
  jmp .release
.import:
  call sheet_new
  mov rbx, rax
  test rax, rax
  jz .release
  mov rdi, rax
  mov rsi, r13
  mov rdx, r14
  mov ecx, r15d
  xor r8d, r8d
  xor r9d, r9d
  call csv_import
  test eax, eax
  jnz .release
  mov rdi, rbx
  call sheet_free
  xor ebx, ebx
.release:
  mov [staged], rbx
  mov dword [staged_count], 1
  mov rdi, r13
  call heap_free
  mov rax, rbx
  mov edx, 1
  EPILOG
ENDPROC read_sheet

; write_sheet(rdi=sheet, rsi=path) -> eax=1
PROC write_sheet
  mov r12, rdi
  mov r13, rsi
  mov rdi, rsi
  call separator_for
  mov r14d, eax
  mov rdi, r12
  test eax, eax
  jz .native
  xor esi, esi
  mov edx, r14d
  call csv_export
  jmp .write
.native:
  call sheet_serialize
.write:
  test rax, rax
  jz .fail
  mov rbx, rax
  mov rdi, r13
  mov rsi, rax
  call pal_write_file             ; rdx already holds the length
  mov r12d, eax
  mov rdi, rbx
  call heap_free
  mov eax, r12d
  EPILOG
.fail:
  xor eax, eax
  EPILOG
ENDPROC write_sheet

PROC reset_state
  call history_clear
  xor eax, eax
  mov [cur_row], eax
  mov [cur_col], eax
  mov [anc_row], eax
  mov [anc_col], eax
  mov [zoom_index], eax
  mov [frozen_rows], eax          ; what the file froze, if it did
  mov [frozen_cols], eax
  mov rcx, [sheet]
  test rcx, rcx
  jz .unfrozen
  mov ecx, [rcx + SH_FROZEN]
  movzx edx, cx
  mov [frozen_rows], edx
  shr ecx, 16
  mov [frozen_cols], ecx
.unfrozen:
  mov eax, [frozen_rows]
  mov [top_row], eax
  mov eax, [frozen_cols]
  mov [left_col], eax
  xor eax, eax
  mov [editing], eax
  mov [dirty], eax
  mov [copied], eax
  mov [message], rax
  EPILOG
ENDPROC reset_state

; load(rdi=path or "") -> eax=1; on failure the current sheet stays
PROC load
  mov r12, rdi
  cmp byte [r12], 0
  je .new
  call read_sheet
  test rax, rax
  jnz .loaded
  test rdx, rdx
  jnz .failed
.new:
  call sheet_font                 ; a new document has the built-in font and landscape pages
  mov byte [rax], 0
  call sheet_flags
  mov dword [rax], 0
  call sheet_new
  test rax, rax
  jz .failed
  mov [staged], rax
  mov dword [staged_count], 1
.loaded:
  call install_staged
  mov rdi, r12
  call set_filename
  call reset_state
  call apply_doc_font
  mov eax, 1
  EPILOG
.failed:
  lea rax, [s_cannot]
  mov [message], rax
  xor eax, eax
  EPILOG
ENDPROC load

PROC save
  mov rax, [filename]
  cmp byte [rax], 0
  je .fail
  mov rdi, rax
  call separator_for
  test eax, eax
  jnz .values
  mov rdi, [filename]
  call write_book
  jmp .written
.values:
  mov rdi, [sheet]
  mov rsi, [filename]
  call write_sheet
.written:
  test eax, eax
  jz .fail
  mov dword [dirty], 0
  mov rdi, [filename]
  call separator_for
  lea rcx, [s_saved]
  test eax, eax
  jz .shown
  lea rcx, [s_savedcsv]
.shown:
  mov [message], rcx
  mov eax, 1
  EPILOG
.fail:
  lea rax, [s_failed]
  mov [message], rax
  xor eax, eax
  EPILOG
ENDPROC save

PROC open_dialog                  ; edi=DLG_*
  mov ebx, edi
  cmp ebx, DLG_SAVE
  ja .drawn
  cmp dword [offscreen], 0
  jne .drawn
  mov edi, ebx
  mov rsi, [filename]
  call dlg_native
  cmp eax, -1
  je .drawn
  mov edi, ebx
  mov esi, eax
  call dialog_done
  EPILOG
.drawn:
  mov edi, [view_w]
  mov esi, [view_h]
  call dlg_set_view
  mov edi, ebx
  mov rsi, [filename]
  call dlg_open
  EPILOG
ENDPROC open_dialog

PROC proceed
  mov ebx, [pending]
  mov dword [pending], ACT_NONE
  cmp ebx, ACT_RECENT
  jne .not_recent
  lea rdi, [recent_path]
  call load
  EPILOG
.not_recent:
  cmp ebx, ACT_NEW
  jne .not_new
  lea rdi, [s_empty]
  call load
  EPILOG
.not_new:
  cmp ebx, ACT_OPEN
  jne .not_open
  mov edi, DLG_OPEN
  call open_dialog
  EPILOG
.not_open:
  cmp ebx, ACT_CLOSE
  jne .done
  mov dword [quitting], 1
.done:
  EPILOG
ENDPROC proceed

PROC request                      ; edi=ACT_*
  mov ebx, edi
  call commit
  mov [pending], ebx
  cmp dword [dirty], 0
  je .now
  mov edi, DLG_UNSAVED
  call open_dialog
  EPILOG
.now:
  call proceed
  EPILOG
ENDPROC request

PROC save_command                 ; edi=1 for "save as"
  mov ebx, edi
  call commit_rename
  call commit
  test ebx, ebx
  jnz .ask
  mov rax, [filename]
  cmp byte [rax], 0
  je .ask
  call save
  EPILOG
.ask:
  mov edi, DLG_SAVE
  call open_dialog
  EPILOG
ENDPROC save_command

PROC dialog_done                  ; edi=dialog, esi=result
  mov r12d, edi
  mov r13d, esi
  cmp r13d, DLG_PENDING
  je .done
  cmp r13d, DLG_CANCEL
  jne .answered
  mov dword [pending], ACT_NONE
  EPILOG
.answered:
  cmp r12d, DLG_UNSAVED
  jne .file
  cmp r13d, DLG_OTHER
  jne .save_first
  mov dword [dirty], 0
  call proceed
  EPILOG
.save_first:
  mov rax, [filename]
  cmp byte [rax], 0
  jne .save_named
  mov edi, DLG_SAVE
  call open_dialog
  EPILOG
.save_named:
  call save
  test eax, eax
  jz .abandon
  call proceed
  EPILOG
.file:
  cmp r12d, DLG_OPEN
  jne .saved_as
  call dlg_path
  mov rdi, rax
  call load
  EPILOG
.saved_as:
  call dlg_path
  mov rdi, rax
  call set_filename
  call save
  test eax, eax
  jz .abandon
  call proceed
  EPILOG
.abandon:
  mov dword [pending], ACT_NONE
.done:
  EPILOG
ENDPROC dialog_done

; ------------------------------------------------------------------ commands
PROC command                      ; edi=CMD_* or tab
  mov ebx, edi
  mov qword [message], 0
  cmp ebx, UI_TAB_BASE
  jb .command
  lea edi, [rbx - UI_TAB_BASE]
  call ui_set_tab
  EPILOG
.command:
  %macro ON 2
    cmp ebx, %1
    je %2
  %endmacro
  ON CMD_COPY, .copy
  ON CMD_CUT, .cut
  ON CMD_PASTE, .paste
  ON CMD_UNDO, .undo
  ON CMD_REDO, .redo
  ON CMD_SUM, .sum
  ON CMD_BOLD, .bold
  ON CMD_ITALIC, .italic
  ON CMD_UNDERLINE, .underline
  ON CMD_BORDERS, .borders
  ON CMD_FREEZE, .freeze
  ON CMD_MERGE, .merge
  ON CMD_WRAP, .wrap
  ON CMD_SIZE_UP, .size_up
  ON CMD_VTOP, .v_top
  ON CMD_NEXT_FONT, .next_font
  ON CMD_ORIENT, .orient
  ON CMD_FILTER, .filter
  ON CMD_UNFILTER, .unfilter
  ON CMD_CHART_COLUMN, .chart_column
  ON CMD_CHART_LINE, .chart_line
  ON CMD_CHART_PIE, .chart_pie
  ON CMD_CHART_BIGGER, .chart_bigger
  ON CMD_CHART_SMALLER, .chart_smaller
  ON CMD_FIND, .find_open
  ON CMD_REPLACE, .replace_open
  ON CMD_XFIND, .find_open
  ON CMD_XREPLACE, .replace_open
  ON CMD_CELL_SERIF, .cell_serif
  ON CMD_VMID, .v_mid
  ON CMD_VBOT, .v_bottom
  ON CMD_SIZE_DOWN, .size_down
  ON CMD_LEFT, .left
  ON CMD_CENTER, .center
  ON CMD_RIGHT, .right
  ON CMD_CURRENCY, .currency
  ON CMD_DATE_FMT, .date_format
  ON CMD_DEC_MORE, .decimals_more
  ON CMD_DEC_LESS, .decimals_less
  mov eax, ebx
  sub eax, CMD_FMT
  cmp eax, 4
  jb .format
  mov eax, ebx
  sub eax, CMD_COLOR
  cmp eax, 8
  jb .colour
  mov eax, ebx
  sub eax, CMD_CELLFILL
  cmp eax, 8
  jb .background
  ON CMD_ROW_INSERT, .row_insert
  ON CMD_ROW_DELETE, .row_delete
  ON CMD_COL_INSERT, .col_insert
  ON CMD_COL_DELETE, .col_delete
  ON CMD_EXPORT, .export
  ON CMD_FILL, .fill
  ON CMD_NEW, .new
  ON CMD_OPEN, .open
  ON CMD_SAVE, .save
  ON CMD_SAVEAS, .saveas
  ON CMD_SORT_AZ, .sort_az
  ON CMD_SORT_ZA, .sort_za
  ON CMD_THEME, .theme
  ON CMD_IME, .ime
  ON CMD_ZOOMIN, .zoom_in
  ON CMD_ZOOMOUT, .zoom_out
  EPILOG
.copy:
  call commit
  xor edi, edi
  call copy_selection
  EPILOG
.cut:
  call commit
  mov edi, 1
  call copy_selection
  EPILOG
.paste:
  call paste
  EPILOG
.undo:
  call commit
  call undo
  EPILOG
.redo:
  call commit
  call redo
  EPILOG
.export:
  call export_beside
  EPILOG
.bold:
  mov edi, CS_BOLD
  call toggle_style
  EPILOG
.italic:
  mov edi, CS_ITALIC
  call toggle_style
  EPILOG
.underline:
  mov edi, CS_UNDER
  call toggle_style
  EPILOG
.borders:
  mov edi, CS_BORDER
  call toggle_style
  EPILOG
.freeze:
  call toggle_freeze
  EPILOG
.merge:
  call toggle_merge
  EPILOG
.filter:
  call filter_by_cell
  EPILOG
.unfilter:
  call clear_filter
  EPILOG
.chart_column:
  mov edi, CHART_COLUMN
  call insert_chart
  EPILOG
.chart_line:
  mov edi, CHART_LINE
  call insert_chart
  EPILOG
.chart_pie:
  mov edi, CHART_PIE
  call insert_chart
  EPILOG
.chart_bigger:
  mov edi, 6
  call chart_resize
  EPILOG
.chart_smaller:
  mov edi, 4
  call chart_resize
  EPILOG
.find_open:
  call commit
  mov dword [find_bar], 1
  mov dword [find_field], 0
  mov qword [message], 0
  EPILOG
.replace_open:
  call commit
  mov dword [find_bar], 2
  mov dword [find_field], 0
  mov qword [message], 0
  EPILOG
.next_font:
  call fontmenu_open
  EPILOG
.orient:
  call sheet_flags
  xor dword [rax], 1
  mov dword [dirty], 1
  EPILOG
.cell_serif:
  mov edi, CS_SERIF
  call toggle_style
  EPILOG
.v_top:
  mov esi, 1 << 23
  jmp .v_set
.v_mid:
  mov esi, 2 << 23
  jmp .v_set
.v_bottom:
  xor esi, esi
.v_set:
  mov edi, CS_VALIGN
  call apply_style
  EPILOG
.size_up:
  mov edi, 1
  call cell_size
  EPILOG
.size_down:
  mov edi, -1
  call cell_size
  EPILOG
.wrap:
  mov edi, CS_WRAP
  call toggle_style
  call wrap_fit
  EPILOG
.left:
  mov esi, 1 << 2
  jmp .align
.center:
  mov esi, 2 << 2
  jmp .align
.right:
  mov esi, 3 << 2
.align:
  mov edi, CS_ALIGN
  call apply_style
  EPILOG
.currency:
  mov eax, 4                      ; kinds are in doc/number.asm
  jmp .format
.date_format:
  mov eax, 5
  jmp .format
.decimals_more:
  mov edi, 1
  call more_decimals
  EPILOG
.decimals_less:
  mov edi, -1
  call more_decimals
  EPILOG
.format:
  shl eax, 10
  mov esi, eax
  mov edi, CS_FORMAT
  call apply_style
  EPILOG
.colour:
  shl eax, 4
  mov esi, eax
  mov edi, CS_COLOUR
  call apply_style
  EPILOG
.background:
  shl eax, 7
  mov esi, eax
  mov edi, CS_FILL
  call apply_style
  EPILOG
.row_insert:
  xor edi, edi
  mov esi, 1
  call lines_command
  EPILOG
.row_delete:
  xor edi, edi
  mov esi, -1
  call lines_command
  EPILOG
.col_insert:
  mov edi, 1
  mov esi, 1
  call lines_command
  EPILOG
.col_delete:
  mov edi, 1
  mov esi, -1
  call lines_command
  EPILOG
.sum:
  call auto_sum
  EPILOG
.fill:
  call commit
  call fill_down
  EPILOG
.new:
  mov edi, ACT_NEW
  call request
  EPILOG
.open:
  mov edi, ACT_OPEN
  call request
  EPILOG
.save:
  xor edi, edi
  call save_command
  EPILOG
.saveas:
  mov edi, 1
  call save_command
  EPILOG
.sort_az:
  xor edi, edi
  call sort_block
  EPILOG
.sort_za:
  mov edi, 1
  call sort_block
  EPILOG
.theme:
  call ui_theme
  mov edi, eax
  xor edi, 1
  call ui_set_theme
  EPILOG
.zoom_in:
  cmp dword [zoom_index], 3
  jge .zoom_done
  inc dword [zoom_index]
.zoom_done:
  EPILOG
.zoom_out:
  cmp dword [zoom_index], -1
  jle .zoom_done
  dec dword [zoom_index]
  EPILOG
.ime:
  mov eax, [ime]
  inc eax
  cmp eax, 3
  jb .set_ime
  xor eax, eax
.set_ime:
  mov [ime], eax
  mov dword [nkeys], 0
  EPILOG
ENDPROC command

PROC select_all, 16
  call commit
  mov rdi, [sheet]
  lea rsi, [LOC]
  call used_bounds
  xor eax, eax
  mov [anc_row], eax
  mov [anc_col], eax
  mov eax, [LOC]
  mov [cur_row], eax
  mov eax, [LOC + 4]
  mov [cur_col], eax
  EPILOG
ENDPROC select_all

section .rodata
shortcut_letters:  db "NOSZYCXVTEPFH", 0
shortcut_commands: db CMD_NEW, CMD_OPEN, CMD_SAVE, CMD_UNDO, CMD_REDO
                   db CMD_COPY, CMD_CUT, CMD_PASTE, CMD_THEME, CMD_IME, CMD_EXPORT
                   db CMD_FIND, CMD_REPLACE
section .text

; key(edi=K_* or letter, esi=modifiers)
PROC key
  mov r12d, edi
  mov r13d, esi
  call fontmenu_close
  call popup_close
  cmp dword [find_bar], 0
  je .no_find_bar
  mov edi, r12d
  mov esi, r13d
  call find_key
  test eax, eax
  jnz .done
.no_find_bar:
  call dlg_active
  test eax, eax
  jz .no_dialog
  test r13d, MOD_CTRL
  jnz .done
  mov ebx, eax
  mov edi, r12d
  call dlg_key
  mov edi, ebx
  mov esi, eax
  call dialog_done
  EPILOG
.no_dialog:
  mov edi, r12d
  mov esi, r13d
  call ui_backstage_key
  test eax, eax
  jnz .done
  mov dword [nkeys], 0
  mov qword [message], 0
  cmp dword [renaming], 0
  je .not_renaming
  mov edi, r12d
  call rename_key
  test eax, eax
  jnz .done
.not_renaming:
  mov r14d, r13d
  shr r14d, 1
  and r14d, 1                     ; Shift extends
  cmp r12d, 0x100
  jae .special
  test r13d, MOD_CTRL
  jz .done
  cmp r12d, 'A'
  jne .not_all
  call select_all
  EPILOG
.not_all:
  cmp r12d, 'B'
  jne .not_bold
  mov edi, CMD_BOLD
  call command
  EPILOG
.not_bold:
  cmp r12d, 'I'
  jne .not_italic
  mov edi, CMD_ITALIC
  call command
  EPILOG
.not_italic:
  cmp r12d, 'D'
  jne .not_fill
  mov edi, CMD_FILL
  call command
  EPILOG
.not_fill:
  cmp r12d, 'U'
  jne .not_edit
  mov edi, 1
  call start_edit
  EPILOG
.not_edit:
  cmp r12d, 'S'
  jne .letter
  test r13d, MOD_SHIFT
  jz .letter
  mov edi, CMD_SAVEAS
  call command
  EPILOG
.letter:
  lea rax, [shortcut_letters]
  xor ecx, ecx
.find:
  cmp byte [rax + rcx], 0
  je .done
  cmp [rax + rcx], r12b
  je .found
  inc ecx
  jmp .find
.found:
  lea rax, [shortcut_commands]
  movzx edi, byte [rax + rcx]
  call command
  EPILOG

.special:
  cmp dword [editing], 0
  je .navigate
  cmp r12d, K_ESCAPE
  jne .e1
  mov dword [editing], 0
  EPILOG
.e1:
  cmp r12d, K_LEFT
  je .caret_left
  cmp r12d, K_RIGHT
  je .caret_right
  cmp r12d, K_HOME
  jne .e2
  mov qword [caret], 0
  EPILOG
.e2:
  cmp r12d, K_END
  jne .e3
  mov rax, [edit_len]
  mov [caret], rax
  EPILOG
.e3:
  cmp r12d, K_BACK
  je .erase_back
  cmp r12d, K_DELETE
  je .erase
  call commit                     ; Enter, Up, Down ... leave the cell
  cmp r12d, K_ENTER
  je .down
  jmp .navigate
.caret_left:
  lea rdi, [edit_buf]
  mov rsi, [edit_len]
  mov rdx, [caret]
  call grapheme_prev
  mov [caret], rax
  EPILOG
.caret_right:
  lea rdi, [edit_buf]
  mov rsi, [edit_len]
  mov rdx, [caret]
  call grapheme_next
  mov [caret], rax
  EPILOG
.erase_back:
  lea rdi, [edit_buf]
  mov rsi, [edit_len]
  mov rdx, [caret]
  call grapheme_prev
  mov rdi, rax
  mov rsi, [caret]
  sub rsi, rax
  xor edx, edx
  xor ecx, ecx
  call edit_replace
  EPILOG
.erase:
  lea rdi, [edit_buf]
  mov rsi, [edit_len]
  mov rdx, [caret]
  call grapheme_next
  mov rsi, rax
  sub rsi, [caret]
  mov rdi, [caret]
  xor edx, edx
  xor ecx, ecx
  call edit_replace
  EPILOG

.navigate:
  xor edi, edi                    ; rows
  xor esi, esi                    ; columns
  cmp r12d, K_UP
  jne .n1
  mov edi, -1
.n1:
  cmp r12d, K_DOWN
  jne .n2
  mov edi, 1
.n2:
  cmp r12d, K_LEFT
  jne .n3
  mov esi, -1
.n3:
  cmp r12d, K_RIGHT
  jne .n4
  mov esi, 1
.n4:
  mov eax, edi
  or eax, esi
  jz .other
  mov edx, r14d
  call step_by
  EPILOG
.other:
  cmp r12d, K_ENTER
  je .down
  cmp dword [chart_sel], 0
  je .no_chart
  cmp r12d, K_DELETE              ; a chosen chart: Delete takes it away
  je .remove_chart
  cmp r12d, K_BACK
  je .remove_chart
.no_chart:
  cmp r12d, K_DELETE
  je .clear
  cmp r12d, K_BACK
  je .clear
  cmp r12d, K_PGUP
  je .page_up
  cmp r12d, K_PGDN
  je .page_down
  cmp r12d, K_HOME
  jne .done
  mov edi, [cur_row]
  test r13d, MOD_CTRL
  jz .home
  xor edi, edi
.home:
  xor esi, esi
  mov edx, r14d
  call move_to
  EPILOG
.down:
  mov edi, 1
  xor esi, esi
  xor edx, edx
  call step_by
  EPILOG
.clear:
  call clear_selection
  EPILOG
.remove_chart:
  call chart_delete
  EPILOG
.page_up:
  call grid_rows
  sub eax, [frozen_rows]
  cmp eax, 1
  jge .up_page
  mov eax, 1
.up_page:
  neg eax
  mov edi, eax
  xor esi, esi
  mov edx, r14d
  call step_by
  EPILOG
.page_down:
  call grid_rows
  sub eax, [frozen_rows]
  cmp eax, 1
  jge .down_page
  mov eax, 1
.down_page:
  mov edi, eax
  xor esi, esi
  mov edx, r14d
  call step_by
.done:
  EPILOG
ENDPROC key

; cell_at(edi=x, esi=y) -> eax=row, edx=column (clamped into the grid)
PROC cell_at
  mov r12d, edi
  mov r13d, esi
  xor r14d, r14d                  ; slot of the column
  mov ebx, HEAD_W
.column:
  SCOL edi, r14d
  call width_of
  add ebx, eax
  cmp r12d, ebx
  jl .found
  inc r14d
  jmp .column
.found:
  SCOL r14d, r14d
  xor r15d, r15d
  mov ebx, GRID_Y
.row:
  SROW edi, r15d
  call height_of
  add ebx, eax
  cmp r13d, ebx
  jl .done
  inc r15d
  jmp .row
.done:
  SROW r15d, r15d
  mov rdi, [sheet]
  mov esi, r15d
  mov edx, r14d
  call sheet_merge_at             ; any cell of a merged range is its first
  test rax, rax
  jz .plain
  mov r15d, [rax]
  mov r14d, [rax + 4]
.plain:
  mov eax, r15d
  mov edx, r14d
  EPILOG
ENDPROC cell_at

; row_edge_at(edi=y) -> eax=row whose bottom edge is under y, or -1;
;     edx=that row's top edge
PROC row_edge_at
  mov r12d, edi
  xor r13d, r13d
  mov ebx, GRID_Y
.row:
  SROW edi, r13d
  call height_of
  mov edx, ebx
  add ebx, eax
  mov ecx, r12d
  sub ecx, ebx
  add ecx, 5
  cmp ecx, 10
  jbe .found
  cmp ebx, r12d
  jg .none
  inc r13d
  jmp .row
.found:
  SROW eax, r13d
  EPILOG
.none:
  mov eax, -1
  EPILOG
ENDPROC row_edge_at

; edge_at(edi=x) -> eax=column whose right edge is under x, or -1;
;     edx=that column's left edge
PROC edge_at
  mov r12d, edi
  xor r13d, r13d
  mov ebx, HEAD_W
.column:
  SCOL edi, r13d
  call width_of
  mov edx, ebx
  add ebx, eax
  mov ecx, r12d
  sub ecx, ebx
  add ecx, 5
  cmp ecx, 10
  jbe .found
  cmp ebx, r12d
  jg .none
  inc r13d
  jmp .column
.found:
  SCOL eax, r13d
  EPILOG
.none:
  mov eax, -1
  EPILOG
ENDPROC edge_at

; pointer_down(edi=x, esi=y)
PROC pointer_down
  mov r12d, edi
  mov r13d, esi
  call popup_is_open
  test eax, eax
  jz .no_popup
  mov edi, r12d                   ; the menu of a right click: an item, or nothing
  mov esi, r13d
  call popup_click
  test eax, eax
  jz .popup_done
  mov edi, eax
  call command
.popup_done:
  EPILOG
.no_popup:
  mov dword [dragging], 0
  mov dword [hdr_drag], 0
  mov dword [chart_drag], 0
  call fontmenu_is_open
  test eax, eax
  jz .no_font_menu
  call sheet_font                 ; a click while the list of fonts is open picks or closes it
  mov rcx, rax
  mov edi, r12d
  mov esi, r13d
  call fontmenu_click
  test eax, eax
  jz .font_menu_done
  call apply_doc_font
  mov dword [dirty], 1
  mov qword [message], 0
.font_menu_done:
  EPILOG
.no_font_menu:
  mov edi, r12d                   ; a chart under the pointer takes the click
  mov esi, r13d
  call chart_press
  test eax, eax
  jz .no_chart
  EPILOG
.no_chart:
  call dlg_active
  test eax, eax
  jz .no_dialog
  mov ebx, eax
  mov edi, r12d
  mov esi, r13d
  call dlg_click
  mov edi, ebx
  mov esi, eax
  call dialog_done
  EPILOG
.no_dialog:
  mov qword [message], 0
  mov edi, r12d
  mov esi, r13d
  mov edx, [view_w]
  mov ecx, [view_h]
  call ui_backstage_click
  cmp eax, -1
  je .no_backstage
  test eax, eax
  jz .done
  cmp eax, UI_RECENT_BASE
  jb .backstage_command
  sub eax, UI_RECENT_BASE         ; a file of the recent list
  mov edi, eax
  lea rsi, [recent_path]
  call recent_copy
  test eax, eax
  jz .done
  mov edi, ACT_RECENT
  call request
  EPILOG
.backstage_command:
  mov edi, eax
  call command
  EPILOG
.no_backstage:
  mov eax, [view_h]
  sub eax, STATUS_H
  cmp r13d, eax
  jl .above_bar
  mov edi, r12d
  mov esi, r13d
  call status_hit                 ; the input method button, the zoom
  test eax, eax
  jz .tabs_area
  cmp eax, UI_ZOOM_BASE
  jb .status_command
  sub eax, UI_ZOOM_BASE + 1
  mov [zoom_index], eax
  EPILOG
.status_command:
  mov edi, eax
  call command
  EPILOG
.tabs_area:
  mov edi, r12d
  call tab_click
  EPILOG
.above_bar:
  call commit_rename
  cmp r13d, RIBBON_H
  jge .below
  xor edi, edi
  mov esi, [view_w]
  mov edx, r12d
  mov ecx, r13d
  call ui_ribbon
  test eax, eax
  jz .done
  mov edi, eax
  call command
  EPILOG
.below:
  cmp r13d, RIBBON_H + BAR_H
  jge .grid
  cmp r12d, HEAD_W                ; the formula bar: its buttons, then the cell
  jl .done
  cmp r12d, HEAD_W + BAR_BTN
  jge .not_cancel
  cmp dword [editing], 0
  je .done
  mov dword [editing], 0          ; as Esc does
  EPILOG
.not_cancel:
  cmp r12d, HEAD_W + BAR_BTN * 2
  jge .not_accept
  call commit
  EPILOG
.not_accept:
  cmp r12d, HEAD_W + BAR_BTN * 3
  jge .field
  cmp dword [editing], 0          ; fx: a formula to be typed
  jne .done
  mov edi, 1
  call start_edit
  cmp qword [edit_len], 0
  jne .done
  mov byte [edit_buf], '='
  mov qword [edit_len], 1
  mov qword [caret], 1
  EPILOG
.field:
  cmp dword [editing], 0
  jne .done
  mov edi, 1
  call start_edit
  EPILOG
.grid:
  mov edi, r12d
  mov esi, r13d
  call scroll_hit
  test eax, eax
  jz .not_bar
  mov [scroll_drag], eax
  dec eax
  mov edi, eax
  mov esi, r12d
  test eax, eax
  jnz .bar_x
  mov esi, r13d
.bar_x:
  call scroll_to
  EPILOG
.not_bar:
  mov edi, r12d
  mov esi, r13d
  call fill_hit
  test eax, eax
  jz .not_handle
  call commit
  call fill_start
  EPILOG
.not_handle:
  cmp r13d, GRID_Y
  jge .cells
  mov edi, r12d                   ; the header: drag a border to resize
  call edge_at
  cmp eax, -1
  je .select_column
  mov r14d, eax                   ; the column
  mov r15d, edx
  call pal_ticks
  mov rcx, rax
  sub rcx, [edge_time]
  mov [edge_time], rax
  cmp rcx, 500
  ja .first_press
  cmp r14d, [edge_col]
  jne .first_press
  mov qword [edge_time], 0        ; a double click: as wide as the cells need
  mov edi, r14d
  call fit_column
  EPILOG
.first_press:
  mov [edge_col], r14d
  lea eax, [r14 + 1]
  mov [sizing], eax
  mov [size_left], r15d
  EPILOG
.cells:
  cmp r12d, HEAD_W
  jge .a_cell
  mov edi, r13d                   ; the row numbers: drag a border
  call row_edge_at
  cmp eax, -1
  je .select_row
  inc eax
  mov [sizing_row], eax
  mov [size_left], edx
  EPILOG
.select_column:                   ; a click on a column's letter: the whole column
  call commit
  call sel_extent                 ; eax=last row to show, edx=last column
  mov r15d, eax
  cmp r12d, HEAD_W
  jl .select_all
  mov edi, r12d
  mov esi, GRID_Y + 1
  call cell_at
  mov [anc_row], r15d
  mov dword [cur_row], 0
  mov [anc_col], edx
  mov [cur_col], edx
  mov dword [hdr_drag], 1
  mov dword [dragging], 1
  EPILOG
.select_all:                      ; the corner above the row numbers
  mov [anc_row], r15d
  mov [anc_col], edx
  mov dword [cur_row], 0
  mov dword [cur_col], 0
  EPILOG
.select_row:                      ; a click on a row's number: the whole row
  call commit
  call sel_extent
  mov r15d, edx
  mov edi, HEAD_W + 1
  mov esi, r13d
  call cell_at
  mov [anc_row], eax
  mov [cur_row], eax
  mov [anc_col], r15d
  mov dword [cur_col], 0
  mov dword [hdr_drag], 2
  mov dword [dragging], 1
  EPILOG
.a_cell:
  mov edi, r12d
  mov esi, r13d
  call cell_at
  mov r14d, eax                   ; row
  mov r15d, edx                   ; column
  call commit
  mov edi, r14d
  mov esi, r15d
  xor edx, edx
  call move_to
  mov dword [dragging], 1
  mov rax, r14
  shl rax, 32
  or rax, r15
  mov rbx, rax
  call pal_ticks
  mov rcx, rax
  sub rcx, [click_time]
  mov [click_time], rax
  cmp rcx, 500
  ja .single
  cmp rbx, [click_cell]
  jne .single
  mov qword [click_time], 0
  mov dword [dragging], 0
  mov edi, 1
  call start_edit
  EPILOG
.single:
  mov [click_cell], rbx
.done:
  EPILOG
ENDPROC pointer_down

PROC drag_to
  cmp dword [chart_drag], 0
  je .no_chart_drag
  call chart_move
  EPILOG
.no_chart_drag:
  cmp dword [fill_drag], 0
  je .not_fill
  call fill_to
  EPILOG
.not_fill:
  cmp dword [scroll_drag], 0
  je .not_scroll
  mov r12d, edi
  mov r13d, esi
  mov eax, [scroll_drag]
  dec eax
  mov edi, eax
  mov esi, r12d
  cmp eax, 0
  jne .across
  mov esi, r13d
.across:
  call scroll_to
  EPILOG
.not_scroll:
  cmp dword [sizing_row], 0
  je .not_row
  mov edi, esi
  sub edi, [size_left]
  call unzoom_px
  mov edx, eax
  mov rdi, [sheet]
  mov esi, [sizing_row]
  dec esi
  call sheet_set_height
  mov dword [dirty], 1
  EPILOG
.not_row:
  cmp dword [sizing], 0
  je .selecting
  sub edi, [size_left]
  call unzoom_px
  mov edx, eax
  mov rdi, [sheet]
  mov esi, [sizing]
  dec esi
  call sheet_set_width
  mov dword [dirty], 1
  EPILOG
.selecting:
  cmp dword [dragging], 0
  je .done
  cmp dword [hdr_drag], 0
  je .cell_drag
  cmp dword [hdr_drag], 1
  jne .row_drag
  mov esi, GRID_Y + 1             ; along the column letters
  call cell_at
  mov [cur_col], edx
  EPILOG
.row_drag:
  mov edi, HEAD_W + 1             ; down the row numbers
  call cell_at
  mov [cur_row], eax
  EPILOG
.cell_drag:
  call cell_at
  mov esi, edx
  mov edi, eax
  mov edx, 1
  call move_to
.done:
  EPILOG
ENDPROC drag_to

PROC release
  mov dword [chart_drag], 0
  mov dword [hdr_drag], 0
  mov dword [scroll_drag], 0
  mov dword [sizing_row], 0
  mov dword [sizing], 0
  mov dword [dragging], 0
  call fill_finish
  EPILOG
ENDPROC release

; first_tab() -> eax: the first sheet tab shown
LEAF first_tab
  mov eax, [cur_sheet]
  sub eax, TABS_SHOWN - 1
  jns .done
  xor eax, eax
.done:
  ret

; tab_click(edi=x) in the bottom bar -> eax=1 if it was on a tab or button
PROC tab_click
  mov eax, edi
  sub eax, 8
  js .no
  xor edx, edx
  mov ecx, SHEET_TAB_W
  div ecx
  mov ebx, eax                    ; position in the strip
  mov r12d, edx
  call first_tab
  mov ecx, [book_count]
  sub ecx, eax                    ; tabs from the first one on
  mov edx, TABS_SHOWN
  cmp ecx, edx
  cmova ecx, edx
  cmp ebx, ecx
  jae .buttons
  lea edi, [rbx + rax]
  mov r12d, edi
  call commit_rename
  call commit
  mov edi, r12d
  call show_sheet
  call pal_ticks                  ; a double click renames
  mov rcx, rax
  sub rcx, [tab_time]
  mov [tab_time], rax
  cmp rcx, 500
  ja .first_click
  cmp r12d, [tab_last]
  jne .first_click
  mov qword [tab_time], 0
  call start_rename
.first_click:
  mov [tab_last], r12d
  jmp .yes
.buttons:                         ; "+" and "-" after the tabs
  jne .no
  mov edi, 1
  cmp r12d, 28
  jb .command
  mov edi, -1
  cmp r12d, 56
  jae .no
.command:
  mov r12d, edi
  call commit_rename
  mov edi, r12d
  call sheet_command
.yes:
  mov eax, 1
  EPILOG
.no:
  xor eax, eax
  EPILOG
ENDPROC tab_click

; ------------------------------------------------------------------- drawing
%macro RECT 5                     ; x, y, w, h, colour
  mov r9d, %5
  mov esi, %1
  mov edx, %2
  mov ecx, %3
  mov r8d, %4
  mov rdi, [cmds]
  call cmd_rect
%endmacro
%include "apps/excel/fill.inc"
%include "apps/excel/chart.inc"

; draw_str(rdi=bytes, rsi=length, edx=x, ecx=baseline, r8d=colour)
PROC draw_str
  mov r12, rdi
  mov r13, rsi
  mov rdi, [cmds]
  mov esi, edx
  mov edx, ecx
  mov r9d, r8d
  mov rcx, r12
  mov r8, r13
  call cmd_text
  EPILOG
ENDPROC draw_str

; draw_cell(edi=row, esi=column, edx=x, ecx=y)
%define AUTOSAVE_TICKS 110        ; about a minute of the caret's blinking

; autosave_now(): a copy of the document with changes in the settings folder
PROC autosave_now
  cmp dword [dirty], 0
  je .done
  lea rdi, [rec_tag]
  lea rsi, [rec_ext]
  call recovery_data_path
  test rax, rax
  jz .done
  mov r12, [filename]
  mov r13d, [dirty]
  mov r14, [message]
  mov [filename], rax
  call save                       ; (in the format the name says)
  mov [filename], r12
  mov [dirty], r13d
  mov [message], r14
  lea rdi, [rec_tag]
  mov rsi, r12
  call recovery_note
  mov dword [rec_active], 1
.done:
  EPILOG
ENDPROC autosave_now

; autosave_tick(): once a blink; a minute apart, the copy is brought up to date, and once
; everything is saved the copy is let go
PROC autosave_tick
  inc dword [autosave_ticks]
  cmp dword [autosave_ticks], AUTOSAVE_TICKS
  jb .done
  mov dword [autosave_ticks], 0
  call dlg_active
  test eax, eax
  jnz .done
  cmp dword [dirty], 0
  jne .write
  cmp dword [rec_active], 0
  je .done
  lea rdi, [rec_tag]
  call recovery_clear
  mov dword [rec_active], 0
  EPILOG
.write:
  call autosave_now
.done:
  EPILOG
ENDPROC autosave_tick

; restore_recovered() -> eax=1 if work that was not saved came back
PROC restore_recovered
  lea rdi, [rec_tag]
  lea rsi, [rec_ext]
  lea rdx, [orig_path]
  call recovery_pending
  test eax, eax
  jz .none
  lea rdi, [rec_tag]
  lea rsi, [rec_ext]
  call recovery_data_path
  mov rdi, rax
  call load
  test eax, eax
  jz .none
  lea rdi, [orig_path]            ; it has its own name again, and is not saved
  call set_filename
  mov dword [dirty], 1
  lea rax, [s_restored]
  mov [message], rax
  mov dword [rec_active], 1
  mov eax, 1
  EPILOG
.none:
  xor eax, eax
  EPILOG
ENDPROC restore_recovered

; right_click(edi=x, esi=y): the menu of the cell under the pointer; that cell is chosen first
; unless it is in the selection
PROC right_click, 48
  mov r12d, edi
  mov r13d, esi
  call commit
  cmp r13d, GRID_Y
  jl .done
  cmp r12d, HEAD_W
  jl .done
  mov eax, [view_h]
  sub eax, STATUS_H
  cmp r13d, eax
  jge .done
  mov edi, r12d
  mov esi, r13d
  call cell_at
  mov r14d, eax                   ; row
  mov r15d, edx                   ; column
  lea rdi, [LOC]
  call selection
  cmp r14d, [LOC]
  jb .outside
  cmp r14d, [LOC + 8]
  ja .outside
  cmp r15d, [LOC + 4]
  jb .outside
  cmp r15d, [LOC + 12]
  jbe .open
.outside:
  mov edi, r14d
  mov esi, r15d
  xor edx, edx
  call move_to
.open:
  mov edi, r12d
  mov esi, r13d
  lea rdx, [cell_menu]
  mov ecx, CELL_MENU_ITEMS
  mov r8d, [view_w]
  mov r9d, [view_h]
  call popup_open
.done:
  EPILOG
ENDPROC right_click

; hide_row_noted(edi=row): hidden now, and part of the undo step of the filter
PROC hide_row_noted
  mov r12d, edi
  mov rdi, [sheet]
  mov esi, r12d
  mov edx, 1
  call sheet_set_hidden
  cmp dword [flt_active], 0
  je .new_run
  mov eax, [flt_end]
  inc eax
  cmp eax, r12d
  jne .flush
  mov [flt_end], r12d
  EPILOG
.flush:
  mov edi, 1
  call flush_hidden_run
.new_run:
  mov [flt_start], r12d
  mov [flt_end], r12d
  mov dword [flt_active], 1
  EPILOG
ENDPROC hide_row_noted

; flush_hidden_run(edi=1 if the rows were hidden, 0 if shown): the run in flt_start .. flt_end
; becomes a record of the undo step (begun with the first)
PROC flush_hidden_run
  mov r12d, edi
  cmp dword [flt_active], 0
  je .done
  mov dword [flt_active], 0
  cmp dword [flt_began], 0
  jne .recorded
  mov dword [flt_began], 1
  call begin_action
.recorded:
  xor edi, edi
  xor esi, esi
  call record
  mov dword [rax + U_KIND], KIND_HIDDEN
  mov ecx, [flt_start]
  mov [rax + U_COL], ecx
  mov ecx, [flt_end]
  mov [rax + U_NEWLEN], rcx
  mov [rax + U_OLDLEN], r12
.done:
  EPILOG
ENDPROC flush_hidden_run

; filter_by_cell(): hide the rows, under the first, whose text in this column differs
; from the cell under the cursor (a second filter narrows the first)
PROC filter_by_cell
  call commit
  cmp dword [cur_row], 0
  jne .below
  lea rax, [s_filter_head]
  mov [message], rax
  EPILOG
.below:
  mov rdi, [sheet]
  mov esi, [cur_row]
  mov edx, [cur_col]
  lea rcx, [find_dst]
  mov r8d, 400
  call sheet_display
  mov r12, rax                    ; the text to keep
  mov dword [flt_active], 0
  mov dword [flt_began], 0
  mov rdi, [sheet]
  lea rsi, [find_tmp]
  call used_bounds                ; the last row that has something in it
  mov eax, [find_tmp]
  cmp eax, MAX_HIDDEN_ROW - 1
  jle .range
  mov eax, MAX_HIDDEN_ROW - 1
.range:
  mov r13d, eax                   ; the last row
  mov r14d, 1
.row:
  cmp r14d, r13d
  jg .done
  mov rdi, [sheet]
  mov esi, r14d
  call sheet_row_hidden
  test eax, eax
  jnz .next
  mov rdi, [sheet]
  mov esi, r14d
  mov edx, [cur_col]
  lea rcx, [find_src]
  mov r8d, 400
  call sheet_display
  cmp rax, r12
  jne .hide
  lea rsi, [find_src]
  lea rdi, [find_dst]
  mov rcx, rax
  test rcx, rcx
  jz .next
  repe cmpsb
  je .next
.hide:
  mov edi, r14d
  call hide_row_noted
.next:
  inc r14d
  jmp .row
.done:
  mov edi, 1
  call flush_hidden_run
  mov dword [dirty], 1
  mov rdi, [sheet]
  call sheet_hidden_count
  lea rdi, [find_msg]
  mov esi, eax
  call fmt_dec
  mov rdi, rax
  lea rsi, [s_rows_hidden]
  call str_append
  lea rax, [find_msg]
  mov [message], rax
  EPILOG
ENDPROC filter_by_cell

; clear_filter(): every row is shown
PROC clear_filter
  call commit
  mov dword [flt_active], 0
  mov dword [flt_began], 0
  xor r12d, r12d
.run:
  mov rdi, [sheet]
  mov esi, r12d
  call sheet_hidden_run           ; eax=first row hidden at or after, edx=last of its run
  cmp eax, -1
  je .noted
  mov [flt_start], eax
  mov [flt_end], edx
  lea r12d, [rdx + 1]
  mov dword [flt_active], 1
  xor edi, edi
  call flush_hidden_run           ; shown by this step
  jmp .run
.noted:
  mov rdi, [sheet]
  call sheet_unhide_all
  mov dword [dirty], 1
  lea rax, [s_rows_shown]
  mov [message], rax
  EPILOG
ENDPROC clear_filter

; match_here(rdi=text) -> eax=1 if the text starts with what is being found,
; ignoring the case of the letters A-Z
LEAF match_here
  mov ecx, [find_len]
  lea rdx, [find_text]
  xor r8d, r8d
.next:
  cmp r8d, ecx
  jae .yes
  movzx eax, byte [rdi + r8]
  movzx r9d, byte [rdx + r8]
  lea r10d, [rax - 'A']
  cmp r10d, 25
  ja .a
  or eax, 32
.a:
  lea r10d, [r9 - 'A']
  cmp r10d, 25
  ja .b
  or r9d, 32
.b:
  cmp eax, r9d
  jne .no
  inc r8d
  jmp .next
.yes:
  mov eax, 1
  ret
.no:
  xor eax, eax
  ret

; contains_find(rdi=text, rsi=length) -> eax=1 if what is being found is in it
PROC contains_find
  mov r12, rdi
  mov r13, rsi
  mov eax, [find_len]
  test eax, eax
  jz .no
  sub r13, rax
  jb .no
  xor r14d, r14d
.try:
  lea rdi, [r12 + r14]
  call match_here
  test eax, eax
  jnz .yes
  inc r14
  cmp r14, r13
  jbe .try
.no:
  xor eax, eax
  EPILOG
.yes:
  mov eax, 1
  EPILOG
ENDPROC contains_find

; replace_in(rdi=text, rsi=length) -> rax=length of the new text in find_dst, edx=replacements
PROC replace_in
  mov r12, rdi
  mov r13, rsi
  xor r14d, r14d                  ; read
  xor r15d, r15d                  ; written
  xor ebx, ebx                    ; replaced
.scan:
  cmp r14, r13
  jae .done
  mov eax, [find_len]
  test eax, eax
  jz .copy
  lea rcx, [r14 + rax]
  cmp rcx, r13
  ja .copy
  lea rdi, [r12 + r14]
  call match_here
  test eax, eax
  jz .copy
  mov ecx, [repl_len]
  lea rax, [r15 + rcx]
  cmp rax, TEXT_MAX - 1
  ja .copy
  lea rdi, [find_dst]
  add rdi, r15
  lea rsi, [repl_text]
  rep movsb
  mov eax, [repl_len]
  add r15, rax
  mov eax, [find_len]
  add r14, rax
  inc ebx
  jmp .scan
.copy:
  cmp r15, TEXT_MAX - 1
  jae .done
  mov al, [r12 + r14]
  lea rcx, [find_dst]
  mov [rcx + r15], al
  inc r15
  inc r14
  jmp .scan
.done:
  mov rax, r15
  mov edx, ebx
  EPILOG
ENDPROC replace_in

; find_keys(): a private copy of the cells' keys -> rax=copy (free it), rdx=count, or 0
PROC find_keys
  mov rdi, [sheet]
  call sheet_keys
  test rax, rax
  jz .none
  test rdx, rdx
  jz .none
  mov r12, rax
  mov r13, rdx
  lea rdi, [r13 * 8]
  call heap_alloc
  test rax, rax
  jz .none
  mov r14, rax
  mov rdi, rax
  mov rsi, r12
  mov rcx, r13
  rep movsq
  mov rax, r14
  mov rdx, r13
  EPILOG
.none:
  xor eax, eax
  xor edx, edx
  EPILOG
ENDPROC find_keys

; find_next() -> eax=1 if the cursor moved to the next cell (after this one, row by row,
; round to the first) whose text has what is being found
PROC find_next, 32
  call commit
  cmp dword [find_len], 0
  je .none
  call find_keys
  test rax, rax
  jz .none
  mov r12, rax
  mov r13, rdx
  mov [LOC + 16], rax
  mov eax, [cur_row]
  shl rax, 32
  mov r14d, [cur_col]
  or r14, rax                     ; this cell's key
  mov qword [LOC], -1             ; the first after it
  mov qword [LOC + 8], -1         ; the first of all
  xor r15d, r15d
.loop:
  cmp r15, r13
  jae .picked
  mov rbx, [r12 + r15 * 8]
  inc r15
  cmp rbx, [LOC + 8]
  jb .check
  cmp rbx, r14
  jbe .loop
  cmp rbx, [LOC]
  jae .loop
.check:
  mov rax, rbx
  shr rax, 32
  mov edi, eax
  mov esi, ebx
  lea rdx, [find_src]
  call typed
  lea rdi, [find_src]
  mov rsi, rax
  call contains_find
  test eax, eax
  jz .loop
  cmp rbx, [LOC + 8]
  jae .not_first
  mov [LOC + 8], rbx
.not_first:
  cmp rbx, r14
  jbe .loop
  cmp rbx, [LOC]
  jae .loop
  mov [LOC], rbx
  jmp .loop
.picked:
  mov rdi, [LOC + 16]
  call heap_free
  mov rbx, [LOC]
  cmp rbx, -1
  jne .go
  mov rbx, [LOC + 8]
  cmp rbx, -1
  je .none
.go:
  mov rax, rbx
  shr rax, 32
  mov edi, eax
  mov esi, ebx
  xor edx, edx
  call move_to
  mov qword [message], 0
  mov eax, 1
  EPILOG
.none:
  lea rax, [s_not_found]
  mov [message], rax
  xor eax, eax
  EPILOG
ENDPROC find_next

; replace_current(): in this cell, then on to the next
PROC replace_current
  call commit
  cmp dword [find_len], 0
  je .done
  mov edi, [cur_row]
  mov esi, [cur_col]
  lea rdx, [find_src]
  call typed
  mov r12, rax
  lea rdi, [find_src]
  mov rsi, rax
  call contains_find
  test eax, eax
  jz .next
  lea rdi, [find_src]
  mov rsi, r12
  call replace_in
  test edx, edx
  jz .next
  mov r13, rax
  call begin_action
  mov edi, [cur_row]
  mov esi, [cur_col]
  lea rdx, [find_dst]
  mov rcx, r13
  call set_cell
.next:
  call find_next
.done:
  EPILOG
ENDPROC replace_current

; replace_all(): in every cell, as one undo step
PROC replace_all
  call commit
  cmp dword [find_len], 0
  je .done
  call find_keys
  test rax, rax
  jz .none
  mov r12, rax
  mov r13, rdx
  xor r14d, r14d                  ; cells changed
  xor r15d, r15d
.cell:
  cmp r15, r13
  jae .finished
  mov rbx, [r12 + r15 * 8]
  inc r15
  mov rax, rbx
  shr rax, 32
  mov edi, eax
  mov esi, ebx
  lea rdx, [find_src]
  call typed
  mov rdx, rax
  lea rdi, [find_src]
  mov rsi, rdx
  call replace_in
  test edx, edx
  jz .cell
  mov rcx, rax
  test r14d, r14d
  jnz .already
  push rcx
  push rcx
  call begin_action
  pop rcx
  pop rcx
.already:
  mov rax, rbx
  shr rax, 32
  mov edi, eax
  mov esi, ebx
  lea rdx, [find_dst]
  call set_cell
  inc r14d
  jmp .cell
.finished:
  mov rdi, r12
  call heap_free
.none:
  test r14d, r14d
  jz .nothing
  lea rdi, [find_msg]
  mov esi, r14d
  call fmt_dec
  mov rdi, rax
  lea rsi, [s_changed]
  call str_append
  lea rax, [find_msg]
  mov [message], rax
  EPILOG
.nothing:
  lea rax, [s_not_found]
  mov [message], rax
.done:
  EPILOG
ENDPROC replace_all

; find_char(edi=codepoint): typing into the bar
PROC find_char, 16
  cmp edi, 9
  jne .not_tab
  cmp dword [find_bar], 2
  jne .done
  xor dword [find_field], 1
  EPILOG
.not_tab:
  cmp edi, 32
  jb .done
  lea rsi, [LOC]
  call utf8_encode
  test eax, eax
  jz .done
  mov ecx, eax
  lea rdx, [find_text]
  lea r8, [find_len]
  cmp dword [find_field], 0
  je .field
  lea rdx, [repl_text]
  lea r8, [repl_len]
.field:
  mov eax, [r8]
  lea r9d, [rax + rcx]
  cmp r9d, 60
  ja .done
  lea rdi, [rdx + rax]
  lea rsi, [LOC]
  rep movsb
  mov [r8], r9d
  mov qword [message], 0
.done:
  EPILOG
ENDPROC find_char

; find_key(edi=key, esi=modifiers) -> eax=1 if the bar took it
PROC find_key
  cmp edi, K_ESCAPE
  jne .not_escape
  mov dword [find_bar], 0
  mov qword [message], 0
  mov eax, 1
  EPILOG
.not_escape:
  cmp edi, K_BACK
  jne .not_back
  lea r8, [find_len]
  cmp dword [find_field], 0
  je .have
  lea r8, [repl_len]
.have:
  lea rdx, [find_text]
  cmp dword [find_field], 0
  je .text
  lea rdx, [repl_text]
.text:
  mov eax, [r8]
.back:
  test eax, eax
  jz .backed
  dec eax
  test eax, eax
  jz .backed
  movzx ecx, byte [rdx + rax]
  and ecx, 0xC0
  cmp ecx, 0x80
  je .back
.backed:
  mov [r8], eax
  mov eax, 1
  EPILOG
.not_back:
  cmp edi, K_ENTER
  jne .not_enter
  cmp dword [find_bar], 2
  jne .next_one
  cmp dword [find_field], 1
  jne .next_one
  call replace_current
  mov eax, 1
  EPILOG
.next_one:
  call find_next
  mov eax, 1
  EPILOG
.not_enter:
  test esi, MOD_CTRL
  jz .no
  cmp edi, 'A'                    ; Ctrl+A: replace all, while replacing
  jne .no
  cmp dword [find_bar], 2
  jne .no
  call replace_all
  mov eax, 1
  EPILOG
.no:
  xor eax, eax
  EPILOG
ENDPROC find_key

; the pieces of the bar
section .bss
bar_x:       resd 1
section .text

; bar_segment(rdi=label, rsi=text, edx=its length, ecx=1 if it has the caret)
PROC bar_segment
  mov r12, rdi
  mov r13, rsi
  mov r14d, edx
  mov r15d, ecx
  call cstr_len
  mov rbx, rax
  mov rdi, r12
  mov rsi, rbx
  mov edx, [bar_x]
  mov ecx, [view_h]
  sub ecx, 7
  mov r8d, [g_tokens + TK_STATUS_INK * 4]
  call draw_str
  mov rdi, r12
  mov rsi, rbx
  mov edx, FONT
  call text_measure
  lea eax, [rax + 4]
  add [bar_x], eax
  mov rdi, r13
  mov esi, r14d
  mov edx, [bar_x]
  mov ecx, [view_h]
  sub ecx, 7
  mov r8d, [g_tokens + TK_STATUS_INK * 4]
  call draw_str
  mov rdi, r13
  mov esi, r14d
  mov edx, FONT
  call text_measure
  add [bar_x], eax
  test r15d, r15d
  jz .gap
  mov ebx, [view_h]
  sub ebx, STATUS_H - 5
  mov eax, [bar_x]
  inc eax
  RECT eax, ebx, 2, STATUS_H - 10, [g_tokens + TK_STATUS_INK * 4]
.gap:
  add dword [bar_x], 28
  EPILOG
ENDPROC bar_segment

; draw_find_bar(): over the left of the status bar
PROC draw_find_bar
  cmp dword [find_bar], 0
  je .done
  mov ebx, [view_h]
  sub ebx, STATUS_H
  mov eax, [view_w]
  sub eax, 330
  RECT 0, ebx, eax, STATUS_H, [g_tokens + TK_STATUS * 4]
  mov rdi, [cmds]
  mov esi, FONT
  call cmd_font_size
  mov dword [bar_x], 12
  lea rdi, [s_find_label]
  lea rsi, [find_text]
  mov edx, [find_len]
  xor ecx, ecx
  cmp dword [find_field], 0
  jne .field_one
  mov ecx, 1
.field_one:
  call bar_segment
  cmp dword [find_bar], 2
  jne .message
  lea rdi, [s_repl_label]
  lea rsi, [repl_text]
  mov edx, [repl_len]
  xor ecx, ecx
  cmp dword [find_field], 1
  jne .replace_segment
  mov ecx, 1
.replace_segment:
  call bar_segment
.message:
  mov r12, [message]
  test r12, r12
  jz .done
  mov rdi, r12
  call cstr_len
  mov rsi, rax
  mov rdi, r12
  mov edx, [bar_x]
  mov ecx, [view_h]
  sub ecx, 7
  mov r8d, [g_tokens + TK_STATUS_INK * 4]
  call draw_str
.done:
  EPILOG
ENDPROC draw_find_bar

; set_page_size(): the pages of the PDF, from the document's page setup
PROC set_page_size
  call sheet_flags
  mov eax, [rax]
  mov ecx, PAGE_LONG
  mov edx, PAGE_SHORT
  test eax, 1
  jz .set
  xchg ecx, edx
.set:
  mov [page_w], ecx
  mov [page_h], edx
  EPILOG
ENDPROC set_page_size

; apply_doc_font(): the document's family into the faces 8..11
PROC apply_doc_font
  call sheet_font
  mov rdi, rax
  lea rsi, [face_files]
  lea rdx, [noto_files]
  lea rcx, [sys_data]
  call fonts_apply
  cmp eax, 1
  jne .not_missing
  lea rax, [s_nofont]
  mov [message], rax
.not_missing:
  cmp eax, 2
  jne .done
  lea rax, [s_noembed]
  mov [message], rax
.done:
  EPILOG
ENDPROC apply_doc_font


; wrap_line(rdi=text, rsi=length > 0, edx=size | face << 16, ecx=width) -> eax=bytes
; of the first line: as many whole words as fit, or as many letters when one
; word alone is too long
PROC wrap_line, 16
  mov r12, rdi
  mov r13, rsi
  mov r14d, edx
  mov r15d, ecx
  xor ebx, ebx
  mov dword [LOC], 0              ; end of the last word that fit
  mov dword [LOC + 4], 0          ; end of the last letter that fit
.next:
  inc ebx
.more:
  cmp rbx, r13
  jae .measure
  movzx eax, byte [r12 + rbx]
  and eax, 0xC0
  cmp eax, 0x80
  jne .measure
  inc ebx                         ; the rest of a multi-byte letter
  jmp .more
.measure:
  mov rdi, r12
  mov esi, ebx
  mov edx, r14d
  call text_measure
  cmp eax, r15d
  jg .over
  mov [LOC + 4], ebx
  cmp byte [r12 + rbx - 1], ' '
  jne .not_space
  mov [LOC], ebx
.not_space:
  cmp rbx, r13
  jb .next
  mov eax, r13d
  EPILOG
.over:
  mov eax, [LOC]
  test eax, eax
  jnz .done
  mov eax, [LOC + 4]
  test eax, eax
  jnz .done
  mov eax, ebx                    ; not even one letter fits: take it anyway
.done:
  EPILOG
ENDPROC wrap_line

; wrap_lines(rdi=text, rsi=length, edx=size, ecx=width) -> eax=lines (1..100)
PROC wrap_lines, 16
  mov [LOC], rdi
  mov [LOC + 8], rsi
  mov r14d, edx
  mov r15d, ecx
  xor ebx, ebx
.line:
  mov rsi, [LOC + 8]
  test rsi, rsi
  jz .done
  mov rdi, [LOC]
  mov edx, r14d
  mov ecx, r15d
  call wrap_line
  inc ebx
  add [LOC], rax
  sub [LOC + 8], rax
  cmp ebx, 100
  jb .line
.done:
  mov eax, 1
  cmp ebx, eax
  cmova eax, ebx
  EPILOG
ENDPROC wrap_lines

; style_px(edi=style) -> eax=the text size in pixels
LEAF style_px
  mov eax, edi
  and eax, CS_SIZE
  shr eax, 21
  lea rcx, [size_px]
  mov eax, [rcx + rax * 4]
  ret

; cell_size(edi=+1 or -1): the next larger or smaller size for the selection
PROC cell_size
  mov ebx, edi
  mov rdi, [sheet]
  mov esi, [cur_row]
  mov edx, [cur_col]
  call sheet_style
  and eax, CS_SIZE
  shr eax, 21
  lea rcx, [size_order]
  mov eax, [rcx + rax * 4]        ; its place from small to huge
  add eax, ebx
  jns .low_ok
  xor eax, eax
.low_ok:
  cmp eax, 3
  jbe .high_ok
  mov eax, 3
.high_ok:
  lea rcx, [size_order]
  mov eax, [rcx + rax * 4]        ; the order is its own inverse
  shl eax, 21
  mov esi, eax
  mov edi, CS_SIZE
  call apply_style
  call wrap_fit
  EPILOG
ENDPROC cell_size

; wrap_fit(): the rows of the selection become tall enough for their wrapped cells
PROC wrap_fit, 64
  lea rdi, [LOC]
  call selection
  lea rdi, [LOC]
  call cells_in
  cmp rax, CLIP_CELLS
  ja .done
  mov r12d, [LOC]
.row:
  mov dword [LOC + 16], ROW_H
  mov r13d, [LOC + 4]
.column:
  mov rdi, [sheet]
  mov esi, r12d
  mov edx, r13d
  call sheet_style
  mov [LOC + 28], eax
  mov edi, eax
  call style_px
  add eax, 8                      ; one line of this size
  cmp eax, ROW_H
  jae .pitch
  mov eax, ROW_H
.pitch:
  mov [LOC + 32], eax
  cmp eax, [LOC + 16]
  jbe .single
  mov [LOC + 16], eax
.single:
  test dword [LOC + 28], CS_WRAP
  jz .next
  mov rdi, [sheet]
  mov esi, r12d
  mov edx, r13d
  lea rcx, [cell_buf]
  mov r8d, 400
  call sheet_display
  test rax, rax
  jz .next
  mov [LOC + 24], rax
  mov edi, r13d
  call width_raw
  mov ecx, eax
  sub ecx, 8
  lea rdi, [cell_buf]
  mov rsi, [LOC + 24]
  mov edi, [LOC + 28]
  mov r9d, ecx
  call style_px
  or eax, 8 << 16
  mov edx, eax
  mov ecx, r9d
  lea rdi, [cell_buf]
  mov rsi, [LOC + 24]
  call wrap_lines
  imul eax, [LOC + 32]
  cmp eax, [LOC + 16]
  jbe .next
  mov [LOC + 16], eax
.next:
  inc r13d
  cmp r13d, [LOC + 12]
  jbe .column
  mov eax, [LOC + 16]
  mov ecx, MAX_HEIGHT
  cmp eax, ecx
  cmova eax, ecx
  mov [LOC + 20], eax
  mov rdi, [sheet]
  mov esi, r12d
  call sheet_height
  cmp eax, [LOC + 20]
  jae .keep
  mov rdi, [sheet]
  mov esi, r12d
  mov edx, [LOC + 20]
  call sheet_set_height
.keep:
  inc r12d
  cmp r12d, [LOC + 8]
  jbe .row
  mov dword [dirty], 1
.done:
  EPILOG
ENDPROC wrap_fit

; cell_box(edi=row, esi=column) -> eax=width, edx=height, ecx=1 if the cell is
; hidden inside a merged range. The first cell of a range is as large as all of it.
PROC cell_box, 16
  mov r12d, edi
  mov r13d, esi
  mov rdi, [sheet]
  mov esi, r12d
  mov edx, r13d
  call sheet_merge_at
  test rax, rax
  jnz .merged
  mov edi, r13d
  call width_of
  mov r14d, eax
  mov edi, r12d
  call height_of
  mov edx, eax
  mov eax, r14d
  xor ecx, ecx
  EPILOG
.merged:
  cmp r12d, [rax]
  jne .hidden
  cmp r13d, [rax + 4]
  jne .hidden
  mov [LOC], rax
  xor r14d, r14d
  mov ecx, [rax + 4]
  mov [LOC + 8], ecx
.across:
  mov edi, [LOC + 8]
  call width_of
  add r14d, eax
  inc dword [LOC + 8]
  mov rax, [LOC]
  mov ecx, [LOC + 8]
  cmp ecx, [rax + 12]
  jbe .across
  xor r15d, r15d
  mov ecx, [rax]
  mov [LOC + 8], ecx
.down:
  mov edi, [LOC + 8]
  call height_of
  add r15d, eax
  inc dword [LOC + 8]
  mov rax, [LOC]
  mov ecx, [LOC + 8]
  cmp ecx, [rax + 8]
  jbe .down
  mov eax, r14d
  mov edx, r15d
  xor ecx, ecx
  EPILOG
.hidden:
  xor eax, eax
  xor edx, edx
  mov ecx, 1
  EPILOG
ENDPROC cell_box

PROC draw_cell, 112
  %define DC_CELL  LOC            ; 16 bytes
  %define DC_X     LOC + 16       ; where the text starts
  %define DC_W     LOC + 20
  %define DC_STYLE LOC + 24
  %define DC_SIZE  LOC + 28       ; font size | face << 16
  %define DC_INK   LOC + 32
  %define DC_VALUE LOC + 40
  %define DC_TYPE  LOC + 48
  %define DC_BOX   LOC + 56       ; selection
  %define DC_H     LOC + 72
  %define DC_PTR   LOC + 80       ; wrapped text: where the next line starts
  %define DC_LY    LOC + 88
  %define DC_N      LOC + 92
  %define DC_PITCH  LOC + 96
  %define DC_BASE   LOC + 100
  mov r12d, edi
  mov r13d, esi
  mov r14d, edx
  mov r15d, ecx
  mov rdi, [sheet]
  mov esi, r12d
  mov edx, r13d
  call sheet_style
  mov [DC_STYLE], eax
  mov edi, r12d
  mov esi, r13d
  call cell_box                   ; the whole merged range at its first cell
  test ecx, ecx
  jnz .hidden_cell
  test edx, edx
  jz .hidden_cell                 ; a row a filter hides: nothing to draw
  mov [DC_W], eax
  mov [DC_H], edx
  ; the background, unless the selection shows there
  mov ebx, [DC_STYLE]
  and ebx, CS_FILL
  shr ebx, 7
  jz .content
  cmp dword [printing], 0
  jne .fill
  lea rdi, [DC_BOX]
  call selection
  cmp r12d, [DC_BOX]
  jb .fill
  cmp r12d, [DC_BOX + 8]
  ja .fill
  cmp r13d, [DC_BOX + 4]
  jb .fill
  cmp r13d, [DC_BOX + 12]
  jbe .content
.fill:
  lea rax, [g_fills]
  mov ebx, [rax + rbx * 4]
  RECT r14d, r15d, [DC_W], [DC_H], ebx
.content:
  test dword [DC_STYLE], CS_BORDER
  jz .no_border
  mov ebx, [g_tokens + TK_INK * 4]
  lea eax, [r15 + 1]             ; the top and left lines lie inside: the headers
  RECT r14d, eax, [DC_W], 1, ebx   ; are drawn over the cell's own edge
  mov eax, r15d
  add eax, [DC_H]
  dec eax
  RECT r14d, eax, [DC_W], 1, ebx
  lea eax, [r14 + 1]
  RECT eax, r15d, 1, [DC_H], ebx
  mov eax, r14d
  add eax, [DC_W]
  dec eax
  RECT eax, r15d, 1, [DC_H], ebx
.no_border:
  mov rdi, [sheet]
  mov esi, r12d
  mov edx, r13d
  lea rcx, [DC_CELL]
  call cell_get
  cmp byte [DC_CELL + C_TYPE], T_EMPTY
  je .done
  mov rdi, [sheet]
  mov esi, r12d
  mov edx, r13d
  lea rcx, [cell_buf]
  mov r8d, 400
  call sheet_display
  mov rbx, rax                    ; length
  mov rdi, [sheet]
  mov esi, r12d
  mov edx, r13d
  call cell_get_numeric
  test eax, eax
  jz .face
  mov eax, [DC_STYLE]             ; numbers take the cell's format
  and eax, CS_FORMAT
  shr eax, 10
  jz .face
  mov [DC_TYPE], eax
  mov rdi, [sheet]
  mov esi, r12d
  mov edx, r13d
  lea rcx, [DC_INK]
  call sheet_value
  cmp dword [DC_INK], T_NUMBER
  jne .face
  movsd [DC_VALUE], xmm0
  lea rdi, [DC_VALUE]
  mov esi, [DC_TYPE]
  lea rdx, [cell_buf]
  call number_styled
  mov rbx, rax
.face:
  mov edi, [DC_STYLE]
  call style_px
  ZOOMED
  mov ecx, [DC_STYLE]
  and ecx, CS_BOLD | CS_ITALIC
  test dword [DC_STYLE], CS_SERIF
  jz .sans
  or ecx, 4                       ; the serif faces follow the sans ones
  jmp .family
.sans:
  or ecx, 8                       ; the document's own family
.family:
  shl ecx, 16
  or eax, ecx
  mov [DC_SIZE], eax
  mov eax, [DC_STYLE]
  and eax, CS_COLOUR
  shr eax, 4
  jz .default_ink
  lea rcx, [g_palette]
  mov eax, [rcx + rax * 4]
  jmp .ink
.default_ink:
  mov eax, [g_tokens + TK_INK * 4]
  test dword [DC_STYLE], CS_FILL
  jz .ink
  mov eax, 0xFF1E1E1E             ; the backgrounds are light in both themes
.ink:
  mov [DC_INK], eax
  mov rdi, [cmds]
  lea esi, [r14 + 1]
  mov edx, r15d
  mov ecx, [DC_W]
  sub ecx, 2
  mov r8d, [DC_H]
  call cmd_clip_push
  lea eax, [r14 + 4]
  mov [DC_X], eax
  lea rdi, [cell_buf]
  mov rsi, rbx
  mov edx, [DC_SIZE]
  call text_measure
  mov ecx, [DC_STYLE]
  and ecx, CS_ALIGN
  shr ecx, 2
  jnz .aligned
  mov ecx, 1                      ; by type: numbers right, text left
  cmp byte [DC_CELL + C_NUMERIC], 0
  je .aligned
  mov ecx, 3
.aligned:
  cmp ecx, 1
  je .draw
  mov edx, [DC_W]
  sub edx, eax                    ; room left over
  cmp ecx, 2
  jne .right
  sar edx, 1
  add edx, r14d
  jmp .place
.right:
  sub edx, 5
  add edx, r14d
.place:
  cmp edx, [DC_X]
  jl .draw
  mov [DC_X], edx
.draw:
  mov rdi, [cmds]
  mov esi, [DC_SIZE]
  call cmd_font_size
  test dword [DC_STYLE], CS_WRAP
  jnz .wrapped
  movzx eax, word [DC_SIZE]       ; where the baseline goes: a line is its size and a little
  add eax, 8
  cmp eax, ROW_H
  jae .va_line
  mov eax, ROW_H
.va_line:
  mov ecx, [DC_STYLE]
  shr ecx, 23
  and ecx, 3
  mov edx, [DC_H]                 ; 0: at the bottom of the cell
  sub edx, 6
  cmp ecx, 1
  jne .va_not_top
  lea edx, [rax - 6]              ; 1: at the top
  jmp .va_have
.va_not_top:
  cmp ecx, 2
  jne .va_have
  mov edx, [DC_H]                 ; 2: in the middle
  sub edx, eax
  sar edx, 1
  lea edx, [rdx + rax - 6]
.va_have:
  add edx, r15d
  mov [DC_BASE], edx
  lea rdi, [cell_buf]
  mov rsi, rbx
  mov edx, [DC_X]
  mov ecx, [DC_BASE]
  mov r8d, [DC_INK]
  call draw_str
  test dword [DC_STYLE], CS_UNDER
  jz .not_underlined
  lea rdi, [cell_buf]
  mov rsi, rbx
  mov edx, [DC_SIZE]
  call text_measure
  mov ecx, eax
  mov edx, [DC_BASE]              ; a line two pixels under the text
  add edx, 2
  RECT [DC_X], edx, ecx, 1, [DC_INK]
  jmp .not_underlined
.wrapped:                         ; line after line, the first at the top
  lea rax, [cell_buf]
  mov [DC_PTR], rax
  movzx eax, word [DC_SIZE]      ; the lines are a size and a little apart
  add eax, 8
  cmp eax, ROW_H
  jae .pitch
  mov eax, ROW_H
.pitch:
  mov [DC_PITCH], eax
  lea eax, [r15 + rax - 6]
  mov [DC_LY], eax
.wline:
  test rbx, rbx
  jz .not_underlined
  mov rdi, [DC_PTR]
  mov rsi, rbx
  mov edx, [DC_SIZE]
  mov ecx, [DC_W]
  sub ecx, 8
  call wrap_line
  mov [DC_N], eax
  mov rdi, [DC_PTR]
  mov esi, eax
  lea edx, [r14 + 4]
  mov ecx, [DC_LY]
  mov r8d, [DC_INK]
  call draw_str
  mov eax, [DC_N]
  add [DC_PTR], rax
  sub rbx, rax
  mov eax, [DC_PITCH]
  add [DC_LY], eax
  mov eax, r15d
  add eax, [DC_H]
  add eax, 16
  cmp [DC_LY], eax
  jl .wline
  jmp .not_underlined
.not_underlined:
  mov rdi, [cmds]
  mov esi, FONT
  call cmd_font_size
  mov rdi, [cmds]
  call cmd_clip_pop
.done:
  EPILOG
.hidden_cell:
  EPILOG
ENDPROC draw_cell

; cell_get_numeric(rdi=sheet, esi=row, edx=column) -> eax=1 for a number
PROC cell_get_numeric, 32
  lea rcx, [LOC]
  call cell_get
  movzx eax, byte [LOC + C_NUMERIC]
  EPILOG
ENDPROC cell_get_numeric

; draw_editor(edi=x, esi=y, edx=width): the text being typed, with the caret
PROC draw_editor, 32
  mov r12d, edi
  mov r13d, esi
  mov r14d, edx
  RECT r12d, r13d, r14d, ROW_H, [g_tokens + TK_PAPER * 4]
  lea rdi, [edit_buf]
  mov rsi, [edit_len]
  lea edx, [r12 + 4]
  lea ecx, [r13 + 16]
  mov r8d, [g_tokens + TK_INK * 4]
  call draw_str
  cmp dword [caret_off], 0
  jne .done
  lea rdi, [edit_buf]
  mov rsi, [caret]
  mov edx, FONT | (8 << 16)
  call text_measure
  lea ebx, [r12 + 4]
  add ebx, eax
  mov r15d, r13d
  add r15d, 3
  RECT ebx, r15d, 2, ROW_H - 6, [g_tokens + TK_ACCENT * 4]
.done:
  EPILOG
ENDPROC draw_editor

PROC draw_grid, 96
  %define G_R0   LOC              ; selection
  %define G_X    LOC + 16
  %define G_Y    LOC + 20
  %define G_R    LOC + 24
  %define G_C    LOC + 28
  %define G_ROWS LOC + 32
  %define G_COLS LOC + 36
  %define G_W    LOC + 40
  %define G_H    LOC + 44
  mov rdi, [sheet]
  call sheet_recalc
  lea rdi, [G_R0]
  call selection
  call grid_rows
  inc eax
  mov [G_ROWS], eax
  call grid_cols
  inc eax
  mov [G_COLS], eax
  mov eax, [view_h]
  sub eax, RIBBON_H
  mov ebx, eax
  RECT 0, RIBBON_H, [view_w], ebx, [g_tokens + TK_PAPER * 4]
  mov rdi, [cmds]
  mov esi, FONT
  call cmd_font_size
  ; selection background
  xor r12d, r12d                  ; visible row
.sel_row:
  SROW r13d, r12d
  cmp r13d, [G_R0]
  jb .sel_next
  cmp r13d, [G_R0 + 8]
  ja .sel_next
  xor r14d, r14d
.sel_col:
  SCOL eax, r14d
  cmp eax, [G_R0 + 4]
  jb .sel_col_next
  cmp eax, [G_R0 + 12]
  ja .sel_col_next
  SCOL edi, r14d
  call column_x
  mov r15d, eax
  SROW edi, r12d
  SCOL esi, r14d
  call cell_box                   ; a merged range is selected as a whole
  mov [G_X], eax
  mov [G_Y], edx
  SROW edi, r12d
  call row_y
  mov ebx, eax
  RECT r15d, ebx, [G_X], [G_Y], [g_tokens + TK_SELECTION * 4]
.sel_col_next:
  inc r14d
  cmp r14d, [G_COLS]
  jb .sel_col
.sel_next:
  inc r12d
  cmp r12d, [G_ROWS]
  jb .sel_row

  ; cells
  xor r12d, r12d
.row:
  xor r13d, r13d
.column:
  SROW edi, r12d
  call row_y
  mov r15d, eax
  SCOL edi, r13d
  call column_x
  mov edx, eax
  SROW edi, r12d
  SCOL esi, r13d
  mov ecx, r15d
  call draw_cell
  inc r13d
  cmp r13d, [G_COLS]
  jb .column
  inc r12d
  cmp r12d, [G_ROWS]
  jb .row

  ; grid lines and headers
  mov rdi, [cmds]
  mov esi, 13
  call cmd_font_size
  RECT 0, RIBBON_H + BAR_H, [view_w], HEAD_H, [g_tokens + TK_RIBBON * 4]
  mov ebx, [view_h]
  sub ebx, GRID_Y
  RECT 0, GRID_Y, HEAD_W, ebx, [g_tokens + TK_RIBBON * 4]
  xor r12d, r12d
.hline:
  SROW edi, r12d
  call row_y
  mov r13d, eax
  RECT 0, r13d, [view_w], 1, [g_tokens + TK_BORDER * 4]
  SROW edi, r12d                  ; the number of a selected row is tinted
  cmp edi, [G_R0]
  jb .row_plain
  cmp edi, [G_R0 + 8]
  ja .row_plain
  call height_of
  lea ecx, [r13 + 1]
  lea r8d, [rax - 1]
  RECT 0, ecx, HEAD_W, r8d, [g_tokens + TK_SELECTION * 4]
.row_plain:
  SROW edi, r12d
  call height_of
  test eax, eax
  jz .row_done                    ; a hidden row has no number
  SROW eax, r12d
  inc rax
  mov rsi, rax
  lea rdi, [number]
  call fmt_dec
  mov rbx, rax
  lea rdi, [number]
  sub rbx, rdi
  SROW edi, r12d
  call height_of
  lea ecx, [r13 + rax - (ROW_H - 16)]
  lea rdi, [number]
  mov rsi, rbx
  mov edx, 6
  mov r8d, [g_tokens + TK_MUTED * 4]
  call draw_str
.row_done:
  inc r12d
  cmp r12d, [G_ROWS]
  jbe .hline
  xor r12d, r12d
.vline:
  SCOL edi, r12d
  call column_x
  mov r13d, eax
  mov ebx, [view_h]
  sub ebx, RIBBON_H + BAR_H
  RECT r13d, RIBBON_H + BAR_H, 1, ebx, [g_tokens + TK_BORDER * 4]
  SCOL edi, r12d                  ; the letter of a selected column is tinted
  cmp edi, [G_R0 + 4]
  jb .column_plain
  cmp edi, [G_R0 + 12]
  ja .column_plain
  call width_of
  lea edx, [r13 + 1]
  lea ecx, [rax - 1]
  RECT edx, RIBBON_H + BAR_H, ecx, HEAD_H, [g_tokens + TK_SELECTION * 4]
.column_plain:
  lea rdi, [number]
  SCOL esi, r12d
  call put_column
  mov rbx, rax
  lea rdi, [number]
  sub rbx, rdi
  SCOL edi, r12d
  call width_of
  shr eax, 1
  lea edx, [r13 + rax - 5]
  lea rdi, [number]
  mov rsi, rbx
  mov ecx, RIBBON_H + BAR_H + 16
  mov r8d, [g_tokens + TK_MUTED * 4]
  call draw_str
  inc r12d
  cmp r12d, [G_COLS]
  jbe .vline

  mov eax, [frozen_rows]          ; a stronger line under the frozen rows and beside the columns
  test eax, eax
  jz .no_frozen_rows
  mov edi, [top_row]
  call row_y
  lea r13d, [rax - 1]
  RECT 0, r13d, [view_w], 2, [g_tokens + TK_MUTED * 4]
.no_frozen_rows:
  mov eax, [frozen_cols]
  test eax, eax
  jz .no_frozen_cols
  mov edi, [left_col]
  call column_x
  lea r13d, [rax - 1]
  mov ebx, [view_h]
  sub ebx, RIBBON_H + BAR_H
  RECT r13d, RIBBON_H + BAR_H, 2, ebx, [g_tokens + TK_MUTED * 4]
.no_frozen_cols:

  ; frame around the current cell, then the editor over it
  mov eax, [cur_col]
  cmp eax, [frozen_cols]
  jb .col_slot
  sub eax, [left_col]
  jb .done
  add eax, [frozen_cols]
.col_slot:
  cmp eax, [G_COLS]
  jae .done
  mov edi, [cur_col]
  call column_x
  mov [G_X], eax
  mov edi, [cur_row]
  mov esi, [cur_col]
  call cell_box
  mov [G_W], eax
  mov [G_H], edx
  mov eax, [cur_row]
  cmp eax, [frozen_rows]
  jb .row_slot
  sub eax, [top_row]
  jb .done
  add eax, [frozen_rows]
.row_slot:
  cmp eax, [G_ROWS]
  jae .done
  mov edi, [cur_row]
  call row_y
  mov [G_Y], eax
  mov eax, [G_H]
  mov ebx, [G_Y]
  add ebx, eax
  dec ebx
  mov r12d, [G_X]
  add r12d, [G_W]
  dec r12d
  RECT [G_X], [G_Y], [G_W], 2, [g_tokens + TK_ACCENT * 4]
  RECT [G_X], ebx, [G_W], 2, [g_tokens + TK_ACCENT * 4]
  RECT [G_X], [G_Y], 2, [G_H], [g_tokens + TK_ACCENT * 4]
  RECT r12d, [G_Y], 2, [G_H], [g_tokens + TK_ACCENT * 4]
  cmp dword [editing], 0
  je .done
  mov rdi, [cmds]
  mov esi, FONT | (8 << 16)
  call cmd_font_size
  lea rdi, [edit_buf]
  mov rsi, [edit_len]
  mov edx, FONT | (8 << 16)
  call text_measure
  add eax, 16
  mov ecx, [G_W]
  cmp eax, ecx
  cmovl eax, ecx
  mov edx, eax
  mov edi, [G_X]
  mov esi, [G_Y]
  call draw_editor
.done:
  call draw_charts
  EPILOG
ENDPROC draw_grid

; formula bar: cell name and what it contains
PROC draw_bar, 16
  RECT 0, RIBBON_H, [view_w], BAR_H, [g_tokens + TK_RIBBON * 4]
  mov rdi, [cmds]
  mov esi, FONT
  call cmd_font_size
  lea rdi, [number]
  mov esi, [cur_row]
  mov edx, [cur_col]
  call ref_name
  lea rdi, [number]
  mov rsi, rax
  sub rsi, rdi
  mov edx, 8
  mov ecx, RIBBON_H + 19
  mov r8d, [g_tokens + TK_RIBBON_INK * 4]
  call draw_str
  ; the name box's frame, then cancel, accept and "fx"
  RECT 2, RIBBON_H + 3, HEAD_W - 6, 1, [g_tokens + TK_BORDER * 4]
  RECT 2, RIBBON_H + BAR_H - 4, HEAD_W - 6, 1, [g_tokens + TK_BORDER * 4]
  mov r12d, CMD_CANCEL_EDIT
  mov r13d, HEAD_W
.button:
  mov edi, r12d
  call ui_icon
  lea rcx, [rax + 1]
  mov r8d, [g_tokens + TK_MUTED * 4]
  cmp dword [editing], 0
  je .icon
  mov r8d, [g_tokens + TK_RIBBON_INK * 4]
.icon:
  mov rdi, [cmds]
  lea esi, [r13 + 4]
  mov edx, RIBBON_H + 6
  call draw_icon
  add r13d, BAR_BTN
  inc r12d
  cmp r12d, CMD_ACCEPT_EDIT
  jbe .button
  lea rdi, [s_fx]
  mov esi, 2
  mov edx, r13d
  add edx, 3
  mov ecx, RIBBON_H + 19
  mov r8d, [g_tokens + TK_RIBBON_INK * 4]
  call draw_str
  mov ebx, [view_w]
  sub ebx, FIELD_X + 8
  RECT FIELD_X, RIBBON_H + 3, ebx, BAR_H - 6, [g_tokens + TK_PAPER * 4]
  cmp dword [editing], 0
  jne .editing
  mov edi, [cur_row]
  mov esi, [cur_col]
  lea rdx, [out_buf]
  call typed
  lea rdi, [out_buf]
  mov rsi, rax
  jmp .show
.editing:
  lea rdi, [edit_buf]
  mov rsi, [edit_len]
.show:
  mov rcx, 1000
  cmp rsi, rcx
  cmova rsi, rcx
  mov edx, FIELD_X + 6
  mov ecx, RIBBON_H + 19
  mov r8d, [g_tokens + TK_INK * 4]
  call draw_str
  EPILOG
ENDPROC draw_bar

; draw_tabs() -> eax=x past the "+" and "-" buttons
PROC draw_tabs, 48
  call first_tab
  mov r12d, eax                   ; sheet
  mov r13d, 8                     ; x
  xor r14d, r14d                  ; tabs drawn
.tab:
  cmp r12d, [book_count]
  jae .buttons
  cmp r14d, TABS_SHOWN
  jae .buttons
  cmp r12d, [cur_sheet]
  jne .label
  mov ebx, [view_h]
  sub ebx, STATUS_H - 2
  RECT r13d, ebx, SHEET_TAB_W - 4, STATUS_H - 4, [g_tokens + TK_PAPER * 4]
.label:
  mov rdi, [cmds]
  lea esi, [r13 + 2]
  mov edx, [view_h]
  sub edx, STATUS_H
  mov ecx, SHEET_TAB_W - 8
  mov r8d, STATUS_H
  call cmd_clip_push
  cmp dword [renaming], 0
  je .stored_name
  cmp r12d, [cur_sheet]
  jne .stored_name
  mov rcx, [rename_len]           ; what is being typed, and a cursor
  lea rsi, [rename_buf]
  lea rdi, [number]
  mov rax, rcx
  rep movsb
  mov byte [rdi], '|'
  lea rsi, [rax + 1]
  jmp .shown
.stored_name:
  lea rcx, [book]
  mov rdi, [rcx + r12 * 8]
  lea rsi, [number]
  call sheet_name
  mov rsi, rax
.shown:
  lea rdi, [number]
  lea edx, [r13 + 8]
  mov ecx, [view_h]
  sub ecx, 7
  mov r8d, [g_tokens + TK_STATUS_INK * 4]
  cmp r12d, [cur_sheet]
  jne .draw
  mov r8d, [g_tokens + TK_INK * 4]
.draw:
  call draw_str
  mov rdi, [cmds]
  call cmd_clip_pop
  add r13d, SHEET_TAB_W
  inc r12d
  inc r14d
  jmp .tab
.buttons:
  lea rdi, [s_plus]
  mov esi, 1
  lea edx, [r13 + 10]
  mov ecx, [view_h]
  sub ecx, 7
  mov r8d, [g_tokens + TK_STATUS_INK * 4]
  call draw_str
  lea rdi, [s_minus]
  mov esi, 1
  lea edx, [r13 + 38]
  mov ecx, [view_h]
  sub ecx, 7
  mov r8d, [g_tokens + TK_STATUS_INK * 4]
  call draw_str
  lea eax, [r13 + 56]
  EPILOG
ENDPROC draw_tabs

PROC draw_status, 64
  mov ebx, [view_h]
  sub ebx, STATUS_H
  RECT 0, ebx, [view_w], STATUS_H, [g_tokens + TK_STATUS * 4]
  mov rdi, [cmds]
  mov esi, FONT
  call cmd_font_size
  call draw_tabs
  mov r13d, eax                   ; where the tabs end
  mov r12, [message]
  test r12, r12
  jz .total
  mov rdi, r12
  call cstr_len
  mov rsi, rax
  mov rdi, r12
  lea edx, [r13 + 12]
  mov ecx, [view_h]
  sub ecx, 7
  mov r8d, [g_tokens + TK_STATUS_INK * 4]
  call draw_str
.total:
  lea rdi, [LOC]
  call selection
  lea rdi, [LOC]
  call cells_in
  cmp rax, 1
  jbe .done
  mov rdi, [sheet]
  lea rsi, [LOC]
  call sheet_range_total
  mov r12, rax                    ; numbers
  test r12, r12
  jz .done
  movsd [LOC + 32], xmm0
  cvtsi2sd xmm1, r12
  divsd xmm0, xmm1
  movsd [LOC + 40], xmm0          ; the average
  lea rdi, [number]
  lea rsi, [s_average]
  call str_append
  mov r13, rax
  lea rdi, [LOC + 40]
  mov rsi, rax
  call number_format
  lea rdi, [r13 + rax]
  lea rsi, [s_count]
  call str_append
  mov rdi, rax
  mov rsi, r12
  call fmt_dec
  mov rdi, rax
  lea rsi, [s_gap]
  call str_append
  mov rdi, rax
  lea rsi, [s_sum]
  call str_append
  mov r13, rax
  lea rdi, [LOC + 32]
  mov rsi, rax
  call number_format
  lea rsi, [r13 + rax]
  lea rdi, [number]
  sub rsi, rdi
  mov edx, [view_w]
  sub edx, 450
  mov ecx, [view_h]
  sub ecx, 7
  mov r8d, [g_tokens + TK_STATUS_INK * 4]
  call draw_str
.done:
  EPILOG
ENDPROC draw_status

PROC update_title
  lea rbx, [title_new]
  cmp dword [dirty], 0
  je .clean
  mov byte [rbx], '*'
  inc rbx
.clean:
  mov rsi, [filename]
  cmp byte [rsi], 0
  jne .base
  lea rsi, [s_untitled]
.base:
  mov rax, rsi
.scan:
  mov cl, [rax]
  test cl, cl
  jz .copy
  inc rax
  cmp cl, '/'
  je .mark
  cmp cl, '\'
  jne .scan
.mark:
  mov rsi, rax
  jmp .scan
.copy:
  mov ecx, 120
.name:
  mov al, [rsi]
  test al, al
  jz .suffix
  mov [rbx], al
  inc rsi
  inc rbx
  dec ecx
  jnz .name
.suffix:
  mov rdi, rbx
  lea rsi, [app_suffix]
  call str_append
  mov byte [rax], 0
  lea rdi, [title_new]
  lea rsi, [title_now]
  call str_eq
  test eax, eax
  jnz .done
  lea rdi, [title_now]
  lea rsi, [title_new]
  mov ecx, 512
  rep movsb
  lea rdi, [title_now]
  call win_set_title
.done:
  EPILOG
ENDPROC update_title

PROC surface_now
  cmp dword [offscreen], 0
  jne .image
  call win_surface
  EPILOG
.image:
  lea rax, [canvas]
  EPILOG
ENDPROC surface_now

PROC redraw
  cmp dword [offscreen], 0
  jne .not_noted
  mov rdi, [filename]
  call recent_watch
.not_noted:
  call surface_now
  mov ecx, [rax + SF_W]
  mov [view_w], ecx
  mov ecx, [rax + SF_H]
  mov [view_h], ecx
  mov rdi, [cmds]
  call cmd_reset
  call draw_grid
  call draw_fill_handle
  call draw_scrollbars
  call draw_bar
  call draw_status
  call draw_find_bar
  call draw_ime_button
  mov rdi, [cmds]
  mov esi, [view_h]
  call fontmenu_draw
  mov rdi, [cmds]
  call popup_draw
  call ui_pointer_at
  mov ecx, edx
  mov edx, eax
  mov rdi, [cmds]
  mov esi, [view_w]
  call ui_ribbon
  mov rdi, [cmds]
  mov esi, [view_w]
  mov edx, [view_h]
  call ui_backstage_draw
  mov rdi, [cmds]
  mov esi, [view_w]
  mov edx, [view_h]
  call dlg_draw
  call surface_now
  mov rsi, rax
  mov rdi, [cmds]
  xor edx, edx
  call gfx_execute
  cmp dword [offscreen], 0
  jne .done
  call update_title
  xor edi, edi
  xor esi, esi
  mov edx, [view_w]
  mov ecx, [view_h]
  call win_present
.done:
  EPILOG
ENDPROC redraw

; ----------------------------------------------------------------------- PDF
; page_cells(edi=first column, esi=end column, edx=first row, ecx=end row)
PROC page_cells, 64
  %define P_C0 LOC
  %define P_C1 LOC + 4
  %define P_R0 LOC + 8
  %define P_R1 LOC + 12
  %define P_RIGHT LOC + 16
  mov [P_C0], edi
  mov [P_C1], esi
  mov [P_R0], edx
  mov [P_R1], ecx
  mov rdi, [cmds]
  mov esi, FONT
  call cmd_font_size
  mov r12d, [P_R0]                ; row
  mov r14d, MARGIN                ; y
.row:
  mov r13d, [P_C0]
  mov r15d, MARGIN                ; x
.column:
  mov edi, r12d
  mov esi, r13d
  mov edx, r15d
  mov ecx, r14d
  call draw_cell
  mov edi, r13d
  call width_of
  add r15d, eax
  inc r13d
  cmp r13d, [P_C1]
  jb .column
  mov [P_RIGHT], r15d
  mov edi, r12d
  call height_of
  add r14d, eax
  inc r12d
  cmp r12d, [P_R1]
  jb .row
  ; the grid around them
  mov ebx, [P_RIGHT]
  sub ebx, MARGIN - 1
  mov r12d, MARGIN
  mov r13d, [P_R0]
.hline:
  RECT MARGIN, r12d, ebx, 1, [g_tokens + TK_BORDER * 4]
  cmp r13d, [P_R1]
  jae .hlines_done
  mov edi, r13d
  call height_of
  add r12d, eax
  inc r13d
  jmp .hline
.hlines_done:
  mov ebx, r14d
  sub ebx, MARGIN
  mov r13d, [P_C0]
  mov r15d, MARGIN
.vline:
  RECT r15d, MARGIN, 1, ebx, [g_tokens + TK_BORDER * 4]
  cmp r13d, [P_C1]
  jae .done
  mov edi, r13d
  call width_of
  add r15d, eax
  inc r13d
  jmp .vline
.done:
  mov edi, [P_C0]
  mov esi, [P_C1]
  mov edx, [P_R0]
  mov ecx, [P_R1]
  call page_charts
  EPILOG
ENDPROC page_cells

; export_to(rdi=path) -> rax=0 on success, else the message to show.
; The used part of the sheet, columns across pages first.
PROC export_to, 64
  %define X_PATH  LOC
  %define X_LAST  LOC + 8         ; {last row, last column}
  %define X_C1    LOC + 16
  %define X_THEME LOC + 20
  %define X_ROWS  LOC + 24
  %define X_BACK  LOC + 28
  mov [X_PATH], rdi
  call apply_doc_font
  call set_page_size
  mov dword [print_pct], 100
  call keep_view
  mov eax, [cur_sheet]
  mov [X_BACK], eax
  mov dword [cur_sheet], 0
  call ui_theme
  mov [X_THEME], eax
  xor edi, edi                    ; paper is white
  call ui_set_theme
  mov rdi, [cmds]
  call cmd_reset
  mov dword [page_count], 0
  mov dword [printing], 1
.next_sheet:
  call take_view
  mov rdi, [sheet]
  call sheet_recalc
  mov rdi, [sheet]
  lea rsi, [X_LAST]
  call used_bounds
  lea rdi, [X_LAST]
  call chart_bounds              ; charts count as used cells
  mov dword [print_pct], 100      ; a sheet a little too wide is scaled to fit across
  cmp dword [X_LAST + 4], 0
  jl .scaled
  xor r12d, r12d
  xor ebx, ebx
.measure:
  mov edi, r12d
  call width_raw
  add ebx, eax
  inc r12d
  cmp r12d, [X_LAST + 4]
  jbe .measure
  mov eax, [page_w]
  sub eax, 2 * MARGIN
  cmp ebx, eax
  jle .scaled
  sub eax, r12d                   ; a pixel of rounding for every column
  imul eax, eax, 100
  xor edx, edx
  div ebx
  cmp eax, 60                     ; much wider: pages side by side stay more readable
  jl .scaled
  mov [print_pct], eax
.scaled:
  xor r12d, r12d                  ; first column of the strip
.strip:
  mov r13d, r12d                  ; its end
  mov ebx, MARGIN
.fit:
  mov edi, r13d
  call width_of
  add ebx, eax
  mov ecx, [page_w]
  sub ecx, MARGIN
  cmp ebx, ecx
  jg .fitted
  inc r13d
  cmp r13d, [X_LAST + 4]
  jbe .fit
.fitted:
  cmp r13d, r12d
  ja .some
  lea r13d, [r12 + 1]             ; a column wider than the page
.some:
  mov [X_C1], r13d
  xor r14d, r14d                  ; first row of the page
.page:
  cmp dword [page_count], MAX_PAGES
  jae .too_large
  mov r15d, r14d                  ; as many rows as fit, at least one
  mov ebx, MARGIN
.rows_fit:
  mov edi, r15d
  call height_of
  add ebx, eax
  mov ecx, [page_h]
  sub ecx, MARGIN
  cmp ebx, ecx
  jg .rows_fitted
  inc r15d
  cmp r15d, [X_LAST]
  jbe .rows_fit
.rows_fitted:
  cmp r15d, r14d
  ja .rows_some
  lea r15d, [r14 + 1]
.rows_some:
  mov [X_ROWS], r15d              ; one past the last row of the page
  mov ecx, r15d
  mov edi, r12d
  mov esi, [X_C1]
  mov edx, r14d
  call page_cells
  mov rax, [cmds]
  mov eax, [rax + 8]
  mov ecx, [page_count]
  lea rdx, [page_ends]
  mov [rdx + rcx * 4], eax
  inc dword [page_count]
  mov r14d, [X_ROWS]
  cmp r14d, [X_LAST]
  jbe .page
  mov r12d, [X_C1]
  cmp r12d, [X_LAST + 4]
  jbe .strip
  mov eax, [cur_sheet]            ; each sheet starts on a new page
  inc eax
  cmp eax, [book_count]
  jae .all_done
  mov [cur_sheet], eax
  jmp .next_sheet
.all_done:
  mov eax, [X_BACK]
  mov [cur_sheet], eax
  call take_view
  mov rdi, [cmds]
  lea rsi, [page_ends]
  mov edx, [page_count]
  mov ecx, [page_w]
  shl ecx, 16
  or ecx, [page_h]
  lea r8, [face_files]
  mov r9, [X_PATH]
  call export_pages
  mov rbx, rax
  mov dword [printing], 0
  mov edi, [X_THEME]
  call ui_set_theme
  mov rax, rbx
  EPILOG
.too_large:
  mov eax, [X_BACK]
  mov [cur_sheet], eax
  call take_view
  mov dword [printing], 0
  mov edi, [X_THEME]
  call ui_set_theme
  lea rax, [s_pages]
  EPILOG
ENDPROC export_to

; export_beside(): Ctrl+P writes <file name without extension>.pdf
PROC export_beside
  call commit
  mov rdi, [filename]
  cmp byte [rdi], 0
  je .noname
  lea rsi, [pdf_name]
  call pdf_beside
  mov rdi, rax
  call export_to
  test rax, rax
  jnz .say
  lea rax, [s_exported]
.say:
  mov [message], rax
  EPILOG
.noname:
  lea rax, [s_savefirst]
  mov [message], rax
  EPILOG
ENDPROC export_beside

; ------------------------------------------------------------------ headless
; load_existing(rdi=path) -> eax=1 ; a missing file is an error here
PROC load_existing
  mov rbx, rdi
  call pal_read_file
  test rax, rax
  jz .no
  mov rdi, rax
  call heap_free
  mov rdi, rbx
  call load
  EPILOG
.no:
  xor eax, eax
  EPILOG
ENDPROC load_existing

; eval_command(): excel eval FILE [--set A1=V]... [--get A1]...
PROC eval_command, 32
  mov r12d, 2                     ; argument index
.argument:
  mov rdi, r12
  call pal_arg
  mov r13, rax
  cmp byte [r13], 0
  je .done
  mov rdi, r13
  lea rsi, [c_sheet]
  call str_eq
  test eax, eax
  jz .not_sheet
  lea rdi, [r12 + 1]              ; the sheet for what follows, from 1
  call pal_arg
  mov rdi, rax
  xor ecx, ecx
.digit:
  movzx eax, byte [rdi]
  test eax, eax
  jz .chosen
  sub eax, '0'
  cmp eax, 9
  ja .bad_ref
  imul ecx, ecx, 10
  add ecx, eax
  inc rdi
  cmp ecx, MAX_SHEETS
  ja .bad_ref
  jmp .digit
.chosen:
  sub ecx, 1
  jc .bad_ref
  cmp ecx, [book_count]
  jae .bad_ref
  mov edi, ecx
  call show_sheet
  add r12d, 2
  jmp .argument
.not_sheet:
  mov rdi, r13
  lea rsi, [c_set]
  call str_eq
  test eax, eax
  jnz .set
  mov rdi, r13
  lea rsi, [c_get]
  call str_eq
  test eax, eax
  jz .usage
  lea rdi, [r12 + 1]
  call pal_arg
  mov rdi, rax
  call parse_ref
  test rax, rax
  jz .bad_ref
  cmp byte [rax], 0
  jne .bad_ref
  mov esi, edx
  mov edx, ecx
  mov rdi, [sheet]
  lea rcx, [out_buf]
  mov r8d, TEXT_MAX
  call sheet_display
  lea rdi, [out_buf]
  mov rsi, rax
  call pal_print
  lea rdi, [newline]
  call print_str
  add r12d, 2
  jmp .argument
.set:
  lea rdi, [r12 + 1]
  call pal_arg
  mov r13, rax
  mov rdi, rax
  call parse_ref
  test rax, rax
  jz .bad_ref
  cmp byte [rax], '='
  jne .bad_ref
  mov r14d, edx
  mov r15d, ecx
  lea rbx, [rax + 1]              ; the value
  mov rdi, rbx
  call cstr_len
  mov rdi, [sheet]
  mov esi, r14d
  mov edx, r15d
  mov rcx, rbx
  mov r8, rax
  call sheet_set
  test eax, eax
  jz .bad_ref
  add r12d, 2
  jmp .argument
.done:
  xor eax, eax
  EPILOG
.bad_ref:
  lea rdi, [e_ref]
  call fail_with
  EPILOG
.usage:
  lea rdi, [e_usage]
  call fail_with
  EPILOG
ENDPROC eval_command

%macro KEY 1
  lea rdi, [%1]
  call json_text
%endmacro

; json_cells(rdi={row0, col0, row1, col1}) -> exit code: typed values, one
; array per row
PROC json_cells, 64
  mov rbx, rdi
  call cells_in
  cmp rax, 1000000
  ja .too_big
  mov rdi, [sheet]
  call sheet_recalc
  KEY j_rows
  mov r12d, [rbx]                 ; row
.row:
  cmp r12d, [rbx]
  je .first_row
  KEY j_comma
.first_row:
  KEY j_row
  mov r13d, [rbx + 4]             ; column
.cell:
  cmp r13d, [rbx + 4]
  je .first_cell
  KEY j_comma
.first_cell:
  mov rdi, [sheet]
  mov esi, r12d
  mov edx, r13d
  lea rcx, [LOC]
  call sheet_value
  movsd [LOC + 8], xmm0
  mov eax, [LOC]
  test eax, eax
  jnz .not_empty
  call json_null
  jmp .next
.not_empty:
  cmp eax, T_NUMBER
  jne .not_number
  lea rdi, [LOC + 8]
  lea rsi, [number]
  call number_format
  lea rcx, [number]
  mov byte [rcx + rax], 0
  mov rdi, rcx
  call json_text
  jmp .next
.not_number:
  cmp eax, T_BOOL
  jne .not_bool
  xor edi, edi
  movsd xmm0, [LOC + 8]
  cvttsd2si edi, xmm0
  call json_bool
  jmp .next
.not_bool:
  mov r14d, eax
  mov rdi, [sheet]
  mov esi, r12d
  mov edx, r13d
  lea rcx, [cell_buf]
  mov r8d, TEXT_MAX
  call sheet_display
  mov r15, rax
  cmp r14d, T_ERROR
  jne .string
  KEY j_error
  lea rdi, [cell_buf]
  mov rsi, r15
  call json_string
  KEY j_brace
  jmp .next
.string:
  lea rdi, [cell_buf]
  mov rsi, r15
  call json_string
.next:
  cmp r13d, [rbx + 12]
  jae .row_end
  inc r13d
  jmp .cell
.row_end:
  KEY j_row_end
  cmp r12d, [rbx + 8]
  jae .end
  inc r12d
  jmp .row
.end:
  KEY j_close
  call json_flush
  xor eax, eax
  EPILOG
.too_big:
  lea rdi, [e_toobig]
  call fail_with
  EPILOG
ENDPROC json_cells

; query_command(rdi=range text or "") -> exit code
PROC query_command, 32
  mov r12, rdi
  mov r14d, esi                   ; as JSON?
  xor r13d, r13d                  ; range pointer
  cmp byte [r12], 0
  je .export
  mov rdi, r12
  call parse_ref
  test rax, rax
  jz .bad
  mov [LOC], edx
  mov [LOC + 4], ecx
  mov [LOC + 8], edx
  mov [LOC + 12], ecx
  lea r13, [LOC]
  cmp byte [rax], 0
  je .export
  cmp byte [rax], ':'
  jne .bad
  lea rdi, [rax + 1]
  call parse_ref
  test rax, rax
  jz .bad
  cmp byte [rax], 0
  jne .bad
  cmp edx, [LOC]
  jb .bad
  cmp ecx, [LOC + 4]
  jb .bad
  mov [LOC + 8], edx
  mov [LOC + 12], ecx
.export:
  test r14d, r14d
  jz .as_csv
  test r13, r13
  jnz .as_json
  mov qword [LOC], 0              ; from A1 to the last used cell
  mov rdi, [sheet]
  lea rsi, [LOC + 8]
  call used_bounds
  lea r13, [LOC]
.as_json:
  mov rdi, r13
  call json_cells
  EPILOG
.as_csv:
  mov rdi, [sheet]
  mov rsi, r13
  mov edx, ','
  call csv_export
  test rax, rax
  jz .bad
  mov rbx, rax
  mov rdi, rax
  mov rsi, rdx
  call pal_print
  mov rdi, rbx
  call heap_free
  xor eax, eax
  EPILOG
.bad:
  lea rdi, [e_ref]
  call fail_with
  EPILOG
ENDPROC query_command

PROC render                       ; rdi=path -> exit code
  mov r12, rdi
  mov edi, 960 * 640 * 4
  call heap_alloc
  test rax, rax
  jz .fail
  mov [canvas + SF_PIXELS], rax
  mov dword [canvas + SF_W], 960
  mov dword [canvas + SF_H], 640
  mov dword [canvas + SF_STRIDE], 960
  mov dword [offscreen], 1
  call redraw
  mov edi, 960 * 640 * 4 + 54
  call heap_alloc
  test rax, rax
  jz .fail
  mov r13, rax
  lea rdi, [canvas]
  mov rsi, rax
  call gfx_bmp_encode
  mov rdx, rax
  mov rdi, r12
  mov rsi, r13
  call pal_write_file
  xor eax, 1
  EPILOG
.fail:
  mov eax, 1
  EPILOG
ENDPROC render

; run_script(rdi=key file) -> exit code
PROC run_script
  call pal_read_file
  test rax, rax
  jz .fail
  mov r12, rax
  lea r13, [rax + rdx]
  mov dword [view_w], 960
  mov dword [view_h], 640
.next:
  cmp dword [quitting], 0
  jne .closed
  cmp r12, r13
  jae .finish
  mov rdi, r12
  mov rsi, r13
  call utf8_next
  add r12, rdx
  cmp eax, -1
  je .fail
  cmp eax, 9
  je .char
  cmp eax, 0x10
  jne .not_ime
  mov edi, CMD_IME
  call command
  jmp .next
.not_ime:
  cmp eax, 0x11
  jne .not_close
  mov edi, ACT_CLOSE
  call request
  jmp .next
.not_close:
  cmp eax, 0x12
  jne .not_saveas
  mov edi, CMD_SAVEAS
  call command
  jmp .next
.not_saveas:
  cmp eax, 0x13
  jne .not_ctrl_motion
  cmp r12, r13
  jae .finish
  movzx edi, byte [r12]
  inc r12
  add edi, K_LEFT - 1
  mov esi, MOD_CTRL
  call key
  jmp .next
.not_ctrl_motion:
  cmp eax, 0x14
  je .page
  cmp eax, 0x15
  je .page
  cmp eax, 0x16
  jne .not_release
  call release
  jmp .next
.not_release:
  cmp eax, 0x1B
  jne .not_ctrl
  cmp r12, r13
  jae .finish
  movzx edi, byte [r12]
  inc r12
  and edi, ~32
  mov esi, MOD_CTRL
  call key
  jmp .next
.not_ctrl:
  cmp eax, 0x1C
  jne .not_shift
  cmp r12, r13
  jae .finish
  movzx edi, byte [r12]
  inc r12
  add edi, K_LEFT - 1
  mov esi, MOD_SHIFT
  call key
  jmp .next
.not_shift:
  cmp eax, 0x1D
  je .mouse
  cmp eax, 0x1E
  je .mouse
  cmp eax, 0x18                   ; a right click (for the tests)
  je .mouse
  cmp eax, 0x0B                   ; (for the tests) stop at once, as if it had crashed
  je .crash
  cmp eax, 0x0E                   ; bring back what was not saved
  je .recover
  cmp eax, 0x0F                   ; write the copy now
  je .autosave
  cmp eax, 0x1F
  jne .not_escape
  mov edi, K_ESCAPE
  xor esi, esi
  call key
  jmp .next
.not_escape:
  cmp eax, 10
  jne .not_enter
  mov edi, K_ENTER
  xor esi, esi
  call key
  jmp .next
.not_enter:
  cmp eax, 8
  ja .char
  test eax, eax
  jz .next
  lea edi, [rax + K_LEFT - 1]
  xor esi, esi
  call key
  jmp .next
.char:
  mov edi, eax
  call type_char
  jmp .next
.page:
  lea edi, [rax + K_PGUP - 0x14]
  xor esi, esi
  call key
  jmp .next
.crash:
  xor eax, eax
  EPILOG
.recover:
  call restore_recovered
  jmp .next
.autosave:
  call autosave_now
  jmp .next
.mouse:
  lea rcx, [r12 + 2]
  cmp rcx, r13
  ja .finish
  movzx edi, byte [r12]
  movzx esi, byte [r12 + 1]
  shl edi, 3
  shl esi, 3
  add r12, 2
  cmp eax, 0x18
  je .right
  cmp eax, 0x1E
  je .drag
  call pointer_down
  jmp .next
.right:
  call right_click
  jmp .next
.drag:
  call drag_to
  jmp .next
.finish:
  call commit
  mov rax, [filename]
  cmp byte [rax], 0
  je .closed
  call save
  xor eax, 1
  EPILOG
.closed:
  xor eax, eax
  EPILOG
.fail:
  mov eax, 1
  EPILOG
ENDPROC run_script

; app_main(rdi, rsi, rdx, rcx = first arguments) -> exit code
PROC app_main, 32
  mov r12, rdi
  mov r13, rsi
  mov r14, rdx
  mov edi, 2
  call ui_set_profile
  lea rdi, [ext_asht]
  call dlg_set_extension
  lea rax, [s_empty]
  mov [filename], rax
  lea rdi, [graph_path]
  call asset_map
  mov rdi, rax
  mov rsi, rdx
  call grapheme_set_table
  lea rdi, [nfc_path]
  call asset_map
  mov rdi, rax
  mov rsi, rdx
  call nfc_set_table
  lea rdi, [font_path]
  call asset_map
  mov [face_files], rax
  mov [face_files + 8], rdx
  mov rdi, rax
  mov rsi, rdx
  call text_set_font
%macro FACE 2                     ; slot, path
  lea rdi, [%2]
  call asset_map
  mov [face_files + (%1) * 16], rax
  mov [face_files + (%1) * 16 + 8], rdx
  mov rsi, rax
  mov edi, %1
  call text_set_face
%endmacro
  FACE 1, face_bold
  FACE 2, face_italic
  FACE 3, face_both
  FACE 4, serif_regular
  FACE 5, serif_bold
  FACE 6, serif_italic
  FACE 7, serif_both
  lea rsi, [face_files]
  lea rdi, [noto_files]
  mov ecx, 8
  rep movsq
%assign i 0
%rep 4
  mov rsi, [face_files + i * 16]
  mov edi, 8 + i
  call text_set_face
%assign i i + 1
%endrep
  call cmd_new
  mov [cmds], rax

  %macro COMMAND_WORD 2
    mov rdi, r12
    lea rsi, [%1]
    call str_eq
    test eax, eax
    jnz %2
  %endmacro
  mov rdi, r12
  lea rsi, [c_plugin]
  call str_eq
  test eax, eax
  jz .not_plugin
  mov rdi, r13
  mov rsi, r14
  call addin_command
  EPILOG
.not_plugin:
  COMMAND_WORD c_eval, .eval
  COMMAND_WORD c_export, .export
  COMMAND_WORD c_query, .query
  COMMAND_WORD c_convert, .convert
  COMMAND_WORD c_render, .render
  COMMAND_WORD c_script, .script

  mov rdi, r12
  call load
  test eax, eax
  jnz .opened
  lea rdi, [s_empty]
  call load
  lea rax, [s_cannot]
  mov [message], rax
.opened:
  mov rax, [filename]
  cmp byte [rax], 0
  jne .no_recovery
  call restore_recovered          ; started with no file: what was not saved last time
.no_recovery:
  mov edi, 960
  mov esi, 640
  lea rdx, [app_suffix + 3]
  call win_open
  test eax, eax
  jnz .no_window
  mov edi, BLINK_MS
  call win_set_timer
  xor ebx, ebx                    ; button held
.loop:
  cmp dword [quitting], 0
  jne .quit
  lea rdi, [LOC]
  call win_wait_event
  mov eax, [LOC]
  cmp eax, EV_TIMER
  jne .not_timer
  call autosave_tick
  cmp dword [editing], 0
  je .loop
  xor dword [caret_off], 1
  jmp .draw
.not_timer:
  cmp eax, EV_MOUSEMOVE
  je .input_done
  mov dword [caret_off], 0
.input_done:
  cmp eax, EV_CLOSE
  je .close
  cmp eax, EV_EXPOSE
  je .draw
  cmp eax, EV_RESIZE
  je .draw
  cmp eax, EV_CHAR
  jne .not_char
  mov edi, [LOC + 12]
  call type_char
  jmp .draw
.not_char:
  cmp eax, EV_KEY
  jne .not_key
  mov edi, [LOC + 12]
  mov esi, [LOC + 4]
  call key
  jmp .draw
.not_key:
  cmp eax, EV_MOUSEDOWN
  jne .not_down
  cmp dword [LOC + 12], 3
  jne .not_right
  mov edi, [LOC + 4]
  mov esi, [LOC + 8]
  call right_click
  jmp .draw
.not_right:
  cmp dword [LOC + 12], 1
  jne .loop
  mov ebx, 1
  mov edi, [LOC + 4]
  mov esi, [LOC + 8]
  call pointer_down
  jmp .draw
.not_down:
  cmp eax, EV_MOUSEUP
  jne .not_up
  xor ebx, ebx
  call release
  jmp .loop
.not_up:
  cmp eax, EV_MOUSEMOVE
  jne .not_move
  test ebx, ebx
  jnz .dragging
  mov edi, [LOC + 4]              ; hover
  mov esi, [LOC + 8]
  mov edx, [view_w]
  mov ecx, [view_h]
  call ui_pointer
  test eax, eax
  jz .loop
  jmp .draw
.dragging:
  mov edi, [LOC + 4]
  mov esi, [LOC + 8]
  call drag_to
  jmp .draw
.not_move:
  cmp eax, EV_WHEEL
  jne .loop
  call dlg_active
  test eax, eax
  jz .scroll
  mov edi, [LOC + 8]
  call dlg_wheel
  jmp .draw
.scroll:
  call fontmenu_is_open
  test eax, eax
  jz .real_scroll
  mov eax, [LOC + 8]              ; the wheel moves the list of fonts instead
  imul eax, eax, -3
  mov edi, eax
  mov esi, [view_h]
  call fontmenu_wheel
  jmp .draw
.real_scroll:
  mov eax, [LOC + 8]
  imul eax, eax, -3
  movsxd rax, eax
  mov ecx, [top_row]
  add rax, rcx
  xor ecx, ecx
  test rax, rax
  cmovs rax, rcx
  cmp eax, [frozen_rows]
  cmovb eax, [frozen_rows]
  mov [top_row], eax
.draw:
  call redraw
  jmp .loop
.close:
  call dlg_active
  test eax, eax
  jnz .loop
  mov edi, ACT_CLOSE
  call request
  cmp dword [quitting], 0
  jne .quit
  jmp .draw
.quit:
  lea rdi, [rec_tag]              ; leaving as it should: nothing is left to recover
  call recovery_clear
  call win_close
  xor eax, eax
  EPILOG
.no_window:
  mov eax, 3
  EPILOG

.eval:
  mov rdi, r13
  call load_existing
  test eax, eax
  jz .cannot
  call eval_command
  EPILOG
.query:
  mov rdi, r13
  call load_existing
  test eax, eax
  jz .cannot
  ; query FILE [RANGE] [--json], the flag in either place
  mov rdi, r14
  lea rsi, [c_json]
  call str_eq
  test eax, eax
  jz .range_given
  lea rdi, [s_empty]
  mov esi, 1
  call query_command
  EPILOG
.range_given:
  mov edi, 3
  call pal_arg
  mov rdi, rax
  lea rsi, [c_json]
  call str_eq
  mov esi, eax
  mov rdi, r14
  call query_command
  EPILOG
.convert:
  cmp byte [r14], 0
  je .usage
  mov rdi, r13
  call load_existing
  test eax, eax
  jz .cannot
  mov rdi, r14                    ; a PDF by the extension
  call cstr_len
  cmp rax, 4
  jb .data
  mov eax, [r14 + rax - 4]
  or eax, 0x20202000
  cmp eax, ".pdf"
  je .pdf
.data:
  mov rdi, r14
  call separator_for
  test eax, eax
  jnz .csv_out
  mov rdi, r14
  call write_book
  jmp .converted
.csv_out:
  mov rdi, [sheet]
  mov rsi, r14
  call write_sheet
.converted:
  xor eax, 1
  test eax, eax
  jz .ok
  lea rdi, [e_write]
  call fail_with
.ok:
  EPILOG
.export:
  cmp byte [r14], 0
  je .usage
  mov rdi, r13
  call load_existing
  test eax, eax
  jz .cannot
.pdf:
  mov rdi, r14
  call export_to
  test rax, rax
  jz .exported
  mov rdi, rax
  call fail_with
  EPILOG
.exported:
  xor eax, eax
  EPILOG
.render:
  cmp byte [r14], 0
  je .usage
  mov rdi, r13
  call load_existing
  test eax, eax
  jz .cannot
  mov edi, 3                      ; an optional range to show as selected
  call pal_arg
  test rax, rax
  jz .picture
  cmp byte [rax], 0
  je .picture
  mov rdi, rax
  call select_range
  test eax, eax
  jz .usage
.picture:
  mov rdi, r14
  call render
  EPILOG
.script:
  mov dword [offscreen], 1
  mov rdi, r14
  call load
  test eax, eax
  jz .cannot
  mov rdi, r13
  call run_script
  EPILOG
.cannot:
  lea rdi, [e_open]
  call fail_with
  EPILOG
.usage:
  lea rdi, [e_usage]
  call fail_with
  EPILOG
ENDPROC app_main

