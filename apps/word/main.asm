; semfice word - first slice: plain UTF-8 editing with Vietnamese input.
;   word [file]                  edit (Ctrl+S save, Ctrl+P export PDF,
;                                Ctrl+E input method, Ctrl+T theme)
; Formatting: Ctrl+B bold, Ctrl+I italic, Ctrl+U underline, Ctrl+G larger,
; Ctrl+K smaller. It is kept only in .docf files.
; Paragraphs: Ctrl+L left, Ctrl+M centre, Ctrl+R right, Ctrl+J justify.
; Files: Ctrl+N new, Ctrl+O open, Ctrl+S save, Ctrl+Shift+S save as.
; Headless (no window; result on stdout, errors on stderr, non-zero exit):
;   word read FILE [--markdown | --json]  print the text, as Markdown, or as
;                                  paragraphs and runs
;   word edit FILE FIND REPLACE  replace every match (ignoring case), save
;   word export FILE [-o] OUT.pdf  write a PDF
;   word render FILE OUT.bmp [--pages | --fonts]  picture of the window
;   word fonts                     installed families: name, may be embedded,
;                                  regular, bold, italic, bold italic files
;   word render FILE OUT.bmp     draw the 800x600 window into an image
;   word --script KEYS FILE      apply a key script without a window, save
;   word --keytest FILE          window test: inject keys, save
;   word --copy FILE             test: copy all of FILE, then keep serving
;   word --paste FILE            test: paste into FILE, save, exit
;   word --blinktest             test: the caret must disappear and return
; Ctrl+F find / Ctrl+H replace: Enter next or replace, Tab switches field,
; Ctrl+A replaces all, Esc closes.
; Script bytes: 01 left 02 right 03 up 04 down 05 home 06 end 07 delete
;               08 backspace 0A enter 10 next input method, others typed.
;               1B c      Ctrl+c          1C m    Shift + motion m
;               1D x y    click at 8x,4y  1E x y  drag to 8x,4y
;               1F        Escape
;               11        close request   12   Save as
;               13 m      Ctrl + motion m (8 = Backspace)
;               14 / 15   Page up / down
%include "inc/abi.inc"
%include "inc/gfx.inc"
%include "inc/ui.inc"
%include "inc/addin.inc"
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
extern g_tokens
extern g_palette
extern ui_ribbon
extern ui_status
extern ui_backstage_click
extern ui_backstage_draw
extern ui_backstage_key
extern ui_backstage_open
extern ui_pointer
extern ui_pointer_at
extern ui_set_tab
extern ui_set_theme
extern ui_theme
extern heap_alloc
extern heap_free
extern heap_realloc
extern utf8_next
extern utf8_encode
extern utf8_count
extern ime_compose
extern pt_new
extern pt_length
extern pt_insert
extern pt_delete
extern pt_read
extern pt_read_styles
extern pt_style_at
extern pt_set_style
extern text_set_face
extern hist_new
extern hist_checkpoint
extern hist_undo
extern hist_redo
extern pal_read_file
extern pal_write_file
extern asset_map
extern search_ignore_accents
extern nfc_set_table
extern nfc_normalize
extern nfc_into
extern json_flush
extern json_text
extern json_string
extern json_cstring
extern json_int
extern json_bool
extern json_null
extern fonts_scan
extern fonts_name
extern fonts_find
extern fonts_path
extern font_read
extern fonts_embeddable
extern export_text
extern export_set_images
extern addin_command
extern addin_disabled
extern plugin_load
extern plugin_symbol
extern text_set_font
extern grapheme_set_table
extern grapheme_next
extern grapheme_prev
extern linebreak
extern linebreak_set_table
extern text_measure
extern cmd_new
extern cmd_reset
extern cmd_rect
extern cmd_text
extern cmd_font_size
extern gfx_execute
extern win_open
extern win_surface
extern gfx_bmp_encode
extern win_present
extern win_wait_event
extern win_test_key
extern win_close
extern clip_set
extern clip_get
extern pal_print
extern dlg_open
extern dlg_native
extern dlg_active
extern dlg_path
extern dlg_set_extension
extern dlg_char
extern dlg_key
extern dlg_click
extern dlg_wheel
extern dlg_draw
extern dlg_set_view
extern win_set_title
extern win_set_timer
extern win_readback
extern win_set_topmost
extern pal_ticks
extern pal_arg
extern fmt_dec
extern export_set_marks
extern win_mouse_mods
extern pal_open_url
extern picture_decode
extern picture_check
extern cmd_image
extern pt_free
extern hist_free
extern pal_eprint
extern text_find

%define FONT_PX     18
%define LINE_H      26
%define MARGIN      24
; pages at 100%: 18 pixels stand for 11 points, as in the PDF. The setup of a
; document is paper (0 A4, 1 Letter) + 2 * margins (0 normal, 1 narrow, 2 wide)
%define PAGE_SETUPS 6
%define PAGE_GAP    24
%define RULER_H     16
%define DESK_LIGHT  0xFFE6E6E6
%define DESK_DARK   0xFF1E1E1E
%define BASELINE    19            ; from the top of a line
%define STATUS_H    24
%define MAX_KEYS    32
%define IME_COUNT   3             ; off, Telex, VNI

%define DOC_TOP     (RIBBON_H + 16)
%define PAPER       [g_tokens + TK_PAPER * 4]
%define INK         [g_tokens + TK_INK * 4]
%define ACCENT      [g_tokens + TK_ACCENT * 4]
%define SELECTION   [g_tokens + TK_SELECTION * 4]
%define STATUS      [g_tokens + TK_STATUS * 4]
%define STATUS_INK  [g_tokens + TK_STATUS_INK * 4]

; undo groups: consecutive edits of one kind are a single step
%define KIND_OTHER   0
; what to do once a question about unsaved changes is answered
%define ACT_NONE   0
%define ACT_NEW    1
%define ACT_OPEN   2
%define ACT_CLOSE  3
%define ACT_RECENT 4              ; open the file in recent_path
%define FILE_MAX   4200
%define KIND_TYPING  1
%define KIND_ERASING 2

; the find bar
%define BAR_CLOSED  0
%define BAR_FIND    1
%define BAR_REPLACE 2
%define LINK_COLOUR 0xFF0563C1
%define BAR_HEADER  3                 ; the bar edits the text over every page
%define BAR_FOOTER  4
%define FIELD_MAX   200

; character style, 16 bits: bold, italic, underline, size code, then the
; paragraph's alignment, text colour, list kind and line spacing
%define ST_BOLD      1
%define ST_ITALIC    2
%define ST_UNDERLINE 4
%define ST_SIZE      0x38          ; code << 3
%define ST_ALIGN     0xC0          ; 0 left, 1 centre, 2 right, 3 justified
%define ST_COLOR     0x700         ; palette index << 8
%define ST_LIST      0x1800        ; 1 bullets, 2 numbers  (<< 11)
%define ST_SPACING   0x6000        ; 1.0, 1.15, 1.5, 2.0   (<< 13)
%define ST_INDENT    0x38000       ; 0..7 steps from the margin (<< 15)
%define ST_SERIF     0x40000       ; Noto Serif instead of Noto Sans
%define ST_MARK      0x80000       ; highlighted
%define ST_IMAGE     0xFFF00000    ; bits 20..31: picture number + 1, on its U+FFFC
%define ST_FORMAT    0x000FFFFF    ; everything but the picture number
%define IMAGE_SHIFT  20
%define MAX_IMAGES   64
%define IM_PIXELS    0            ; the first three are what cmd_image reads
%define IM_W         8
%define IM_H         12
%define IM_DATA      16           ; the file as inserted, kept for saving
%define IM_LEN       24
%define IM_SIZE      32
%define IMAGE_BAR    8            ; space around a picture's line
%define MARK_COLOUR  0x80FFE000
%define FOUND_COLOUR 0x60FF9800    ; every match while the find bar is open
%define INDENT_STEP  40
%define LIST_INDENT  30
%define SCROLL_W     8
%define DOUBLE_MS    500

; A paragraph with a tab in it is a row of a table: cells of a fixed width, the
; tabs between them, one line high, with their borders drawn.
%define TABLE_CELL 120
%define TABLE_PAD  5
%define TABLE_LINE 0xFF8A8A8A
%macro LINE_PTR 2                  ; destination, line index (both 64-bit)
  mov %1, %2
  shl %1, 5                        ; {start, end, top, height, indent,
                                   ;  extra per space, remainder, text end}
  add %1, [lines]
%endmacro

section .rodata
rec_tag:    db "word", 0
rec_ext:    db ".docf", 0
s_restored: db "Restored the work that was not saved", 0
menu_cut:    db "Cut", 0
menu_copy:   db "Copy", 0
menu_paste:  db "Paste", 0
menu_find:   db "Find", 0
menu_replace: db "Replace", 0
align 8
text_menu:
  dd CMD_CUT, 0
  dq menu_cut
  dd CMD_COPY, 0
  dq menu_copy
  dd CMD_PASTE, 0
  dq menu_paste
  dd 0, 0
  dq 0
  dd CMD_FIND, 0
  dq menu_find
  dd CMD_REPLACE, 0
  dq menu_replace
%define TEXT_MENU_ITEMS 6
newline_byte: db 10
table_rows:   db 9, 9, 10, 9, 9, 10, 9, 9, 10
align 16
spaces_after: times 16 db 33
title:      db "semfice word", 0
font_path:  db "assets/fonts/NotoSans-Regular.ttf", 0
table_path: db "assets/unicode/grapheme.bin", 0
break_path: db "assets/unicode/linebreak.bin", 0
arg_script: db "--script", 0
arg_keytest: db "--keytest", 0
arg_copy:   db "--copy", 0
arg_paste:  db "--paste", 0
arg_blink:  db "--blinktest", 0
s_ready:    db "ready", 10
s_noclip:   db "Clipboard has no usable text", 0
s_cannot:   db "Cannot open that file (unreadable, or not UTF-8 text)", 0
s_notfound: db "Not found", 0
s_find:     db "Find:", 0
s_head_label: db "Header:", 0
s_foot_label: db "Footer:", 0
s_replace:  db "Replace with:", 0
s_accents:  db "Accents ignored (Ctrl+D)", 0
s_empty:    db 0
c_read:     db "read", 0
c_edit:     db "edit", 0
c_export:   db "export", 0
c_dash_o:   db "-o", 0
c_markdown: db "--markdown", 0
c_json:     db "--json", 0
j_open:     db '{"paper":', 0
j_margins:  db ',"margins":', 0
j_font:     db ',"font":', 0
j_paras:    db ',"paragraphs":[', 0
j_align:    db '{"align":', 0
j_list:     db ',"list":', 0
j_indent:   db ',"indent":', 0
j_runs:     db ',"runs":[', 0
j_text:     db '{"text":', 0
j_bold:     db ',"bold":', 0
j_italic:   db ',"italic":', 0
j_under:    db ',"underline":', 0
j_serif:    db ',"serif":', 0
j_mark:     db ',"highlight":', 0
j_size:     db ',"size":', 0
j_colour:   db ',"colour":', 0
j_close_run: db '}', 0
j_close_par: db ']}', 0
j_close:    db ']}', 10, 0
j_comma:    db ',', 0
v_a4:       db "A4", 0
v_letter:   db "Letter", 0
v_normal:   db "normal", 0
v_narrow:   db "narrow", 0
v_wide:     db "wide", 0
v_left:     db "left", 0
v_center:   db "center", 0
v_right:    db "right", 0
v_justify:  db "justify", 0
v_bullet:   db "bullet", 0
v_number:   db "number", 0
json_pt:    db 11, 15, 20, 27, 11, 11, 7, 9    ; points per size code, as the PDF
md_escaped: db "\*_`[]<>", 0     ; always escaped in Markdown
c_render:   db "render", 0
c_bench:    db "bench", 0            ; how long one typed key takes
c_words:    db "words", 0            ; as the status bar counts them
s_per_key:  db " us per key", 10, 0
c_plugin:   db "plugin", 0
c_flow:     db "--flow", 0          ; no pages
c_findopt:  db "--find", 0          ; render with the find bar open
c_pages:    db "--pages", 0         ; pages at 100%
nfc_path:   db "assets/unicode/nfc.bin", 0
plugin_tools: db "plugins/tools", 0
n_tools:    db "tools", 0
n_entry:    db "office_plugin_init", 0
n_word:     db "word", 0
s_noaddins: db "No add-ins", 0
c_fontcmd:  db "fonts", 0
t_yes:      db 9, "yes", 0
t_no:       db 9, "no", 0
t_tab:      db 9, 0
t_eol:      db 10, 0
c_fonts:    db "--fonts", 0
c_addins:   db "--addins", 0
s_default:  db "Noto Sans (built in)", 0
s_nofont:   db "This document's font is not on this computer: showing Noto Sans", 0
s_noembed:  db "This font may not be embedded: the PDF uses Noto Sans", 0
paper_px:   dd 974, 1001           ; width: A4, Letter
tall_px:    dd 1378, 1296
edge_px:    dd 118, 59, 177        ; 72, 36 and 108 points
s_a4:       db "Paper: A4", 0
s_letter:   db "Paper: Letter", 0
s_normal:   db "Margins: normal (72 pt)", 0
s_narrow:   db "Margins: narrow (36 pt)", 0
s_wide:     db "Margins: wide (108 pt)", 0
s_exported: db "Exported to PDF", 0
; Ctrl+letter behind each CMD_* in order
command_keys: db "SPZYXCVFHTEBIUGKNOSLMRJ"
s_words:    db " words", 0
s_page:     db "Page ", 0
s_of:       db " of ", 0
spacing_pct: dd 100, 115, 150, 200
zoom_steps:  dd 75, 100, 125, 150, 200
s_bullet:    db 0xE2, 0x80, 0xA2, 0
s_untitled: db "Untitled", 0
s_apptitle: db " - semfice word", 0
; size code -> pixels; code 0 is the default 18 so plain text needs no style
size_px:    db 18, 24, 32, 44, 18, 18, 12, 14
size_up:    db 1, 2, 3, 3, 0, 0, 7, 0
size_down:  db 7, 0, 1, 2, 0, 0, 6, 6
face_bold:   db "assets/fonts/NotoSans-Bold.ttf", 0
face_italic: db "assets/fonts/NotoSans-Italic.ttf", 0
face_both:   db "assets/fonts/NotoSans-BoldItalic.ttf", 0
face_serif:  db "assets/fonts/NotoSerif-Regular.ttf", 0
face_serifb: db "assets/fonts/NotoSerif-Bold.ttf", 0
face_serifi: db "assets/fonts/NotoSerif-Italic.ttf", 0
face_serifz: db "assets/fonts/NotoSerif-BoldItalic.ttf", 0
ext_adoc:   db ".docf", 0              ; the native document: kept formatting
ext_adoc_old: db ".adoc", 0          ; what versions before 0.62 called it
ext_bmp:    db ".bmp", 0              ; selects the picture filter of the OS dialog
s_nopicture: db "Not a picture that can be inserted (BMP 24 or 32 bit, PNG or JPEG)", 0
magic_doc:  db "SFDOC1", 0, 0
s_plain:    db "Saved as plain text: formatting is kept only in .docf files", 0
s_pdffail:  db "Could not export the PDF", 0
e_open:     db "word: cannot read that file (missing, unreadable or not UTF-8)", 10, 0
e_write:    db "word: cannot write the file", 10, 0
e_usage:    db "usage: word read FILE | edit FILE FIND REPLACE | export FILE OUT.pdf", 10, 0
e_nomatch:  db "word: text not found", 10, 0
; status bar texts: length byte, then text
s_saved:    db "Saved", 0
s_failed:   db "Could not save the file", 0
s_noname:   db "The document has no name yet", 0
; keys injected by --keytest (Telex): "tieengs Vieetj" Enter "xy" Backspace
align 4
test_keys:  dd 't','i','e','e','n','g','s',' ','V','i','e','e','t','j', K_ENTER, 'x','y', K_BACK
%define TEST_COUNT 18

section .bss
alignb 16
img_tab:    resb MAX_IMAGES * IM_SIZE
img_new:    resb MAX_IMAGES * IM_SIZE     ; the ones of a file being opened
img_count:  resd 1
img_new_n:  resd 1
picking:    resd 1                ; the open dialog is choosing a picture
doc:        resq 1
cursor:     resq 1
filename:   resq 1
text:       resq 1                ; flat copy of the document for layout
text_cap:   resq 1
text_len:   resq 1
lines:      resq 1                ; {u32 start, u32 end} per visual line
line_cap:   resq 1
line_count: resq 1
cmds:       resq 1
top_line:   resq 1
view_w:     resd 1
view_h:     resd 1
message:    resq 1
dirty:      resd 1
warned:     resd 1
crlf:       resd 1
ime:        resd 1
nkeys:      resd 1
syl_start:  resq 1
syl_len:    resq 1
keys:       resb MAX_KEYS
composed:   resb MAX_KEYS * 4 + 8
alignb 8
anchor:     resq 1                ; other end of the selection, -1 if none
history:    resq 1
last_kind:  resd 1
scrolled:   resd 1                ; wheel used: do not follow the cursor
dragging:   resd 1
recent_path: resb 4200            ; the file to open from the recent list
orig_path:  resb 4200             ; the name a recovered document had
autosave_ticks: resd 1
rec_active: resd 1                ; a copy of the document has been written and may be out of date
url_buf:    resb 1024             ; the address being opened
has_window: resd 1
alignb 8
local_clip: resq 1                ; stands in for the clipboard without a window
local_len:  resq 1
bar:        resd 1
alignb 4
query_len:  resd 1
repl_len:   resd 1
head_len:   resd 1                ; the text over every page, and under it
foot_len:   resd 1
pend_head_len: resd 1             ; read from a file, not yet the document's
pend_foot_len: resd 1
head_text:  resb FIELD_MAX + MAX_KEYS * 4 + 8
foot_text:  resb FIELD_MAX + MAX_KEYS * 4 + 8
pend_head:  resb FIELD_MAX + 8
pend_foot:  resb FIELD_MAX + 8
query:      resb FIELD_MAX + MAX_KEYS * 4 + 8
repl:       resb FIELD_MAX + MAX_KEYS * 4 + 8
alignb 8
face_files: resq 16               ; {file, length} per face, for the PDF
pdf_name:   resb 4200
mouse_x:    resd 1
mouse_y:    resd 1
hover:      resd 1
typing:     resd 1                ; style for new text, -1 to inherit
pending:    resd 1                ; ACT_*
quitting:   resd 1
caret_off:  resd 1                ; blink phase: 1 while hidden
caret_rect: resd 4                ; where it was last drawn
blinking:   resd 1                ; this repaint is only the caret
seen_on:    resd 1
seen_off:   resd 1
offscreen:  resd 1
canvas:     resb 24               ; surface used instead of a window
wrap_w:     resd 1
page_view:  resd 1                 ; show the document as pages
theme_now:  resd 1                 ; the theme while the pages are drawn light
zoom_drag:  resd 1
ruler_drag: resd 1                 ; 1 the left margin, 2 the right one
page_buf:   resb 64
left_x:     resd 1                 ; where the text starts on screen
page_h:     resd 1
page_m:     resd 1
page_setup: resd 1
page_numbers: resd 1               ; 1: each page shows its number at the foot
plain_find: resd 1                 ; the find bar ignores accents
addin_n:    resd 1                 ; commands the add-ins registered
addins_tried: resd 1
alignb 8
host_api:   resb HOST_BYTES
addin_runs: resq 8
addin_names: resb 8 * 48
font_menu:  resd 1                 ; the list of families is showing
menu_top:   resd 1                 ; its first row
menu_rows:  resd 1
alignb 8
sys_data:   resq 4                 ; files of the document's own family
noto_files: resq 8                 ; the built-in four, to go back to
doc_font:   resb 64                ; its name, "" for Noto Sans
zoom_index: resd 1                ; step relative to 100%
marker:     resb 32
bar_drag:   resd 1                ; dragging the scrollbar
alignb 8
click_time: resq 1
click_pos:  resq 1
count_buf:  resb 48
alignb 8
doc_buffer: resq 1                ; file contents the piece table borrows
name_buf:   resb FILE_MAX
title_now:  resb 512
title_new:  resb 512
native:     resd 1                ; the document is an .adoc file
alignb 8
styles:     resq 1                ; one dword per byte of `text`
breaks:     resq 1                ; where a line may start (UAX #14)
cache:      resq 1                ; paragraph line cache
cache_used: resd 1
cache_width: resd 1
cache_zoom: resd 1
wrapped_last: resd 1              ; paragraphs wrapped by the last layout

section .text

; str_eq(rdi, rsi) -> eax=1 when equal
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

; cstr_len(rdi) -> rax
LEAF cstr_len
  xor eax, eax
.loop:
  cmp byte [rdi + rax], 0
  je .done
  inc rax
  jmp .loop
.done:
  ret

; sync_text(): copy the document into `text`
PROC sync_text
  mov rdi, [doc]
  call pt_length
  mov rbx, rax
  cmp rax, [text_cap]
  jb .fits
  lea r12, [rax * 2 + 4096]
  mov rdi, [text]
  mov rsi, r12
  call heap_realloc
  test rax, rax
  jz .oom
  mov [text], rax
  mov rdi, [styles]
  lea rsi, [r12 * 4]
  call heap_realloc
  test rax, rax
  jz .oom
  mov [styles], rax
  mov rdi, [breaks]
  lea rsi, [r12 + 1]
  call heap_realloc
  test rax, rax
  jz .oom
  mov [breaks], rax
  mov [text_cap], r12
.fits:
  mov rdi, [doc]
  xor esi, esi
  mov rdx, [text]
  mov rcx, rbx
  call pt_read
  mov rdi, [doc]
  mov rsi, [styles]
  call pt_read_styles
  mov [text_len], rbx
  EPILOG
.oom:
  ud2
ENDPROC sync_text

; zoom() -> eax=percent
LEAF zoom
  mov eax, [zoom_index]
  inc eax                         ; index 1 is 100%
  lea rcx, [zoom_steps]
  mov eax, [rcx + rax * 4]
  ret

; scale(eax=pixels) -> eax=pixels at the current zoom; clobbers rcx, rdx
LEAF scale
  mov edx, [zoom_index]
  inc edx
  lea rcx, [zoom_steps]
  imul eax, [rcx + rdx * 4]
  xor edx, edx
  mov ecx, 100
  div ecx
  ret

; img_free(rdi=table, esi=count): release what a table holds
PROC img_free
  mov r12, rdi
  mov r13d, esi
  xor r14d, r14d
.one:
  cmp r14d, r13d
  jae .done
  mov eax, r14d
  shl eax, 5
  mov rdi, [r12 + rax + IM_PIXELS]
  call heap_free
  mov eax, r14d
  shl eax, 5
  mov rdi, [r12 + rax + IM_DATA]
  call heap_free
  inc r14d
  jmp .one
.done:
  EPILOG
ENDPROC img_free

; img_add(rdi=table, rsi=count pointer, rdx=file, rcx=length) -> eax=its number
; (1 based) or 0 when it is not a picture we can show or the table is full
PROC img_add
  mov r12, rdi
  mov r13, rsi
  mov r14, rdx
  mov r15, rcx
  cmp dword [r13], MAX_IMAGES
  jae .no
  mov rdi, rdx
  mov rsi, rcx
  call picture_decode
  test rax, rax
  jz .no
  mov ebx, [r13]
  shl ebx, 5
  add rbx, r12
  mov [rbx + IM_PIXELS], rax
  mov [rbx + IM_W], edx
  mov [rbx + IM_H], ecx
  mov rdi, r15
  call heap_alloc
  test rax, rax
  jz .drop
  mov [rbx + IM_DATA], rax
  mov [rbx + IM_LEN], r15
  mov rdi, rax
  mov rsi, r14
  mov rcx, r15
  rep movsb
  inc dword [r13]
  mov eax, [r13]
  EPILOG
.drop:
  mov rdi, [rbx + IM_PIXELS]
  call heap_free
.no:
  xor eax, eax
  EPILOG
ENDPROC img_add

; img_of(edi=start, esi=end) -> rax=the picture of a line that is just one
; U+FFFC with a picture number, else 0 (the text is synced)
LEAF img_of
  lea eax, [rdi + 3]
  cmp eax, esi
  jne .none
  mov rcx, [text]
  cmp byte [rcx + rdi], 0xEF
  jne .none
  cmp byte [rcx + rdi + 1], 0xBF
  jne .none
  cmp byte [rcx + rdi + 2], 0xBC
  jne .none
  mov rcx, [styles]
  mov eax, [rcx + rdi * 4]
  shr eax, IMAGE_SHIFT
  jz .none
  cmp eax, [img_count]
  ja .none
  dec eax
  shl eax, 5
  lea rcx, [img_tab]
  lea rax, [rcx + rax]
  ret
.none:
  xor eax, eax
  ret

; img_size(rdi=picture) -> eax=width, edx=height on screen: its own size at
; this zoom, cut to the text width and to a page
PROC img_size
  mov rbx, rdi
  mov eax, [rbx + IM_W]
  call scale
  mov r12d, eax
  mov eax, [rbx + IM_H]
  call scale
  mov r13d, eax
  mov ecx, [wrap_w]
  cmp r12d, ecx
  jle .fits
  imul r13d, ecx                  ; keep the proportions
  mov eax, r13d
  xor edx, edx
  div r12d
  mov r13d, eax
  mov r12d, ecx
.fits:
  cmp dword [page_view], 0
  je .minimum
  mov ecx, [page_h]
  mov eax, [page_m]
  add eax, eax
  sub ecx, eax
  cmp r13d, ecx
  jle .minimum
  imul r12d, ecx
  mov eax, r12d
  xor edx, edx
  div r13d
  mov r12d, eax
  mov r13d, ecx
.minimum:
  mov eax, 1
  cmp r12d, eax
  cmovl r12d, eax
  cmp r13d, eax
  cmovl r13d, eax
  mov eax, r12d
  mov edx, r13d
  EPILOG
ENDPROC img_size

; line_height(rdi=start, rsi=end) -> eax=pixels
PROC line_height
  mov r12, rdi
  mov r13, rsi
  call img_of
  test rax, rax
  jz .text
  mov rdi, rax
  call img_size
  lea eax, [rdx + IMAGE_BAR * 2]
  EPILOG
.text:
  mov rdi, r12
  mov rsi, r13
  mov r10, rdi
  lea r8, [size_px]
  mov r9, [styles]
  mov eax, FONT_PX
  cmp rdi, [text_len]
  jae .scale
  xor eax, eax
.next:                             ; at least the character at start
  mov ecx, [r9 + rdi * 4]
  shr ecx, 3
  and ecx, 7
  movzx ecx, byte [r8 + rcx]
  cmp ecx, eax
  cmova eax, ecx
  inc rdi
  cmp rdi, rsi
  jb .next
.scale:
  imul eax, eax, 13                ; 18 px -> 26 px of line
  xor edx, edx
  mov ecx, 9
  div ecx
  cmp r10, [text_len]
  jae .zoomed
  mov edx, [r9 + r10 * 4]
  shr edx, 13
  and edx, 3
  lea rcx, [spacing_pct]
  imul eax, [rcx + rdx * 4]
  xor edx, edx
  mov ecx, 100
  div ecx
.zoomed:
  call scale
  EPILOG
ENDPROC line_height

; style_at(rdi=position) -> eax: of that byte, or of an empty last paragraph
PROC style_at
  cmp rdi, [text_len]
  jae .tail
  mov rax, [styles]
  mov eax, [rax + rdi * 4]
  EPILOG
.tail:
  mov rax, [cursor]
  cmp rax, [text_len]
  jne .last
  call current_style
  EPILOG
.last:
  xor eax, eax
  mov rcx, [text_len]
  test rcx, rcx
  jz .done
  mov rax, [styles]
  mov eax, [rax + rcx * 4 - 4]
.done:
  EPILOG
ENDPROC style_at

; align_line(rdi=line record): fill indent, justification and text end
PROC align_line
  mov rbx, rdi
  xor eax, eax
  mov [rbx + 16], rax
  mov [rbx + 24], eax
  mov r12d, [rbx]                 ; start
  mov r13d, [rbx + 4]             ; end
  mov r14, [text]
  mov edi, r12d
  mov esi, r13d
  call img_of
  test rax, rax
  jnz .done                       ; a picture sits at the left edge
  mov rax, r12
.row_tab:                         ; a row of a table is not aligned
  cmp rax, r13
  jae .trim
  cmp byte [r14 + rax], 9
  je .done
  inc rax
  jmp .row_tab
.trim:                            ; trailing spaces do not count
  cmp r13, r12
  jbe .trimmed
  cmp byte [r14 + r13 - 1], ' '
  jne .trimmed
  dec r13
  jmp .trim
.trimmed:
  mov [rbx + 28], r13d
  mov rdi, r12
  call style_at
  mov r15d, eax
  test r15d, ST_LIST
  jz .no_list
  mov dword [rbx + 16], LIST_INDENT
.no_list:
  mov eax, r15d
  and eax, ST_INDENT
  shr eax, 15
  imul eax, eax, INDENT_STEP
  add [rbx + 16], eax
  shr r15d, 6
  and r15d, 3
  jz .done
  mov rdi, r12
  mov rsi, r13
  sub rsi, r12
  call width_of
  mov ecx, [wrap_w]
  sub ecx, [rbx + 16]
  sub ecx, eax
  jle .done                       ; ecx = free space
  cmp r15d, 2
  je .right
  cmp r15d, 3
  je .justify
  sar ecx, 1
.right:
  add [rbx + 16], ecx
  EPILOG
.justify:
  mov eax, [rbx + 4]              ; the last line of a paragraph stays ragged
  cmp rax, [text_len]
  jae .done
  cmp byte [r14 + rax], 10
  je .done
  xor r8d, r8d                    ; spaces
  mov rax, r12
.count:
  cmp rax, r13
  jae .counted
  cmp byte [r14 + rax], ' '
  jne .next
  inc r8d
.next:
  inc rax
  jmp .count
.counted:
  test r8d, r8d
  jz .done
  mov eax, ecx
  xor edx, edx
  div r8d
  mov [rbx + 20], eax
  mov [rbx + 24], edx
.done:
  EPILOG
ENDPROC align_line

; para_width(rdi=paragraph start) -> eax=room for its text
PROC para_width
  call style_at
  mov ecx, [wrap_w]
  test eax, ST_LIST
  jz .no_list
  sub ecx, LIST_INDENT
.no_list:
  and eax, ST_INDENT
  shr eax, 15
  imul eax, eax, INDENT_STEP
  sub ecx, eax
  mov eax, 32                     ; never squeezed away
  cmp ecx, eax
  cmovl ecx, eax
  mov eax, ecx
  EPILOG
ENDPROC para_width

; grow_lines(): room for one more line record
PROC grow_lines
  mov rax, [line_count]
  cmp rax, [line_cap]
  jb .done
  lea r14, [rax * 2 + 256]
  mov rdi, [lines]
  mov rsi, r14
  shl rsi, 5
  call heap_realloc
  test rax, rax
  jz .oom
  mov [lines], rax
  mov [line_cap], r14
.done:
  EPILOG
.oom:
  ud2
ENDPROC grow_lines

; place_top(ecx=where a line would start, edx=its height) -> ecx: moved to the
; next page when it does not fit on this one
LEAF place_top
  cmp dword [page_view], 0
  je .done
  mov r8d, edx                    ; height
  mov eax, [page_h]
  add eax, PAGE_GAP
  mov r9d, eax                    ; from one page to the next
  mov eax, ecx
  xor edx, edx
  div r9d
  imul eax, r9d                   ; top of this page
  mov r10d, eax
  add eax, [page_m]               ; its first line
  cmp ecx, eax
  jg .inside
  mov ecx, eax
  ret
.inside:
  lea eax, [rcx + r8]
  mov edx, r10d
  add edx, [page_h]
  sub edx, [page_m]
  cmp eax, edx
  jle .done
  lea ecx, [r10 + r9]
  add ecx, [page_m]
.done:
  ret

; break_top(rbx=line record after another, esi=its first byte,
; ecx=where it would go) -> ecx: a line starting with a form feed goes to the
; page after the previous line's; clobbers rax, rdx
LEAF break_top
  cmp dword [page_view], 0
  je .done
  mov eax, esi
  cmp rax, [text_len]
  jae .done
  add rax, [text]
  cmp byte [rax], 12
  jne .done
  mov eax, [rbx - 24]             ; top of the line before
  xor edx, edx
  mov ecx, [page_h]
  add ecx, PAGE_GAP
  div ecx
  inc eax
  imul eax, ecx
  mov ecx, eax                    ; place_top adds the margin
.done:
  ret

; view_origin() -> ecx=document y at the top of the view
LEAF view_origin
  mov rax, [top_line]
  xor ecx, ecx
  cmp dword [page_view], 0
  je .line
  test rax, rax
  jz .done                        ; show the top margin of the first page
.line:
  LINE_PTR rcx, rax
  mov ecx, [rcx + 8]
.done:
  ret

; add_line(rdi=start, rsi=end)
PROC add_line
  mov r12, rdi
  mov r13, rsi
  call grow_lines
  mov rdi, r12
  mov rsi, r13
  call line_height
  mov r15d, eax
  mov rax, [line_count]
  LINE_PTR rbx, rax
  xor ecx, ecx
  test rax, rax
  jz .first
  mov ecx, [rbx - 24]              ; previous top
  add ecx, [rbx - 20]              ; + previous height
  mov esi, r12d
  call break_top
.first:
  mov edx, r15d
  call place_top
  mov [rbx], r12d
  mov [rbx + 4], r13d
  mov [rbx + 8], ecx
  mov [rbx + 12], r15d
  inc qword [line_count]
  mov rdi, rbx
  call align_line
  EPILOG
ENDPROC add_line

; char_at(rdi=pos) -> eax=codepoint, rdx=bytes
PROC char_at
  mov rsi, [text]
  add rsi, [text_len]
  add rdi, [text]
  call utf8_next
  EPILOG
ENDPROC char_at

; font_param(edi=style) -> eax=size argument for the text renderer
LEAF font_param
  mov eax, edi
  shr eax, 3
  and eax, 7
  lea rcx, [size_px]
  movzx eax, byte [rcx + rax]
  call scale
  mov ecx, 8                      ; the document's family ...
  test edi, ST_SERIF
  jz .family
  mov ecx, 4                      ; ... unless it asks for serif
.family:
  and edi, ST_BOLD | ST_ITALIC
  or edi, ecx
  shl edi, 16
  or eax, edi
  ret

; run_end(rdi=pos, rsi=limit) -> rax=end of the run of equal style at pos
LEAF run_end
  mov r8, [styles]
  mov ecx, [r8 + rdi * 4]
  mov rax, rdi
.next:
  inc rax
  cmp rax, rsi
  jae .done
  cmp [r8 + rax * 4], ecx
  je .next
.done:
  ret

; draw_run_end(rdi=start, rsi=end) -> rax: like run_end, but a tab (the border
; between two cells of a table) is a run of its own
LEAF draw_run_end
  mov r8, [styles]
  mov ecx, [r8 + rdi * 4]
  mov rax, rdi
  mov r9, [text]
  cmp rdi, rsi
  jae .next
  cmp byte [r9 + rdi], 9
  jne .next
  inc rax
  ret
.next:
  inc rax
  cmp rax, rsi
  jae .done
  cmp byte [r9 + rax], 9
  je .done
  cmp [r8 + rax * 4], ecx
  je .next
.done:
  ret

; width_of(rdi=pos, rsi=bytes) -> eax=pixels, each run in its own style
PROC width_of
  mov r12, rdi
  lea r13, [rdi + rsi]
  xor r14d, r14d
.run:
  cmp r12, r13
  jae .done
  mov rdi, r12
  mov rsi, r13
  call run_end
  mov r15, rax
  mov rax, [styles]
  mov edi, [rax + r12 * 4]
  call font_param
  mov edx, eax
  mov rdi, [text]
  add rdi, r12
  mov rsi, r15
  sub rsi, r12
  call text_measure
  add r14d, eax
  mov r12, r15
  jmp .run
.done:
  mov eax, r14d
  EPILOG
ENDPROC width_of

; ---- paragraph line cache
; Wrapping is the expensive part, so the lines of each paragraph are kept,
; keyed by a hash of its bytes and styles. A keystroke only re-wraps the
; paragraph that changed; undo, paste and replace need no bookkeeping.
%define C_HASH   0
%define C_LEN    8
%define C_COUNT  12
%define C_LINES  16               ; heap copy of the records, relative
%define C_SIZE   24
%define C_SLOTS  32768            ; power of two
%define C_MAX    24000

; lines_forget(): forget everything (page width or zoom changed)
PROC lines_forget
  xor ebx, ebx
  mov r12, [cache]
  test r12, r12
  jz .done
.slot:
  imul rax, rbx, C_SIZE
  mov rdi, [r12 + rax + C_LINES]
  call heap_free
  imul rax, rbx, C_SIZE
  xor ecx, ecx
  mov [r12 + rax + C_HASH], rcx
  mov [r12 + rax + C_LINES], rcx
  inc ebx
  cmp ebx, C_SLOTS
  jb .slot
.done:
  mov dword [cache_used], 0
  EPILOG
ENDPROC lines_forget

; para_hash(rdi=start, rsi=end) -> rax, never 0. The style of the newline
; counts too: it sets the height and alignment of an empty paragraph.
; Four characters a step in three independent lanes (their styles two by two,
; then their bytes), so the multiplications overlap.
LEAF para_hash
  mov rax, 0xCBF29CE484222325
  mov r8, 0x100000001B3
  mov r9, [text]
  mov r10, [styles]
  mov rdx, 0x9E3779B97F4A7C15
  mov r11, 0xD6E8FEB86659FD93
.four:
  lea rcx, [rdi + 4]
  cmp rcx, rsi
  ja .join
  xor rax, [r10 + rdi * 4]
  xor rdx, [r10 + rdi * 4 + 8]
  mov ecx, [r9 + rdi]
  xor r11, rcx
  imul rax, r8
  imul rdx, r8
  imul r11, r8
  add rdi, 4
  jmp .four
.join:
  rol rdx, 21
  xor rax, rdx
  imul rax, r8
  rol r11, 42
  xor rax, r11
  imul rax, r8
.byte:
  cmp rdi, rsi
  jae .tail
  mov ecx, [r10 + rdi * 4]
  shl ecx, 8
  movzx edx, byte [r9 + rdi]
  or ecx, edx
  xor rax, rcx
  imul rax, r8
  inc rdi
  jmp .byte
.tail:
  cmp rsi, [text_len]
  jae .done
  mov ecx, [r10 + rsi * 4]
  bts rcx, 40
  xor rax, rcx
  imul rax, r8
.done:
  or rax, 1
  ret

; cache_find(rdi=hash, esi=length) -> rax=slot holding it, or the empty slot
; where it belongs
LEAF cache_find
  mov rax, rdi
  shr rax, 40
  and eax, C_SLOTS - 1
.probe:
  imul rcx, rax, C_SIZE
  add rcx, [cache]
  cmp qword [rcx + C_HASH], 0
  je .done
  cmp [rcx + C_HASH], rdi
  jne .next
  cmp [rcx + C_LEN], esi
  je .done
.next:
  inc eax
  and eax, C_SLOTS - 1
  jmp .probe
.done:
  mov rax, rcx
  ret

; reuse_lines(rdi=cache slot, rsi=paragraph start): append them, moved
PROC reuse_lines
  mov r12, rdi
  mov r13, rsi
  mov r14, [r12 + C_LINES]
  mov r15d, [r12 + C_COUNT]
.line:
  test r15d, r15d
  jz .done
  call grow_lines
  mov rax, [line_count]
  LINE_PTR rbx, rax
  movups xmm0, [r14]
  movups xmm1, [r14 + 16]
  movups [rbx], xmm0
  movups [rbx + 16], xmm1
  add [rbx], r13d                 ; start
  add [rbx + 4], r13d             ; end
  add [rbx + 28], r13d            ; end without trailing spaces
  xor ecx, ecx
  test rax, rax
  jz .top
  mov ecx, [rbx - 24]
  add ecx, [rbx - 20]
  mov esi, [rbx]
  call break_top
.top:
  mov edx, [rbx + 12]
  call place_top
  mov [rbx + 8], ecx
  inc qword [line_count]
  add r14, 32
  dec r15d
  jmp .line
.done:
  EPILOG
ENDPROC reuse_lines

; keep_lines(rdi=slot, rsi=hash, edx=paragraph length, rcx=first line,
;            r8=paragraph start)
PROC keep_lines
  mov r12, rdi
  mov [r12 + C_LEN], edx
  mov r13, rcx                    ; first line
  mov r14, r8
  mov r15, rsi
  mov rbx, [line_count]
  sub rbx, r13                    ; lines of this paragraph
  mov rdi, rbx
  shl rdi, 5
  call heap_alloc
  test rax, rax
  jz .done                        ; not cached, still laid out
  mov [r12 + C_LINES], rax
  mov [r12 + C_COUNT], ebx
  mov [r12 + C_HASH], r15
  inc dword [cache_used]
  mov rdi, rax
  mov rax, r13
  LINE_PTR rsi, rax
  mov rcx, rbx
  shl rcx, 2                      ; qwords
  rep movsq
  mov rdi, [r12 + C_LINES]
.rebase:
  sub [rdi], r14d
  sub [rdi + 4], r14d
  sub [rdi + 28], r14d
  add rdi, 32
  dec rbx
  jnz .rebase
.done:
  EPILOG
ENDPROC keep_lines

; wrap_paragraph(rdi=start, rsi=end): break it into lines
PROC wrap_paragraph, 32
  mov rax, rdi
  mov r8, [text]
.row_scan:                        ; a row of a table is one line, never wrapped
  cmp rax, rsi
  jae .not_row
  cmp byte [r8 + rax], 9
  je .a_row
  inc rax
  jmp .row_scan
.a_row:
  call add_line
  EPILOG
.not_row:
  mov r13, rdi                    ; line start
  mov r12, rdi                    ; position
  mov [LOC + 8], rsi              ; paragraph end
  mov dword [LOC + 16], 0         ; 1 once a picture has a line
  mov rax, rdi
  mov rsi, [LOC + 8]
  sub rsi, rax
  mov rdi, [text]
  add rdi, rax
  mov rdx, [breaks]
  add rdx, rax
  call linebreak
  mov rdi, r13
  call para_width
  mov [LOC], eax                  ; wrap width
  xor r14d, r14d                  ; x
  xor r15d, r15d                  ; last break opportunity
.next:
  cmp r12, [LOC + 8]
  jae .end
  mov rdi, r12
  call char_at
  mov ebx, eax
  cmp ebx, 0xFFFC                 ; a picture: alone on its line
  jne .not_object
  mov rax, [styles]
  mov eax, [rax + r12 * 4]
  cmp eax, ST_FORMAT
  jbe .not_object                 ; (no picture number: an empty mark)
  cmp r12, r13
  jbe .object_line
  mov rdi, r13                    ; what came before it
  mov rsi, r12
  call add_line
.object_line:
  mov rdi, r12
  lea rsi, [r12 + 3]
  call add_line
  add r12, 3
  mov r13, r12
  xor r14d, r14d
  xor r15d, r15d
  mov dword [LOC + 16], 1
  jmp .next
.not_object:
  cmp r12, r13
  jbe .no_opportunity
  mov rax, [breaks]
  cmp byte [rax + r12], 0
  je .no_opportunity
  mov r15, r12                    ; a line may start here
.no_opportunity:
  mov rdi, r12
  call next_pos
  sub rax, r12
  mov [LOC + 4], eax              ; bytes of this cluster
  mov rdi, r12
  mov rsi, rax
  call width_of
  lea ecx, [r14 + rax]
  cmp ecx, [LOC]
  jle .fits
  cmp ebx, ' '
  je .fits                        ; spaces may hang past the margin
  cmp r12, r13
  je .fits                        ; one glyph wider than the page
  cmp r15, r13
  jbe .hard
  mov r12, r15                    ; wrap at the last opportunity
.hard:
  mov rdi, r13
  mov rsi, r12
  call add_line
  mov r13, r12
  xor r14d, r14d
  xor r15d, r15d
  jmp .next
.fits:
  mov r14d, ecx
  mov eax, [LOC + 4]
  add r12, rax
  jmp .next
.end:
  cmp r13, [LOC + 8]
  jb .last_line
  cmp dword [LOC + 16], 0
  jne .done                       ; it ended with a picture: that was the line
.last_line:
  mov rdi, r13
  mov rsi, [LOC + 8]
  call add_line
.done:
  EPILOG
ENDPROC wrap_paragraph

; layout(): lines of the whole document, re-wrapping only changed paragraphs
PROC layout, 32
  call sync_text
  mov qword [line_count], 0
  mov dword [left_x], MARGIN
  mov eax, [view_w]
  sub eax, MARGIN * 2
  mov ecx, 32
  cmp eax, ecx
  cmovl eax, ecx
  mov [wrap_w], eax
  cmp dword [page_view], 0
  je .width_set
  mov eax, [page_setup]
  shr eax, 1
  lea rcx, [edge_px]
  mov eax, [rcx + rax * 4]
  call scale
  mov [page_m], eax
  mov eax, [page_setup]
  and eax, 1
  lea rcx, [tall_px]
  mov eax, [rcx + rax * 4]
  call scale
  mov [page_h], eax
  mov eax, [page_setup]
  mov ecx, eax
  and ecx, 1
  lea rdx, [paper_px]
  mov ecx, [rdx + rcx * 4]
  shr eax, 1
  lea rdx, [edge_px]
  mov eax, [rdx + rax * 4]
  add eax, eax
  sub ecx, eax                    ; text width
  mov eax, ecx
  call scale
  cmp eax, [wrap_w]               ; a narrow window wraps earlier
  jae .width_set
  mov [wrap_w], eax
  mov ecx, [view_w]
  sub ecx, eax
  sar ecx, 1
  mov [left_x], ecx
.width_set:
  cmp qword [cache], 0
  jne .have_cache
  mov edi, C_SLOTS * C_SIZE
  call heap_alloc
  test rax, rax
  jz .oom
  mov [cache], rax
  mov rdi, rax
  mov ecx, C_SLOTS * C_SIZE / 8
  xor eax, eax
  rep stosq
.have_cache:
  mov eax, [wrap_w]
  cmp eax, [cache_width]
  jne .invalidate
  mov eax, [zoom_index]
  cmp eax, [cache_zoom]
  jne .invalidate
  cmp dword [cache_used], C_MAX
  jb .valid
.invalidate:
  call lines_forget
  mov eax, [wrap_w]
  mov [cache_width], eax
  mov eax, [zoom_index]
  mov [cache_zoom], eax
.valid:
  mov dword [wrapped_last], 0
  xor r12d, r12d                  ; paragraph start
.paragraph:
  mov r13, r12                    ; paragraph end
  mov rax, [text]
.find:
  cmp r13, [text_len]
  jae .found
  cmp byte [rax + r13], 10
  je .found
  inc r13
  jmp .find
.found:
  cmp r12, [text_len]
  jb .cached
  ; an empty last paragraph follows the typing style: never cached
  mov rdi, r12
  mov rsi, r12
  call add_line
  EPILOG
.cached:
  mov rdi, r12
  mov rsi, r13
  call para_hash
  mov r14, rax                    ; hash
  mov rdi, rax
  mov rsi, r13
  sub rsi, r12
  call cache_find
  mov r15, rax                    ; slot
  cmp qword [r15 + C_HASH], 0
  je .miss
  mov rdi, r15
  mov rsi, r12
  call reuse_lines
  jmp .next_paragraph
.miss:
  mov rax, [line_count]
  mov [LOC], rax                  ; first line of this paragraph
  mov rdi, r12
  mov rsi, r13
  call wrap_paragraph
  inc dword [wrapped_last]
  mov rdi, r15
  mov rsi, r14
  mov rdx, r13
  sub rdx, r12
  mov rcx, [LOC]
  mov r8, r12
  call keep_lines
.next_paragraph:
  cmp r13, [text_len]
  jae .done
  lea r12, [r13 + 1]
  jmp .paragraph
.done:
  EPILOG
.oom:
  ud2
ENDPROC layout

; cursor_line() -> rax=index of the visual line holding the cursor
LEAF cursor_line
  mov rcx, [lines]
  mov rax, [line_count]
  mov rdx, [cursor]
.back:
  dec rax
  jz .done
  mov r9, rax
  shl r9, 5
  mov r8d, [rcx + r9]
  cmp r8, rdx
  ja .back
.done:
  ret

; prev_pos(rdi=pos) -> rax=start of the previous cluster (text is synced)
PROC prev_pos
  mov rdx, rdi
  mov rdi, [text]
  mov rsi, [text_len]
  call grapheme_prev
  EPILOG
ENDPROC prev_pos

; next_pos(rdi=pos) -> rax=end of the cluster at pos
PROC next_pos
  mov rdx, rdi
  mov rdi, [text]
  mov rsi, [text_len]
  call grapheme_next
  EPILOG
ENDPROC next_pos

; current_style() -> eax: the style new text gets
PROC current_style
  mov eax, [typing]
  cmp eax, -1
  jne .done
  mov rsi, [cursor]
  test rsi, rsi
  jz .first
  dec rsi
.first:
  mov rdi, [doc]
  call pt_style_at
  cmp eax, -1
  jne .masked
  xor eax, eax
.masked:
  and eax, ST_FORMAT
.done:
  EPILOG
ENDPROC current_style

; insert_bytes(rdi=data, rsi=length): at the cursor
PROC insert_bytes, 16
  mov r12, rdi
  mov r13, rsi
  call nfc_normalize              ; everything enters in form C
  mov [LOC], rax                  ; a new copy, or 0
  test rax, rax
  jz .normal
  mov r12, rax
  mov r13, rdx
.normal:
  call current_style
  mov r8d, eax
  mov rdi, [doc]
  mov rsi, [cursor]
  mov rdx, r12
  mov rcx, r13
  call pt_insert
  test eax, eax
  jz .done
  add [cursor], r13
  mov dword [dirty], 1
.done:
  mov rdi, [LOC]
  call heap_free
  EPILOG
ENDPROC insert_bytes

; join_mark(edi=combining mark just typed) -> eax=1 if it merged with the
; character before the cursor (a keyboard that types tones separately)
PROC join_mark, 192
  mov r12d, edi
  cmp qword [cursor], 0
  je .no
  call sync_text                  ; prev_pos reads the copy of the document
  mov rdi, [cursor]
  call prev_pos
  mov r13, rax                    ; start of the character before
  mov r14, [cursor]
  sub r14, rax                    ; its bytes
  cmp r14, 48
  ja .no
  mov rdi, [doc]
  mov rsi, r13
  lea rdx, [LOC]
  mov rcx, r14
  call pt_read
  mov edi, r12d
  lea rsi, [LOC + r14]
  call utf8_encode
  lea r15, [r14 + rax]            ; bytes with the mark
  lea rdi, [LOC]
  mov rsi, r15
  lea rdx, [LOC + 96]
  mov ecx, 80
  call nfc_into
  cmp rax, r15
  jae .no                         ; nothing composed
  mov rbx, rax
  mov rdi, r13
  mov rsi, [cursor]
  call delete_range
  mov [cursor], r13
  lea rdi, [LOC + 96]
  mov rsi, rbx
  call insert_bytes
  mov eax, 1
  EPILOG
.no:
  xor eax, eax
  EPILOG
ENDPROC join_mark

; delete_range(rdi=from, rsi=to)
PROC delete_range
  mov r12, rdi
  mov rdx, rsi
  sub rdx, rdi
  jbe .done
  mov rdi, [doc]
  mov rsi, r12
  call pt_delete
  mov [cursor], r12
  mov dword [dirty], 1
.done:
  EPILOG
ENDPROC delete_range

; checkpoint(edi=kind): record an undo step unless it continues the last one
PROC checkpoint
  cmp edi, KIND_OTHER
  je .record
  cmp edi, [last_kind]
  je .done
.record:
  mov [last_kind], edi
  mov rdi, [history]
  mov rsi, [doc]
  mov rdx, [cursor]
  call hist_checkpoint
.done:
  EPILOG
ENDPROC checkpoint

; selection() -> rax=start, rdx=end (equal when nothing is selected)
LEAF selection
  mov rax, [cursor]
  mov rdx, rax
  mov rcx, [anchor]
  cmp rcx, -1
  je .done
  cmp rcx, rax
  cmovb rax, rcx
  cmova rdx, rcx
.done:
  ret

; delete_selection() -> eax=1 if something was removed (as its own undo step)
PROC delete_selection
  call selection
  mov qword [anchor], -1
  cmp rax, rdx
  je .none
  mov r12, rax
  mov r13, rdx
  mov edi, KIND_OTHER
  call checkpoint
  mov dword [nkeys], 0
  mov rdi, r12
  mov rsi, r13
  call delete_range
  mov eax, 1
  EPILOG
.none:
  xor eax, eax
  EPILOG
ENDPROC delete_selection

; copy_selection() -> eax=1 if something was copied
PROC copy_selection
  call selection
  mov r12, rax
  mov r13, rdx
  sub r13, rax
  jz .none
  mov rdi, r13
  call heap_alloc
  test rax, rax
  jz .none
  mov r14, rax
  mov rdi, [doc]
  mov rsi, r12
  mov rdx, rax
  mov rcx, r13
  call pt_read
  cmp dword [has_window], 0
  je .local
  mov rdi, r14
  mov rsi, r13
  call clip_set
  mov r15d, eax
  mov rdi, r14
  call heap_free
  mov eax, r15d
  EPILOG
.local:
  mov rdi, [local_clip]
  call heap_free
  mov [local_clip], r14
  mov [local_len], r13
  mov eax, 1
  EPILOG
.none:
  xor eax, eax
  EPILOG
ENDPROC copy_selection

; paste(): clipboard text replaces the selection, as one undo step
PROC paste
  cmp dword [has_window], 0
  je .local
  call clip_get
  mov r12, rax                    ; owned here
  mov r13, rdx
  jmp .have
.local:
  mov r13, [local_len]
  test r13, r13
  jz .empty
  mov rdi, r13
  call heap_alloc
  test rax, rax
  jz .empty
  mov r12, rax
  mov rdi, rax
  mov rsi, [local_clip]
  mov rcx, r13
  rep movsb
.have:
  test r12, r12
  jz .empty
  mov rdi, r12
  mov rsi, r13
  call utf8_count
  cmp rax, -1
  je .bad
  xor ecx, ecx                    ; read
  xor edx, edx                    ; write: drop CR and NUL
.clean:
  cmp rcx, r13
  jae .cleaned
  mov al, [r12 + rcx]
  inc rcx
  test al, al
  jz .clean
  cmp al, 13
  je .clean
  mov [r12 + rdx], al
  inc rdx
  jmp .clean
.cleaned:
  mov r13, rdx
  test r13, r13
  jz .bad
  mov edi, KIND_OTHER
  call checkpoint                 ; selection and text in one step
  call selection
  mov qword [anchor], -1
  mov rdi, rax
  mov rsi, rdx
  call delete_range
  mov rdi, r12
  mov rsi, r13
  call insert_bytes
  mov rdi, r12
  call heap_free
  EPILOG
.bad:
  mov rdi, r12
  call heap_free
.empty:
  lea rax, [s_noclip]
  mov [message], rax
  EPILOG
ENDPROC paste

; field() -> rax=buffer of the active field, rdx=its length variable
LEAF field
  lea rax, [query]
  lea rdx, [query_len]
  cmp dword [bar], BAR_REPLACE
  je .replace
  cmp dword [bar], BAR_HEADER
  je .header
  cmp dword [bar], BAR_FOOTER
  jne .done
  lea rax, [foot_text]
  lea rdx, [foot_len]
  ret
.header:
  lea rax, [head_text]
  lea rdx, [head_len]
  ret
.replace:
  lea rax, [repl]
  lea rdx, [repl_len]
.done:
  ret

; open_bar(): Ctrl+F / Ctrl+H
LEAF open_bar
  mov dword [bar], BAR_FIND
  mov dword [nkeys], 0
  mov dword [query_len], 0
  ret

; bar_char(edi=codepoint): typing into the find bar, input method included
PROC bar_char, 16
  mov r12d, edi
  mov qword [message], 0
  cmp r12d, 9
  jne .not_tab
  mov dword [nkeys], 0
  mov eax, [bar]
  cmp eax, BAR_REPLACE
  ja .done                        ; a header or a footer has one field
  xor eax, BAR_FIND ^ BAR_REPLACE
  mov [bar], eax
  EPILOG
.not_tab:
  call field
  mov r13, rax                    ; buffer
  mov r14, rdx                    ; length variable
  cmp dword [r14], FIELD_MAX
  jae .done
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
  cmp dword [nkeys], MAX_KEYS
  jae .plain
  cmp dword [nkeys], 0
  jne .extend
  mov eax, [r14]
  mov [syl_start], rax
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
  mov ecx, eax                    ; composed bytes
  mov rdi, r13
  add rdi, [syl_start]
  lea rsi, [composed]
  rep movsb
  add rax, [syl_start]
  mov [r14], eax
  EPILOG
.plain:
  mov dword [nkeys], 0
  mov eax, [r14]
  lea rsi, [r13 + rax]
  mov edi, r12d
  call utf8_encode
  add [r14], eax
.done:
  EPILOG
ENDPROC bar_char

; find_from(rdi=start) -> rax=match start or -1, rdx=match end (text synced)
PROC find_from
  mov r8, rdi
  mov rdi, [text]
  mov rsi, [text_len]
  lea rdx, [query]
  mov ecx, [query_len]
  call text_find
  EPILOG
ENDPROC find_from

; find_next(): select the next match after the selection, wrapping around
PROC find_next
  mov dword [scrolled], 0
  mov dword [last_kind], KIND_OTHER
  call sync_text
  call selection
  mov rdi, rdx
  call find_from
  cmp rax, -1
  jne .select
  xor edi, edi
  call find_from
  cmp rax, -1
  jne .select
  lea rax, [s_notfound]
  mov [message], rax
  EPILOG
.select:
  mov [anchor], rax
  mov [cursor], rdx
  EPILOG
ENDPROC find_next

; replace_range(rdi=from, rsi=to): put the replacement there
PROC replace_range
  call delete_range
  mov [cursor], rdi
  EPILOG
ENDPROC replace_range

; replace_one(): replace the selected match, then move to the next one
PROC replace_one
  call sync_text
  call selection
  mov r12, rax
  mov r13, rdx
  cmp rax, rdx
  je .next
  mov rdi, rax
  call find_from
  cmp rax, r12
  jne .next
  cmp rdx, r13
  jne .next
  mov edi, KIND_OTHER
  call checkpoint
  mov qword [anchor], -1
  mov rdi, [doc]
  mov rsi, r12
  call pt_style_at
  mov [typing], eax
  mov rdi, r12
  mov rsi, r13
  call delete_range
  mov [cursor], r12
  lea rdi, [repl]
  mov esi, [repl_len]
  call insert_bytes
  mov dword [typing], -1
.next:
  call find_next
  EPILOG
ENDPROC replace_one

; replace_all(): every match, as a single undo step
PROC replace_all
  xor r12d, r12d                  ; search position
  xor r13d, r13d                  ; replaced anything?
.next:
  call sync_text
  mov rdi, r12
  call find_from
  cmp rax, -1
  je .done
  mov r14, rax
  mov r15, rdx
  test r13d, r13d
  jnz .edit
  mov edi, KIND_OTHER
  call checkpoint
  mov r13d, 1
  mov qword [anchor], -1
.edit:
  mov rdi, [doc]
  mov rsi, r14
  call pt_style_at
  mov [typing], eax
  mov rdi, r14
  mov rsi, r15
  call delete_range
  mov [cursor], r14
  lea rdi, [repl]
  mov esi, [repl_len]
  call insert_bytes
  mov dword [typing], -1
  mov r12, [cursor]               ; never search inside the replacement
  jmp .next
.done:
  test r13d, r13d
  jnz .out
  lea rax, [s_notfound]
  mov [message], rax
.out:
  mov dword [last_kind], KIND_OTHER
  mov dword [scrolled], 0
  EPILOG
ENDPROC replace_all

; bar_key(edi=key, esi=modifiers) -> eax=1 if the bar consumed it
PROC bar_key
  mov r12d, edi
  mov dword [nkeys], 0
  mov qword [message], 0
  test esi, MOD_CTRL
  jz .plain
  cmp r12d, 'A'
  je .all
  cmp r12d, 'F'
  je .reopen
  cmp r12d, 'H'
  je .reopen
  cmp r12d, 'D'
  jne .not_accents
  xor dword [plain_find], 1
  mov edi, [plain_find]
  call search_ignore_accents
  jmp .used
.not_accents:
  xor eax, eax                    ; Ctrl+S, Ctrl+Z ... still work
  EPILOG
.all:
  call replace_all
  jmp .used
.reopen:
  call open_bar
  jmp .used
.plain:
  cmp r12d, K_ESCAPE
  jne .not_escape
  cmp dword [bar], BAR_HEADER
  jb .close
  mov dword [dirty], 1
.close:
  mov dword [bar], BAR_CLOSED
  jmp .used
.accept_text:
  mov dword [dirty], 1
  mov dword [bar], BAR_CLOSED
  jmp .used
.not_escape:
  cmp r12d, K_ENTER
  jne .not_enter
  cmp dword [bar], BAR_HEADER
  jae .accept_text
  cmp dword [bar], BAR_REPLACE
  je .replace
  call find_next
  jmp .used
.replace:
  call replace_one
  jmp .used
.not_enter:
  cmp r12d, K_BACK
  jne .used                       ; other keys are ignored in the bar
  call field
  mov ecx, [rdx]
.back:
  test ecx, ecx
  jz .shorten
  dec ecx
  mov r8b, [rax + rcx]
  and r8b, 0xC0
  cmp r8b, 0x80
  je .back
.shorten:
  mov [rdx], ecx
.used:
  mov eax, 1
  EPILOG
ENDPROC bar_key

; pick(rdi=first of a run of zero terminated words, esi=which) -> rax
LEAF pick_word
  mov rax, rdi
  test esi, esi
  jz .done
.skip:
  inc rax
  cmp byte [rax - 1], 0
  jne .skip
  dec esi
  jnz .skip
.done:
  ret

%macro KEY 1
  lea rdi, [%1]
  call json_text
%endmacro
%macro FLAG 2                     ; key, style bit (style in r15d)
  KEY %1
  xor edi, edi
  test r15d, %2
  setnz dil
  call json_bool
%endmacro

; print_json(): the document as paragraphs of runs
PROC print_json, 48
  call sync_text
  KEY j_open
  lea rdi, [v_a4]
  mov esi, [page_setup]
  and esi, 1
  call pick_word
  mov rdi, rax
  call json_cstring
  KEY j_margins
  lea rdi, [v_normal]
  mov esi, [page_setup]
  shr esi, 1
  call pick_word
  mov rdi, rax
  call json_cstring
  KEY j_font
  cmp byte [doc_font], 0
  jne .named
  call json_null
  jmp .paragraphs
.named:
  lea rdi, [doc_font]
  call json_cstring
.paragraphs:
  KEY j_paras
  xor r12d, r12d                  ; position
.paragraph:
  mov r13, r12                    ; end of the paragraph
.find:
  cmp r13, [text_len]
  jae .found
  mov rax, [text]
  cmp byte [rax + r13], 10
  je .found
  inc r13
  jmp .find
.found:
  mov rdi, r12
  call style_at
  mov r15d, eax
  KEY j_align
  lea rdi, [v_left]
  mov esi, r15d
  shr esi, 6
  and esi, 3
  call pick_word
  mov rdi, rax
  call json_cstring
  KEY j_list
  mov esi, r15d
  and esi, ST_LIST
  shr esi, 11
  jnz .listed
  call json_null
  jmp .indent
.listed:
  dec esi
  lea rdi, [v_bullet]
  call pick_word
  mov rdi, rax
  call json_cstring
.indent:
  KEY j_indent
  mov eax, r15d
  and eax, ST_INDENT
  shr eax, 15
  mov esi, eax
  call json_int
  KEY j_runs
  mov r14, r12                    ; run start
.run:
  cmp r14, r13
  jae .runs_done
  cmp r14, r12
  je .first_run
  KEY j_comma
.first_run:
  mov rax, [styles]
  mov r15d, [rax + r14 * 4]
  mov rdi, r14
  mov rsi, r13
  call run_end
  mov [LOC], rax                  ; run end
  KEY j_text
  mov rdi, [text]
  add rdi, r14
  mov rsi, [LOC]
  sub rsi, r14
  call json_string
  FLAG j_bold, ST_BOLD
  FLAG j_italic, ST_ITALIC
  FLAG j_under, ST_UNDERLINE
  FLAG j_serif, ST_SERIF
  FLAG j_mark, ST_MARK
  KEY j_size
  mov eax, r15d
  shr eax, 3
  and eax, 7
  lea rcx, [json_pt]
  movzx esi, byte [rcx + rax]
  call json_int
  KEY j_colour
  mov esi, r15d
  shr esi, 8
  and esi, 7
  call json_int
  KEY j_close_run
  mov r14, [LOC]
  jmp .run
.runs_done:
  KEY j_close_par
  cmp r13, [text_len]
  jae .end
  KEY j_comma
  lea r12, [r13 + 1]
  jmp .paragraph
.end:
  KEY j_close
  call json_flush
  xor eax, eax
  EPILOG
ENDPROC print_json

PROC print_cstr                   ; rdi
  mov rbx, rdi
  call cstr_len
  mov rdi, rbx
  mov rsi, rax
  call pal_print
  EPILOG
ENDPROC print_cstr

; list_fonts() -> eax=0: one line per family, tab separated
PROC list_fonts
  call fonts_scan
  mov r12d, eax
  xor r13d, r13d                  ; family
.family:
  cmp r13d, r12d
  jae .done
  mov edi, r13d
  call fonts_name
  mov rdi, rax
  call print_cstr
  mov edi, r13d
  call fonts_embeddable
  lea rdi, [t_yes]
  test eax, eax
  jnz .rights
  lea rdi, [t_no]
.rights:
  call print_cstr
  xor r14d, r14d                  ; style
.style:
  lea rdi, [t_tab]
  call print_cstr
  mov edi, r13d
  mov esi, r14d
  call fonts_path
  mov rdi, rax
  call print_cstr
  inc r14d
  cmp r14d, 4
  jb .style
  lea rdi, [t_eol]
  call print_cstr
  inc r13d
  jmp .family
.done:
  xor eax, eax
  EPILOG
ENDPROC list_fonts

; ----------------------------------------------------------------- add-ins
; What a plugin may do (inc/addin.inc). These are entered with the C ABI.
EXPORT host_add_command, add_command
EXPORT host_insert_text, plugin_insert
EXPORT host_selection, plugin_selection
EXPORT host_theme_color, plugin_theme

; add_command(rdi=label, rsi=function)
LEAF add_command
  mov eax, [addin_n]
  cmp eax, 8
  jae .done
  test rdi, rdi
  jz .done
  test rsi, rsi
  jz .done
  lea rcx, [addin_runs]
  mov [rcx + rax * 8], rsi
  imul eax, eax, 48
  lea rcx, [addin_names]
  add rcx, rax
  xor edx, edx
.copy:
  mov al, [rdi + rdx]
  mov [rcx + rdx], al
  test al, al
  jz .copied
  inc edx
  cmp edx, 47
  jb .copy
  mov byte [rcx + rdx], 0
.copied:
  inc dword [addin_n]
.done:
  ret

; plugin_insert(rdi=utf8, rsi=length): in place of the selection
PROC plugin_insert
  mov r12, rdi
  mov r13, rsi
  test r12, r12
  jz .done
  cmp r13, 0x100000
  ja .done
  call utf8_count
  cmp rax, -1
  je .done
  mov edi, KIND_OTHER
  call checkpoint
  call selection
  mov qword [anchor], -1
  mov rdi, rax
  mov rsi, rdx
  call delete_range
  test r13, r13
  jz .done
  mov rdi, r12
  mov rsi, r13
  call insert_bytes
.done:
  EPILOG
ENDPROC plugin_insert

; plugin_selection(rdi=out, rsi=capacity) -> rax=length
PROC plugin_selection
  mov r12, rdi
  mov r13, rsi
  call selection
  mov r14, rax                    ; start
  sub rdx, rax
  mov r15, rdx                    ; length
  jz .done
  cmp r15, r13
  ja .done
  test r12, r12
  jz .done
  mov rdi, [doc]
  mov rsi, r14
  mov rdx, r12
  mov rcx, r15
  call pt_read
.done:
  mov rax, r15
  EPILOG
ENDPROC plugin_selection

LEAF plugin_theme                 ; edi=TK_* -> eax
  xor eax, eax
  cmp edi, 12
  jae .done
  mov edi, edi
  lea rax, [g_tokens]
  mov eax, [rax + rdi * 4]
.done:
  ret

; load_addins(): once, when their list is first opened
PROC load_addins
  cmp dword [addins_tried], 0
  jne .done
  mov dword [addins_tried], 1
  lea rdi, [n_tools]
  call addin_disabled
  test eax, eax
  jnz .done
  lea rdi, [plugin_tools]
  call plugin_load
  test rax, rax
  jz .done
  mov rdi, rax
  lea rsi, [n_entry]
  call plugin_symbol
  test rax, rax
  jz .done
  mov dword [host_api + HOST_SIZE], HOST_BYTES
  mov dword [host_api + HOST_ABI], ADDIN_ABI
  lea rcx, [n_word]
  mov [host_api + HOST_APP], rcx
  lea rcx, [host_add_command]
  mov [host_api + HOST_ADD], rcx
  lea rcx, [host_insert_text]
  mov [host_api + HOST_INSERT], rcx
  lea rcx, [host_selection]
  mov [host_api + HOST_SELECTION], rcx
  lea rcx, [host_theme_color]
  mov [host_api + HOST_THEME], rcx
  lea rdi, [host_api]
  CCALL
.done:
  EPILOG
ENDPROC load_addins

; the sizes the menu offers, as codes of size_px (12, 14, 18, 24, 32, 44 pixels)
size_menu_codes: db 6, 7, 0, 1, 2, 3
s_size_labels:   db "12", 0, "14", 0, "18  (normal)", 0, "24", 0, "32", 0, "44", 0

PROC open_size_menu
  mov dword [nkeys], 0
  mov dword [menu_rows], 6
  mov dword [menu_top], 0
  mov dword [font_menu], 3
  EPILOG
ENDPROC open_size_menu

PROC open_addin_menu
  mov dword [nkeys], 0
  call load_addins
  mov eax, [addin_n]
  test eax, eax
  jnz .rows
  inc eax                         ; "No add-ins"
.rows:
  mov [menu_rows], eax
  mov dword [menu_top], 0
  mov dword [font_menu], 2
  EPILOG
ENDPROC open_addin_menu

; ------------------------------------------------------- the document's font
%define MENU_X     200
%define MENU_W     320
%define MENU_ROW   22

; apply_font(): put the faces of `doc_font` in the four text slots (and the
; PDF's), or the built-in ones
PROC apply_font, 32
  xor ebx, ebx
.release:                         ; back to the built-in files first
  lea rax, [noto_files]
  mov ecx, ebx
  shl ecx, 4
  mov rsi, [rax + rcx]
  mov rdx, [rax + rcx + 8]
  lea rax, [face_files]
  mov [rax + rcx], rsi
  mov [rax + rcx + 8], rdx
  lea edi, [rbx + 8]              ; the interface keeps slots 0..3
  call text_set_face
  lea rax, [sys_data]
  mov rdi, [rax + rbx * 8]
  mov qword [rax + rbx * 8], 0
  call heap_free
  inc ebx
  cmp ebx, 4
  jb .release
  call lines_forget
  cmp byte [doc_font], 0
  je .done
  lea rdi, [doc_font]
  call fonts_find
  cmp eax, -1
  je .missing
  mov r12d, eax                   ; family
  mov edi, eax
  call fonts_embeddable
  mov r13d, eax
  xor ebx, ebx
.face:
  mov edi, r12d
  mov esi, ebx
  call fonts_path
  cmp byte [rax], 0
  je .next
  mov rdi, rax
  call font_read
  test rax, rax
  jz .next
  mov r14, rax
  mov r15, rdx
  lea rcx, [sys_data]
  mov [rcx + rbx * 8], rax
  lea edi, [rbx + 8]
  mov rsi, rax
  call text_set_face
  test r13d, r13d
  jz .next                        ; shown, but not put in a PDF
  mov ecx, ebx
  shl ecx, 4
  lea rax, [face_files]
  mov [rax + rcx], r14
  mov [rax + rcx + 8], r15
.next:
  inc ebx
  cmp ebx, 4
  jb .face
  test r13d, r13d
  jnz .done
  lea rax, [s_noembed]
  mov [message], rax
  EPILOG
.missing:
  lea rax, [s_nofont]
  mov [message], rax
.done:
  EPILOG
ENDPROC apply_font

PROC open_font_menu
  mov dword [nkeys], 0
  call fonts_scan
  inc eax                         ; the built-in one comes first
  mov [menu_rows], eax
  mov dword [menu_top], 0
  mov dword [font_menu], 1
  EPILOG
ENDPROC open_font_menu

LEAF menu_visible                 ; -> eax: rows that fit
  mov eax, [view_h]
  sub eax, RIBBON_H + STATUS_H + 8
  xor edx, edx
  mov ecx, MENU_ROW
  div ecx
  ret

; menu_scroll(edi=rows, negative up)
PROC menu_scroll
  mov ebx, edi
  call menu_visible
  mov ecx, [menu_rows]
  sub ecx, eax                    ; last first row
  mov edx, [menu_top]
  add edx, ebx
  cmp edx, ecx
  cmovg edx, ecx
  xor eax, eax
  test edx, edx
  cmovs edx, eax
  mov [menu_top], edx
  EPILOG
ENDPROC menu_scroll

; menu_click(edi=x, esi=y): choose a family, or close
PROC menu_click
  mov r12d, edi
  mov r13d, esi
  mov r14d, [font_menu]           ; which list
  mov dword [font_menu], 0
  sub r12d, MENU_X
  cmp r12d, MENU_W
  jae .done
  mov eax, r13d
  sub eax, RIBBON_H + 4
  js .done
  xor edx, edx
  mov ecx, MENU_ROW
  div ecx
  add eax, [menu_top]
  cmp eax, [menu_rows]
  jae .done
  mov ebx, eax
  cmp r14d, 3
  jne .not_size
  lea rax, [size_menu_codes]      ; a size for the selection, or the next typing
  movzx esi, byte [rax + rbx]
  shl esi, 3
  mov edi, ST_SIZE
  call restyle
  EPILOG
.not_size:
  cmp r14d, 2
  jne .a_font
  cmp ebx, [addin_n]
  jae .done
  mov qword [message], 0
  lea rax, [addin_runs]
  mov rax, [rax + rbx * 8]
  CCALL
  EPILOG
.a_font:
  mov byte [doc_font], 0
  test ebx, ebx
  jz .chosen
  lea edi, [rbx - 1]
  call fonts_name
  lea rdi, [doc_font]
  mov rsi, rax
  mov ecx, 63
.copy:
  mov al, [rsi]
  mov [rdi], al
  test al, al
  jz .chosen
  inc rsi
  inc rdi
  dec ecx
  jnz .copy
  mov byte [rdi], 0
.chosen:
  mov qword [message], 0
  mov dword [dirty], 1
  call apply_font
.done:
  EPILOG
ENDPROC menu_click

PROC draw_font_menu, 32
  cmp dword [font_menu], 0
  je .done
  call menu_visible
  mov r14d, eax                   ; rows shown
  mov ecx, [menu_rows]
  cmp r14d, ecx
  cmova r14d, ecx
  mov rdi, [cmds]
  mov esi, MENU_X - 1
  mov edx, RIBBON_H - 1
  mov ecx, MENU_W + 2
  imul r8d, r14d, MENU_ROW
  add r8d, 10
  mov r9d, [g_tokens + TK_BORDER * 4]
  call cmd_rect
  mov rdi, [cmds]
  mov esi, MENU_X
  mov edx, RIBBON_H
  mov ecx, MENU_W
  imul r8d, r14d, MENU_ROW
  add r8d, 8
  mov r9d, PAPER
  call cmd_rect
  mov rdi, [cmds]
  mov esi, 14
  call cmd_font_size
  xor r12d, r12d                  ; row on screen
.row:
  cmp r12d, r14d
  jae .done
  mov r13d, [menu_top]
  add r13d, r12d
  cmp dword [font_menu], 3
  jne .not_sizes
  lea r15, [s_size_labels]        ; the r13th label
  mov ecx, r13d
.next_label:
  test ecx, ecx
  jz .label
.skip_label:
  inc r15
  cmp byte [r15 - 1], 0
  jne .skip_label
  dec ecx
  jmp .next_label
.not_sizes:
  cmp dword [font_menu], 2
  jne .a_family
  lea r15, [s_noaddins]
  cmp dword [addin_n], 0
  je .label
  imul eax, r13d, 48
  lea r15, [addin_names]
  add r15, rax
  jmp .label
.a_family:
  lea r15, [s_default]
  test r13d, r13d
  jz .label
  lea edi, [r13 - 1]
  call fonts_name
  mov r15, rax
.label:
  mov rdi, r15
  call cstr_len
  mov r8, rax
  mov rcx, r15
  mov rdi, [cmds]
  mov esi, MENU_X + 10
  imul edx, r12d, MENU_ROW
  add edx, RIBBON_H + 20
  mov r9d, [g_tokens + TK_INK * 4]
  call cmd_text
  inc r12d
  jmp .row
.done:
  EPILOG
ENDPROC draw_font_menu

; export_to(rdi=path) -> rax=0 on success, else the message to show
PROC export_to
  mov r12, rdi
  cmp qword [face_files], 0
  je .fail
  call sync_text
  lea rdi, [img_tab]
  mov esi, [img_count]
  call export_set_images
  mov eax, [head_len]             ; the texts end with a NUL for the plugin
  lea rcx, [head_text]
  mov byte [rcx + rax], 0
  mov eax, [foot_len]
  lea rdx, [foot_text]
  mov byte [rdx + rax], 0
  xor edi, edi
  xor esi, esi
  cmp dword [head_len], 0
  cmovne rdi, rcx
  cmp dword [foot_len], 0
  cmovne rsi, rdx
  call export_set_marks
  mov rdi, [text]
  mov rsi, [text_len]
  lea rdx, [face_files]
  mov rcx, [styles]
  mov r8, r12
  mov r9d, [page_numbers]
  shl r9d, 16
  or r9d, [page_setup]
  call export_text
  EPILOG
.fail:
  lea rax, [s_pdffail]
  EPILOG
ENDPROC export_to

; export_beside(): Ctrl+P writes <file name without extension>.pdf
PROC export_beside
  mov rsi, [filename]
  cmp byte [rsi], 0
  je .noname
  lea rdi, [pdf_name]
  xor ecx, ecx                    ; length
  xor edx, edx                    ; position of the extension dot
.copy:
  mov al, [rsi + rcx]
  test al, al
  jz .copied
  mov [rdi + rcx], al
  cmp al, '/'
  je .separator
  cmp al, '\'
  je .separator
  cmp al, '.'
  jne .next
  test ecx, ecx
  jz .next
  mov al, [rsi + rcx - 1]         ; ".hidden" has no extension
  cmp al, '/'
  je .next
  cmp al, '\'
  je .next
  mov edx, ecx
  jmp .next
.separator:
  xor edx, edx
.next:
  inc ecx
  cmp ecx, 4090
  jb .copy
.copied:
  test edx, edx
  cmovnz ecx, edx
  mov eax, ".pdf"
  mov [rdi + rcx], eax
  mov byte [rdi + rcx + 4], 0
  call export_to
  test rax, rax
  jnz .show
  lea rax, [s_exported]
.show:
  mov [message], rax
  EPILOG
.noname:
  lea rax, [s_noname]
  mov [message], rax
  EPILOG
ENDPROC export_beside

; fail_with(rdi=text) -> eax=1 after printing it to stderr
PROC fail_with
  mov rbx, rdi
  call cstr_len
  mov rdi, rbx
  mov rsi, rax
  call pal_eprint
  mov eax, 1
  EPILOG
ENDPROC fail_with

; copy_field(rdi=destination, rsi=argument, rdx=length variable) -> eax=1 ok
LEAF copy_field
  xor ecx, ecx
.next:
  mov al, [rsi + rcx]
  test al, al
  jz .done
  cmp ecx, FIELD_MAX
  jae .long
  mov [rdi + rcx], al
  inc ecx
  jmp .next
.done:
  mov [rdx], ecx
  mov eax, 1
  ret
.long:
  xor eax, eax
  ret

; cli(rdi=command, rsi=file, rdx=arg, rcx=arg) -> eax=exit code
PROC cli
  mov r12, rdi
  mov r13, rsi
  mov r14, rdx
  mov r15, rcx
  cmp byte [r13], 0
  je .usage
  mov [filename], r13
  mov rdi, r13                    ; the file must exist for every command
  call pal_read_file
  test rax, rax
  jz .cannot
  mov rdi, rax
  call heap_free
  call open_document
  test eax, eax
  jz .cannot
  mov rdi, r12
  lea rsi, [c_read]
  call str_eq
  test eax, eax
  jnz .read
  mov rdi, r12
  lea rsi, [c_edit]
  call str_eq
  test eax, eax
  jnz .edit
  mov rdi, r12
  lea rsi, [c_words]
  call str_eq
  test eax, eax
  jz .not_words
  call print_words
  EPILOG
.not_words:
  mov rdi, r12
  lea rsi, [c_bench]
  call str_eq
  test eax, eax
  jz .not_bench
  call bench
  EPILOG
.not_bench:
  mov rdi, r12
  lea rsi, [c_render]
  call str_eq
  test eax, eax
  jz .export
  cmp byte [r14], 0
  je .usage
  mov rdi, r15
  lea rsi, [c_flow]
  call str_eq
  test eax, eax
  jnz .flow
  call fit_pages                  ; as the window opens
  mov rdi, r15
  lea rsi, [c_pages]
  call str_eq
  test eax, eax
  jz .flow
  mov dword [zoom_index], 0
.flow:
  mov rdi, r15
  lea rsi, [c_addins]
  call str_eq
  test eax, eax
  jz .not_addin_list
  call open_addin_menu
  jmp .picture
.not_addin_list:
  mov rdi, r15
  lea rsi, [c_findopt]
  call str_eq
  test eax, eax
  jz .not_find_option
  mov edi, 4                      ; word render FILE OUT --find TEXT
  call pal_arg
  test rax, rax
  jz .usage
  xor ecx, ecx
  lea rdx, [query]
.copy_query:
  mov r8b, [rax + rcx]
  test r8b, r8b
  jz .query_done
  mov [rdx + rcx], r8b
  inc ecx
  cmp ecx, FIELD_MAX - 1
  jb .copy_query
.query_done:
  mov [query_len], ecx
  mov dword [bar], BAR_FIND
  jmp .picture
.not_find_option:
  mov rdi, r15
  lea rsi, [c_fonts]
  call str_eq
  test eax, eax
  jz .picture
  call open_font_menu
.picture:
  mov rdi, r14
  call render_to
  test eax, eax
  jz .ok
  lea rdi, [e_write]
  call fail_with
  EPILOG
.export:
  mov rdi, r14
  lea rsi, [c_dash_o]
  call str_eq
  test eax, eax
  jz .output
  mov r14, r15
.output:

  cmp byte [r14], 0               ; export
  je .usage
  mov rdi, r14
  call export_to
  test rax, rax
  jz .ok
  mov rbx, rax
  mov rdi, rax
  call cstr_len
  mov rdi, rbx
  mov rsi, rax
  call pal_eprint
  mov eax, 1
  EPILOG
.read:
  mov rdi, r14
  lea rsi, [c_json]
  call str_eq
  test eax, eax
  jz .not_json
  call print_json
  EPILOG
.not_json:
  mov rdi, r14
  lea rsi, [c_markdown]
  call str_eq
  test eax, eax
  jz .plain_read
  call print_markdown
  EPILOG
.plain_read:
  call sync_text
  mov rdi, [text]
  mov rsi, [text_len]
  call pal_print
.ok:
  xor eax, eax
  EPILOG
.edit:
  cmp byte [r14], 0
  je .usage
  lea rdi, [query]
  mov rsi, r14
  lea rdx, [query_len]
  call copy_field
  test eax, eax
  jz .usage
  lea rdi, [repl]
  mov rsi, r15
  lea rdx, [repl_len]
  call copy_field
  test eax, eax
  jz .usage
  call replace_all
  cmp dword [dirty], 0
  je .nomatch
  call save
  test eax, eax
  jnz .ok
  lea rdi, [e_write]
  call fail_with
  EPILOG
.nomatch:
  lea rdi, [e_nomatch]
  call fail_with
  EPILOG
.cannot:
  lea rdi, [e_open]
  call fail_with
  EPILOG
.usage:
  lea rdi, [e_usage]
  call fail_with
  EPILOG
ENDPROC cli

; new_style(edi=old style, esi=mask, edx=bits or -1 grow / -2 shrink) -> eax
LEAF new_style
  mov eax, edi
  cmp edx, -1
  je .grow
  cmp edx, -2
  je .shrink
  not esi
  and eax, esi
  or eax, edx
  ret
.grow:
  lea r8, [size_up]
  jmp .resize
.shrink:
  lea r8, [size_down]
.resize:
  mov ecx, edi
  shr ecx, 3
  and ecx, 7
  movzx ecx, byte [r8 + rcx]
  shl ecx, 3
  and eax, ~ST_SIZE
  or eax, ecx
  ret

; restyle(edi=mask, esi=bits or -1 / -2): the selection as one undo step, or
; the text typed next
PROC restyle, 32
  mov [LOC], edi
  mov [LOC + 4], esi
  mov dword [nkeys], 0
  call selection
  mov r12, rax                    ; position
  mov r13, rdx                    ; end
  cmp rax, rdx
  jne .selected
  call current_style
  mov edi, eax
  mov esi, [LOC]
  mov edx, [LOC + 4]
  call new_style
  mov [typing], eax
  EPILOG
.selected:
  mov edi, KIND_OTHER
  call checkpoint
  call sync_text
.run:
  cmp r12, r13
  jae .finished
  mov rdi, r12
  mov rsi, r13
  call run_end
  mov r14, rax
  mov rax, [styles]
  mov edi, [rax + r12 * 4]
  mov esi, [LOC]
  mov edx, [LOC + 4]
  call new_style
  mov ecx, eax
  mov rdi, [doc]
  mov rsi, r12
  mov rdx, r14
  sub rdx, r12
  call pt_set_style
  mov r12, r14
  jmp .run
.finished:
  mov dword [dirty], 1
  mov dword [last_kind], KIND_OTHER
  mov dword [typing], -1
  EPILOG
ENDPROC restyle

; toggle(edi=style bit): clear it if the whole selection has it, else set it
PROC toggle
  mov ebx, edi
  call selection
  mov r12, rax
  mov r13, rdx
  cmp rax, rdx
  jne .selected
  call current_style
  and eax, ebx
  xor eax, ebx
  jmp .apply
.selected:
  call sync_text
  mov rax, [styles]
.all:
  test [rax + r12 * 4], ebx
  jz .set
  inc r12
  cmp r12, r13
  jb .all
  xor eax, eax                    ; everything has it: remove
  jmp .apply
.set:
  mov eax, ebx
.apply:
  mov edi, ebx
  mov esi, eax
  call restyle
  EPILOG
ENDPROC toggle

; set_filename(rdi=path): keep our own copy
LEAF set_filename
  lea rdx, [name_buf]
  mov [filename], rdx
  mov ecx, FILE_MAX - 1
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

; reset_view(): a different document is on screen
LEAF reset_view
  mov qword [top_line], 0
  mov qword [message], 0
  mov dword [dirty], 0
  mov dword [nkeys], 0
  mov dword [last_kind], KIND_OTHER
  mov dword [scrolled], 0
  mov dword [bar], BAR_CLOSED
  ret

; load(rdi=path or ""): replace the document; on failure the current one stays
PROC load, 128
  mov r12, rdi
  mov rax, [doc]
  mov [LOC], rax
  mov rax, [history]
  mov [LOC + 8], rax
  mov rax, [doc_buffer]
  mov [LOC + 16], rax
  mov eax, [native]
  mov [LOC + 24], eax
  mov eax, [crlf]
  mov [LOC + 28], eax
  mov rax, [cursor]
  mov [LOC + 32], rax
  mov rax, [filename]             ; remember the old name text
  mov [LOC + 40], rax
  mov eax, [page_setup]
  mov [LOC + 48], eax
  mov dword [page_setup], 0
  mov eax, [page_numbers]
  mov [LOC + 120], eax
  mov dword [page_numbers], 0
  lea rsi, [doc_font]
  lea rdi, [LOC + 56]
  mov ecx, 64
  rep movsb
  mov byte [doc_font], 0
  mov qword [doc_buffer], 0
  mov dword [native], 0
  mov dword [crlf], 0
  mov [filename], r12
  mov dword [pend_head_len], 0
  mov dword [pend_foot_len], 0
  call open_document
  test eax, eax
  jz .failed
  mov rdi, r12
  call set_filename
  mov rdi, [LOC]
  test rdi, rdi
  jz .loaded
  call pt_free
  mov rdi, [LOC + 8]
  call hist_free
  mov rdi, [LOC + 16]
  call heap_free
.loaded:
  call reset_view
  call apply_font
  mov eax, 1
  EPILOG
.failed:
  mov rdi, [doc_buffer]
  call heap_free
  mov rax, [LOC]
  mov [doc], rax
  mov rax, [LOC + 8]
  mov [history], rax
  mov rax, [LOC + 16]
  mov [doc_buffer], rax
  mov eax, [LOC + 24]
  mov [native], eax
  mov eax, [LOC + 28]
  mov [crlf], eax
  mov rax, [LOC + 32]
  mov [cursor], rax
  mov rax, [LOC + 40]
  mov [filename], rax
  mov eax, [LOC + 48]
  mov [page_setup], eax
  mov eax, [LOC + 120]
  mov [page_numbers], eax
  lea rsi, [LOC + 56]
  lea rdi, [doc_font]
  mov ecx, 64
  rep movsb
  lea rax, [s_cannot]
  mov [message], rax
  xor eax, eax
  EPILOG
ENDPROC load

; open_dialog(edi=DLG_*)
; end_picking(): the open dialog is for documents again
PROC end_picking
  cmp dword [picking], 0
  je .done
  mov dword [picking], 0
  xor edi, edi
  call dlg_set_extension
.done:
  EPILOG
ENDPROC end_picking

PROC pick_picture
  mov dword [picking], 1
  lea rdi, [ext_bmp]
  call dlg_set_extension
  mov edi, DLG_OPEN
  call open_dialog
  EPILOG
ENDPROC pick_picture

; insert_picture(rdi=path): the picture on a line of its own at the cursor
PROC insert_picture, 32
  call pal_read_file
  test rax, rax
  jz .cannot
  mov r12, rax
  mov r13, rdx
  lea rdi, [img_tab]
  lea rsi, [img_count]
  mov rdx, r12
  mov rcx, r13
  call img_add
  mov r14d, eax                   ; its number
  mov rdi, r12
  call heap_free
  test r14d, r14d
  jz .cannot
  call delete_selection
  mov edi, KIND_OTHER
  call checkpoint
  call sync_text
  call current_style
  mov r15d, eax                   ; the paragraph's look
  mov rbx, [cursor]
  test rbx, rbx
  jz .picture
  mov rax, [text]
  cmp byte [rax + rbx - 1], 10
  je .picture
  mov byte [LOC], 10              ; start a paragraph first
  mov rdi, [doc]
  mov rsi, rbx
  lea rdx, [LOC]
  mov ecx, 1
  mov r8d, r15d
  call pt_insert
  inc rbx
.picture:
  mov byte [LOC], 0xEF            ; U+FFFC, with the picture's number
  mov byte [LOC + 1], 0xBF
  mov byte [LOC + 2], 0xBC
  mov r8d, r14d
  shl r8d, IMAGE_SHIFT
  or r8d, r15d
  mov rdi, [doc]
  mov rsi, rbx
  lea rdx, [LOC]
  mov ecx, 3
  call pt_insert
  add rbx, 3
  mov byte [LOC], 10
  mov rdi, [doc]
  mov rsi, rbx
  lea rdx, [LOC]
  mov ecx, 1
  mov r8d, r15d
  call pt_insert
  inc rbx
  mov [cursor], rbx
  mov qword [anchor], -1
  mov dword [typing], -1
  mov dword [dirty], 1
  mov dword [last_kind], KIND_OTHER
  EPILOG
.cannot:
  lea rax, [s_nopicture]
  mov [message], rax
  EPILOG
ENDPROC insert_picture

PROC open_dialog
  mov ebx, edi
  cmp ebx, DLG_SAVE
  ja .drawn
  cmp dword [has_window], 0
  je .drawn                       ; headless runs never open a system window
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

; proceed(): carry out the pending action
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

; request(edi=ACT_*): ask first if there are unsaved changes
PROC request
  mov [pending], edi
  mov dword [nkeys], 0
  cmp dword [dirty], 0
  je .now
  mov edi, DLG_UNSAVED
  call open_dialog
  EPILOG
.now:
  call proceed
  EPILOG
ENDPROC request

; save_command(edi=1 for "save as")
PROC save_command
  mov dword [nkeys], 0
  test edi, edi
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

; dialog_done(edi=DLG_* that was showing, esi=result)
PROC dialog_done
  mov r12d, edi
  mov r13d, esi
  cmp r13d, DLG_PENDING
  je .done
  cmp r13d, DLG_CANCEL
  jne .answered
  mov dword [pending], ACT_NONE
  call end_picking
  EPILOG
.answered:
  cmp r12d, DLG_UNSAVED
  jne .file
  cmp r13d, DLG_OTHER             ; do not save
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
  cmp dword [picking], 0
  je .open_file
  call end_picking
  call dlg_path
  mov rdi, rax
  call insert_picture
  EPILOG
.open_file:
  call dlg_path
  mov rdi, rax
  call load
  EPILOG
.saved_as:                        ; DLG_SAVE or its "replace?" question
  call dlg_path
  mov rdi, rax
  call set_filename
  mov dword [native], 0           ; the new name decides the format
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

; align_paragraphs(edi=0..3)
PROC align_paragraphs
  shl edi, 6
  mov esi, edi
  mov edi, ST_ALIGN
  call para_attr
  EPILOG
ENDPROC align_paragraphs

; para_attr(edi=mask, esi=bits): the paragraphs touched by the selection
PROC para_attr, 16
  mov [LOC], esi
  mov [LOC + 4], edi
  mov dword [nkeys], 0
  call sync_text
  call selection
  mov r12, rax
  mov r13, rdx
  mov rbx, [text]
.back:                            ; to the start of the first paragraph
  test r12, r12
  jz .forward
  cmp byte [rbx + r12 - 1], 10
  je .forward
  dec r12
  jmp .back
.forward:                         ; to the end of the last one, newline too
  cmp r13, [text_len]
  jae .bounded
  inc r13
  cmp byte [rbx + r13 - 1], 10
  jne .forward
.bounded:
  call current_style              ; also for text typed next
  mov ecx, [LOC + 4]
  not ecx
  and eax, ecx
  or eax, [LOC]
  mov [typing], eax
  cmp r12, r13
  jae .done                       ; an empty last paragraph
  mov edi, KIND_OTHER
  call checkpoint
.run:
  mov rdi, r12
  mov rsi, r13
  call run_end
  mov r14, rax
  mov rax, [styles]
  mov ecx, [rax + r12 * 4]
  mov edx, [LOC + 4]
  not edx
  and ecx, edx
  or ecx, [LOC]
  mov rdi, [doc]
  mov rsi, r12
  mov rdx, r14
  sub rdx, r12
  call pt_set_style
  mov r12, r14
  cmp r12, r13
  jb .run
  mov dword [dirty], 1
  mov dword [last_kind], KIND_OTHER
.done:
  EPILOG
ENDPROC para_attr

; toggle_list(edi=1 bullets, 2 numbers): pressing it again removes the list
PROC toggle_list
  mov ebx, edi
  shl ebx, 11
  call sync_text
  call current_style
  and eax, ST_LIST
  cmp eax, ebx
  jne .set
  xor ebx, ebx
.set:
  mov edi, ST_LIST
  mov esi, ebx
  call para_attr
  EPILOG
ENDPROC toggle_list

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
  call save                       ; (as .docf: the name says so)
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
  mov rax, [filename]
  cmp byte [rax], 0
  je .named
  call is_adoc                    ; saved as the name says: a plain file stays plain
  test eax, eax
  jnz .named
  mov dword [native], 0
.named:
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

; right_click(edi=x, esi=y): the menu of the text under the pointer; with nothing selected,
; the caret goes there first
PROC right_click
  mov r12d, edi
  mov r13d, esi
  call dlg_active
  test eax, eax
  jnz .done
  call ui_backstage_open
  test eax, eax
  jnz .done
  cmp r13d, RIBBON_H
  jl .done
  mov eax, [view_h]
  sub eax, STATUS_H
  cmp r13d, eax
  jge .done
  call selection
  cmp rax, rdx
  jne .open                       ; a selection is kept as it is
  mov edi, r12d
  mov esi, r13d
  xor edx, edx
  call click
.open:
  mov edi, r12d
  mov esi, r13d
  lea rdx, [text_menu]
  mov ecx, TEXT_MENU_ITEMS
  mov r8d, [view_w]
  mov r9d, [view_h]
  call popup_open
.done:
  EPILOG
ENDPROC right_click

; table_row() -> rax=start of the cursor's paragraph, rdx=its end, ecx=its tabs
; (0: not a row of a table); the text must be synced
LEAF table_row
  mov rax, [cursor]
  mov r8, [text]
.back:
  test rax, rax
  jz .at_start
  cmp byte [r8 + rax - 1], 10
  je .at_start
  dec rax
  jmp .back
.at_start:
  mov r9, rax
  mov rax, [cursor]
.forward:
  cmp rax, [text_len]
  jae .at_end
  cmp byte [r8 + rax], 10
  je .at_end
  inc rax
  jmp .forward
.at_end:
  mov r10, rax
  xor ecx, ecx
  mov rax, r9
.count:
  cmp rax, r10
  jae .counted
  cmp byte [r8 + rax], 9
  jne .next
  inc ecx
.next:
  inc rax
  jmp .count
.counted:
  mov rax, r9
  mov rdx, r10
  ret

; table_new_row(rdi=end of a row, esi=its tabs): a new row after it, cursor in it
PROC table_new_row, 80
  mov r12, rdi
  mov r13d, esi
  mov edi, KIND_OTHER
  call checkpoint
  mov [cursor], r12
  mov byte [LOC], 10
  lea rdi, [LOC + 1]
  mov ecx, r13d
  cmp ecx, 60
  jbe .some
  mov ecx, 60
.some:
  mov r13d, ecx
  mov al, 9
  rep stosb
  lea rdi, [LOC]
  lea esi, [r13 + 1]
  call insert_bytes
  lea rax, [r12 + 1]
  mov [cursor], rax
  mov qword [anchor], -1
  mov dword [last_kind], KIND_OTHER
  EPILOG
ENDPROC table_new_row

; table_tab() -> eax=1 if the cursor was in a table: to the next cell
PROC table_tab
  call sync_text
  call table_row
  test ecx, ecx
  jz .no
  mov r12, rdx                    ; end of the row
  mov r14d, ecx
  mov rax, [cursor]
  mov r8, [text]
.next:
  cmp rax, r12
  jae .last
  cmp byte [r8 + rax], 9
  je .found
  inc rax
  jmp .next
.found:
  inc rax
  mov [cursor], rax
  jmp .moved
.last:
  lea rax, [r12 + 1]              ; the first cell of the next row, if it is one
.scan:
  cmp rax, [text_len]
  jae .add
  cmp byte [r8 + rax], 10
  je .add
  cmp byte [r8 + rax], 9
  je .next_row
  inc rax
  jmp .scan
.next_row:
  lea rax, [r12 + 1]
  mov [cursor], rax
  jmp .moved
.add:
  mov rdi, r12
  mov esi, r14d
  call table_new_row
.moved:
  mov qword [anchor], -1
  mov dword [scrolled], 0
  mov eax, 1
  EPILOG
.no:
  xor eax, eax
  EPILOG
ENDPROC table_tab

; table_enter() -> eax=1 if the cursor was in a table: a new row after this one
; (on a row of empty cells: the row becomes an ordinary paragraph again)
PROC table_enter
  call sync_text
  call table_row
  test ecx, ecx
  jz .no
  mov r12, rax                    ; start
  mov r13, rdx                    ; end
  mov r14d, ecx
  mov rax, r13
  sub rax, r12
  cmp eax, r14d
  jne .new_row                    ; some cell has text
  mov edi, KIND_OTHER
  call checkpoint
  mov rdi, r12
  mov rsi, r13
  call delete_range
  mov qword [anchor], -1
  mov eax, 1
  EPILOG
.new_row:
  mov rdi, r13
  mov esi, r14d
  call table_new_row
  mov eax, 1
  EPILOG
.no:
  xor eax, eax
  EPILOG
ENDPROC table_enter

; insert_table(): three rows of three cells at the cursor
PROC insert_table
  call sync_text
  mov edi, KIND_OTHER
  call checkpoint
  mov qword [anchor], -1
  mov rax, [cursor]
  test rax, rax
  jz .at_start
  mov rcx, [text]
  cmp byte [rcx + rax - 1], 10
  je .at_start
  lea rdi, [newline_byte]         ; start on a line of its own
  mov esi, 1
  call insert_bytes
.at_start:
  mov r12, [cursor]
  lea rdi, [table_rows]
  mov esi, 9
  call insert_bytes
  mov [cursor], r12
  mov dword [last_kind], KIND_OTHER
  EPILOG
ENDPROC insert_table

; tab_indent(edi=+1 or -1) -> eax=1 if the key moved the paragraph: only in a
; .adoc file (text files keep real tabs), with nothing selected and the cursor
; at the start of a paragraph
PROC tab_indent
  mov r12d, edi
  call is_adoc
  test eax, eax
  jz .no
  call selection
  cmp rax, rdx
  jne .no
  call sync_text
  mov rax, [cursor]
  test rax, rax
  jz .at_start
  mov rcx, [text]
  cmp byte [rcx + rax - 1], 10
  jne .no
.at_start:
  cmp r12d, 0
  jg .move
  call current_style
  test eax, ST_INDENT
  jz .no                          ; nothing to take back: erase as usual
.move:
  mov edi, r12d
  call indent_by
  mov dword [last_kind], KIND_OTHER
  mov eax, 1
  EPILOG
.no:
  xor eax, eax
  EPILOG
ENDPROC tab_indent

; indent_by(edi=+1 or -1 steps)
PROC indent_by
  mov ebx, edi
  call sync_text
  call current_style
  and eax, ST_INDENT
  shr eax, 15
  add eax, ebx
  js .done
  cmp eax, 7
  ja .done
  shl eax, 15
  mov esi, eax
  mov edi, ST_INDENT
  call para_attr
.done:
  EPILOG
ENDPROC indent_by

; cycle_spacing(): 1.0 -> 1.15 -> 1.5 -> 2.0 -> 1.0
PROC cycle_spacing
  call sync_text
  call current_style
  add eax, 1 << 13
  and eax, ST_SPACING
  mov esi, eax
  mov edi, ST_SPACING
  call para_attr
  EPILOG
ENDPROC cycle_spacing

; extra_command(edi=CMD_*): ribbon commands without a shortcut
PROC extra_command
  mov ebx, edi
  mov dword [nkeys], 0
  mov dword [scrolled], 0
  call dlg_active
  test eax, eax
  jnz .done
  cmp ebx, CMD_SIZEMENU
  jne .not_size_menu
  call open_size_menu
  jmp .done
.not_size_menu:
  cmp ebx, CMD_PICTURE
  jne .not_picture
  call pick_picture
  jmp .done
.not_picture:
  cmp ebx, CMD_TABLE
  jne .not_table
  call insert_table
  jmp .done
.not_table:
  cmp ebx, CMD_MARK
  jne .not_mark
  mov edi, ST_MARK
  call toggle
  jmp .done
.not_mark:
  cmp ebx, CMD_HEADER
  jne .not_header
  mov dword [bar], BAR_HEADER
  mov dword [nkeys], 0
  jmp .done
.not_header:
  cmp ebx, CMD_FOOTER
  jne .not_footer
  mov dword [bar], BAR_FOOTER
  mov dword [nkeys], 0
  jmp .done
.not_footer:
  cmp ebx, CMD_PAGENUM
  jne .not_pagenum
  xor dword [page_numbers], 1
  mov dword [dirty], 1
  mov dword [scrolled], 0
  jmp .done
.not_pagenum:
  cmp ebx, CMD_SERIF
  jne .not_serif
  mov edi, ST_SERIF
  call toggle
  jmp .done
.not_serif:
  cmp ebx, CMD_INDENT
  jne .not_indent
  mov edi, 1
  call indent_by
  jmp .done
.not_indent:
  cmp ebx, CMD_OUTDENT
  jne .not_outdent
  mov edi, -1
  call indent_by
  jmp .done
.not_outdent:
  cmp ebx, CMD_BULLETS
  jne .not_bullets
  mov edi, 1
  call toggle_list
  EPILOG
.not_bullets:
  cmp ebx, CMD_NUMBERS
  jne .not_numbers
  mov edi, 2
  call toggle_list
  EPILOG
.not_numbers:
  cmp ebx, CMD_SPACING
  jne .not_spacing
  call cycle_spacing
  EPILOG
.not_spacing:
  cmp ebx, CMD_ADDINS
  jne .not_addins
  call open_addin_menu
  jmp .done
.not_addins:
  cmp ebx, CMD_FONT
  jne .not_font
  call open_font_menu
  jmp .done
.not_font:
  cmp ebx, CMD_PAPER
  je .paper
  cmp ebx, CMD_MARGINS
  je .margins
  cmp ebx, CMD_PAGES
  jne .not_pages
  xor dword [page_view], 1
  mov dword [scrolled], 0
  jmp .done
.not_pages:
  jmp .zoom_check
.paper:
  xor dword [page_setup], 1
  lea rax, [s_a4]
  test dword [page_setup], 1
  jz .said
  lea rax, [s_letter]
.said:
  mov [message], rax
  mov dword [dirty], 1
  jmp .done
.margins:
  mov eax, [page_setup]
  add eax, 2
  cmp eax, PAGE_SETUPS
  jb .margins_set
  sub eax, PAGE_SETUPS
.margins_set:
  mov [page_setup], eax
  shr eax, 1
  lea rcx, [s_normal]
  cmp eax, 1
  jb .margins_said
  lea rcx, [s_narrow]
  je .margins_said
  lea rcx, [s_wide]
.margins_said:
  mov [message], rcx
  mov dword [dirty], 1
  jmp .done
.zoom_check:
  cmp ebx, CMD_ZOOMIN
  jne .not_in
  cmp dword [zoom_index], 3
  jge .done
  inc dword [zoom_index]
  EPILOG
.not_in:
  cmp ebx, CMD_ZOOMOUT
  jne .not_out
  cmp dword [zoom_index], -1
  jle .done
  dec dword [zoom_index]
  EPILOG
.not_out:
  sub ebx, CMD_COLOR
  cmp ebx, 8
  jae .done
  mov esi, ebx
  shl esi, 8
  mov edi, ST_COLOR
  call restyle
.done:
  EPILOG
ENDPROC extra_command

; word_count() -> rax: runs of bytes above the space. Sixteen at a time, by
; comparing each byte with the one before it.
LEAF word_count
  mov rsi, [text]
  mov rcx, [text_len]
  xor eax, eax
  xor edx, edx                    ; inside a word
  test rcx, rcx
  jz .done
  cmp byte [rsi], ' '             ; the first byte has nothing before it
  jbe .after_first
  mov eax, 1
  mov edx, 1
.after_first:
  inc rsi
  dec rcx
  movdqa xmm3, [spaces_after]     ; 33 in every byte
  pxor xmm4, xmm4                 ; per-lane counts
  pxor xmm5, xmm5                 ; their total
  xor r8d, r8d                    ; steps since the counts were summed
.sixteen:
  cmp rcx, 16
  jb .summed
  movdqu xmm0, [rsi]
  movdqu xmm1, [rsi - 1]
  movdqa xmm2, xmm0
  pmaxub xmm2, xmm3
  pcmpeqb xmm2, xmm0              ; this byte is part of a word
  movdqa xmm0, xmm1
  pmaxub xmm0, xmm3
  pcmpeqb xmm0, xmm1              ; so was the one before
  pandn xmm0, xmm2                ; a word starts here
  psubb xmm4, xmm0
  add rsi, 16
  sub rcx, 16
  inc r8d
  cmp r8d, 255
  jb .sixteen
  pxor xmm0, xmm0
  psadbw xmm4, xmm0
  paddq xmm5, xmm4
  pxor xmm4, xmm4
  xor r8d, r8d
  jmp .sixteen
.summed:
  pxor xmm0, xmm0
  psadbw xmm4, xmm0
  paddq xmm5, xmm4
  movq r9, xmm5
  add rax, r9
  pshufd xmm5, xmm5, 0xEE
  movq r9, xmm5
  add rax, r9
.tail:
  test rcx, rcx
  jz .done
  cmp byte [rsi], ' '
  jbe .next
  cmp byte [rsi - 1], ' '
  ja .next
  inc rax
.next:
  inc rsi
  dec rcx
  jmp .tail
.done:
  ret

; mark_found(rdi=line, esi=top): shade every match of the find bar's text
PROC mark_found, 48
  cmp dword [bar], BAR_CLOSED
  je .done
  cmp dword [query_len], 0
  je .done
  mov r14, rdi                    ; line
  mov [LOC], esi
  LINE_PTR rax, r14
  mov ecx, [rax]
  mov [LOC + 4], ecx              ; start
  mov ecx, [rax + 4]
  mov [LOC + 8], ecx              ; end
  mov ecx, [rax + 12]
  mov [LOC + 12], ecx             ; height
  mov eax, [query_len]            ; a match may be longer than the query
  lea eax, [rax * 4 + 16]         ; (accents ignored)
  mov ecx, [LOC + 4]
  sub ecx, eax
  jns .from
  xor ecx, ecx
.from:
  mov r12d, ecx                   ; search from here
  mov r13d, [LOC + 8]
  add r13d, eax                   ; and look no further than this
  cmp r13, [text_len]
  jbe .next
  mov r13, [text_len]
.next:
  mov rdi, [text]
  mov rsi, r13
  lea rdx, [query]
  mov ecx, [query_len]
  mov r8, r12
  call text_find
  cmp rax, -1
  je .done
  cmp eax, [LOC + 8]
  jae .done
  mov r12d, edx                   ; carry on after it
  cmp rdx, rax
  jbe .done
  mov ecx, [LOC + 4]
  cmp eax, ecx
  cmovb eax, ecx
  mov ecx, [LOC + 8]
  cmp edx, ecx
  cmova edx, ecx
  cmp eax, edx
  jae .next
  mov r15d, eax
  mov ebx, edx
  mov rdi, r14
  mov rsi, r15
  call x_of
  mov r15d, eax
  mov rdi, r14
  mov rsi, rbx
  call x_of
  sub eax, r15d
  mov rdi, [cmds]
  mov esi, [left_x]
  add esi, r15d
  mov edx, [LOC]
  mov ecx, eax
  mov r8d, [LOC + 12]
  mov r9d, FOUND_COLOUR
  call cmd_rect
  jmp .next
.done:
  EPILOG
ENDPROC mark_found

; draw_page_number(): "Page X of Y", in page view
PROC draw_page_number
  cmp dword [page_view], 0
  je .done
  mov r14d, [page_h]
  add r14d, PAGE_GAP
  call cursor_line
  LINE_PTR rcx, rax
  mov eax, [rcx + 8]
  xor edx, edx
  div r14d
  lea r12d, [rax + 1]             ; X
  mov rax, [line_count]
  dec rax
  LINE_PTR rcx, rax
  mov eax, [rcx + 8]
  xor edx, edx
  div r14d
  lea r13d, [rax + 1]             ; Y
  lea rdi, [page_buf]
  lea rsi, [s_page]
  call put_word
  mov rdi, rax
  mov esi, r12d
  call fmt_dec
  mov rdi, rax
  lea rsi, [s_of]
  call put_word
  mov rdi, rax
  mov esi, r13d
  call fmt_dec
  mov byte [rax], 0
  lea rdi, [page_buf]
  mov esi, 100
  mov edx, [view_h]
  sub edx, 7
  mov ecx, STATUS_INK
  call draw_string
.done:
  EPILOG
ENDPROC draw_page_number

LEAF put_word                     ; rdi=cursor, rsi=cstr -> rax=at its end
.next:
  mov al, [rsi]
  mov [rdi], al
  test al, al
  jz .done
  inc rdi
  inc rsi
  jmp .next
.done:
  mov rax, rdi
  ret

; draw_ruler(): centimetres across the sheet, the margins shaded
PROC draw_ruler, 32
  cmp dword [page_view], 0
  je .done
  mov r12d, [left_x]
  sub r12d, [page_m]              ; left edge of the sheet
  mov r13d, [wrap_w]
  add r13d, [page_m]
  add r13d, [page_m]              ; its width
  mov rdi, [cmds]
  xor esi, esi
  mov edx, RIBBON_H
  mov ecx, [view_w]
  mov r8d, RULER_H
  mov r9d, [g_tokens + TK_RIBBON * 4]
  call cmd_rect
  mov rdi, [cmds]
  mov esi, r12d
  mov edx, RIBBON_H + 3
  mov ecx, r13d
  mov r8d, RULER_H - 6
  mov r9d, [g_tokens + TK_BORDER * 4]
  call cmd_rect
  mov rdi, [cmds]
  mov esi, [left_x]
  mov edx, RIBBON_H + 3
  mov ecx, [wrap_w]
  mov r8d, RULER_H - 6
  mov r9d, [g_tokens + TK_PAPER * 4]
  call cmd_rect
  ; a tick each half centimetre (18.9 px at 100%), longer on the whole ones
  xor r14d, r14d
.tick:
  imul eax, r14d, 189
  imul eax, eax, 1
  call zoom_scaled_tenths
  cmp eax, r13d
  jg .handles
  mov esi, r12d
  add esi, eax
  mov edx, RIBBON_H + 7
  mov r8d, 2
  test r14d, 1
  jnz .short
  mov edx, RIBBON_H + 5
  mov r8d, 6
.short:
  mov rdi, [cmds]
  mov ecx, 1
  mov r9d, [g_tokens + TK_MUTED * 4]
  call cmd_rect
  inc r14d
  jmp .tick
.handles:
  mov esi, [left_x]
  call ruler_handle
  mov esi, [left_x]
  add esi, [wrap_w]
  call ruler_handle
.done:
  EPILOG
ENDPROC draw_ruler

; zoom_scaled_tenths(eax=tenths of a pixel at 100%) -> eax=pixels now
PROC zoom_scaled_tenths
  call scale
  xor edx, edx
  mov ecx, 10
  div ecx
  EPILOG
ENDPROC zoom_scaled_tenths

PROC ruler_handle                 ; esi=x of a margin
  sub esi, 3
  mov rdi, [cmds]
  mov edx, RIBBON_H + 9
  mov ecx, 7
  mov r8d, RULER_H - 10
  mov r9d, [g_tokens + TK_ACCENT * 4]
  call cmd_rect
  EPILOG
ENDPROC ruler_handle

; ruler_to(edi=x): the dragged margin takes the preset nearest the pointer
; (the file keeps one of three: narrow 36, normal 72, wide 108 pt)
PROC ruler_to
  mov eax, edi
  mov ecx, [left_x]
  sub ecx, [page_m]               ; left edge of the sheet
  sub eax, ecx
  cmp dword [ruler_drag], 2
  jne .measured
  mov eax, [wrap_w]
  add eax, [page_m]
  add eax, [page_m]
  add eax, ecx
  sub eax, edi                    ; from the right edge
.measured:
  imul eax, eax, 100              ; as pixels at 100%
  mov r12d, eax
  call zoom
  mov ecx, eax
  mov eax, r12d
  cdq
  idiv ecx
  lea rcx, [edge_px]              ; normal, narrow, wide
  mov ebx, 1                      ; narrow
  mov edx, [rcx]
  add edx, [rcx + 4]
  sar edx, 1
  cmp eax, edx
  jl .chosen
  mov ebx, 0                      ; normal
  mov edx, [rcx]
  add edx, [rcx + 8]
  sar edx, 1
  cmp eax, edx
  jl .chosen
  mov ebx, 2                      ; wide
.chosen:
  mov eax, [page_setup]
  and eax, 1
  lea eax, [rax + rbx * 2]
  cmp eax, [page_setup]
  je .done
  mov [page_setup], eax
  mov dword [dirty], 1
.done:
  EPILOG
ENDPROC ruler_to

; fit_pages(): page view, starting at 75% so that the whole sheet shows in
; the 800 pixel window
PROC fit_pages
  mov dword [page_view], 1
  mov dword [zoom_index], -1
  EPILOG
ENDPROC fit_pages

; status_to(edi=what ui_status found)
PROC status_to
  test edi, edi
  jz .done
  cmp edi, UI_ZOOM_BASE
  jb .command
  sub edi, UI_ZOOM_BASE + 1
  mov [zoom_index], edi
  mov dword [scrolled], 0
  EPILOG
.command:
  call ribbon_command
.done:
  EPILOG
ENDPROC status_to

; status_hit(edi=x, esi=y) -> eax=what is there on the status bar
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
  mov r9d, 1
  call ui_status
  EPILOG
ENDPROC status_hit

; word_left(rdi=pos) / word_right(rdi=pos) -> rax (text synced)
LEAF word_left
  mov rax, rdi
  mov rcx, [text]
.spaces:
  test rax, rax
  jz .done
  cmp byte [rcx + rax - 1], ' '
  ja .word
  dec rax
  jmp .spaces
.word:
  test rax, rax
  jz .done
  cmp byte [rcx + rax - 1], ' '
  jbe .done
  dec rax
  jmp .word
.done:
  ret

LEAF word_right
  mov rax, rdi
  mov rcx, [text]
  mov rdx, [text_len]
.word:
  cmp rax, rdx
  jae .done
  cmp byte [rcx + rax], ' '
  jbe .spaces
  inc rax
  jmp .word
.spaces:
  cmp rax, rdx
  jae .done
  cmp byte [rcx + rax], ' '
  ja .done
  inc rax
  jmp .spaces
.done:
  ret

; select_word(rdi=pos): double click
PROC select_word
  mov r12, rdi
  mov r13, rdi
  call sync_text
  mov rbx, [text]
.back:
  test r12, r12
  jz .forward
  cmp byte [rbx + r12 - 1], ' '
  jbe .forward
  dec r12
  jmp .back
.forward:
  cmp r13, [text_len]
  jae .select
  cmp byte [rbx + r13], ' '
  jbe .select
  inc r13
  jmp .forward
.select:
  mov [anchor], r12
  mov [cursor], r13
  EPILOG
ENDPROC select_word

; scroll_to(edi=pointer y on the scrollbar): centre the view there
PROC scroll_to
  mov r12d, edi
  call layout
  mov r13d, [view_h]
  sub r13d, DOC_TOP + STATUS_H    ; visible height
  jle .done
  mov rax, [line_count]
  dec rax
  LINE_PTR rcx, rax
  mov r14d, [rcx + 8]
  add r14d, [rcx + 12]            ; document height
  mov eax, r12d
  sub eax, DOC_TOP
  jns .positive
  xor eax, eax
.positive:
  mov ecx, r14d
  imul rax, rcx
  xor edx, edx
  mov ecx, r13d
  div rcx
  mov ecx, r13d
  shr ecx, 1
  sub rax, rcx                    ; document y wanted at the top
  xor ecx, ecx
  test rax, rax
  cmovs rax, rcx
  mov r15, rax
  xor ebx, ebx
.find:
  lea rax, [rbx + 1]
  cmp rax, [line_count]
  jae .found
  LINE_PTR rcx, rax
  mov edx, [rcx + 8]
  cmp rdx, r15
  jg .found
  mov rbx, rax
  jmp .find
.found:
  mov [top_line], rbx
  mov dword [scrolled], 1
.done:
  EPILOG
ENDPROC scroll_to

; draw_scrollbar() and draw_word_count(), parts of redraw
PROC draw_scrollbar
  mov r12d, [view_h]
  sub r12d, DOC_TOP + STATUS_H
  jle .done
  mov rax, [line_count]
  dec rax
  LINE_PTR rcx, rax
  mov r13d, [rcx + 8]
  add r13d, [rcx + 12]            ; document height
  cmp r13d, r12d
  jle .done
  mov eax, r12d
  imul eax, r12d
  xor edx, edx
  div r13d
  mov ecx, 24
  cmp eax, ecx
  cmovl eax, ecx
  mov r14d, eax                   ; thumb height
  mov rax, [top_line]
  LINE_PTR rcx, rax
  mov eax, [rcx + 8]
  imul eax, r12d
  xor edx, edx
  div r13d
  add eax, DOC_TOP
  mov ecx, DOC_TOP
  add ecx, r12d
  sub ecx, r14d
  cmp eax, ecx
  cmovg eax, ecx
  mov edx, eax
  mov rdi, [cmds]
  mov esi, [view_w]
  sub esi, SCROLL_W + 2
  mov ecx, SCROLL_W
  mov r8d, r14d
  mov r9d, [g_tokens + TK_BORDER * 4]
  call cmd_rect
.done:
  EPILOG
ENDPROC draw_scrollbar

PROC draw_word_count
  call word_count
  mov rsi, rax
  lea rdi, [count_buf]
  call fmt_dec
  lea rsi, [s_words]
.copy:
  mov cl, [rsi]
  mov [rax], cl
  inc rax
  inc rsi
  test cl, cl
  jnz .copy
  lea rdi, [count_buf]
  mov esi, 198
  mov edx, [view_h]
  sub edx, 7
  mov ecx, STATUS_INK
  call draw_string
  EPILOG
ENDPROC draw_word_count

; page_lines() -> eax=lines of normal text that fit in the view
LEAF page_lines
  mov eax, [view_h]
  sub eax, DOC_TOP + STATUS_H + LINE_H
  jns .positive
  xor eax, eax
.positive:
  xor edx, edx
  mov ecx, LINE_H
  div ecx
  test eax, eax
  jnz .done
  inc eax
.done:
  ret

; ---- Markdown. rdi is the output cursor in these helpers.

; md_marks(edi=style bits) writes the ** and * that open or close them
LEAF md_marks                     ; rsi=style, rdi=cursor
  test esi, ST_BOLD
  jz .italic
  mov word [rdi], "**"
  add rdi, 2
.italic:
  test esi, ST_ITALIC
  jz .done
  mov byte [rdi], '*'
  inc rdi
.done:
  ret

; md_byte(al=byte, rdi=cursor): escape what Markdown would interpret
LEAF md_byte
  lea r8, [md_escaped]
.look:
  mov cl, [r8]
  test cl, cl
  jz .plain
  cmp cl, al
  je .escape
  inc r8
  jmp .look
.escape:
  mov byte [rdi], '\'
  inc rdi
.plain:
  mov [rdi], al
  inc rdi
  ret

; md_paragraph(rsi=start, rdx=end, rdi=cursor) -> rdi
PROC md_paragraph
  mov r12, rsi                    ; position
  mov r13, rdx                    ; end
  ; a leading '#', '-', '+' or "1." would start a block of its own
  cmp r12, r13
  jae .runs
  mov rax, [text]
  mov al, [rax + r12]
  cmp al, '#'
  je .guard
  cmp al, '-'
  je .guard
  cmp al, '+'
  jne .runs
.guard:
  mov byte [rdi], '\'
  inc rdi
.runs:
  cmp r12, r13
  jae .done
  mov rax, [styles]
  mov ebx, [rax + r12 * 4]
  and ebx, ST_BOLD | ST_ITALIC
  mov r14, r12                    ; end of the run of equal emphasis
.extend:
  inc r14
  cmp r14, r13
  jae .have
  mov rax, [styles]
  mov ecx, [rax + r14 * 4]
  and ecx, ST_BOLD | ST_ITALIC
  cmp ecx, ebx
  je .extend
.have:
  mov r15, r14                    ; delimiters must hug the words
  mov rax, [text]
.lead:
  cmp r12, r15
  jae .trail
  cmp byte [rax + r12], ' '
  jne .trail
  mov byte [rdi], ' '
  inc rdi
  inc r12
  jmp .lead
.trail:
  cmp r15, r12
  jbe .body
  cmp byte [rax + r15 - 1], ' '
  jne .body
  dec r15
  jmp .trail
.body:
  cmp r12, r15
  jae .spaces
  mov esi, ebx
  call md_marks
.byte:
  mov rax, [text]
  mov al, [rax + r12]
  call md_byte
  inc r12
  cmp r12, r15
  jb .byte
  mov esi, ebx
  call md_marks
.spaces:
  cmp r12, r14
  jae .runs
  mov byte [rdi], ' '
  inc rdi
  inc r12
  jmp .spaces
.done:
  EPILOG
ENDPROC md_paragraph

; print_markdown() -> eax=0 on success: headings from large sizes, lists,
; bold and italic. Colour, alignment and underline have no Markdown form.
PROC print_markdown, 32
  call sync_text
  mov rax, [text_len]
  shl rax, 4
  add rax, 64
  mov rdi, rax
  call heap_alloc
  test rax, rax
  jz .fail
  mov [LOC], rax                  ; buffer
  mov dword [LOC + 24], 0         ; 1 while the paragraphs are rows of a table
  mov rdi, rax
  xor r12d, r12d                  ; paragraph start
  xor r13d, r13d                  ; list kind of the previous paragraph
  xor r15d, r15d                  ; number in the list
.paragraph:
  cmp r12, [text_len]
  jae .done
  mov r14, r12                    ; paragraph end
  mov rax, [text]
.find:
  cmp r14, [text_len]
  jae .found
  cmp byte [rax + r14], 10
  je .found
  inc r14
  jmp .find
.found:
  cmp r14, r12
  je .empty_paragraph             ; empty paragraphs only separate
  mov rax, [text]                 ; a row of a table becomes a row of a Markdown table
  mov rcx, r12
.is_row:
  cmp rcx, r14
  jae .not_row
  cmp byte [rax + rcx], 9
  je .md_row
  inc rcx
  jmp .is_row
.not_row:
  mov dword [LOC + 24], 0
  mov rax, [styles]
  mov ebx, [rax + r12 * 4]
  mov eax, ebx
  and eax, ST_LIST
  mov [LOC + 8], eax
  ; a blank line between blocks, except between items of one list
  cmp rdi, [LOC]
  je .prefix
  test eax, eax
  jz .blank
  cmp eax, r13d
  je .prefix
.blank:
  mov byte [rdi], 10
  inc rdi
.prefix:
  mov eax, [LOC + 8]
  cmp eax, r13d
  je .same_list
  xor r15d, r15d
.same_list:
  mov r13d, eax
  cmp eax, 1 << 11
  jne .numbered
  mov word [rdi], "- "
  add rdi, 2
  jmp .text
.numbered:
  cmp eax, 2 << 11
  jne .heading
  inc r15d
  mov [LOC + 16], rdi
  mov esi, r15d
  call fmt_dec
  mov rdi, rax
  mov word [rdi], ". "
  add rdi, 2
  jmp .text
.heading:
  mov eax, ebx                    ; 32 px and up: "#", 24 px: "##"
  and eax, ST_SIZE
  cmp eax, 2 << 3
  je .h1
  cmp eax, 3 << 3
  je .h1
  cmp eax, 1 << 3
  jne .text
  mov byte [rdi], '#'
  inc rdi
.h1:
  mov word [rdi], "# "
  add rdi, 2
.text:
  mov rsi, r12
  mov rdx, r14
  call md_paragraph
  mov byte [rdi], 10
  inc rdi
.empty_paragraph:
  mov dword [LOC + 24], 0
.skip:
  lea r12, [r14 + 1]
  jmp .paragraph
.md_row:
  cmp dword [LOC + 24], 0
  jne .md_start                   ; the table goes on
  cmp rdi, [LOC]
  je .md_start
  mov byte [rdi], 10              ; a blank line before it
  inc rdi
.md_start:
  mov byte [rdi], '|'
  inc rdi
  mov dword [LOC + 28], 0
.md_cell:
  mov rax, [text]
  mov rbx, r12
.md_cell_end:
  cmp rbx, r14
  jae .md_cell_known
  cmp byte [rax + rbx], 9
  je .md_cell_known
  inc rbx
  jmp .md_cell_end
.md_cell_known:
  mov byte [rdi], ' '
  inc rdi
  mov rsi, r12
  mov rdx, rbx
  call md_paragraph
  mov word [rdi], " |"
  add rdi, 2
  inc dword [LOC + 28]
  cmp rbx, r14
  jae .md_cells_done
  lea r12, [rbx + 1]
  jmp .md_cell
.md_cells_done:
  mov byte [rdi], 10
  inc rdi
  cmp dword [LOC + 24], 0
  jne .md_row_done
  mov byte [rdi], '|'             ; the first row is the header: its rule
  inc rdi
  mov ecx, [LOC + 28]
.md_rule:
  mov dword [rdi], " ---"
  mov word [rdi + 4], " |"
  add rdi, 6
  dec ecx
  jnz .md_rule
  mov byte [rdi], 10
  inc rdi
.md_row_done:
  mov dword [LOC + 24], 1
  xor r13d, r13d
  xor r15d, r15d
  jmp .skip
.done:
  mov rsi, rdi
  mov rdi, [LOC]
  sub rsi, rdi
  call pal_print
  mov rdi, [LOC]
  call heap_free
  xor eax, eax
  EPILOG
.fail:
  mov eax, 1
  EPILOG
ENDPROC print_markdown

; type_char(edi=codepoint)
PROC type_char, 16
  mov r12d, edi
  call popup_close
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
  cmp dword [bar], BAR_CLOSED
  je .document
  call bar_char
  EPILOG
.document:
  cmp r12d, 9                     ; Tab at the start of a paragraph indents
  jne .typed
  call table_tab                  ; in a table: on to the next cell
  test eax, eax
  jnz .done
  mov edi, 1
  call tab_indent
  test eax, eax
  jnz .done
.typed:
  mov dword [warned], 0
  mov qword [message], 0
  mov dword [scrolled], 0
  call selection
  cmp rax, rdx
  je .no_selection
  mov rdi, [doc]
  mov rsi, rax
  call pt_style_at
  and eax, ST_FORMAT
  mov [typing], eax
.no_selection:
  call delete_selection
  mov edi, KIND_TYPING
  call checkpoint
  cmp r12d, ' '                   ; every word is its own undo step
  je .boundary
  cmp r12d, 10
  jne .group_done
.boundary:
  mov dword [last_kind], KIND_OTHER
.group_done:
  ; letters (and VNI digits) join the current syllable
  cmp dword [ime], 0
  je .plain
  mov eax, r12d
  or eax, 32
  sub eax, 'a'
  cmp eax, 25
  ja .not_letter
  cmp r12d, 0x80
  jb .compose
.not_letter:
  cmp dword [ime], 2
  jne .plain
  cmp dword [nkeys], 0
  je .plain
  mov eax, r12d
  sub eax, '0'
  cmp eax, 9
  ja .plain
.compose:
  cmp dword [nkeys], MAX_KEYS
  jae .plain
  cmp dword [nkeys], 0
  jne .extend
  mov rax, [cursor]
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
  mov r13, rax                    ; new length
  mov rdi, [syl_start]
  mov rsi, rdi
  add rsi, [syl_len]
  call delete_range
  mov rax, [syl_start]
  mov [cursor], rax
  lea rdi, [composed]
  mov rsi, r13
  call insert_bytes
  mov [syl_len], r13
  EPILOG
.plain:
  mov dword [nkeys], 0
  mov eax, r12d
  sub eax, 0x300                  ; a combining mark on its own
  cmp eax, 0x70
  jae .ordinary
  mov edi, r12d
  call join_mark
  test eax, eax
  jnz .done
.ordinary:
  mov edi, r12d
  lea rsi, [LOC]
  call utf8_encode
  test eax, eax
  jz .done
  lea rdi, [LOC]
  mov esi, eax
  call insert_bytes
.done:
  EPILOG
ENDPROC type_char

; x_of(rdi=line, rsi=position) -> eax=pixels from the left margin
PROC x_of
  LINE_PTR rbx, rdi
  mov r12, rsi
  mov edi, [rbx]
  mov esi, [rbx + 4]
  call img_of
  test rax, rax
  jz .text_line
  xor ecx, ecx
  mov edx, [rbx]
  cmp r12, rdx
  jbe .picture_x                  ; before it
  mov rdi, rax
  call img_size
  mov ecx, eax
.picture_x:
  mov eax, ecx
  add eax, [rbx + 16]
  EPILOG
.text_line:
  mov edi, [rbx]                  ; a row of a table: the cells have a fixed width
  mov r8, rdi
  mov r9d, [rbx + 4]
  mov r10, [text]
  xor r11d, r11d                  ; 1 if it has a tab at all
  xor ecx, ecx                    ; tabs before the position
.row_tabs:
  cmp r8, r9
  jae .row_scanned
  cmp byte [r10 + r8], 9
  jne .row_next
  mov r11d, 1
  cmp r8, r12
  jae .row_next
  inc ecx
  lea rdi, [r8 + 1]               ; where its cell starts
.row_next:
  inc r8
  jmp .row_tabs
.row_scanned:
  test r11d, r11d
  jz .plain_line
  mov r13d, ecx
  mov rsi, r12
  sub rsi, rdi
  call width_of
  mov r14d, eax
  mov eax, TABLE_CELL
  call scale
  imul eax, r13d
  add eax, r14d
  add eax, TABLE_PAD
  EPILOG
.plain_line:
  mov edi, [rbx]
  mov rsi, r12
  sub rsi, rdi
  call width_of
  add eax, [rbx + 16]
  mov ecx, [rbx + 20]
  or ecx, [rbx + 24]
  jz .done
  mov r8d, [rbx]                  ; count the stretched spaces before it
  mov r9d, [rbx + 28]
  cmp r9, r12
  cmova r9, r12
  mov r10, [text]
  xor edx, edx
.count:
  cmp r8, r9
  jae .counted
  cmp byte [r10 + r8], ' '
  jne .next
  inc edx
.next:
  inc r8
  jmp .count
.counted:
  mov ecx, [rbx + 24]
  cmp ecx, edx
  cmova ecx, edx
  add eax, ecx
  imul edx, [rbx + 20]
  add eax, edx
.done:
  EPILOG
ENDPROC x_of

; pos_in_line(rdi=line, esi=x from the margin) -> rax=nearest position
PROC pos_in_line, 16
  mov [LOC], esi
  mov [LOC + 8], rdi
  LINE_PTR rcx, rdi
  mov r13d, [rcx]                 ; position
  mov r14d, [rcx + 4]             ; end
.walk:
  cmp r13, r14
  jae .done
  mov rdi, r13
  call next_pos
  mov r15, rax                    ; after this cluster
  mov rdi, [LOC + 8]
  mov rsi, r13
  call x_of
  mov ebx, eax
  mov rdi, [LOC + 8]
  mov rsi, r15
  call x_of
  add eax, ebx
  sar eax, 1                      ; middle of the cluster
  cmp eax, [LOC]
  jge .done
  mov r13, r15
  jmp .walk
.done:
  mov rax, r13
  EPILOG
ENDPROC pos_in_line

; move_vertical(edi=-1 or 1): keep the horizontal position
PROC move_vertical, 16
  mov r15d, edi
  call layout
  call cursor_line
  mov r12, rax                    ; current line
  mov rdi, rax
  mov rsi, [cursor]
  call x_of
  mov [LOC], eax                  ; wanted x
  movsxd rax, r15d
  add rax, r12
  xor ecx, ecx                    ; pages may overshoot: stop at the ends
  test rax, rax
  cmovs rax, rcx
  mov rcx, [line_count]
  dec rcx
  cmp rax, rcx
  cmova rax, rcx
  cmp rax, r12
  je .done
  mov r12, rax
  mov rdi, r12
  mov esi, [LOC]
  call pos_in_line
  mov [cursor], rax
.done:
  EPILOG
ENDPROC move_vertical

; hit_test(edi=x, esi=y) -> rax=document position under the pointer
PROC hit_test
  mov r12d, edi
  mov r13d, esi
  call layout
  mov rax, [top_line]
  mov rcx, [line_count]
  dec rcx
  cmp rax, rcx
  cmova rax, rcx
  mov [top_line], rax
  call view_origin
  sub r13d, DOC_TOP
  add r13d, ecx                   ; y in document pixels
  xor ebx, ebx                    ; last line starting at or above y
.find:
  lea rax, [rbx + 1]
  cmp rax, [line_count]
  jae .found
  LINE_PTR rdx, rax
  cmp [rdx + 8], r13d
  jg .found
  mov rbx, rax
  jmp .find
.found:
  mov rdi, rbx
  mov esi, r12d
  sub esi, [left_x]
  call pos_in_line
  EPILOG
ENDPROC hit_test

; ribbon_command(edi=hit code): the buttons do what the shortcuts do
PROC ribbon_command
  test edi, edi
  jz .done
  cmp edi, UI_TAB_BASE
  jb .command
  sub edi, UI_TAB_BASE
  call ui_set_tab
  EPILOG
.command:
  cmp edi, CMD_BULLETS
  jb .shortcut
  call extra_command
  EPILOG
.shortcut:
  cmp edi, CMD_SAVEAS
  jne .letter
  mov edi, 'S'
  mov esi, MOD_CTRL | MOD_SHIFT
  call key
  EPILOG
.letter:
  lea rax, [command_keys - 1]
  movzx edi, byte [rax + rdi]
  mov esi, MOD_CTRL
  call key
.done:
  EPILOG
ENDPROC ribbon_command

; click(edi=x, esi=y, edx=extend the selection)
PROC click
  mov r14d, edx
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
  call ribbon_command
.popup_done:
  EPILOG
.no_popup:
  call dlg_active
  test eax, eax
  jz .no_dialog
  test r14d, r14d
  jnz .ignore                     ; no dragging inside a dialog
  mov ebx, eax
  mov edi, r12d
  mov esi, r13d
  call dlg_click
  mov edi, ebx
  mov esi, eax
  call dialog_done
  EPILOG
.no_dialog:
  cmp dword [font_menu], 0
  je .no_menu
  test r14d, r14d
  jnz .ignore
  mov edi, r12d
  mov esi, r13d
  call menu_click
  EPILOG
.no_menu:
  mov edi, r12d
  mov esi, r13d
  mov edx, [view_w]
  mov ecx, [view_h]
  call ui_backstage_click
  cmp eax, -1
  je .no_backstage
  cmp eax, UI_RECENT_BASE
  jb .backstage_command
  sub eax, UI_RECENT_BASE         ; a file of the recent list
  mov edi, eax
  lea rsi, [recent_path]
  call recent_copy
  test eax, eax
  jz .backstage_done
  mov edi, ACT_RECENT
  call request
.backstage_done:
  EPILOG
.backstage_command:
  mov edi, eax
  call ribbon_command             ; 0 does nothing
  EPILOG
.no_backstage:
  test r14d, r14d
  jz .pressed
  cmp dword [ruler_drag], 0
  je .no_margin
  mov edi, r12d
  call ruler_to
  EPILOG
.no_margin:
  cmp dword [zoom_drag], 0
  je .no_chrome                   ; a selection drag may end over them
  mov edi, r12d
  mov esi, [view_h]
  sub esi, 12
  call status_hit
  cmp eax, UI_ZOOM_BASE
  jl .ignore
  mov edi, eax
  call status_to
  EPILOG
.pressed:
  mov dword [ruler_drag], 0
  mov dword [zoom_drag], 0
  cmp dword [bar], BAR_CLOSED
  jne .no_status
  mov eax, [view_h]
  sub eax, STATUS_H
  cmp r13d, eax
  jl .no_status
  mov edi, r12d
  mov esi, r13d
  call status_hit
  cmp eax, UI_ZOOM_BASE
  jl .status_go
  mov dword [zoom_drag], 1
.status_go:
  mov edi, eax
  call status_to
  EPILOG
.no_status:
  cmp dword [page_view], 0
  je .no_chrome
  mov eax, r13d
  sub eax, RIBBON_H
  cmp eax, RULER_H
  jae .no_chrome
  call layout                     ; where the margins are now
  mov eax, [left_x]               ; on a margin handle?
  sub eax, r12d
  add eax, 6
  cmp eax, 12
  ja .not_left
  mov dword [ruler_drag], 1
  EPILOG
.not_left:
  mov eax, [left_x]
  add eax, [wrap_w]
  sub eax, r12d
  add eax, 6
  cmp eax, 12
  ja .ruler_done
  mov dword [ruler_drag], 2
.ruler_done:
  EPILOG
.no_chrome:
  mov eax, [view_w]
  sub eax, SCROLL_W + 6
  cmp r12d, eax
  jl .not_bar
  cmp r13d, RIBBON_H
  jl .not_bar
  test r14d, r14d
  jnz .not_bar                    ; a selection drag may end over the bar
  mov dword [bar_drag], 1
  mov edi, r13d
  call scroll_to
  EPILOG
.not_bar:
  mov edi, r12d
  mov esi, r13d
  mov edx, r14d
  cmp esi, RIBBON_H
  jge .document
  test edx, edx
  jnz .ignore                     ; dragging over the ribbon does nothing
  mov edx, esi
  mov esi, edi
  xor edi, edi                    ; hit test only
  mov ecx, edx
  mov edx, esi
  mov esi, [view_w]
  call ui_ribbon
  mov edi, eax
  call ribbon_command
.ignore:
  EPILOG
.document:
  call hit_test
  mov dword [typing], -1
  mov dword [nkeys], 0
  mov dword [last_kind], KIND_OTHER
  mov dword [scrolled], 0
  test r14d, r14d
  jz .fresh
  cmp qword [anchor], -1
  jne .move
  mov rcx, [cursor]
  mov [anchor], rcx
  jmp .move
.fresh:
  mov [anchor], rax
  mov rbx, rax
  call pal_ticks
  mov rcx, rax
  sub rcx, [click_time]
  mov [click_time], rax
  cmp rcx, DOUBLE_MS
  ja .single
  cmp rbx, [click_pos]
  jne .single
  mov qword [click_time], 0
  mov dword [dragging], 0         ; keep the word selected
  mov rdi, rbx
  call select_word
  EPILOG
.single:
  mov [click_pos], rbx
  mov rax, rbx
.move:
  mov [cursor], rax
  EPILOG
ENDPROC click

; is_adoc() -> eax=1 if the file name ends in .docf (or the old .adoc), any case
PROC is_adoc
  mov rdi, [filename]
  call cstr_len
  cmp rax, 5
  jb .no
  mov rsi, [filename]
  lea rsi, [rsi + rax - 5]
  lea rdi, [ext_adoc]
  call ends_with
  test eax, eax
  jnz .yes
  mov rdi, [filename]
  call cstr_len
  mov rsi, [filename]
  lea rsi, [rsi + rax - 5]
  lea rdi, [ext_adoc_old]
  call ends_with
  test eax, eax
  jz .no
.yes:
  mov eax, 1
  EPILOG
.no:
  xor eax, eax
  EPILOG
ENDPROC is_adoc

; ends_with(rsi=the last 5 bytes of a name, rdi=a 5 byte extension in lower case)
; -> eax=1 if they are equal, ignoring case
LEAF ends_with
  mov ecx, 5
.compare:
  mov al, [rsi]
  cmp al, 'A'
  jb .folded
  cmp al, 'Z'
  ja .folded
  add al, 32
.folded:
  cmp al, [rdi]
  jne .no
  inc rsi
  inc rdi
  dec ecx
  jnz .compare
  mov eax, 1
  ret
.no:
  xor eax, eax
  ret

; has_formatting() -> eax=1 if any character has a style (text synced)
LEAF has_formatting
  mov rax, [styles]
  mov rcx, [text_len]
.next:
  test rcx, rcx
  jz .no
  cmp dword [rax + rcx * 4 - 4], 0
  jne .yes
  dec rcx
  jmp .next
.yes:
  mov eax, 1
  ret
.no:
  xor eax, eax
  ret

; build_native() -> rax=file image or 0, rdx=length (text synced)
; "SFDOC1\0\0", u64 text length, text, u32 run count, {u32 length, u32 style}
PROC build_native
  xor eax, eax                    ; room for the pictures
  xor ecx, ecx
.size:
  cmp ecx, [img_count]
  jae .sized
  mov edx, ecx
  shl edx, 5
  lea r8, [img_tab]
  add rax, [r8 + rdx + IM_LEN]
  add rax, 4
  inc ecx
  jmp .size
.sized:
  mov rdi, [text_len]
  imul rdi, rdi, 9                ; worst case: one run per byte
  add rdi, 112 + 440              ; and the blocks after the runs
  add rdi, rax
  call heap_alloc
  test rax, rax
  jz .done
  mov rbx, rax
  lea rax, [magic_doc]
  mov rax, [rax]
  mov [rbx], rax
  mov rax, [text_len]
  mov [rbx + 8], rax
  lea rdi, [rbx + 16]
  mov rsi, [text]
  mov rcx, rax
  rep movsb
  mov r13, rdi                    ; run count goes here
  lea r14, [rdi + 4]              ; next run
  xor r12d, r12d                  ; position
  xor r15d, r15d                  ; runs
.run:
  cmp r12, [text_len]
  jae .finished
  mov rdi, r12
  mov rsi, [text_len]
  call run_end
  mov rcx, rax
  sub rcx, r12
  mov [r14], ecx
  mov rdx, [styles]
  mov ecx, [rdx + r12 * 4]
  mov [r14 + 4], ecx
  add r14, 8
  inc r15d
  mov r12, rax
  jmp .run
.finished:
  mov [r13], r15d
  cmp dword [page_setup], 0
  je .no_setup
  mov dword [r14], "PAGE"
  mov eax, [page_setup]
  mov [r14 + 4], eax
  add r14, 8
.no_setup:
  cmp dword [page_numbers], 0
  je .no_numbers
  mov dword [r14], "PGNO"
  mov dword [r14 + 4], 1
  add r14, 8
.no_numbers:
  cmp dword [head_len], 0
  je .no_head
  mov dword [r14], "HEAD"
  mov eax, [head_len]
  mov [r14 + 4], eax
  lea rdi, [r14 + 8]
  lea rsi, [head_text]
  mov ecx, eax
  rep movsb
  mov r14, rdi
.no_head:
  cmp dword [foot_len], 0
  je .no_foot
  mov dword [r14], "FOOT"
  mov eax, [foot_len]
  mov [r14 + 4], eax
  lea rdi, [r14 + 8]
  lea rsi, [foot_text]
  mov ecx, eax
  rep movsb
  mov r14, rdi
.no_foot:
  cmp byte [doc_font], 0
  je .no_font
  mov dword [r14], "FONT"
  xor ecx, ecx
.font_byte:
  lea rax, [doc_font]
  mov al, [rax + rcx]
  test al, al
  jz .font_end
  mov [r14 + rcx + 8], al
  inc ecx
  cmp ecx, 63
  jb .font_byte
.font_end:
  mov [r14 + 4], ecx
  lea r14, [r14 + rcx + 8]
.no_font:
  cmp dword [img_count], 0
  je .no_images
  mov dword [r14], "IMGS"
  mov eax, [img_count]
  mov [r14 + 8], eax
  lea rdi, [r14 + 12]
  xor r12d, r12d
.put_image:
  cmp r12d, [img_count]
  jae .images_done
  mov eax, r12d
  shl eax, 5
  lea r8, [img_tab]
  add r8, rax
  mov ecx, [r8 + IM_LEN]
  mov [rdi], ecx
  add rdi, 4
  mov rsi, [r8 + IM_DATA]
  rep movsb
  inc r12d
  jmp .put_image
.images_done:
  lea rax, [r14 + 8]
  mov rcx, rdi
  sub rcx, rax
  mov [r14 + 4], ecx              ; the length of the block
  mov r14, rdi
.no_images:
  mov rax, rbx
  mov rdx, r14
  sub rdx, rbx
.done:
  EPILOG
ENDPROC build_native

; save(): .adoc keeps formatting; anything else is plain UTF-8 with the line
; ends the file had
PROC save
  mov dword [warned], 0
  mov rax, [filename]
  cmp byte [rax], 0
  je .noname
  call sync_text
  cmp dword [native], 0
  jne .native
  call is_adoc
  test eax, eax
  jnz .native
  mov rbx, [text_len]
  mov rdi, rbx
  add rdi, rbx
  inc rdi
  call heap_alloc
  test rax, rax
  jz .fail
  mov r12, rax
  mov rsi, [text]
  mov rdi, rax
  mov rcx, rbx
.copy:
  test rcx, rcx
  jz .copied
  mov al, [rsi]
  inc rsi
  dec rcx
  cmp al, 0xEF                    ; a picture is not text: leave its mark out
  jne .not_mark
  cmp rcx, 2
  jb .not_mark
  cmp byte [rsi], 0xBF
  jne .not_mark
  cmp byte [rsi + 1], 0xBC
  jne .not_mark
  add rsi, 2
  sub rcx, 2
  jmp .copy
.not_mark:
  cmp al, 10
  jne .put
  cmp dword [crlf], 0
  je .put
  mov byte [rdi], 13
  inc rdi
.put:
  mov [rdi], al
  inc rdi
  jmp .copy
.copied:
  mov rdx, rdi
  sub rdx, r12
.write:
  mov rdi, [filename]
  mov rsi, r12
  call pal_write_file
  mov r13d, eax
  mov rdi, r12
  call heap_free
  test r13d, r13d
  jz .fail
  mov dword [dirty], 0
  lea rbx, [s_saved]
  cmp dword [native], 0
  jne .saved
  call is_adoc
  test eax, eax
  jnz .saved
  call has_formatting
  test eax, eax
  jz .saved
  lea rbx, [s_plain]
.saved:
  mov [message], rbx
  mov eax, 1
  EPILOG
.native:
  call build_native
  test rax, rax
  jz .fail
  mov r12, rax
  jmp .write                      ; rdx = length
.noname:
  lea rax, [s_noname]
  mov [message], rax
  xor eax, eax
  EPILOG
.fail:
  lea rax, [s_failed]
  mov [message], rax
  xor eax, eax
  EPILOG
ENDPROC save

; key(edi=K_* or Ctrl letter, esi=modifiers)
PROC key
  mov r12d, edi
  mov r13d, esi
  call popup_close
  call dlg_active
  test eax, eax
  jz .no_dialog
  test r13d, MOD_CTRL
  jnz .done                       ; shortcuts wait until the dialog closes
  mov ebx, eax
  mov edi, r12d
  call dlg_key
  mov edi, ebx
  mov esi, eax
  call dialog_done
  jmp .done
.no_dialog:
  mov edi, r12d
  mov esi, r13d
  call ui_backstage_key
  test eax, eax
  jnz .done
  cmp dword [font_menu], 0
  je .no_menu
  mov edi, -10
  cmp r12d, K_PGUP
  je .menu_moves
  mov edi, 10
  cmp r12d, K_PGDN
  je .menu_moves
  mov edi, -1
  cmp r12d, K_UP
  je .menu_moves
  mov edi, 1
  cmp r12d, K_DOWN
  je .menu_moves
  mov dword [font_menu], 0        ; any other key closes it
  jmp .done
.menu_moves:
  call menu_scroll
  jmp .done
.no_menu:
  cmp dword [bar], BAR_CLOSED
  je .no_bar
  call bar_key
  test eax, eax
  jnz .done
.no_bar:
  mov dword [nkeys], 0            ; any command ends the syllable
  mov qword [message], 0
  test r13d, MOD_CTRL
  jz .plain
  cmp r12d, 0x100
  jae .plain                      ; Ctrl+arrows, Ctrl+Home ...
  cmp r12d, 'L'
  je .left_align
  cmp r12d, 'M'
  je .centre_align
  cmp r12d, 'R'
  je .right_align
  cmp r12d, 'J'
  je .justify
  cmp r12d, 'N'
  je .new
  cmp r12d, 'O'
  je .open
  cmp r12d, 'S'
  je .save
  cmp r12d, 'E'
  je .ime
  cmp r12d, 'Z'
  je .undo
  cmp r12d, 'Y'
  je .redo
  cmp r12d, 'A'
  je .all
  cmp r12d, 'C'
  je .copy
  cmp r12d, 'X'
  je .cut
  cmp r12d, 'V'
  je .paste
  cmp r12d, 'F'
  je .find
  cmp r12d, 'H'
  je .find
  cmp r12d, 'P'
  je .export
  cmp r12d, 'T'
  je .theme
  cmp r12d, 'B'
  je .bold
  cmp r12d, 'I'
  je .italic
  cmp r12d, 'U'
  je .underline
  cmp r12d, 'G'
  je .grow
  cmp r12d, 'K'
  je .shrink
  jmp .done
.left_align:
  xor edi, edi
  jmp .align
.centre_align:
  mov edi, 1
  jmp .align
.right_align:
  mov edi, 2
  jmp .align
.justify:
  mov edi, 3
.align:
  call align_paragraphs
  jmp .done
.bold:
  mov edi, ST_BOLD
  call toggle
  jmp .done
.italic:
  mov edi, ST_ITALIC
  call toggle
  jmp .done
.underline:
  mov edi, ST_UNDERLINE
  call toggle
  jmp .done
.grow:
  mov edi, ST_SIZE
  mov esi, -1
  call restyle
  jmp .done
.shrink:
  mov edi, ST_SIZE
  mov esi, -2
  call restyle
  jmp .done
.export:
  call export_beside
  jmp .done
.find:
  call open_bar
  jmp .done
.theme:
  call ui_theme
  mov edi, eax
  xor edi, 1
  call ui_set_theme
  jmp .done
.copy:
  call copy_selection
  jmp .done
.cut:
  call copy_selection
  test eax, eax
  jz .done                        ; never delete what was not copied
  call delete_selection
  mov dword [last_kind], KIND_OTHER
  mov dword [scrolled], 0
  jmp .done
.paste:
  mov dword [scrolled], 0
  call paste
  mov dword [last_kind], KIND_OTHER
  jmp .done
.undo:
  mov rdi, [history]
  mov rsi, [doc]
  mov rdx, [cursor]
  call hist_undo
  jmp .restored
.redo:
  mov rdi, [history]
  mov rsi, [doc]
  mov rdx, [cursor]
  call hist_redo
.restored:
  cmp rax, -1
  je .done
  mov [cursor], rax
  mov qword [anchor], -1
  mov dword [last_kind], KIND_OTHER
  mov dword [scrolled], 0
  mov dword [dirty], 1
  jmp .done
.all:
  mov rdi, [doc]
  call pt_length
  mov [cursor], rax
  mov qword [anchor], 0
  jmp .done
.save:
  mov edi, r13d
  shr edi, 1
  and edi, 1                      ; MOD_SHIFT: save as
  call save_command
  jmp .done
.new:
  mov edi, ACT_NEW
  call request
  jmp .done
.open:
  mov edi, ACT_OPEN
  call request
  jmp .done
.ime:
  mov eax, [ime]
  inc eax
  cmp eax, IME_COUNT
  jb .set_ime
  xor eax, eax
.set_ime:
  mov [ime], eax
  jmp .done
.plain:
  mov dword [warned], 0
  mov dword [scrolled], 0
  cmp r12d, K_ESCAPE
  je .done
  cmp r12d, K_ENTER
  je .enter
  cmp r12d, K_F5
  je .done
  cmp r12d, K_BACK
  je .erase
  cmp r12d, K_DELETE
  je .erase
  ; a motion: Shift extends the selection, otherwise it is dropped
  mov dword [typing], -1
  mov dword [last_kind], KIND_OTHER
  test r13d, MOD_SHIFT
  jz .drop_selection
  cmp qword [anchor], -1
  jne .moving
  mov rax, [cursor]
  mov [anchor], rax
  jmp .moving
.drop_selection:
  mov qword [anchor], -1
  jmp .moving
.erase:
  cmp r12d, K_BACK
  jne .not_outdent_key
  mov edi, -1
  call tab_indent
  test eax, eax
  jnz .done
.not_outdent_key:
  call delete_selection
  test eax, eax
  jnz .done
  mov edi, KIND_ERASING
  call checkpoint
.moving:
  call sync_text
  mov rbx, [cursor]
  cmp r12d, K_LEFT
  je .left
  cmp r12d, K_RIGHT
  je .right
  cmp r12d, K_UP
  je .up
  cmp r12d, K_DOWN
  je .down
  cmp r12d, K_HOME
  je .home
  cmp r12d, K_END
  je .end
  cmp r12d, K_PGUP
  je .page_up
  cmp r12d, K_PGDN
  je .page_down
  cmp r12d, K_BACK
  je .back
  cmp r12d, K_DELETE
  je .delete
  jmp .done
.page_up:
  call page_lines
  neg eax
  mov edi, eax
  call move_vertical
  jmp .done
.page_down:
  call page_lines
  mov edi, eax
  call move_vertical
  jmp .done
.left:
  mov rdi, rbx
  test r13d, MOD_CTRL
  jz .left_one
  call word_left
  mov [cursor], rax
  jmp .done
.left_one:
  call prev_pos
  mov [cursor], rax
  jmp .done
.right:
  mov rdi, rbx
  test r13d, MOD_CTRL
  jz .right_one
  call word_right
  mov [cursor], rax
  jmp .done
.right_one:
  call next_pos
  mov [cursor], rax
  jmp .done
.up:
  mov edi, -1
  call move_vertical
  jmp .done
.down:
  mov edi, 1
  call move_vertical
  jmp .done
.home:
  test r13d, MOD_CTRL
  jz .line_home
  mov qword [cursor], 0
  jmp .done
.line_home:
  call layout
  call cursor_line
  LINE_PTR rcx, rax
  mov eax, [rcx]
  mov [cursor], rax
  jmp .done
.end:
  test r13d, MOD_CTRL
  jz .line_end
  mov rax, [text_len]
  mov [cursor], rax
  jmp .done
.line_end:
  call layout
  call cursor_line
  LINE_PTR rcx, rax
  mov edx, [rcx + 4]
  inc rax
  cmp rax, [line_count]
  jae .end_set
  cmp [rcx + 32], edx
  jne .end_set                    ; ends at a newline
  mov rdi, rdx                    ; wrapped: stay before the break
  call prev_pos
  mov rdx, rax
.end_set:
  mov [cursor], rdx
  jmp .done
.back:
  mov rdi, rbx
  test r13d, MOD_CTRL
  jz .back_one
  call word_left
  jmp .back_from
.back_one:
  call prev_pos
.back_from:
  mov rdi, rax
  mov rsi, rbx
  call delete_range
  jmp .done
.delete:
  mov rdi, rbx
  test r13d, MOD_CTRL
  jz .delete_one
  call word_right
  jmp .delete_to
.delete_one:
  call next_pos
.delete_to:
  mov rdi, rbx
  mov rsi, rax
  call delete_range
  jmp .done
.enter:
  test r13d, MOD_CTRL
  jz .plain_enter
  mov edi, 10                     ; Ctrl+Enter: the new paragraph starts a page
  call type_char
  mov edi, 12
  call type_char
  jmp .done
.plain_enter:
  call table_enter                ; in a table: a new row
  test eax, eax
  jnz .done
  call sync_text
  mov rbx, [cursor]
  mov rax, [text]
  test rbx, rbx
  jz .maybe_empty
  cmp byte [rax + rbx - 1], 10
  jne .newline
.maybe_empty:
  cmp rbx, [text_len]
  jae .empty
  cmp byte [rax + rbx], 10
  jne .newline
.empty:
  call current_style
  test eax, ST_LIST
  jz .newline
  mov edi, ST_LIST
  xor esi, esi
  call para_attr
  jmp .done
.newline:
  mov edi, 10
  call type_char
.done:
  EPILOG
ENDPROC key

; draw_string(rdi=cstr, esi=x, edx=baseline, ecx=colour)
PROC draw_string, 16
  mov rbx, rdi
  mov r12d, esi
  mov r13d, edx
  mov r14d, ecx
  call cstr_len
  mov rdi, [cmds]
  mov esi, r12d
  mov edx, r13d
  mov rcx, rbx
  mov r8, rax
  mov r9d, r14d
  call cmd_text
  EPILOG
ENDPROC draw_string

; highlight(rdi=line, esi=top): selection background of one line
PROC highlight, 16
  mov r12, rdi
  mov [LOC], esi
  call selection
  LINE_PTR rcx, r12
  mov r8d, [rcx + 12]
  mov [LOC + 4], r8d              ; height
  mov r8d, [rcx]
  mov r9d, [rcx + 4]
  cmp rax, r8
  cmovb rax, r8
  cmp rdx, r9
  cmova rdx, r9
  cmp rax, rdx
  jae .done
  mov r15, rdx
  mov rdi, r12
  mov rsi, rax
  call x_of
  mov ebx, eax
  mov rdi, r12
  mov rsi, r15
  call x_of
  sub eax, ebx
  mov ecx, eax
  mov rdi, [cmds]
  mov esi, [left_x]
  add esi, ebx
  mov edx, [LOC]
  mov r8d, [LOC + 4]
  mov r9d, SELECTION
  call cmd_rect
.done:
  EPILOG
ENDPROC highlight

; draw_bar(): "Find: ...  Replace with: ..." in the status bar
PROC draw_accent_note
  cmp dword [plain_find], 0
  je .done
  lea rdi, [s_accents]
  mov esi, [view_w]
  sub esi, 200
  mov edx, [view_h]
  sub edx, 7
  mov ecx, STATUS_INK
  call draw_string
.done:
  EPILOG
ENDPROC draw_accent_note

PROC draw_bar, 16
  call draw_accent_note
  mov ebx, 12                     ; x
  cmp dword [bar], BAR_HEADER
  jb .find_fields
  lea r15, [s_head_label]         ; a header or a footer: one field
  lea r13, [head_text]
  mov r14d, [head_len]
  cmp dword [bar], BAR_HEADER
  je .head_set
  lea r15, [s_foot_label]
  lea r13, [foot_text]
  mov r14d, [foot_len]
.head_set:
  mov eax, [bar]
  mov [LOC], eax
  jmp .field
.find_fields:
  lea r15, [s_find]
  lea r13, [query]
  mov r14d, [query_len]
  mov dword [LOC], BAR_FIND
.field:
  mov rdi, r15
  mov esi, ebx
  mov edx, [view_h]
  sub edx, 7
  mov ecx, STATUS_INK
  call draw_string
  mov rdi, r15
  call cstr_len
  mov rdi, r15
  mov rsi, rax
  mov edx, 14
  call text_measure
  lea ebx, [rbx + rax + 8]
  mov rdi, [cmds]
  mov esi, ebx
  mov edx, [view_h]
  sub edx, 7
  mov rcx, r13
  mov r8d, r14d
  mov r9d, STATUS_INK
  call cmd_text
  mov rdi, r13
  mov esi, r14d
  mov edx, 14
  call text_measure
  add ebx, eax
  mov eax, [LOC]
  cmp eax, [bar]
  jne .next
  mov rdi, [cmds]                 ; caret of the active field
  lea esi, [rbx + 1]
  mov edx, [view_h]
  sub edx, STATUS_H - 5
  mov ecx, 2
  mov r8d, STATUS_H - 10
  mov r9d, STATUS_INK
  call cmd_rect
.next:
  cmp dword [LOC], BAR_FIND
  jne .done
  mov dword [LOC], BAR_REPLACE
  lea r15, [s_replace]
  lea r13, [repl]
  mov r14d, [repl_len]
  add ebx, 28
  jmp .field
.done:
  mov rdi, [message]
  test rdi, rdi
  jz .out
  lea esi, [rbx + 28]
  mov edx, [view_h]
  sub edx, 7
  mov ecx, STATUS_INK
  call draw_string
.out:
  EPILOG
ENDPROC draw_bar

; colour_of(edi=style) -> eax ; changes only rax and r11, so callers may keep
; argument registers across the call
LEAF colour_of
  mov eax, edi
  shr eax, 8
  and eax, 7
  jz .ink
  lea r11, [g_palette]
  mov eax, [r11 + rax * 4]
  ret
.ink:
  mov eax, INK
  ret

; list_number(rdi=paragraph start) -> eax: its place in the numbered list
LEAF list_number
  mov eax, 1
  mov r8, [text]
  mov r9, [styles]
.previous:
  test rdi, rdi
  jz .done
  dec rdi                          ; the newline before it
.start:
  test rdi, rdi
  jz .check
  cmp byte [r8 + rdi - 1], 10
  je .check
  dec rdi
  jmp .start
.check:
  mov ecx, [r9 + rdi * 4]
  and ecx, ST_LIST
  cmp ecx, 2 << 11
  jne .done
  inc eax
  jmp .previous
.done:
  ret

; draw_marker(rdi=line, esi=baseline): bullet or number of a list item
PROC draw_marker, 16
  mov [LOC], esi
  LINE_PTR rbx, rdi
  mov r12d, [rbx]
  test r12, r12
  jz .first
  mov rax, [text]
  cmp byte [rax + r12 - 1], 10
  jne .done                        ; a wrapped line has no marker
.first:
  mov rdi, r12
  call style_at
  mov r13d, eax
  test r13d, ST_LIST
  jz .done
  mov edi, r13d
  and edi, ~(ST_BOLD | ST_ITALIC)
  call font_param
  mov rdi, [cmds]
  mov esi, eax
  call cmd_font_size
  lea r14, [s_bullet]
  mov r15d, 3                      ; bytes
  mov eax, r13d
  and eax, ST_LIST
  cmp eax, 2 << 11
  jne .draw
  mov rdi, r12
  call list_number
  mov esi, eax
  lea rdi, [marker]
  call fmt_dec
  mov byte [rax], '.'
  inc rax
  lea r14, [marker]
  mov r15, rax
  sub r15, r14
.draw:
  mov edi, r13d
  call colour_of
  mov r9d, eax
  mov rdi, [cmds]
  mov esi, [rbx + 16]
  add esi, [left_x]
  add esi, 6 - LIST_INDENT
  mov edx, [LOC]
  mov rcx, r14
  mov r8, r15
  call cmd_text
.done:
  EPILOG
ENDPROC draw_marker

; url_trim(rdi=start, rsi=end) -> rax=start, rdx=end of the web address in text[start .. end)
; (brackets and quotes round it, and the punctuation after it, are not part of it); rax=-1
; if it is not an address: http:// or https:// and something after it. The text is synced.
PROC url_trim
  mov r8, [text]
.lead:                            ; "(http://..." and the like
  cmp rdi, rsi
  jae .no
  movzx eax, byte [r8 + rdi]
  cmp al, '('
  je .skip_lead
  cmp al, '['
  je .skip_lead
  cmp al, '{'
  je .skip_lead
  cmp al, '<'
  je .skip_lead
  cmp al, '"'
  je .skip_lead
  cmp al, 0x27
  jne .trail
.skip_lead:
  inc rdi
  jmp .lead
.trail:
  cmp rsi, rdi
  jbe .no
  movzx eax, byte [r8 + rsi - 1]
  cmp al, '.'
  je .cut
  cmp al, ','
  je .cut
  cmp al, ';'
  je .cut
  cmp al, ':'
  je .cut
  cmp al, '!'
  je .cut
  cmp al, '?'
  je .cut
  cmp al, ')'
  je .cut
  cmp al, ']'
  je .cut
  cmp al, '}'
  je .cut
  cmp al, '>'
  je .cut
  cmp al, '"'
  je .cut
  cmp al, 0x27
  jne .have
.cut:
  dec rsi
  jmp .trail
.have:
  mov rcx, rsi
  sub rcx, rdi
  cmp rcx, 9                      ; "http://" and at least a letter
  jb .no
  cmp rcx, 1000
  ja .no
  mov eax, [r8 + rdi]
  or eax, 0x20202020
  cmp eax, "http"
  jne .no
  cmp byte [r8 + rdi + 4], ':'
  jne .secure
  cmp byte [r8 + rdi + 5], '/'
  jne .no
  cmp byte [r8 + rdi + 6], '/'
  jne .no
  jmp .yes
.secure:
  movzx eax, byte [r8 + rdi + 4]
  or al, 0x20
  cmp al, 's'
  jne .no
  cmp byte [r8 + rdi + 5], ':'
  jne .no
  cmp byte [r8 + rdi + 6], '/'
  jne .no
  cmp byte [r8 + rdi + 7], '/'
  jne .no
.yes:
  mov rax, rdi
  mov rdx, rsi
  EPILOG
.no:
  mov rax, -1
  EPILOG
ENDPROC url_trim

; url_at(rdi=position) -> rax=start, rdx=end of the web address the position is in, or rax=-1
PROC url_at
  mov r12, rdi
  mov r13, [text]
  mov r14, [text_len]
  cmp r12, r14
  ja .no
  mov rdi, r12                    ; the word round it: from the space before to the space after
  xor ecx, ecx
.back:
  test rdi, rdi
  jz .back_done
  cmp byte [r13 + rdi - 1], ' '
  jbe .back_done
  dec rdi
  inc ecx
  cmp ecx, 1100
  jb .back
  jmp .no
.back_done:
  mov rsi, r12
  xor ecx, ecx
.forward:
  cmp rsi, r14
  jae .forward_done
  cmp byte [r13 + rsi], ' '
  jbe .forward_done
  inc rsi
  inc ecx
  cmp ecx, 1100
  jb .forward
  jmp .no
.forward_done:
  call url_trim
  cmp rax, -1
  je .no
  cmp r12, rax
  jb .no
  cmp r12, rdx
  ja .no
  EPILOG
.no:
  mov rax, -1
  EPILOG
ENDPROC url_at

; link_click(edi=x, esi=y) -> eax=1 if the pointer was on a web address, now opened
PROC link_click
  mov r12d, edi
  mov r13d, esi
  call sync_text
  mov edi, r12d
  mov esi, r13d
  call hit_test
  mov rdi, rax
  call url_at
  cmp rax, -1
  je .no
  mov rcx, rdx
  sub rcx, rax
  mov rsi, [text]
  add rsi, rax
  lea rdi, [url_buf]
  rep movsb
  mov byte [rdi], 0
  lea rdi, [url_buf]
  call pal_open_url
  mov eax, 1
  EPILOG
.no:
  xor eax, eax
  EPILOG
ENDPROC link_click

; draw_links(edi=line, esi=its baseline): a blue line under each web address on it
PROC draw_links, 32
  mov r12d, edi
  mov [LOC], esi
  mov rax, r12
  LINE_PTR rbx, rax
  mov r13d, [rbx]                 ; start of the line
  mov r14d, [rbx + 4]             ; its end
  mov r15, [text]
  mov rdx, r13                    ; a web address may have begun on the line before
.back:
  test rdx, rdx
  jz .scan
  cmp byte [r15 + rdx - 1], ' '
  jbe .scan
  dec rdx
  jmp .back
.scan:
  mov [LOC + 8], rdx              ; where the next word may start
.word:
  mov rdx, [LOC + 8]
  mov r15, [text]
.space:
  cmp rdx, r14
  jae .done
  cmp byte [r15 + rdx], ' '
  ja .start
  inc rdx
  jmp .space
.start:
  mov rdi, rdx                    ; the word: up to the next space, past the end of the line too
  mov rsi, rdx
  mov rcx, [text_len]
.end:
  cmp rsi, rcx
  jae .word_end
  cmp byte [r15 + rsi], ' '
  jbe .word_end
  inc rsi
  jmp .end
.word_end:
  mov [LOC + 8], rsi
  call url_trim
  cmp rax, -1
  je .word
  cmp rax, r13                    ; only the part on this line
  cmovb rax, r13
  cmp rdx, r14
  cmova rdx, r14
  cmp rax, rdx
  jae .word
  mov [LOC + 16], rax
  mov [LOC + 24], rdx
  mov rdi, r12
  mov rsi, rax
  call x_of
  mov ebx, eax
  mov rdi, r12
  mov rsi, [LOC + 24]
  call x_of
  sub eax, ebx
  jle .word
  add ebx, [left_x]
  mov ecx, eax
  mov rdi, [cmds]
  mov esi, ebx
  mov edx, [LOC]
  add edx, 2
  mov r8d, 1
  mov r9d, LINK_COLOUR
  call cmd_rect
  jmp .word
.done:
  EPILOG
ENDPROC draw_links

; draw_line(rdi=line, esi=top): each run in its own face and size
PROC draw_line, 48
  mov [LOC], esi
  mov [LOC + 16], rdi
  LINE_PTR rax, rdi
  mov edi, [rax]
  mov esi, [rax + 4]
  call img_of
  test rax, rax
  jz .text_line
  mov r12, rax
  mov rdi, rax
  call img_size
  mov [LOC + 24], eax             ; the box: x y w h
  mov [LOC + 28], edx
  mov rax, [LOC + 16]
  LINE_PTR rcx, rax
  mov eax, [left_x]
  add eax, [rcx + 16]
  mov [LOC + 32], eax
  mov eax, [LOC]
  add eax, IMAGE_BAR
  mov [LOC + 36], eax
  mov eax, [LOC + 24]
  mov [LOC + 40], eax
  mov eax, [LOC + 28]
  mov [LOC + 44], eax
  mov rdi, [cmds]
  lea rsi, [LOC + 32]
  mov rdx, r12
  call cmd_image
  EPILOG
.text_line:
  mov rdi, [LOC + 16]
  LINE_PTR rax, rdi
  mov ecx, [rax + 20]
  or ecx, [rax + 24]
  mov [LOC + 12], ecx             ; justified?
  mov r12d, [rax]                 ; position
  mov r13d, [rax + 4]             ; end
  mov eax, [rax + 12]
  imul eax, eax, 19               ; common baseline at 19/26 of the line
  xor edx, edx
  mov ecx, 26
  div ecx
  add eax, [LOC]
  mov [LOC + 4], eax              ; baseline
  mov rdi, [LOC + 16]
  mov esi, eax
  call draw_marker
  xor ecx, ecx                    ; a row of a table: the borders first
  mov rax, r12
  mov r8, [text]
.border_count:
  cmp rax, r13
  jae .border_counted
  cmp byte [r8 + rax], 9
  jne .border_next
  inc ecx
.border_next:
  inc rax
  jmp .border_count
.border_counted:
  test ecx, ecx
  jz .run
  inc ecx                         ; cells
  mov [LOC + 32], ecx
  mov eax, TABLE_CELL
  call scale
  mov [LOC + 28], eax
  mov rax, [LOC + 16]
  LINE_PTR rdx, rax
  mov eax, [rdx + 12]
  mov [LOC + 36], eax
  mov dword [LOC + 24], 0
.border_vertical:
  mov eax, [LOC + 24]
  cmp eax, [LOC + 32]
  ja .border_horizontal
  imul eax, [LOC + 28]
  add eax, [left_x]
  mov esi, eax
  mov edx, [LOC]
  mov ecx, 1
  mov r8d, [LOC + 36]
  mov r9d, TABLE_LINE
  mov rdi, [cmds]
  call cmd_rect
  inc dword [LOC + 24]
  jmp .border_vertical
.border_horizontal:
  mov eax, [LOC + 32]
  imul eax, [LOC + 28]
  inc eax
  mov [LOC + 40], eax
  mov rdi, [cmds]
  mov esi, [left_x]
  mov edx, [LOC]
  mov ecx, eax
  mov r8d, 1
  mov r9d, TABLE_LINE
  call cmd_rect
  mov rdi, [cmds]
  mov esi, [left_x]
  mov edx, [LOC]
  add edx, [LOC + 36]
  dec edx
  mov ecx, [LOC + 40]
  mov r8d, 1
  mov r9d, TABLE_LINE
  call cmd_rect
.run:
  cmp r12, r13
  jae .done
  mov rdi, [LOC + 16]
  mov rsi, r12
  call x_of
  mov ebx, [left_x]
  add ebx, eax
  mov rdi, r12
  mov rsi, r13
  call draw_run_end
  mov r14, rax
  mov rax, [text]
  cmp byte [rax + r12], 9
  je .advance                     ; a border, not a glyph
  cmp dword [LOC + 12], 0
  je .have_end
  mov rax, [text]
  mov rcx, r12
.space:
  inc rcx
  cmp rcx, r14
  jae .have_end
  cmp byte [rax + rcx - 1], ' '
  jne .space
  mov r14, rcx
.have_end:
  mov rax, [styles]
  mov r15d, [rax + r12 * 4]
  mov edi, r15d
  call font_param
  mov rdi, [cmds]
  mov esi, eax
  call cmd_font_size
  test r15d, ST_MARK
  jz .unmarked
  mov rdi, r12
  mov rsi, r14
  sub rsi, r12
  call width_of
  mov ecx, eax
  mov rax, [LOC + 16]
  LINE_PTR rdx, rax
  mov r8d, [rdx + 12]             ; the line's height
  mov rdi, [cmds]
  mov esi, ebx
  mov edx, [LOC]
  mov r9d, MARK_COLOUR
  call cmd_rect
.unmarked:
  mov rdi, [cmds]
  mov esi, ebx
  mov edx, [LOC + 4]
  mov rcx, [text]
  add rcx, r12
  mov r8, r14
  sub r8, r12
  mov edi, r15d
  call colour_of
  mov r9d, eax
  mov rdi, [cmds]
  call cmd_text
  mov rdi, r12
  mov rsi, r14
  sub rsi, r12
  call width_of
  mov [LOC + 8], eax
  test r15d, ST_UNDERLINE
  jz .advance
  mov rdi, [cmds]
  mov esi, ebx
  mov edx, [LOC + 4]
  add edx, 2
  mov ecx, eax
  mov r8d, 1
  mov edi, r15d
  call colour_of
  mov r9d, eax
  mov rdi, [cmds]
  call cmd_rect
.advance:
  mov r12, r14
  jmp .run
.done:
  mov rdi, [LOC + 16]            ; web addresses on the line are underlined
  mov esi, [LOC + 4]
  call draw_links
  EPILOG
ENDPROC draw_line

; update_title(): "*name - semfice word"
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
.base:                            ; the part after the last separator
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
  lea rsi, [s_apptitle]
.tail:
  mov al, [rsi]
  mov [rbx], al
  inc rsi
  inc rbx
  test al, al
  jnz .tail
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

; surface_now() -> rax=the surface to draw on
PROC surface_now
  cmp dword [offscreen], 0
  jne .image
  call win_surface
  EPILOG
.image:
  lea rax, [canvas]
  EPILOG
ENDPROC surface_now

; render_to(rdi=path) -> eax=0 on success
; offscreen_window() -> eax=1: an 800 x 600 picture to draw into
PROC offscreen_window
  mov edi, 800 * 600 * 4
  call heap_alloc
  test rax, rax
  jz .fail
  mov [canvas + SF_PIXELS], rax
  mov dword [canvas + SF_W], 800
  mov dword [canvas + SF_H], 600
  mov dword [canvas + SF_STRIDE], 800
  mov dword [offscreen], 1
  mov dword [mouse_x], -1
  mov dword [mouse_y], -1
  call cmd_new
  mov [cmds], rax
  test rax, rax
  jz .fail
  mov eax, 1
  EPILOG
.fail:
  xor eax, eax
  EPILOG
ENDPROC offscreen_window

PROC print_words, 48              ; -> eax=0
  call sync_text
  call word_count
  mov rsi, rax
  lea rdi, [LOC]
  call fmt_dec
  mov byte [rax], 10
  lea rdi, [LOC]
  sub rax, rdi
  lea rsi, [rax + 1]
  call pal_print
  xor eax, eax
  EPILOG
ENDPROC print_words

%define BENCH_KEYS 200

; bench(): type in the middle of the document, painting after every key as
; the window does, and print the average time
PROC bench, 48
  call fit_pages
  call offscreen_window
  test eax, eax
  jz .fail
  call sync_text
  mov rax, [text_len]
  shr rax, 1
  mov rcx, [text]
.end_of_paragraph:
  cmp rax, [text_len]
  jae .there
  cmp byte [rcx + rax], 10
  je .there
  inc rax
  jmp .end_of_paragraph
.there:
  mov [cursor], rax
  call redraw
  call pal_ticks
  mov r12, rax
  xor ebx, ebx
.key:
  mov edi, 'a'
  mov eax, ebx
  and eax, 7
  cmp eax, 7
  jne .typed
  mov edi, ' '
.typed:
  call type_char
  call redraw
  inc ebx
  cmp ebx, BENCH_KEYS
  jb .key
  call pal_ticks
  sub rax, r12
  imul rax, rax, 1000 / BENCH_KEYS
  mov rsi, rax
  lea rdi, [LOC]
  call fmt_dec
  mov rdi, rax
  lea rsi, [s_per_key]
  call put_word
  lea rdi, [LOC]
  sub rax, rdi
  mov rsi, rax
  call pal_print
  xor eax, eax
  EPILOG
.fail:
  mov eax, 1
  EPILOG
ENDPROC bench

PROC render_to
  mov r12, rdi
  call offscreen_window
  test eax, eax
  jz .fail
  call redraw
  mov edi, 800 * 600 * 4 + 54
  call heap_alloc
  test rax, rax
  jz .fail
  mov r13, rax
  lea rdi, [canvas]
  mov rsi, rax
  call gfx_bmp_encode
  mov rdi, r12
  mov rsi, r13
  mov rdx, rax
  call pal_write_file
  xor eax, 1
  EPILOG
.fail:
  mov eax, 1
  EPILOG
ENDPROC render_to

; inside_window(edi=x, esi=y, edx=w, ecx=h): present it if it is on screen
PROC inside_window
  test edi, edi
  js .done
  test esi, esi
  js .done
  mov eax, edi
  add eax, edx
  cmp eax, [view_w]
  jg .done
  mov eax, esi
  add eax, ecx
  cmp eax, [view_h]
  jg .done
  call win_present
.done:
  EPILOG
ENDPROC inside_window

; blink(): the timer fired
PROC blink
  call dlg_active
  test eax, eax
  jnz .done
  cmp dword [bar], BAR_CLOSED
  jne .done
  xor dword [caret_off], 1
  mov dword [blinking], 1
  call redraw
  mov dword [blinking], 0
.done:
  EPILOG
ENDPROC blink

; redraw(): lay out, keep the cursor visible, paint the whole window
; a sheet at esi, edx sized ecx, r8d: a soft shadow, a thin border, the paper
%macro push_page 0
  mov [LOC], esi
  mov [LOC + 4], edx
  mov [LOC + 8], ecx
  mov [LOC + 12], r8d
  add esi, 3
  add edx, 3
  mov r9d, 0x38000000
  call cmd_rect
  mov rdi, [cmds]
  mov esi, [LOC]
  mov edx, [LOC + 4]
  mov ecx, [LOC + 8]
  mov r8d, [LOC + 12]
  dec esi
  dec edx
  add ecx, 2
  add r8d, 2
  mov r9d, 0xFFBEBEBE
  call cmd_rect
  mov rdi, [cmds]
  mov esi, [LOC]
  mov edx, [LOC + 4]
  mov ecx, [LOC + 8]
  mov r8d, [LOC + 12]
  mov r9d, PAPER
  call cmd_rect
%endmacro

; draw_pages(): grey around white sheets (r13d of the caller = view origin)
; draw_mark(rdi=text, esi=its length, edx=baseline, ecx=0 centred on the page, 1 at the
; right margin)
PROC draw_mark
  mov r12, rdi
  mov r13d, esi
  mov r14d, edx
  mov r15d, ecx
  mov rdi, r12
  mov esi, r13d
  mov edx, 14
  call text_measure
  mov ebx, [wrap_w]
  test r15d, r15d
  jnz .right
  add ebx, [page_m]
  add ebx, [page_m]
  sub ebx, eax
  shr ebx, 1
  mov esi, [left_x]
  sub esi, [page_m]
  add esi, ebx
  jmp .draw
.right:
  sub ebx, eax
  mov esi, [left_x]
  add esi, ebx
.draw:
  mov rdi, r12
  mov edx, r14d
  mov ecx, [g_tokens + TK_MUTED * 4]
  call draw_string
  EPILOG
ENDPROC draw_mark

; draw_page_marks(edi=top of the page on the screen, esi=its number)
PROC draw_page_marks, 32
  mov r12d, edi
  mov r13d, esi
  cmp dword [page_numbers], 0
  jne .some
  cmp dword [head_len], 0
  jne .some
  cmp dword [foot_len], 0
  je .done
.some:
  mov rdi, [cmds]
  mov esi, 14
  call cmd_font_size
  mov r14d, [page_m]              ; the baselines: in the margins, over the text and under it
  shr r14d, 1
  mov eax, [head_len]
  test eax, eax
  jz .no_head
  lea rdi, [head_text]
  mov byte [rdi + rax], 0
  mov esi, eax
  lea edx, [r12 + r14 + 5]
  xor ecx, ecx
  call draw_mark
.no_head:
  mov r15d, [page_h]
  add r15d, r12d
  sub r15d, r14d
  add r15d, 5                     ; the baseline of the foot
  mov eax, [foot_len]
  test eax, eax
  jz .no_foot
  lea rdi, [foot_text]
  mov byte [rdi + rax], 0
  mov esi, eax
  mov edx, r15d
  xor ecx, ecx
  call draw_mark
.no_foot:
  cmp dword [page_numbers], 0
  je .done
  mov esi, r13d
  lea rdi, [LOC]
  call fmt_dec
  mov byte [rax], 0
  lea rdx, [LOC]
  sub rax, rdx
  mov esi, eax
  lea rdi, [LOC]
  mov edx, r15d
  xor ecx, ecx
  cmp dword [foot_len], 0
  je .number_centred
  mov ecx, 1                      ; beside a footer: at the right
.number_centred:
  call draw_mark
.done:
  EPILOG
ENDPROC draw_page_marks

PROC draw_pages, 16
  call view_origin
  mov r13d, ecx
  mov rdi, [cmds]
  xor esi, esi
  mov edx, RIBBON_H
  mov ecx, [view_w]
  mov r8d, [view_h]
  mov r9d, DESK_LIGHT
  cmp dword [theme_now], 0
  je .desk
  mov r9d, DESK_DARK
.desk:
  call cmd_rect
  mov eax, [page_h]
  add eax, PAGE_GAP
  mov r14d, eax                   ; from one page to the next
  mov eax, r13d
  xor edx, edx
  div r14d
  imul eax, r14d
  mov r12d, eax                   ; document y of the page
  ; as far as the text goes, plus the page it is on
  mov rax, [line_count]
  dec rax
  LINE_PTR rcx, rax
  mov r15d, [rcx + 8]             ; top of the last line
.page:
  cmp r12d, r15d
  jg .done
  mov edx, r12d
  sub edx, r13d
  add edx, DOC_TOP
  cmp edx, [view_h]
  jge .done
  mov rdi, [cmds]
  mov esi, [left_x]
  sub esi, [page_m]
  mov ecx, [wrap_w]
  add ecx, [page_m]
  add ecx, [page_m]
  mov r8d, [page_h]
  push_page
  mov edi, r12d                   ; the head, the foot and the number of this page
  sub edi, r13d
  add edi, DOC_TOP
  mov eax, r12d
  xor edx, edx
  div r14d
  lea esi, [rax + 1]
  call draw_page_marks
  add r12d, r14d
  jmp .page
.done:
  EPILOG
ENDPROC draw_pages

PROC redraw
  cmp dword [has_window], 0
  je .not_noted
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
  call layout

  call cursor_line
  mov r12, rax                    ; cursor line
  mov r13d, [view_h]
  sub r13d, DOC_TOP + STATUS_H    ; height available to the document
  mov rax, [line_count]
  dec rax
  cmp [top_line], rax
  jbe .in_range
  mov [top_line], rax
.in_range:
  cmp dword [scrolled], 0
  jne .scrolled
  cmp r12, [top_line]
  jae .below
  mov [top_line], r12
.below:
  mov rax, [top_line]
  cmp rax, r12
  jae .scrolled
  call view_origin
  LINE_PTR rdx, r12
  mov eax, [rdx + 8]
  add eax, [rdx + 12]
  sub eax, ecx                    ; bottom of the cursor line in the view
  cmp eax, r13d
  jle .scrolled
  inc qword [top_line]
  jmp .below
.scrolled:

  mov rdi, [cmds]
  call cmd_reset
  mov rdi, [cmds]
  xor esi, esi
  xor edx, edx
  mov ecx, [view_w]
  mov r8d, [view_h]
  mov r9d, PAPER
  call cmd_rect
  call view_origin
  mov r13d, ecx                   ; document y at the top of the view
  call ui_theme
  mov [theme_now], eax
  cmp dword [page_view], 0
  je .paper_done
  xor edi, edi
  call ui_set_theme
  call draw_pages
.paper_done:
  mov rdi, [cmds]
  mov esi, FONT_PX
  call cmd_font_size

  mov r14, [top_line]             ; line
.line:
  cmp r14, [line_count]
  jae .cursor
  LINE_PTR rax, r14
  mov r15d, [rax + 8]
  sub r15d, r13d
  add r15d, DOC_TOP               ; top of the line on screen
  mov eax, [view_h]
  sub eax, STATUS_H
  cmp r15d, eax
  jge .cursor
  mov rdi, r14
  mov esi, r15d
  call highlight
  mov rdi, r14
  mov esi, r15d
  call mark_found
  mov rdi, r14
  mov esi, r15d
  call draw_line
  inc r14
  jmp .line

.cursor:
  cmp r12, [top_line]
  jb .status                      ; scrolled out of view
  cmp r12, r14
  jae .status
  LINE_PTR rax, r12
  mov r15d, [rax + 8]
  sub r15d, r13d
  add r15d, DOC_TOP
  mov r14d, [rax + 12]
  mov rdi, r12
  mov rsi, [cursor]
  call x_of
  mov esi, [left_x]
  add esi, eax
  mov edx, r15d
  mov [caret_rect], esi
  mov [caret_rect + 4], edx
  mov dword [caret_rect + 8], 2
  lea eax, [r14 - 2]
  mov [caret_rect + 12], eax
  cmp dword [caret_off], 0
  jne .status
  mov rdi, [cmds]
  mov ecx, 2
  lea r8d, [r14 - 2]
  mov r9d, ACCENT
  call cmd_rect

.status:
  mov edi, [theme_now]            ; the rest of the window follows the theme
  call ui_set_theme
  call draw_ruler
  call draw_scrollbar
  mov rdi, [cmds]                 ; the ribbon is drawn over the document
  mov esi, [view_w]
  mov edx, [mouse_x]
  mov ecx, [mouse_y]
  call ui_ribbon
  mov rdi, [cmds]
  xor esi, esi
  mov edx, [view_h]
  sub edx, STATUS_H
  mov ecx, [view_w]
  mov r8d, STATUS_H
  mov r9d, STATUS
  call cmd_rect
  mov rdi, [cmds]
  mov esi, 14
  call cmd_font_size
  cmp dword [bar], BAR_CLOSED
  je .normal_status
  call draw_bar
  jmp .paint
.normal_status:
  mov rdi, [cmds]
  mov esi, [view_w]
  mov edx, [view_h]
  mov ecx, [ime]
  mov r8d, [zoom_index]
  inc r8d
  mov r9d, 1
  call ui_status
  mov rdi, [cmds]
  mov esi, 12
  call cmd_font_size
  call draw_page_number
  call draw_word_count
  mov rdi, [message]
  test rdi, rdi
  jz .paint
  mov esi, 286
  mov edx, [view_h]
  sub edx, 7
  mov ecx, STATUS_INK
  call draw_string
.paint:
  call draw_font_menu
  mov rdi, [cmds]
  call popup_draw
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
  cmp dword [blinking], 0
  je .execute
  lea rdx, [caret_rect]
.execute:
  call gfx_execute
  cmp dword [offscreen], 0
  jne .shown
  cmp dword [blinking], 0
  je .present_all
  mov edi, [caret_rect]
  mov esi, [caret_rect + 4]
  mov edx, [caret_rect + 8]
  mov ecx, [caret_rect + 12]
  call inside_window
  jmp .shown
.present_all:
  call update_title
  xor edi, edi
  xor esi, esi
  mov edx, [view_w]
  mov ecx, [view_h]
  call win_present
.shown:
  EPILOG
ENDPROC redraw

; open_document() -> eax=1; refuses unreadable or non UTF-8 files so that a
; later save cannot destroy them
; read_images(rdi=payload, esi=its length) -> eax=1: the pictures of an IMGS
; block go into the new table (a count, then a length and a file each)
PROC read_images
  mov r12, rdi
  mov r13d, esi
  cmp r13d, 4
  jb .bad
  mov r14d, [r12]                 ; how many
  cmp r14d, MAX_IMAGES
  ja .bad
  mov ebx, 4                      ; where we are
.one:
  test r14d, r14d
  jz .end
  lea eax, [rbx + 4]
  cmp eax, r13d
  ja .bad
  mov r15d, [r12 + rbx]           ; its length
  add ebx, 4
  mov eax, r13d
  sub eax, ebx
  cmp r15d, eax
  ja .bad
  lea rdi, [img_new]
  lea rsi, [img_new_n]
  lea rdx, [r12 + rbx]
  mov ecx, r15d
  call img_add
  test eax, eax
  jz .bad
  add ebx, r15d
  dec r14d
  jmp .one
.end:
  xor eax, eax
  cmp ebx, r13d                   ; nothing left over
  sete al
  EPILOG
.bad:
  xor eax, eax
  EPILOG
ENDPROC read_images

; img_discard(): drop the pictures of a file that was not accepted
PROC img_discard
  lea rdi, [img_new]
  mov esi, [img_new_n]
  call img_free
  mov dword [img_new_n], 0
  EPILOG
ENDPROC img_discard

; img_commit(): the new file's pictures replace the old ones
PROC img_commit
  lea rdi, [img_tab]
  mov esi, [img_count]
  call img_free
  lea rsi, [img_new]
  lea rdi, [img_tab]
  mov ecx, MAX_IMAGES * IM_SIZE / 8
  rep movsq
  mov eax, [img_new_n]
  mov [img_count], eax
  mov dword [img_new_n], 0
  EPILOG
ENDPROC img_commit

PROC open_document
  mov dword [img_new_n], 0
  mov dword [pend_head_len], 0
  mov dword [pend_foot_len], 0
  xor r12d, r12d                  ; data
  xor r13d, r13d                  ; length
  mov rdi, [filename]
  cmp byte [rdi], 0
  je .create
  call pal_read_file
  test rax, rax
  jnz .loaded
  test rdx, rdx
  jnz .fail
  jmp .create                     ; new file
.loaded:
  mov r12, rax
  mov [doc_buffer], rax
  mov r13, rdx
  cmp r13, 20
  jb .plain_text
  lea rax, [magic_doc]
  mov rax, [rax]
  cmp [r12], rax
  je .load_native
.plain_text:
  mov rdi, r12
  mov rsi, r13
  call utf8_count
  cmp rax, -1
  je .fail
  ; CRLF -> LF in place
  xor ecx, ecx                    ; read
  xor edx, edx                    ; write
.strip:
  cmp rcx, r13
  jae .stripped
  mov al, [r12 + rcx]
  inc rcx
  cmp al, 13
  jne .keep
  cmp rcx, r13
  jae .keep
  cmp byte [r12 + rcx], 10
  jne .keep
  mov dword [crlf], 1
  jmp .strip
.keep:
  mov [r12 + rdx], al
  inc rdx
  jmp .strip
.stripped:
  mov r13, rdx
  mov rdi, r12
  mov rsi, r13
  call nfc_normalize
  test rax, rax
  jz .create
  mov r12, rax
  mov r13, rdx
  mov rdi, [doc_buffer]
  mov [doc_buffer], r12
  call heap_free
  jmp .create

.load_native:                     ; check everything before using any of it
  mov r14, [r12 + 8]              ; text length
  mov rax, r13
  sub rax, 20
  cmp r14, rax
  ja .fail
  lea rdi, [r12 + 16]
  mov rsi, r14
  call utf8_count
  cmp rax, -1
  je .fail
  lea r15, [r12 + r14 + 16]       ; run table: count, then {length, style}
  mov ecx, [r15]
  lea rax, [rcx * 8 + 20]
  add rax, r14                    ; where the runs end
  cmp rax, r13
  ja .fail
.block:                           ; optional tagged blocks follow
  cmp rax, r13
  je .size_ok
  lea rdx, [rax + 8]
  cmp rdx, r13
  ja .fail
  cmp dword [r12 + rax], "PAGE"
  jne .not_page
  mov edx, [r12 + rax + 4]
  cmp edx, PAGE_SETUPS
  jae .fail
  mov [page_setup], edx
  add rax, 8
  jmp .block
.not_page:
  cmp dword [r12 + rax], "PGNO"
  jne .not_pgno
  mov edx, [r12 + rax + 4]
  cmp edx, 1
  ja .fail
  mov [page_numbers], edx
  add rax, 8
  jmp .block
.not_pgno:
  mov edx, [r12 + rax]
  cmp edx, "HEAD"
  je .mark
  cmp edx, "FOOT"
  jne .not_mark
.mark:                            ; the text over the pages, or under them
  mov ebx, [r12 + rax + 4]
  test ebx, ebx
  jz .fail
  cmp ebx, FIELD_MAX
  ja .fail
  lea rdi, [rax + rbx + 8]        ; (rcx holds the run count: not to be touched)
  cmp rdi, r13
  ja .fail
  push rcx
  push rax
  push rdx
  lea rdi, [r12 + rax + 8]
  mov esi, ebx
  call utf8_count
  cmp rax, -1
  pop rdx
  pop rax
  pop rcx
  je .fail
  lea rdi, [pend_head]
  lea r8, [pend_head_len]
  cmp edx, "HEAD"
  je .mark_copy
  lea rdi, [pend_foot]
  lea r8, [pend_foot_len]
.mark_copy:
  mov [r8], ebx
  lea rsi, [r12 + rax + 8]
  push rcx
  mov ecx, ebx
  rep movsb
  pop rcx
  lea rax, [rax + rbx + 8]
  jmp .block
.not_mark:
  cmp dword [r12 + rax], "IMGS"
  je .images
  cmp dword [r12 + rax], "FONT"
  jne .fail
  mov edx, [r12 + rax + 4]        ; bytes of the name
  test edx, edx
  jz .fail
  cmp edx, 63
  ja .fail
  lea rbx, [rax + rdx + 8]
  cmp rbx, r13
  ja .fail
  push rcx
  push rax
  lea rdi, [doc_font]
  lea rsi, [r12 + rax + 8]
  mov ecx, edx
  rep movsb
  mov byte [rdi], 0
  pop rax
  pop rcx
  mov rax, rbx
  jmp .block
.images:                          ; the pictures of the document
  mov edx, [r12 + rax + 4]        ; bytes after the tag and this length
  lea rbx, [rax + rdx + 8]
  cmp rbx, r13
  ja .fail
  push rcx
  push rax
  push rbx
  push rbx                        ; (keeps the stack aligned)
  lea rdi, [r12 + rax + 8]
  mov esi, edx
  call read_images
  pop rbx
  pop rbx
  pop rax
  pop rcx
  test eax, eax
  jz .fail
  mov rax, rbx
  jmp .block
.size_ok:
  xor eax, eax
  xor edx, edx                    ; bytes covered
.check_run:
  cmp eax, ecx
  jae .runs_checked
  mov ebx, [r15 + rax * 8 + 4]
  add rdx, rbx
  mov r8d, [r15 + rax * 8 + 8]
  mov r9d, r8d
  and r9d, ST_FORMAT
  cmp r9d, ST_MARK * 2            ; no unknown bits
  jae .fail
  shr r8d, IMAGE_SHIFT
  cmp r8d, [img_new_n]            ; only pictures the file has
  ja .fail
  inc eax
  jmp .check_run
.runs_checked:
  cmp rdx, r14
  jne .fail
  mov dword [native], 1
  mov r13, r14
  add r12, 16

.create:
  mov rdi, r12                    ; borrowed by the piece table for good
  mov rsi, r13
  call pt_new
  test rax, rax
  jz .fail
  mov [doc], rax
  mov qword [cursor], 0
  mov qword [anchor], -1
  mov dword [typing], -1
  cmp dword [native], 0
  je .no_runs
  mov r14d, [r15]                 ; runs
  add r15, 4
  xor r13d, r13d                  ; position
.apply_run:
  test r14d, r14d
  jz .no_runs
  mov rdi, [doc]
  mov rsi, r13
  mov edx, [r15]
  mov ecx, [r15 + 4]
  add r13, rdx
  call pt_set_style
  add r15, 8
  dec r14d
  jmp .apply_run
.no_runs:
  call hist_new
  mov [history], rax
  test rax, rax
  jz .fail
  call apply_font                 ; the family the document asks for
  call img_commit
  mov eax, [pend_head_len]        ; the header and footer of the file are the document's now
  mov [head_len], eax
  lea rsi, [pend_head]
  lea rdi, [head_text]
  mov ecx, eax
  rep movsb
  mov eax, [pend_foot_len]
  mov [foot_len], eax
  lea rsi, [pend_foot]
  lea rdi, [foot_text]
  mov ecx, eax
  rep movsb
  mov eax, 1
  EPILOG
.fail:
  call img_discard
  xor eax, eax
  EPILOG
ENDPROC open_document

; run_script(rdi=path of the key script) -> exit code
PROC run_script
  call pal_read_file
  test rax, rax
  jz .fail
  mov r12, rax
  lea r13, [rax + rdx]            ; end
  call open_document
  test eax, eax
  jz .fail
  mov dword [view_w], 640
  mov dword [view_h], 480
.next:
  cmp r12, r13
  jae .save
  mov rdi, r12
  mov rsi, r13
  call utf8_next
  add r12, rdx
  cmp eax, 0x10
  je .toggle
  cmp eax, 0x11
  je .close_request
  cmp eax, 0x12
  je .save_as
  cmp eax, 0x13
  je .ctrl_motion
  cmp eax, 0x14
  je .page_key
  cmp eax, 0x15
  je .page_key
  cmp eax, 0x1F
  je .escape
  cmp eax, 0x1B
  je .ctrl
  cmp eax, 0x1C
  je .shift
  cmp eax, 0x1D
  je .mouse
  cmp eax, 0x1E
  je .mouse
  cmp eax, 0x0B                   ; (for the tests) stop at once, as if it had crashed
  je .crash
  cmp eax, 0x0E                   ; bring back what was not saved
  je .recover
  cmp eax, 0x0F                   ; write the copy now
  je .autosave
  cmp eax, 0x1A                   ; a click with Ctrl down (for the tests)
  je .mouse
  cmp eax, 0x18                   ; a right click (for the tests)
  je .mouse
  cmp eax, 10
  je .enter
  cmp eax, 8
  je .back
  cmp eax, 8
  jb .motion
  cmp eax, -1
  je .fail
  mov edi, eax
  call type_char
  jmp .next
.motion:
  test eax, eax
  jz .next
  lea edi, [rax + K_LEFT - 1]
  xor esi, esi
  call key
  jmp .next
.enter:
  mov edi, K_ENTER
  xor esi, esi
  call key
  jmp .quit_check
.back:
  mov edi, K_BACK
  xor esi, esi
  call key
  jmp .next
.close_request:
  mov edi, ACT_CLOSE
  call request
  cmp dword [quitting], 0
  je .next
  xor eax, eax
  EPILOG
.ctrl_motion:
  cmp r12, r13
  jae .save
  movzx edi, byte [r12]
  inc r12
  add edi, K_LEFT - 1
  mov esi, MOD_CTRL
  call key
  jmp .next
.page_key:
  lea edi, [rax + K_PGUP - 0x14]
  xor esi, esi
  call key
  jmp .next
.save_as:
  mov edi, 'S'
  mov esi, MOD_CTRL | MOD_SHIFT
  call key
  jmp .next
.toggle:
  mov edi, 'E'
  mov esi, MOD_CTRL
  call key
  jmp .next
.quit_check:
  cmp dword [quitting], 0
  je .next
  xor eax, eax                    ; closed: nothing more is saved
  EPILOG
.escape:
  mov edi, K_ESCAPE
  xor esi, esi
  call key
  jmp .next
.ctrl:
  cmp r12, r13
  jae .save
  movzx edi, byte [r12]
  inc r12
  cmp edi, 10                     ; Ctrl+Enter
  jne .ctrl_letter
  mov edi, K_ENTER
  jmp .ctrl_key
.ctrl_letter:
  and edi, ~32                    ; upper case letter
.ctrl_key:
  mov esi, MOD_CTRL
  call key
  jmp .next
.shift:
  cmp r12, r13
  jae .save
  movzx edi, byte [r12]
  inc r12
  add edi, K_LEFT - 1
  mov esi, MOD_SHIFT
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
  ja .save
  cmp eax, 0x18
  jne .not_right_click
  movzx edi, byte [r12]
  movzx esi, byte [r12 + 1]
  shl edi, 3
  shl esi, 2
  add r12, 2
  call right_click
  jmp .next
.not_right_click:
  cmp eax, 0x1A
  jne .normal_press
  movzx edi, byte [r12]           ; a click with Ctrl: a web address opens, else it is a click
  movzx esi, byte [r12 + 1]
  shl edi, 3
  shl esi, 2
  add r12, 2
  call link_click
  test eax, eax
  jnz .next
  sub r12, 2
  mov eax, 0x1D
.normal_press:
  xor edx, edx
  cmp eax, 0x1E
  sete dl                         ; drag extends
  movzx edi, byte [r12]
  movzx esi, byte [r12 + 1]
  shl edi, 3
  shl esi, 2
  add r12, 2
  call click
  cmp dword [quitting], 0
  je .next
  xor eax, eax
  EPILOG
.save:
  mov rax, [filename]
  cmp byte [rax], 0
  je .unnamed
  call save
  xor eax, 1
  EPILOG
.unnamed:
  xor eax, eax
  EPILOG
.fail:
  mov eax, 1
  EPILOG
ENDPROC run_script

; app_main(rdi, rsi, rdx, rcx = arguments) -> exit code
PROC app_main, 48
  mov r12, rdi
  mov r13, rsi
  mov r14, rdx
  mov [LOC + 32], rcx
  xor r15d, r15d                  ; keytest state
  mov [filename], r12

  lea rdi, [table_path]
  call asset_map
  mov rdi, rax
  mov rsi, rdx
  call grapheme_set_table
  lea rdi, [break_path]
  call asset_map
  mov rdi, rax
  mov rsi, rdx
  call linebreak_set_table

  lea rdi, [font_path]            ; without the font the app still runs
  call asset_map
  mov [face_files], rax
  mov [face_files + 8], rdx
  mov rdi, rax
  mov rsi, rdx
  call text_set_font
  %macro FACE 2
    lea rdi, [%2]
    call asset_map
    mov [face_files + (%1) * 16], rax
    mov [face_files + (%1) * 16 + 8], rdx
    mov edi, %1
    mov rsi, rax                  ; rdx already holds the length
    call text_set_face
  %endmacro
  lea rdi, [nfc_path]
  call asset_map
  mov rdi, rax
  mov rsi, rdx
  call nfc_set_table
  FACE ST_BOLD, face_bold
  FACE ST_ITALIC, face_italic
  FACE ST_BOLD | ST_ITALIC, face_both
  FACE 4, face_serif
  FACE 5, face_serifb
  FACE 6, face_serifi
  FACE 7, face_serifz
  lea rsi, [face_files]
  lea rdi, [noto_files]
  mov ecx, 8
  rep movsq
%assign i 0
%rep 4
  mov rsi, [face_files + i * 16]
  mov rdx, [face_files + i * 16 + 8]
  mov edi, 8 + i
  call text_set_face
%assign i i + 1
%endrep

  ; subcommands run without any window
  %macro COMMAND 1
    mov rdi, r12
    lea rsi, [%1]
    call str_eq
    test eax, eax
    jnz .cli
  %endmacro
  COMMAND c_read
  COMMAND c_edit
  COMMAND c_export
  COMMAND c_render
  COMMAND c_bench
  COMMAND c_words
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
  mov rdi, r12
  lea rsi, [c_fontcmd]
  call str_eq
  test eax, eax
  jz .not_fonts
  call list_fonts
  EPILOG
.not_fonts:

  mov rdi, r12
  lea rsi, [arg_script]
  call str_eq
  test eax, eax
  jz .not_script
  mov [filename], r14
  mov rdi, r13
  call run_script
  EPILOG
.not_script:
  mov rdi, r12
  lea rsi, [arg_keytest]
  call str_eq
  test eax, eax
  jz .not_keytest
  mov [filename], r13
  mov dword [ime], 1              ; Telex
  mov r15d, 1
  jmp .window
.not_keytest:
  mov rdi, r12
  lea rsi, [arg_copy]
  call str_eq
  test eax, eax
  jz .not_copy
  mov [filename], r13
  mov r15d, 3
  jmp .window
.not_copy:
  mov rdi, r12
  lea rsi, [arg_blink]
  call str_eq
  test eax, eax
  jz .not_blink
  lea rax, [s_empty]
  mov [filename], rax
  mov r15d, 6
  jmp .window
.not_blink:
  mov rdi, r12
  lea rsi, [arg_paste]
  call str_eq
  test eax, eax
  jz .window
  mov [filename], r13
  mov r15d, 4
.window:
  call open_document
  test eax, eax
  jnz .opened
  test r15d, r15d
  jnz .bad_file                   ; test modes report with the exit code
  lea rax, [s_empty]              ; no name, so nothing can overwrite it
  mov [filename], rax
  call open_document
  test eax, eax
  jz .bad_file
  lea rax, [s_cannot]
  mov [message], rax
.opened:
  test r15d, r15d
  jnz .no_recovery
  mov rax, [filename]
  cmp byte [rax], 0
  jne .no_recovery
  call restore_recovered          ; started with no file: what was not saved last time
.no_recovery:
  call fit_pages
  call cmd_new
  mov [cmds], rax
  mov edi, 800
  mov esi, 600
  lea rdx, [title]
  call win_open
  test eax, eax
  jnz .no_window
  mov dword [has_window], 1
  mov edi, BLINK_MS
  call win_set_timer
  cmp r15d, 6
  jne .not_on_top
  call win_set_topmost            ; test only: it reads the screen
.not_on_top:
  xor ebx, ebx                    ; keys received in keytest

.loop:
  cmp dword [quitting], 0
  jne .quit
  lea rdi, [LOC]
  call win_wait_event
  mov eax, [LOC]
  cmp eax, EV_TIMER
  je .timer
  cmp eax, EV_MOUSEMOVE
  je .not_input
  mov dword [caret_off], 0        ; solid while typing or clicking
.not_input:
  cmp eax, EV_CLOSE
  je .close
  cmp eax, EV_EXPOSE
  je .draw
  cmp eax, EV_RESIZE
  je .draw
  cmp eax, EV_CHAR
  je .char
  cmp eax, EV_KEY
  je .key
  cmp eax, EV_MOUSEDOWN
  je .mouse_down
  cmp eax, EV_MOUSEUP
  je .mouse_up
  cmp eax, EV_MOUSEMOVE
  je .mouse_move
  cmp eax, EV_WHEEL
  je .wheel
  jmp .loop
.timer:
  call blink
  test r15d, r15d
  jnz .test_mode
  call autosave_tick
  jmp .loop
.test_mode:
  cmp r15d, 6
  jne .loop
  ; blink test: read the caret pixel after each phase
  mov edi, [caret_rect]
  mov esi, [caret_rect + 4]
  add esi, 3
  call win_readback
  mov ecx, ACCENT
  and ecx, 0x00FFFFFF
  cmp eax, ecx
  jne .hidden
  mov dword [seen_on], 1
  jmp .check
.hidden:
  mov ecx, PAPER
  and ecx, 0x00FFFFFF
  cmp eax, ecx
  jne .check
  mov dword [seen_off], 1
.check:
  mov eax, [seen_on]
  and eax, [seen_off]
  jz .loop
  call win_close
  xor eax, eax
  EPILOG
.mouse_down:
  cmp dword [LOC + 12], 3         ; the right button opens a menu
  jne .not_right
  mov edi, [LOC + 4]
  mov esi, [LOC + 8]
  call right_click
  call redraw
  jmp .loop
.not_right:
  cmp dword [LOC + 12], 1         ; left button
  jne .loop
  call dlg_active
  test eax, eax
  jnz .ribbon_down                ; a single click, never a drag
  call ui_backstage_open
  test eax, eax
  jnz .ribbon_down
  mov eax, [view_h]
  sub eax, STATUS_H
  cmp [LOC + 8], eax
  jge .ribbon_down
  cmp dword [page_view], 0
  je .not_ruler
  mov eax, [LOC + 8]
  sub eax, RIBBON_H
  cmp eax, RULER_H
  jb .ribbon_down
.not_ruler:
  cmp dword [LOC + 8], RIBBON_H
  jl .ribbon_down
  call win_mouse_mods             ; Ctrl and a click on a web address opens it
  test eax, eax
  jz .no_link
  mov edi, [LOC + 4]
  mov esi, [LOC + 8]
  call link_click
  test eax, eax
  jnz .loop
.no_link:
  mov dword [dragging], 1
  mov edi, [LOC + 4]
  mov esi, [LOC + 8]
  xor edx, edx
  call click
  call redraw
  jmp .loop
.mouse_up:
  mov dword [zoom_drag], 0
  mov dword [ruler_drag], 0
  mov dword [bar_drag], 0
  mov dword [dragging], 0
  jmp .loop
.ribbon_down:
  mov edi, [LOC + 4]
  mov esi, [LOC + 8]
  xor edx, edx
  call click
  call redraw
  jmp .loop
.mouse_move:
  mov eax, [LOC + 4]
  mov [mouse_x], eax
  mov eax, [LOC + 8]
  mov [mouse_y], eax
  mov eax, [ruler_drag]
  or eax, [zoom_drag]
  jz .no_zoom_drag
  mov edi, [mouse_x]
  mov esi, [mouse_y]
  mov edx, 1
  call click
  call redraw
  jmp .loop
.no_zoom_drag:
  cmp dword [bar_drag], 0
  je .no_bar_drag
  mov edi, [mouse_y]
  call scroll_to
  call redraw
  jmp .loop
.no_bar_drag:
  cmp dword [dragging], 0
  jne .drag
  mov edi, [mouse_x]
  mov esi, [mouse_y]
  mov edx, [view_w]
  mov ecx, [view_h]
  call ui_pointer
  test eax, eax
  jz .loop                        ; repaint only when the highlight changes
  call redraw
  jmp .loop
.drag:
  mov edi, [LOC + 4]
  mov esi, [LOC + 8]
  mov edx, 1
  call click
  call redraw
  jmp .loop
.wheel:
  call dlg_active
  test eax, eax
  jz .scroll_document
  mov edi, [LOC + 8]
  call dlg_wheel
  call redraw
  jmp .loop
.scroll_document:
  movsxd rax, dword [LOC + 8]
  imul rax, rax, -3               ; three lines per notch
  add rax, [top_line]
  xor ecx, ecx
  test rax, rax
  cmovs rax, rcx
  mov [top_line], rax
  mov dword [scrolled], 1
  call redraw
  jmp .loop
.draw:
  call redraw
  cmp r15d, 3
  je .test_copy
  cmp r15d, 4
  je .test_paste
  cmp r15d, 1
  jne .loop
  mov r15d, 2                     ; inject once, after the first paint
  xor r12d, r12d
.inject:
  lea rax, [test_keys]
  mov edi, [rax + r12 * 4]
  call win_test_key
  inc r12d
  cmp r12d, TEST_COUNT
  jb .inject
  jmp .loop
.test_copy:
  mov r15d, 5                     ; serve until closed or killed
  mov edi, 'A'
  mov esi, MOD_CTRL
  call key
  mov edi, 'C'
  mov esi, MOD_CTRL
  call key
  lea rdi, [s_ready]
  mov esi, 6
  call pal_print
  jmp .loop
.test_paste:
  mov edi, 'V'
  mov esi, MOD_CTRL
  call key
  call save
  mov r12d, eax
  call win_close
  mov eax, r12d
  xor eax, 1
  EPILOG
.char:
  mov edi, [LOC + 12]
  call type_char
  jmp .after_key
.key:
  mov edi, [LOC + 12]
  mov esi, [LOC + 4]
  call key
.after_key:
  call redraw
  cmp r15d, 2
  jne .loop
  inc ebx
  cmp ebx, TEST_COUNT
  jb .loop
  call save
  mov r12d, eax
  call win_close
  mov eax, r12d
  xor eax, 1
  EPILOG
.close:
  test r15d, r15d
  jnz .keytest_closed
  call dlg_active
  test eax, eax
  jnz .loop                       ; answer the dialog first
  mov edi, ACT_CLOSE
  call request
  cmp dword [quitting], 0
  jne .quit
  call redraw
  jmp .loop
.quit:
  lea rdi, [rec_tag]              ; leaving as it should: nothing is left to recover
  call recovery_clear
  call win_close
  xor eax, eax
  EPILOG
.keytest_closed:
  mov eax, 4
  EPILOG
.cli:
  mov rdi, r12
  mov rsi, r13
  mov rdx, r14
  mov rcx, [LOC + 32]
  call cli
  EPILOG
.bad_file:
  mov eax, 2
  EPILOG
.no_window:
  mov eax, 3
  EPILOG
ENDPROC app_main
