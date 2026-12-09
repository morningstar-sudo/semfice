; semfice slides - first slice of the presentation program.
;   slides [file]                 edit
;   slides outline FILE           the text of every slide, as Markdown
;   slides render FILE OUT.bmp [N]  picture of slide N (960 x 540)
;   slides render FILE OUT.bmp --window   the whole window (800 x 600)
;   slides --script KEYS FILE     apply a key script without a window, save
; Keys: Ctrl+M new slide, Ctrl+D delete slide, PageUp/Down change slide,
; Ctrl+B text box, Ctrl+Q rectangle, Ctrl+L ellipse, Ctrl+Up/Down order,
; Ctrl+J duplicate the slide, F5 or Ctrl+R present (Esc ends), Ctrl+N/O/S/Shift+S files, Ctrl+Z/Y undo.
; A selected object: arrows nudge, Delete removes, Enter or typing edits its
; text, Esc leaves the text, then the object.
; Script bytes are those of word, except that pointer positions are 8x, 8y;
; 16 releases the mouse button.
%include "inc/abi.inc"
%include "inc/gfx.inc"
%include "inc/ui.inc"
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
extern utf8_next
extern utf8_encode
extern utf8_count
extern fmt_dec
extern ime_compose
extern pt_new
extern pt_free
extern pt_length
extern pt_read
extern pt_insert
extern clip_set
extern clip_get
extern pt_delete
extern grapheme_set_table
extern grapheme_next
extern grapheme_prev
extern linebreak
extern linebreak_set_table
extern asset_map
extern nfc_set_table
extern nfc_normalize
extern json_flush
extern json_text
extern json_string
extern json_cstring
extern json_int
extern json_bool
extern json_null
extern addin_command
extern export_pages
extern pdf_beside
extern text_set_font
extern text_set_face
extern fonts_scan
extern fonts_name
extern fonts_find
extern fonts_apply
extern g_fills
extern fontmenu_open
extern fontmenu_is_open
extern fontmenu_close
extern fontmenu_wheel
extern fontmenu_click
extern fontmenu_draw
extern text_measure
extern cmd_new
extern cmd_reset
extern cmd_rect
extern cmd_ellipse
extern cmd_round_rect
extern cmd_text
extern cmd_font_size
extern cmd_line
extern cmd_image
extern picture_check
extern picture_decode
extern cmd_clip_push
extern cmd_clip_pop
extern gfx_execute
extern gfx_bmp_encode
extern pal_read_file
extern pal_write_file
extern pal_print
extern pal_eprint
extern win_open
extern win_surface
extern win_present
extern win_wait_event
extern win_set_title
extern win_set_timer
extern win_fullscreen
extern win_close
extern ui_ribbon
extern ui_backstage_click
extern ui_backstage_draw
extern ui_backstage_key
extern ui_backstage_open
extern ui_pointer
extern ui_status
extern ui_pointer_at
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
extern g_palette

%define SLIDE_W     960
%define SLIDE_H     540
%define MAX_SLIDES  200
%define MAX_OBJECTS 64
%define MAX_TEXT    16000
%define TEXT_UNITS  28
%define PAD_UNITS   8
%define MIN_SIZE    16
%define PANEL_W     160
%define STATUS_H    24
%define THUMB_W     128
%define THUMB_H     72
%define THUMB_STEP  82
%define UNDO_MAX    100
%define MAX_KEYS    32

%define T_PICTURE 0               ; O_COLOR is its number in `images`
%define MAX_IMAGES 256
%define IM_PIXELS  0              ; the first three fields are what cmd_image reads
%define IM_W       8
%define IM_H       12
%define IM_DATA    16             ; the BMP file as inserted
%define IM_LEN     24
%define IM_SIZE    32
%define T_TEXT    1
%define T_RECT    2
%define T_ELLIPSE 3
%define T_LINE    4               ; from one corner of the box to the opposite
%define T_ARROW   5
%define FLIP_H    8               ; in O_COLOR: the line starts on the right
%define FLIP_V    16              ; ... at the bottom
%define ROUND     32              ; in O_COLOR of a rectangle: with rounded corners
; the text of a text box or a shape, also in O_COLOR
%define TS_BOLD   0x40
%define TS_ITALIC 0x80
%define TS_UNDER  0x100
%define TS_ALIGN  0x600           ; 0 left, 1 centre, 2 right (<< 9)
%define TS_SIZE   0x3800          ; a step of the size table, xor 3 (<< 11)
%define TS_ALL    0x3FC0
%define TS_SERIF  0x80000         ; the serif family instead of the sans
%define TS_BULLET 0x40000         ; a bullet in front of every paragraph
%define OUTLINE   0x4000          ; in O_COLOR of a shape: with an outline ...
%define OUTLINE_C 0x38000         ; ... of this palette colour (<< 15)
%define OUTLINE_ALL 0x3C000
%define LINE_UNITS 5

; object (32 bytes)
%define O_TYPE   0
%define O_X      4
%define O_Y      8
%define O_W      12
%define O_H      16
%define O_COLOR  20
%define O_TEXT   24               ; piece table
%define O_SIZE   32
; slide: count, objects
%define S_COUNT  0
%define S_OBJ    8
%define S_NLEN   (8 + MAX_OBJECTS * O_SIZE)      ; speaker notes: length, then the bytes
%define S_NOTE   (S_NLEN + 8)
%define NOTE_MAX 1000
%define NOTES_H  60                                ; the notes area below the slide
%define S_SIZE   (S_NOTE + NOTE_MAX)

%define KIND_OTHER   0
%define KIND_TYPING  1
%define KIND_NUDGE   2

%define ACT_NONE   0
%define ACT_NEW    1
%define ACT_OPEN   2
%define ACT_CLOSE  3
%define ACT_RECENT 4              ; open the file in recent_path

%define DRAG_NONE  0
%define DRAG_MOVE  1
%define DRAG_SIZE  2              ; 2 + handle (0..7, clockwise from top left)
%define DRAG_END   16             ; 16 + end of a line (0 tail, 1 head)
%define DRAG_SLIDE 32             ; a thumbnail, to another place
%define THUMB_X    24             ; room for the slide number at its left

section .rodata
app_suffix:  db " - semfice slides", 0
s_untitled:  db "Untitled", 0
s_slide:     db "Slide ", 0
s_of:        db " / ", 0
s_saved:     db "Saved", 0
s_failed:    db "Could not save the file", 0
s_cannot:    db "Cannot open that file (not a presentation, or damaged)", 0
s_empty:     db 0
ext_asld:    db ".pptf", 0              ; (files called .asld before 0.62 open as before)
font_path:   db "assets/fonts/NotoSans-Regular.ttf", 0
font_bold:   db "assets/fonts/NotoSans-Bold.ttf", 0
font_italic: db "assets/fonts/NotoSans-Italic.ttf", 0
font_both:   db "assets/fonts/NotoSans-BoldItalic.ttf", 0
serif_regular: db "assets/fonts/NotoSerif-Regular.ttf", 0
serif_bold:  db "assets/fonts/NotoSerif-Bold.ttf", 0
serif_italic: db "assets/fonts/NotoSerif-Italic.ttf", 0
serif_both:  db "assets/fonts/NotoSerif-BoldItalic.ttf", 0
align 8
face_paths:  dq font_bold, font_italic, font_both, serif_regular, serif_bold, serif_italic, serif_both
size_units:  dd 16, 20, 24, 28, 36, 44, 60, 80       ; the text sizes, in slide units
graph_path:  db "assets/unicode/grapheme.bin", 0
break_path:  db "assets/unicode/linebreak.bin", 0
magic:       db "SFSLD1", 0, 0
c_outline:   db "outline", 0
nfc_path:    db "assets/unicode/nfc.bin", 0
c_json:      db "--json", 0
j_slides:    db '{"slides":[', 0
j_objects:   db '{"objects":[', 0
j_type:      db '{"type":', 0
j_x:         db ',"x":', 0
j_y:         db ',"y":', 0
j_w:         db ',"width":', 0
j_h:         db ',"height":', 0
j_text:      db ',"text":', 0
j_obj_end:   db '}', 0
j_slide_end: db ']}', 0
j_comma:     db ',', 0
j_close:     db ']}', 10, 0
kinds:       db "picture", 0, "text", 0, "rect", 0, "ellipse", 0, "line", 0, "arrow", 0
c_render:    db "render", 0
c_window:    db "--window", 0
c_plugin:    db "plugin", 0
c_script:    db "--script", 0
c_export:    db "export", 0
ext_bmp:     db ".bmp", 0
s_nopicture: db "Not a picture that can be inserted (BMP 24 or 32 bit, PNG or JPEG)", 0
c_dash_o:    db "-o", 0
s_exported:  db "Exported the PDF next to the file", 0
s_savefirst: db "Save the presentation first", 0
s_notes_prompt: db "Click to add notes", 0
m_notes:     db "Notes: ", 0
e_open:      db "slides: cannot read that presentation", 10, 0
e_write:     db "slides: cannot write the file", 10, 0
e_usage:     db "usage: slides outline FILE | render FILE OUT.bmp [N]", 10, 0
m_slide:     db "## Slide ", 0
m_item:      db "- ", 0
; handle position in halves of the width and height
handle_x:    db 0, 1, 2, 2, 2, 1, 0, 0
handle_y:    db 0, 0, 0, 1, 2, 2, 2, 1

section .bss
alignb 16
deck:        resq MAX_SLIDES
deck_count:  resd 1
obj_clip:    resb 32              ; the copied object
obj_clip_text: resq 1             ; its text, on the heap
obj_clip_len: resq 1
obj_clip_valid: resd 1
find_bar:    resd 1               ; 0 closed, 1 find, 2 find and replace
find_field:  resd 1               ; 0 the text to find, 1 its replacement
find_len:    resd 1
repl_len:    resd 1
bar_x:       resd 1
find_text:   resb 64
repl_text:   resb 64
find_msg:    resb 64
find_dst:    resb MAX_TEXT + 64
deck_bg:     resd 1               ; background of every slide: 0 white, else a light colour 1..7
current:     resd 1
selected:    resd 1               ; object index or -1
editing:     resd 1
caret:       resq 1
presenting:  resd 1
dirty:       resd 1
quitting:    resd 1
caret_off:   resd 1               ; blink phase: 1 while hidden
notes_focus: resd 1               ; typing goes to the speaker notes
load_end:    resq 1
pending:     resd 1
drag:        resd 1
drag_x:      resd 1               ; slide units where the drag started
drag_y:      resd 1
drag_rect:   resd 4
drag_colour: resd 1
image_count: resd 1
picking:     resd 1               ; the open dialog is choosing a picture
snapshot:    resd 1               ; serialising for undo: pictures by number
alignb 8
images:      resb MAX_IMAGES * IM_SIZE
alignb 8
face_files:  resq 16              ; {pointer, length} of the faces
noto_files:  resq 8               ; the built-in four, to go back to
sys_data:    resq 4               ; the document's family, loaded
doc_font:    resb 64              ; its name, "" for the built-in one
page_ends:   resd MAX_SLIDES
pdf_name:    resb 4200
drag_saved:  resd 1               ; an undo step was recorded for it
view_w:      resd 1
view_h:      resd 1
ox:          resd 1               ; slide on screen
oy:          resd 1
ow:          resd 1
zoom_index:  resd 1               ; -1..3: 75% .. 200% of the fitted slide
pan_y:       resd 1               ; pixels of a zoomed slide scrolled off the top
recent_path: resb 4200            ; the file to open from the recent list
orig_path:  resb 4200             ; the name a recovered document had
autosave_ticks: resd 1
rec_active: resd 1                ; a copy of the document has been written and may be out of date
offscreen:   resd 1
want_window: resd 1
canvas:      resb 24
alignb 8
cmds:        resq 1
filename:    resq 1
message:     resq 1
ime:         resd 1
nkeys:       resd 1
last_kind:   resd 1
alignb 8
syl_start:   resq 1
syl_len:     resq 1
undo_count:  resq 1
redo_count:  resq 1
undo_data:   resq UNDO_MAX
undo_len:    resq UNDO_MAX
redo_data:   resq UNDO_MAX
redo_len:    resq UNDO_MAX
keys:        resb MAX_KEYS
composed:    resb MAX_KEYS * 4 + 8
number:      resb 64
name_buf:    resb 4200
title_now:   resb 512
title_new:   resb 512
scratch:     resb 65536
thumb_text:  resb 32 * 8
breaks:      resb 65537

section .text

; ------------------------------------------------------------------ strings
LEAF cstr_len                     ; rdi -> rax
  xor eax, eax
.loop:
  cmp byte [rdi + rax], 0
  je .done
  inc rax
  jmp .loop
.done:
  ret

LEAF str_eq                       ; rdi, rsi -> eax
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

LEAF str_append                       ; rdi=cursor, rsi=cstr -> rax=new cursor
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

PROC print_line                   ; rdi=cstr to stdout
  mov rbx, rdi
  call cstr_len
  mov rdi, rbx
  mov rsi, rax
  call pal_print
  EPILOG
ENDPROC print_line

PROC fail_with                    ; rdi=cstr to stderr -> eax=1
  mov rbx, rdi
  call cstr_len
  mov rdi, rbx
  mov rsi, rax
  call pal_eprint
  mov eax, 1
  EPILOG
ENDPROC fail_with

; ------------------------------------------------------------------- model
; slide_new() -> rax=empty slide
PROC slide_new
  mov edi, S_SIZE
  call heap_alloc
  test rax, rax
  jz .oom
  mov rbx, rax
  mov rdi, rax
  mov ecx, S_SIZE / 8
  xor eax, eax
  rep stosq
  mov rax, rbx
  EPILOG
.oom:
  ud2
ENDPROC slide_new

PROC slide_free                   ; rdi=slide
  mov rbx, rdi
  xor r12d, r12d
.object:
  cmp r12d, [rbx + S_COUNT]
  jae .done
  mov rax, r12
  shl rax, 5
  mov rdi, [rbx + S_OBJ + rax + O_TEXT]
  call pt_free
  inc r12d
  jmp .object
.done:
  mov rdi, rbx
  call heap_free
  EPILOG
ENDPROC slide_free

PROC deck_clear
.next:
  mov eax, [deck_count]
  test eax, eax
  jz .done
  dec eax
  mov [deck_count], eax
  lea rcx, [deck]
  mov rdi, [rcx + rax * 8]
  call slide_free
  jmp .next
.done:
  EPILOG
ENDPROC deck_clear

PROC deck_init                    ; one empty slide
  call deck_clear
  call slide_new
  mov [deck], rax
  mov dword [deck_count], 1
  mov dword [current], 0
  mov dword [selected], -1
  mov dword [editing], 0
  EPILOG
ENDPROC deck_init

LEAF cur_slide                    ; -> rax
  mov eax, [current]
  lea rcx, [deck]
  mov rax, [rcx + rax * 8]
  ret

; object_at(edi=index) -> rax=object of the current slide
LEAF object_at
  mov eax, [current]
  lea rcx, [deck]
  mov rax, [rcx + rax * 8]
  mov ecx, edi
  shl rcx, 5
  lea rax, [rax + rcx + S_OBJ]
  ret

; chosen() -> rax=selected object or 0
LEAF chosen
  xor eax, eax
  cmp dword [selected], -1
  je .none
  mov edi, [selected]
  jmp object_at
.none:
  ret

; text_of(rdi=object) -> rax=length, bytes in `scratch`
PROC text_of
  mov rbx, rdi
  mov rdi, [rbx + O_TEXT]
  call pt_length
  mov r12d, 65535
  cmp rax, r12
  cmovb r12, rax
  mov rdi, [rbx + O_TEXT]
  xor esi, esi
  lea rdx, [scratch]
  mov rcx, r12
  call pt_read
  mov rax, r12
  EPILOG
ENDPROC text_of

; ---------------------------------------------------------------- pictures
; images_clear(): only when no deck or undo step can refer to them
PROC images_clear
.next:
  mov eax, [image_count]
  test eax, eax
  jz .done
  dec eax
  mov [image_count], eax
  imul rbx, rax, IM_SIZE
  lea rax, [images]
  add rbx, rax
  mov rdi, [rbx + IM_PIXELS]
  call heap_free
  mov rdi, [rbx + IM_DATA]
  call heap_free
  jmp .next
.done:
  EPILOG
ENDPROC images_clear

; image_add(rdi=BMP bytes, rsi=length) -> eax=number, or -1
PROC image_add
  mov r12, rdi
  mov r13, rsi
  cmp dword [image_count], MAX_IMAGES
  jae .no
  call picture_decode
  test rax, rax
  jz .no
  mov ebx, [image_count]
  imul rbx, rbx, IM_SIZE
  lea r8, [images]
  add rbx, r8
  mov [rbx + IM_PIXELS], rax
  mov [rbx + IM_W], edx
  mov [rbx + IM_H], ecx
  mov rdi, r13
  call heap_alloc
  test rax, rax
  jz .drop
  mov [rbx + IM_DATA], rax
  mov [rbx + IM_LEN], r13
  mov rdi, rax
  mov rsi, r12
  mov rcx, r13
  rep movsb
  mov eax, [image_count]
  inc dword [image_count]
  EPILOG
.drop:
  mov rdi, [rbx + IM_PIXELS]
  call heap_free
.no:
  mov eax, -1
  EPILOG
ENDPROC image_add

LEAF image_entry                  ; edi=number -> rax
  mov eax, edi
  imul rax, rax, IM_SIZE
  lea rcx, [images]
  add rax, rcx
  ret

; insert_picture(rdi=path): centred, at most 600 x 400, same proportions
PROC insert_picture, 16
  call pal_read_file
  test rax, rax
  jz .cannot
  mov r12, rax
  mov rdi, rax
  mov rsi, rdx
  call image_add
  mov r13d, eax
  mov rdi, r12
  call heap_free
  cmp r13d, -1
  je .cannot
  call cur_slide
  cmp dword [rax + S_COUNT], MAX_OBJECTS
  jae .done
  mov edi, T_PICTURE
  call add_object
  call chosen
  test rax, rax
  jz .done
  mov rbx, rax
  mov [rbx + O_COLOR], r13d
  mov edi, r13d
  call image_entry
  mov r14d, [rax + IM_W]
  mov r15d, [rax + IM_H]
  ; shrink to fit, never enlarge
  cmp r14d, 600
  jle .wide
  imul eax, r15d, 600
  xor edx, edx
  div r14d
  mov r15d, eax
  mov r14d, 600
.wide:
  cmp r15d, 400
  jle .tall
  imul eax, r14d, 400
  xor edx, edx
  div r15d
  mov r14d, eax
  mov r15d, 400
.tall:
  mov eax, MIN_SIZE
  cmp r14d, eax
  cmovl r14d, eax
  cmp r15d, eax
  cmovl r15d, eax
  mov [rbx + O_W], r14d
  mov [rbx + O_H], r15d
  mov eax, SLIDE_W
  sub eax, r14d
  sar eax, 1
  mov [rbx + O_X], eax
  mov eax, SLIDE_W * 9 / 16
  sub eax, r15d
  sar eax, 1
  mov [rbx + O_Y], eax
.done:
  EPILOG
.cannot:
  lea rax, [s_nopicture]
  mov [message], rax
  EPILOG
ENDPROC insert_picture

; pick_picture(): ask for a file; dialog_done inserts it
PROC pick_picture
  call leave_text
  mov dword [picking], 1
  lea rdi, [ext_bmp]
  call dlg_set_extension
  mov edi, DLG_OPEN
  call open_dialog
  EPILOG
ENDPROC pick_picture

; ------------------------------------------------------- serialisation
; file: magic, u32 slides; per slide u32 objects; per object
;       u32 type, i32 x y w h, u32 colour, u32 length, text
; A picture (type 0) carries its BMP file instead of text; undo snapshots
; hold only its number, in the colour field.
; serialize() -> rax=image (heap), rdx=length
PROC serialize, 16
  mov r15d, 12                    ; size
  mov dword [LOC + 8], 0          ; bytes the notes of every slide take
  mov dword [LOC + 12], 0         ; and whether any has text
  xor r12d, r12d
.count_slide:
  cmp r12d, [deck_count]
  jae .allocate
  lea rax, [deck]
  mov r13, [rax + r12 * 8]
  add r15, 4
  xor r14d, r14d
.count_object:
  cmp r14d, [r13 + S_COUNT]
  jae .counted
  mov rax, r14
  shl rax, 5
  cmp dword [r13 + S_OBJ + rax + O_TYPE], T_PICTURE
  jne .count_text
  add r15, 28
  cmp dword [snapshot], 0
  jne .count_next
  mov edi, [r13 + S_OBJ + rax + O_COLOR]
  call image_entry
  add r15, [rax + IM_LEN]
  jmp .count_next
.count_text:
  mov rdi, [r13 + S_OBJ + rax + O_TEXT]
  call pt_length
  lea r15, [r15 + rax + 28]
.count_next:
  inc r14d
  jmp .count_object
.counted:
  mov eax, [r13 + S_NLEN]
  add [LOC + 8], eax
  add dword [LOC + 8], 4
  or [LOC + 12], eax
  inc r12d
  jmp .count_slide
.allocate:
  cmp dword [LOC + 12], 0
  je .no_notes_room
  mov eax, [LOC + 8]
  lea r15, [r15 + rax + 8]
.no_notes_room:
  add r15, 81                     ; and the name of the font and the background
  mov rdi, r15
  call heap_alloc
  test rax, rax
  jz .oom
  mov [LOC], rax
  mov rbx, rax                    ; cursor
  lea rax, [magic]
  mov rax, [rax]
  mov [rbx], rax
  mov eax, [deck_count]
  mov [rbx + 8], eax
  add rbx, 12
  xor r12d, r12d
.slide:
  cmp r12d, [deck_count]
  jae .done
  lea rax, [deck]
  mov r13, [rax + r12 * 8]
  mov eax, [r13 + S_COUNT]
  mov [rbx], eax
  add rbx, 4
  xor r14d, r14d
.object:
  cmp r14d, [r13 + S_COUNT]
  jae .next_slide
  mov rax, r14
  shl rax, 5
  lea r15, [r13 + rax + S_OBJ]
  movups xmm0, [r15]              ; type x y w
  movups [rbx], xmm0
  mov rax, [r15 + O_H]            ; h, colour
  mov [rbx + 16], rax
  cmp dword [r15 + O_TYPE], T_PICTURE
  jne .write_text
  mov dword [rbx + 24], 0
  cmp dword [snapshot], 0
  jne .numbered
  mov dword [rbx + 20], 0
  mov edi, [r15 + O_COLOR]
  call image_entry
  mov rcx, [rax + IM_LEN]
  mov rsi, [rax + IM_DATA]
  mov [rbx + 24], ecx
  lea rdi, [rbx + 28]
  rep movsb
  mov rbx, rdi
  inc r14d
  jmp .object
.numbered:
  add rbx, 28
  inc r14d
  jmp .object
.write_text:
  mov rdi, [r15 + O_TEXT]
  call pt_length
  mov [rbx + 24], eax
  mov rcx, rax
  mov rdi, [r15 + O_TEXT]
  xor esi, esi
  lea rdx, [rbx + 28]
  call pt_read
  lea rbx, [rbx + rax + 28]
  inc r14d
  jmp .object
.next_slide:
  inc r12d
  jmp .slide
.done:
  cmp dword [LOC + 12], 0
  je .font_block
  mov dword [rbx], "NOTE"
  mov eax, [LOC + 8]
  mov [rbx + 4], eax
  add rbx, 8
  xor r12d, r12d
.note_slide:
  cmp r12d, [deck_count]
  jae .font_block
  lea rax, [deck]
  mov r13, [rax + r12 * 8]
  mov ecx, [r13 + S_NLEN]
  mov [rbx], ecx
  add rbx, 4
  lea rsi, [r13 + S_NOTE]
  mov rdi, rbx
  rep movsb
  mov rbx, rdi
  inc r12d
  jmp .note_slide
.font_block:                      ; the document's font, when it has one (not in undo steps)
  cmp dword [snapshot], 0
  jne .finished
  lea rsi, [doc_font]
  cmp byte [rsi], 0
  je .back_block
  xor ecx, ecx
.font_length:
  cmp byte [rsi + rcx], 0
  je .font_measured
  inc ecx
  jmp .font_length
.font_measured:
  mov dword [rbx], "FONT"
  mov [rbx + 4], ecx
  add rbx, 8
  mov rdi, rbx
  rep movsb
  mov rbx, rdi
.back_block:                      ; and the background, when it is not white
  cmp dword [deck_bg], 0
  je .finished
  mov dword [rbx], "BACK"
  mov dword [rbx + 4], 1
  mov eax, [deck_bg]
  mov [rbx + 8], al
  add rbx, 9
.finished:
  mov rax, [LOC]
  mov rdx, rbx
  sub rdx, rax
  EPILOG
.oom:
  ud2
ENDPROC serialize

; check_image(rdi=data, rsi=length) -> eax=1 if it is a sound presentation
PROC check_image, 16
  cmp rsi, 12
  jb .bad
  mov rbx, rdi
  lea r12, [rdi + rsi]            ; end
  lea rax, [magic]
  mov rax, [rax]
  cmp [rbx], rax
  jne .bad
  mov r13d, [rbx + 8]             ; slides
  test r13d, r13d
  jz .bad
  cmp r13d, MAX_SLIDES
  ja .bad
  mov [LOC + 8], r13d
  add rbx, 12
  mov dword [LOC], 0
.slide:
  lea rax, [rbx + 4]
  cmp rax, r12
  ja .bad
  mov r14d, [rbx]                 ; objects
  add rbx, 4
  cmp r14d, MAX_OBJECTS
  ja .bad
.object:
  test r14d, r14d
  jz .next_slide
  lea rax, [rbx + 28]
  cmp rax, r12
  ja .bad
  cmp dword [rbx], T_ARROW        ; types 0..5
  ja .bad
  %macro RANGE 3                  ; offset, low, high
    mov eax, [rbx + %1]
    cmp eax, %2
    jl .bad
    cmp eax, %3
    jg .bad
  %endmacro
  RANGE 4, -4000, 4000
  RANGE 8, -4000, 4000
  cmp dword [rbx], T_PICTURE
  je .a_picture
  cmp dword [rbx], T_LINE
  jae .a_line
  RANGE 12, MIN_SIZE, 4000
  RANGE 16, MIN_SIZE, 4000
  mov eax, [rbx + 20]             ; a palette number, and perhaps rounded corners
  and eax, ~(7 | ROUND | TS_ALL | OUTLINE_ALL | TS_BULLET | TS_SERIF)
  jnz .bad
  jmp .sized
.a_picture:
  RANGE 12, MIN_SIZE, 4000
  RANGE 16, MIN_SIZE, 4000
  mov r15d, [rbx + 24]
  add rbx, 28
  lea rax, [rbx + r15]
  cmp rax, r12
  ja .bad
  cmp dword [snapshot], 0
  jne .picture_ok
  inc dword [LOC]                 ; pictures in the file
  cmp dword [LOC], MAX_IMAGES
  ja .bad
  mov rdi, rbx
  mov rsi, r15
  call picture_check
  test eax, eax
  jz .bad
.picture_ok:
  add rbx, r15
  dec r14d
  jmp .object
.a_line:
  RANGE 12, 0, 4000
  RANGE 16, 0, 4000
  RANGE 20, 0, 31
.sized:
  RANGE 24, 0, MAX_TEXT
  mov r15d, [rbx + 24]
  add rbx, 28
  lea rax, [rbx + r15]
  cmp rax, r12
  ja .bad
  mov rdi, rbx
  mov rsi, r15
  call utf8_count
  cmp rax, -1
  je .bad
  add rbx, r15
  dec r14d
  jmp .object
.next_slide:
  dec r13d
  jnz .slide
  cmp rbx, r12
  je .sound
  lea rax, [rbx + 8]              ; the speaker notes, then the font, end the file
  cmp rax, r12
  ja .bad
  cmp dword [rbx], "NOTE"
  jne .font_check
  mov eax, [rbx + 4]
  lea rcx, [rbx + rax + 8]
  cmp rcx, r12
  ja .bad
  mov r14, rcx                    ; where the notes must end
  add rbx, 8
  mov r13d, [LOC + 8]
.note:
  test r13d, r13d
  jz .notes_done
  lea rax, [rbx + 4]
  cmp rax, r12
  ja .bad
  mov r15d, [rbx]
  cmp r15d, NOTE_MAX
  ja .bad
  add rbx, 4
  lea rax, [rbx + r15]
  cmp rax, r12
  ja .bad
  mov rdi, rbx
  mov rsi, r15
  call utf8_count
  cmp rax, -1
  je .bad
  add rbx, r15
  dec r13d
  jmp .note
.notes_done:
  cmp rbx, r14
  jne .bad
  cmp rbx, r12
  je .sound
.font_check:
  lea rax, [rbx + 8]
  cmp rax, r12
  ja .bad
  cmp dword [rbx], "BACK"
  je .back_check
  cmp dword [rbx], "FONT"
  jne .bad
  mov eax, [rbx + 4]
  test eax, eax
  jz .bad
  cmp eax, 63
  ja .bad
  lea rcx, [rbx + rax + 8]
  cmp rcx, r12
  ja .bad
  lea rdi, [rbx + 8]
  mov esi, eax
  call utf8_count
  cmp rax, -1
  je .bad
  mov eax, [rbx + 4]
  lea rbx, [rbx + rax + 8]
  cmp rbx, r12
  je .sound
  lea rax, [rbx + 8]
  cmp rax, r12
  ja .bad
.back_check:
  lea rax, [rbx + 9]              ; "BACK", one byte long, the colour
  cmp rax, r12
  jne .bad
  cmp dword [rbx], "BACK"
  jne .bad
  cmp dword [rbx + 4], 1
  jne .bad
  cmp byte [rbx + 8], 7
  ja .bad
.sound:
  mov eax, 1
  EPILOG
.bad:
  xor eax, eax
  EPILOG
ENDPROC check_image

; deserialize(rdi=data, rsi=length) -> eax=1; the deck is unchanged on failure
PROC deserialize
  mov r12, rdi
  mov r13, rsi
  lea rax, [rdi + rsi]
  mov [load_end], rax
  call check_image
  test eax, eax
  jz .done
  cmp dword [snapshot], 0
  jne .keep_font
  lea rax, [doc_font]            ; a loaded file brings its own font, if any
  mov byte [rax], 0
  mov dword [deck_bg], 0
.keep_font:
  call deck_clear
  lea rbx, [r12 + 12]
.slide:
  mov eax, [deck_count]
  cmp eax, [r12 + 8]
  jae .loaded
  call slide_new
  mov r14, rax
  mov ecx, [deck_count]
  lea rdx, [deck]
  mov [rdx + rcx * 8], rax
  inc dword [deck_count]
  mov r15d, [rbx]                 ; objects
  add rbx, 4
.object:
  test r15d, r15d
  jz .slide
  mov eax, [r14 + S_COUNT]
  shl rax, 5
  lea r13, [r14 + rax + S_OBJ]
  movups xmm0, [rbx]
  movups [r13], xmm0
  mov rax, [rbx + 16]
  mov [r13 + O_H], rax
  xor edi, edi
  xor esi, esi
  call pt_new                     ; the image is not borrowed: copy the text
  test rax, rax
  jz .oom
  mov [r13 + O_TEXT], rax
  inc dword [r14 + S_COUNT]
  cmp dword [r13 + O_TYPE], T_PICTURE
  jne .read_text
  cmp dword [snapshot], 0
  jne .have_picture
  lea rdi, [rbx + 28]
  mov esi, [rbx + 24]
  call image_add
  cmp eax, -1
  je .oom
  mov [r13 + O_COLOR], eax
.have_picture:
  mov eax, [rbx + 24]
  lea rbx, [rbx + rax + 28]
  dec r15d
  jmp .object
.read_text:
  mov rdi, [r13 + O_TEXT]
  xor esi, esi
  lea rdx, [rbx + 28]
  mov ecx, [rbx + 24]
  xor r8d, r8d
  call pt_insert
  mov eax, [rbx + 24]
  lea rbx, [rbx + rax + 28]
  dec r15d
  jmp .object
.loaded:
  mov rax, [load_end]
  cmp rbx, rax
  jae .notes_loaded
  cmp dword [rbx], "NOTE"
  jne .notes_loaded
  add rbx, 8                      ; the notes: a length and the bytes for each slide
  xor r15d, r15d
.note_slide:
  cmp r15d, [deck_count]
  jae .notes_loaded
  lea rax, [deck]
  mov rdx, [rax + r15 * 8]
  mov ecx, [rbx]
  mov [rdx + S_NLEN], ecx
  add rbx, 4
  lea rdi, [rdx + S_NOTE]
  mov rsi, rbx
  add rbx, rcx
  rep movsb
  inc r15d
  jmp .note_slide
.notes_loaded:
  cmp dword [snapshot], 0
  jne .no_font
  mov rax, [load_end]
  cmp rbx, rax
  jae .no_font
  cmp dword [rbx], "FONT"
  jne .back
  mov edx, [rbx + 4]
  lea rsi, [rbx + 8]
  mov ecx, edx
  lea rdi, [doc_font]
  rep movsb
  mov byte [rdi], 0
  lea rbx, [rbx + rdx + 8]
.back:
  mov rax, [load_end]
  cmp rbx, rax
  jae .no_font
  cmp dword [rbx], "BACK"
  jne .no_font
  movzx eax, byte [rbx + 8]
  mov [deck_bg], eax
.no_font:
  mov eax, [current]              ; stay on the same slide if it exists
  mov ecx, [deck_count]
  dec ecx
  cmp eax, ecx
  cmova eax, ecx
  mov [current], eax
  mov dword [selected], -1
  mov dword [editing], 0
  mov dword [nkeys], 0
  mov eax, 1
.done:
  EPILOG
.oom:
  ud2
ENDPROC deserialize

; ----------------------------------------------------------------- history
; stack_free(rdi=data array, rsi=count variable)
PROC stack_free
  mov rbx, rdi
  mov r12, rsi
.next:
  mov rax, [r12]
  test rax, rax
  jz .done
  dec rax
  mov [r12], rax
  mov rdi, [rbx + rax * 8]
  call heap_free
  jmp .next
.done:
  EPILOG
ENDPROC stack_free

PROC history_clear
  lea rdi, [undo_data]
  lea rsi, [undo_count]
  call stack_free
  lea rdi, [redo_data]
  lea rsi, [redo_count]
  call stack_free
  EPILOG
ENDPROC history_clear

; checkpoint(edi=kind): remember the deck before a change; changes of one
; kind in a row are one step
PROC checkpoint
  mov dword [dirty], 1
  cmp edi, KIND_OTHER
  je .record
  cmp edi, [last_kind]
  je .done
.record:
  mov [last_kind], edi
  lea rdi, [redo_data]
  lea rsi, [redo_count]
  call stack_free
  cmp qword [undo_count], UNDO_MAX
  jb .room
  mov rdi, [undo_data]            ; forget the oldest
  call heap_free
  lea rdi, [undo_data]
  lea rsi, [undo_data + 8]
  mov ecx, UNDO_MAX - 1
  rep movsq
  lea rdi, [undo_len]
  lea rsi, [undo_len + 8]
  mov ecx, UNDO_MAX - 1
  rep movsq
  dec qword [undo_count]
.room:
  mov dword [snapshot], 1
  call serialize
  mov dword [snapshot], 0
  mov rcx, [undo_count]
  lea r8, [undo_data]
  mov [r8 + rcx * 8], rax
  lea r8, [undo_len]
  mov [r8 + rcx * 8], rdx
  inc qword [undo_count]
.done:
  EPILOG
ENDPROC checkpoint

; step(edi=0 undo, 1 redo)
PROC step, 32
  lea r12, [undo_data]            ; from
  lea r13, [undo_count]
  lea r14, [redo_data]            ; to
  lea r15, [redo_count]
  mov rax, undo_len - undo_data
  mov rcx, redo_len - redo_data
  test edi, edi
  jz .chosen
  xchg r12, r14
  xchg r13, r15
  xchg rax, rcx
.chosen:
  mov [LOC], rax                  ; offset from data to length, source
  mov [LOC + 8], rcx              ; and destination
  cmp qword [r13], 0
  je .done
  cmp qword [r15], UNDO_MAX
  jae .done
  mov dword [snapshot], 1
  call serialize
  mov rcx, [r15]
  mov [r14 + rcx * 8], rax
  mov r8, r14
  add r8, [LOC + 8]
  mov [r8 + rcx * 8], rdx
  inc qword [r15]
  dec qword [r13]
  mov rcx, [r13]
  mov rbx, [r12 + rcx * 8]
  mov r8, r12
  add r8, [LOC]
  mov rsi, [r8 + rcx * 8]
  mov rdi, rbx
  call deserialize
  mov dword [snapshot], 0
  mov rdi, rbx
  call heap_free
  mov dword [dirty], 1
  mov dword [last_kind], KIND_OTHER
.done:
  EPILOG
ENDPROC step

; ---------------------------------------------------------------- editing
; leave_text(): finish typing into the selected object
LEAF leave_text
  mov dword [editing], 0
  mov dword [nkeys], 0
  mov dword [last_kind], KIND_OTHER
  ret

PROC enter_text                   ; edit the selected object, caret at the end
  call chosen
  test rax, rax
  jz .done
  cmp dword [rax + O_TYPE], T_PICTURE
  je .done
  cmp dword [rax + O_TYPE], T_LINE
  jae .done                       ; lines and pictures hold no text
  mov rdi, [rax + O_TEXT]
  call pt_length
  mov [caret], rax
  mov dword [editing], 1
  mov dword [nkeys], 0
.done:
  EPILOG
ENDPROC enter_text

; add_object(edi=type)
PROC add_object
  mov r12d, edi
  call leave_text
  call cur_slide
  cmp dword [rax + S_COUNT], MAX_OBJECTS
  jae .done
  mov edi, KIND_OTHER
  call checkpoint
  call cur_slide
  mov r13, rax
  mov r14d, [rax + S_COUNT]
  mov edi, r14d
  call object_at
  mov r15, rax
  mov [r15 + O_TYPE], r12d
  mov ebx, r14d                   ; cascade so new ones do not hide old ones
  and ebx, 7
  imul ebx, ebx, 20
  cmp r12d, T_TEXT
  jne .shape
  lea eax, [rbx + 200]
  mov [r15 + O_X], eax
  lea eax, [rbx + 160]
  mov [r15 + O_Y], eax
  mov dword [r15 + O_W], 480
  mov dword [r15 + O_H], 90
  mov dword [r15 + O_COLOR], 0
  jmp .text
.shape:
  lea eax, [rbx + 330]
  mov [r15 + O_X], eax
  lea eax, [rbx + 170]
  mov [r15 + O_Y], eax
  mov dword [r15 + O_W], 300
  mov dword [r15 + O_H], 200
  mov dword [r15 + O_COLOR], 4
  cmp r12d, T_LINE
  jb .text
  mov dword [r15 + O_H], 0
  lea eax, [rbx + 270]
  mov [r15 + O_Y], eax
.text:
  xor edi, edi
  xor esi, esi
  call pt_new
  test rax, rax
  jz .done
  mov [r15 + O_TEXT], rax
  inc dword [r13 + S_COUNT]
  mov [selected], r14d
  cmp r12d, T_TEXT
  jne .done
  call enter_text
.done:
  EPILOG
ENDPROC add_object

PROC delete_object
  cmp dword [selected], -1
  je .done
  mov edi, KIND_OTHER
  call checkpoint
  call chosen
  mov rdi, [rax + O_TEXT]
  call pt_free
  call chosen
  mov r12, rax                    ; the hole
  call cur_slide
  mov ecx, [rax + S_COUNT]
  dec ecx
  mov [rax + S_COUNT], ecx
  sub ecx, [selected]             ; objects above it move down
  shl ecx, 2                      ; qwords
  mov rdi, r12
  lea rsi, [r12 + O_SIZE]
  rep movsq
  mov dword [selected], -1
  call leave_text
.done:
  EPILOG
ENDPROC delete_object

; reorder(edi=+1 towards the front, -1 towards the back)
PROC reorder
  cmp dword [selected], -1
  je .done
  mov r12d, edi
  add r12d, [selected]            ; new index
  js .done
  call cur_slide
  cmp r12d, [rax + S_COUNT]
  jae .done
  mov edi, KIND_OTHER
  call checkpoint
  call chosen
  mov r13, rax
  mov edi, r12d
  call object_at
  movups xmm0, [r13]
  movups xmm1, [r13 + 16]
  movups xmm2, [rax]
  movups xmm3, [rax + 16]
  movups [r13], xmm2
  movups [r13 + 16], xmm3
  movups [rax], xmm0
  movups [rax + 16], xmm1
  mov [selected], r12d
.done:
  EPILOG
ENDPROC reorder

; show_slide(edi=index), clamped
PROC show_slide
  mov r12d, edi
  call leave_text
  mov dword [selected], -1
  xor eax, eax
  test r12d, r12d
  cmovs r12d, eax
  mov eax, [deck_count]
  dec eax
  cmp r12d, eax
  cmovg r12d, eax
  mov [current], r12d
  EPILOG
ENDPROC show_slide

PROC new_slide                    ; after the current one
  cmp dword [deck_count], MAX_SLIDES
  jae .done
  mov edi, KIND_OTHER
  call checkpoint
  call slide_new
  mov r12, rax
  lea rbx, [deck]
  mov ecx, [deck_count]
.shift:
  mov eax, [current]
  inc eax
  cmp ecx, eax
  jbe .insert
  mov rax, [rbx + rcx * 8 - 8]
  mov [rbx + rcx * 8], rax
  dec ecx
  jmp .shift
.insert:
  mov [rbx + rcx * 8], r12
  inc dword [deck_count]
  mov edi, ecx
  call show_slide
.done:
  EPILOG
ENDPROC new_slide

; duplicate_slide(): a copy of the current one, right after it
PROC duplicate_slide, 16
  cmp dword [deck_count], MAX_SLIDES
  jae .done
  call leave_text
  call cur_slide
  mov r12, rax                    ; the original
  call new_slide                  ; an empty one after it, now current
  call cur_slide
  mov r13, rax
  xor r14d, r14d
.object:
  cmp r14d, [r12 + S_COUNT]
  jae .copy_notes
  mov eax, r14d
  shl eax, 5
  lea rbx, [r12 + rax + S_OBJ]
  lea r15, [r13 + rax + S_OBJ]
  movups xmm0, [rbx]
  movups [r15], xmm0
  movups xmm0, [rbx + 16]
  movups [r15 + 16], xmm0
  xor edi, edi
  xor esi, esi
  call pt_new
  test rax, rax
  jz .done
  mov [r15 + O_TEXT], rax
  inc dword [r13 + S_COUNT]
  mov rdi, rbx
  call text_of                    ; into scratch
  test rax, rax
  jz .next
  mov rcx, rax
  mov rdi, [r15 + O_TEXT]
  xor esi, esi
  lea rdx, [scratch]
  xor r8d, r8d
  call pt_insert
.next:
  inc r14d
  jmp .object
.copy_notes:
  mov eax, [r12 + S_NLEN]
  mov [r13 + S_NLEN], eax
  lea rsi, [r12 + S_NOTE]
  lea rdi, [r13 + S_NOTE]
  mov ecx, NOTE_MAX
  rep movsb
.done:
  EPILOG
ENDPROC duplicate_slide

; drag_slide(edi=pointer y): the dragged slide goes where the pointer is
PROC drag_slide
  mov eax, edi
  sub eax, RIBBON_H + 10
  jns .below
  xor eax, eax
.below:
  xor edx, edx
  mov ecx, THUMB_STEP
  div ecx
  mov ebx, eax
  call first_thumb
  add eax, ebx
  mov ecx, [deck_count]
  dec ecx
  cmp eax, ecx
  cmovg eax, ecx
  mov r12d, eax                   ; where to
  cmp r12d, [current]
  je .done
  cmp dword [drag_saved], 0
  jne .move
  mov dword [drag_saved], 1
  mov edi, KIND_OTHER
  call checkpoint                 ; one undo step for the whole drag
.move:
  mov eax, [current]
  cmp eax, r12d
  je .done
  mov ecx, 1
  jl .step
  mov ecx, -1
.step:
  lea edx, [rax + rcx]
  lea rbx, [deck]
  mov r8, [rbx + rax * 8]
  mov r9, [rbx + rdx * 8]
  mov [rbx + rax * 8], r9
  mov [rbx + rdx * 8], r8
  mov [current], edx
  jmp .move
.done:
  EPILOG
ENDPROC drag_slide

PROC delete_slide
  call leave_text
  mov edi, KIND_OTHER
  call checkpoint
  call cur_slide
  mov rdi, rax
  call slide_free
  lea rbx, [deck]
  mov ecx, [current]
.shift:
  mov eax, [deck_count]
  dec eax
  cmp ecx, eax
  jae .shifted
  mov rax, [rbx + rcx * 8 + 8]
  mov [rbx + rcx * 8], rax
  inc ecx
  jmp .shift
.shifted:
  dec dword [deck_count]
  jnz .show
  call slide_new                  ; a deck always has one slide
  mov [deck], rax
  mov dword [deck_count], 1
.show:
  mov edi, [current]
  call show_slide
  EPILOG
ENDPROC delete_slide

; move_slide(edi=-1 or +1)
PROC move_slide
  mov r12d, edi
  add r12d, [current]
  js .done
  cmp r12d, [deck_count]
  jae .done
  mov edi, KIND_OTHER
  call checkpoint
  lea rbx, [deck]
  mov eax, [current]
  mov rcx, [rbx + rax * 8]
  mov rdx, [rbx + r12 * 8]
  mov [rbx + rax * 8], rdx
  mov [rbx + r12 * 8], rcx
  mov [current], r12d
  mov dword [selected], -1
  call leave_text
.done:
  EPILOG
ENDPROC move_slide

; insert_bytes(rdi=data, rsi=length): into the text at the caret
PROC insert_bytes, 16
  mov r12, rdi
  mov r13, rsi
  call nfc_normalize
  mov [LOC], rax
  test rax, rax
  jz .normal
  mov r12, rax
  mov r13, rdx
.normal:
  call chosen
  test rax, rax
  jz .done
  mov rbx, [rax + O_TEXT]
  mov rdi, rbx
  call pt_length
  add rax, r13
  cmp rax, MAX_TEXT
  ja .done
  mov rdi, rbx
  mov rsi, [caret]
  mov rdx, r12
  mov rcx, r13
  xor r8d, r8d
  call pt_insert
  test eax, eax
  jz .done
  add [caret], r13
.done:
  mov rdi, [LOC]
  call heap_free
  EPILOG
ENDPROC insert_bytes

; delete_text(rdi=from, rsi=to)
PROC delete_text
  mov r12, rdi
  mov r13, rsi
  call chosen
  test rax, rax
  jz .done
  mov rdx, r13
  sub rdx, r12
  jbe .done
  mov rdi, [rax + O_TEXT]
  mov rsi, r12
  call pt_delete
  mov [caret], r12
.done:
  EPILOG
ENDPROC delete_text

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
  cmp dword [presenting], 0
  jne .presenting_char
  cmp dword [notes_focus], 0
  je .editing
  mov edi, r12d
  call notes_char
  EPILOG
.presenting_char:
  cmp r12d, ' '
  jne .done
  mov edi, [current]
  inc edi
  call show_slide
  EPILOG
.editing:
  mov qword [message], 0
  cmp dword [selected], -1
  je .done
  call chosen
  cmp dword [rax + O_TYPE], T_PICTURE
  je .done
  cmp dword [rax + O_TYPE], T_LINE
  jae .done
  cmp dword [editing], 0
  jne .typing
  call enter_text
.typing:
  mov edi, KIND_TYPING
  call checkpoint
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
  mov r13, rax
  mov rdi, [syl_start]
  mov rsi, rdi
  add rsi, [syl_len]
  call delete_text
  mov rax, [syl_start]
  mov [caret], rax
  lea rdi, [composed]
  mov rsi, r13
  call insert_bytes
  mov [syl_len], r13
  EPILOG
.plain:
  mov dword [nkeys], 0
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

; ------------------------------------------------------------------- files
LEAF set_filename                 ; rdi=path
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

PROC reset_state
  call history_clear
  mov dword [dirty], 0
  mov dword [current], 0
  mov dword [selected], -1
  mov dword [editing], 0
  mov dword [last_kind], KIND_OTHER
  mov dword [zoom_index], 0
  mov dword [pan_y], 0
  mov qword [message], 0
  EPILOG
ENDPROC reset_state

; load(rdi=path or "") -> eax=1; on failure the current deck stays
PROC load
  mov r12, rdi
  cmp byte [r12], 0
  je .fresh
  call pal_read_file
  test rax, rax
  jnz .read
  test rdx, rdx
  jnz .failed
.fresh:                           ; a new presentation (or a new file name)
  call images_clear
  call deck_init
  lea rax, [doc_font]
  mov byte [rax], 0
  mov dword [deck_bg], 0
  jmp .named
.read:
  mov r13, rax
  mov r15, rdx
  mov rdi, rax
  mov rsi, rdx
  call check_image
  mov r14d, eax
  test eax, eax
  jz .checked
  call images_clear
  mov rdi, r13
  mov rsi, r15
  call deserialize
  mov r14d, eax
.checked:
  mov rdi, r13
  call heap_free
  test r14d, r14d
  jz .failed
.named:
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
  call serialize
  mov rbx, rax
  mov rdi, [filename]
  mov rsi, rax
  call pal_write_file
  mov r12d, eax
  mov rdi, rbx
  call heap_free
  test r12d, r12d
  jz .fail
  mov dword [dirty], 0
  lea rax, [s_saved]
  mov [message], rax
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
  jne .drawn                      ; headless runs never open a system window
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

PROC proceed                      ; carry out the pending action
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
  mov [pending], edi
  call leave_text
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

PROC dialog_done                  ; edi=dialog that was showing, esi=result
  mov r12d, edi
  mov r13d, esi
  cmp r13d, DLG_PENDING
  je .done
  cmp dword [picking], 0
  je .not_picking
  mov dword [picking], 0
  lea rdi, [ext_asld]
  call dlg_set_extension
  cmp r13d, DLG_ACCEPT
  jne .done
  call dlg_path
  mov rdi, rax
  call insert_picture
  EPILOG
.not_picking:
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

; ---------------------------------------------------------------- commands
PROC present                      ; edi=1 start, 0 stop
  mov ebx, edi
  call leave_text
  mov dword [selected], -1
  mov [presenting], ebx
  cmp dword [offscreen], 0
  jne .done
  mov edi, ebx
  call win_fullscreen
.done:
  EPILOG
ENDPROC present

; set_colour(edi=palette index)
; text_object() -> rax=the selected object if it has text to format (a text box
; or a shape), else 0
PROC text_object
  call chosen
  test rax, rax
  jz .none
  mov ecx, [rax + O_TYPE]
  cmp ecx, T_TEXT
  jb .none
  cmp ecx, T_ELLIPSE
  ja .none
  EPILOG
.none:
  xor eax, eax
  EPILOG
ENDPROC text_object

; toggle_text(edi=TS_BOLD, TS_ITALIC or TS_UNDER)
PROC toggle_text
  mov ebx, edi
  call text_object
  test rax, rax
  jz .done
  mov edi, KIND_OTHER
  call checkpoint
  call text_object
  xor [rax + O_COLOR], ebx
.done:
  EPILOG
ENDPROC toggle_text

; set_align(edi=0 left, 1 centre, 2 right)
PROC set_align
  mov ebx, edi
  call text_object
  test rax, rax
  jz .done
  mov edi, KIND_OTHER
  call checkpoint
  call text_object
  and dword [rax + O_COLOR], ~TS_ALIGN
  shl ebx, 9
  or [rax + O_COLOR], ebx
.done:
  EPILOG
ENDPROC set_align

; size_step(edi=+1 or -1): a step up or down the table of sizes
PROC size_step
  mov ebx, edi
  call text_object
  test rax, rax
  jz .done
  mov edi, KIND_OTHER
  call checkpoint
  call text_object
  mov ecx, [rax + O_COLOR]
  mov edx, ecx
  shr edx, 11
  and edx, 7
  xor edx, 3                      ; the step (a field of 0 is the usual size)
  add edx, ebx
  jns .not_below
  xor edx, edx
.not_below:
  cmp edx, 7
  jbe .not_above
  mov edx, 7
.not_above:
  xor edx, 3
  shl edx, 11
  and ecx, ~TS_SIZE
  or ecx, edx
  mov [rax + O_COLOR], ecx
.done:
  EPILOG
ENDPROC size_step


PROC set_colour
  mov ebx, edi
  cmp dword [selected], -1
  je .done
  mov edi, KIND_OTHER
  call checkpoint
  call chosen
  cmp dword [rax + O_TYPE], T_PICTURE
  je .done
  and dword [rax + O_COLOR], FLIP_H | FLIP_V | ROUND | TS_ALL | OUTLINE_ALL | TS_BULLET | TS_SERIF
  or [rax + O_COLOR], ebx
.done:
  EPILOG
ENDPROC set_colour

; apply_doc_font(): the document's family into the faces 8..11
PROC apply_doc_font
  lea rdi, [doc_font]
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


; copy_object() -> eax=1 if something was copied: the chosen object (kept here,
; with its text) and its text to the system clipboard; while typing, the box's text
PROC copy_object
  call chosen
  test rax, rax
  jz .none
  mov rbx, rax
  movups xmm0, [rbx]
  movups [obj_clip], xmm0
  movups xmm0, [rbx + 16]
  movups [obj_clip + 16], xmm0
  mov rdi, rbx
  call text_of                    ; into scratch
  mov r12, rax
  mov rdi, [obj_clip_text]
  call heap_free
  mov qword [obj_clip_text], 0
  mov qword [obj_clip_len], 0
  test r12, r12
  jz .stored
  lea rdi, [r12 + 1]
  call heap_alloc
  test rax, rax
  jz .stored
  mov [obj_clip_text], rax
  mov rdi, rax
  lea rsi, [scratch]
  mov rcx, r12
  rep movsb
  mov [obj_clip_len], r12
.stored:
  mov dword [obj_clip_valid], 1
  cmp dword [offscreen], 0
  jne .copied                     ; no window: the copy stays here
  cmp qword [obj_clip_len], 0
  je .copied
  mov rdi, [obj_clip_text]
  mov rsi, [obj_clip_len]
  call clip_set
.copied:
  mov eax, 1
  EPILOG
.none:
  xor eax, eax
  EPILOG
ENDPROC copy_object

; cut_command(): copy, then take the object away, or all the text while typing
PROC cut_command
  call copy_object
  test eax, eax
  jz .done
  cmp dword [editing], 0
  jne .text
  call delete_object
  EPILOG
.text:
  mov edi, KIND_OTHER
  call checkpoint
  call chosen
  mov rdi, [rax + O_TEXT]
  call pt_length
  mov rsi, rax
  xor edi, edi
  call delete_text
.done:
  EPILOG
ENDPROC cut_command

; clipboard_text() -> rax=text on the heap (the caller frees it), rdx=length, or 0
PROC clipboard_text
  cmp dword [offscreen], 0
  jne .local
  call clip_get
  EPILOG
.local:
  mov r12, [obj_clip_len]
  test r12, r12
  jz .none
  lea rdi, [r12 + 1]
  call heap_alloc
  test rax, rax
  jz .none
  mov rdi, rax
  mov rsi, [obj_clip_text]
  mov rcx, r12
  rep movsb
  sub rdi, r12
  mov rax, rdi
  mov rdx, r12
  EPILOG
.none:
  xor eax, eax
  xor edx, edx
  EPILOG
ENDPROC clipboard_text

; paste_command(): into the text being typed, or a new object
PROC paste_command
  call clipboard_text
  mov r12, rax
  mov r13, rdx
  test r12, r12
  jnz .have
  cmp dword [editing], 0          ; nothing in the system clipboard
  jne .done
  cmp dword [obj_clip_valid], 0
  je .done
  jmp .object
.have:
  mov rdi, r12                    ; no carriage returns, no NUL, and it must be UTF-8
  mov rsi, r13
  call utf8_count
  cmp rax, -1
  je .free
  xor ecx, ecx
  xor edx, edx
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
  cmp dword [editing], 0
  je .not_typing
  test r13, r13
  jz .free
  mov edi, KIND_OTHER
  call checkpoint
  mov rdi, r12
  mov rsi, r13
  call insert_bytes
  jmp .free
.not_typing:
  cmp dword [obj_clip_valid], 0
  je .text_box
  cmp dword [offscreen], 0
  jne .object_free                ; no window: it is our own copy
  cmp r13, [obj_clip_len]
  jne .text_box
  test r13, r13
  jz .object_free
  mov rsi, r12
  mov rdi, [obj_clip_text]
  mov rcx, r13
  repe cmpsb
  jne .text_box
.object_free:
  mov rdi, r12
  call heap_free
.object:
  call paste_object
  EPILOG
.text_box:
  test r13, r13
  jz .free
  call cur_slide
  cmp dword [rax + S_COUNT], MAX_OBJECTS
  jae .free
  mov edi, T_TEXT
  call add_object
  mov rdi, r12
  mov rsi, r13
  call insert_bytes
  call leave_text
.free:
  mov rdi, r12
  call heap_free
.done:
  EPILOG
ENDPROC paste_command

; paste_object(): the copied object again, a little lower and to the right
PROC paste_object
  call leave_text
  call cur_slide
  cmp dword [rax + S_COUNT], MAX_OBJECTS
  jae .done
  mov edi, KIND_OTHER
  call checkpoint
  call cur_slide
  mov r13, rax
  mov r14d, [rax + S_COUNT]
  mov edi, r14d
  call object_at
  mov r15, rax
  movups xmm0, [obj_clip]
  movups [r15], xmm0
  movups xmm0, [obj_clip + 16]
  movups [r15 + 16], xmm0
  add dword [r15 + O_X], 24
  add dword [r15 + O_Y], 24
  cmp dword [r15 + O_X], 700
  jle .x_ok
  mov dword [r15 + O_X], 40
.x_ok:
  cmp dword [r15 + O_Y], 400
  jle .y_ok
  mov dword [r15 + O_Y], 40
.y_ok:
  xor edi, edi
  xor esi, esi
  call pt_new
  test rax, rax
  jz .done
  mov [r15 + O_TEXT], rax
  inc dword [r13 + S_COUNT]
  mov [selected], r14d
  mov rcx, [obj_clip_len]
  test rcx, rcx
  jz .done
  mov rdi, [r15 + O_TEXT]
  xor esi, esi
  mov rdx, [obj_clip_text]
  xor r8d, r8d
  call pt_insert
.done:
  EPILOG
ENDPROC paste_object

; apply_layout(edi=0 a title, 1 a title and a bulleted body): empty text boxes in
; the usual places; the title is the one left ready for typing
PROC apply_layout
  mov ebx, edi
  call cur_slide
  cmp dword [rax + S_COUNT], MAX_OBJECTS - 2
  jae .done
  test ebx, ebx
  jz .title
  mov edi, T_TEXT
  call add_object
  call chosen
  test rax, rax
  jz .done
  mov dword [rax + O_X], 60
  mov dword [rax + O_Y], 170
  mov dword [rax + O_W], 840
  mov dword [rax + O_H], 320
  mov dword [rax + O_COLOR], TS_BULLET | (1 << 11)
.title:
  mov edi, T_TEXT
  call add_object
  call chosen
  test rax, rax
  jz .done
  mov dword [rax + O_X], 60
  mov dword [rax + O_Y], 40
  mov dword [rax + O_W], 840
  mov dword [rax + O_H], 110
  mov dword [rax + O_COLOR], TS_BOLD | (1 << 9) | (5 << 11)
.done:
  EPILOG
ENDPROC apply_layout

; set_outline(edi=palette colour 0..7, or -1 for none): of the selected shape
PROC set_outline
  mov ebx, edi
  cmp dword [selected], -1
  je .done
  mov edi, KIND_OTHER
  call checkpoint
  call chosen
  cmp dword [rax + O_TYPE], T_PICTURE
  je .done
  cmp dword [rax + O_TYPE], T_LINE
  jae .done
  and dword [rax + O_COLOR], ~OUTLINE_ALL
  test ebx, ebx
  js .done
  shl ebx, 15
  or ebx, OUTLINE
  or [rax + O_COLOR], ebx
.done:
  EPILOG
ENDPROC set_outline

; --------------------------------------------------------------------- PDF
; export_to(rdi=path) -> rax=0 on success, else the message to show.
; Each slide is recorded at 960 x 540, the same commands the screen uses.
PROC export_to
  mov r15, rdi
  call apply_doc_font
  mov rdi, [cmds]
  call cmd_reset
  mov r12d, [current]
  xor ebx, ebx                    ; slide
.slide:
  mov [current], ebx
  call cur_slide
  mov rdi, rax
  xor esi, esi
  xor edx, edx
  mov ecx, SLIDE_W
  xor r8d, r8d
  call draw_slide
  mov rax, [cmds]
  mov eax, [rax + 8]              ; records so far
  lea rcx, [page_ends]
  mov [rcx + rbx * 4], eax
  inc ebx
  cmp ebx, [deck_count]
  jb .slide
  mov [current], r12d
  mov rdi, [cmds]
  lea rsi, [page_ends]
  mov edx, [deck_count]
  mov ecx, SLIDE_W << 16 | (SLIDE_W * 9 / 16)
  lea r8, [face_files]
  mov r9, r15
  call export_pages
  EPILOG
ENDPROC export_to

; export_beside(): Ctrl+P writes <file name without extension>.pdf
PROC export_beside
  call leave_text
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

; command(edi=CMD_*): ribbon buttons and shortcuts end up here
PROC command
  mov ebx, edi
  mov qword [message], 0
  cmp ebx, UI_TAB_BASE
  jb .command
  lea edi, [rbx - UI_TAB_BASE]
  call ui_set_tab
  EPILOG
.command:
  %macro ON 2                     ; command, label
    cmp ebx, %1
    je %2
  %endmacro
  ON CMD_SLIDE_NEW, .slide_new
  ON CMD_SLIDE_DUP, .slide_dup
  ON CMD_SLIDE_DEL, .slide_del
  ON CMD_SLIDE_UP, .slide_up
  ON CMD_SLIDE_DOWN, .slide_down
  ON CMD_ADD_TEXT, .add_text
  ON CMD_ADD_RECT, .add_rect
  ON CMD_ADD_ELLIPSE, .add_ellipse
  ON CMD_ADD_ROUND, .add_round
  ON CMD_BOLD, .bold
  ON CMD_ITALIC, .italic
  ON CMD_UNDERLINE, .underline
  ON CMD_GROW, .grow
  ON CMD_SHRINK, .shrink
  ON CMD_LEFT, .align_left
  ON CMD_CENTER, .align_centre
  ON CMD_RIGHT, .align_right
  ON CMD_ADD_LINE, .add_line
  ON CMD_ADD_ARROW, .add_arrow
  ON CMD_ADD_PICTURE, .add_picture
  ON CMD_FRONT, .front
  ON CMD_BACKWARD, .backward
  ON CMD_PRESENT, .present
  ON CMD_EXPORT, .export
  ON CMD_NEW, .new
  ON CMD_OPEN, .open
  ON CMD_SAVE, .save
  ON CMD_SAVEAS, .saveas
  ON CMD_UNDO, .undo
  ON CMD_REDO, .redo
  ON CMD_THEME, .theme
  ON CMD_IME, .ime
  ON CMD_ZOOMIN, .zoom_in
  ON CMD_FIND, .find_open
  ON CMD_REPLACE, .replace_open
  ON CMD_XFIND, .find_open
  ON CMD_XREPLACE, .replace_open
  ON CMD_COPY, .copy
  ON CMD_CUT, .cut
  ON CMD_PASTE, .paste
  ON CMD_BULLETS, .bullets
  ON CMD_SERIF, .serif
  ON CMD_NEXT_FONT, .next_font
  ON CMD_LAYOUT_TITLE, .layout_title
  ON CMD_LAYOUT_BODY, .layout_body
  ON CMD_ZOOMOUT, .zoom_out
  lea eax, [rbx - CMD_CELLFILL]   ; the swatches of the View tab: the background
  cmp eax, 8
  jb .background
  lea eax, [rbx - CMD_LINECOL]
  cmp eax, 8
  jb .outline_colour
  cmp ebx, CMD_NOLINE
  je .no_outline
  mov eax, ebx
  sub eax, CMD_COLOR
  cmp eax, 8
  jae .done
  mov edi, eax
  call set_colour
  EPILOG
.find_open:
  call leave_text
  mov dword [find_bar], 1
  mov dword [find_field], 0
  mov qword [message], 0
  EPILOG
.replace_open:
  call leave_text
  mov dword [find_bar], 2
  mov dword [find_field], 0
  mov qword [message], 0
  EPILOG
.copy:
  call copy_object
  EPILOG
.cut:
  call cut_command
  EPILOG
.paste:
  call paste_command
  EPILOG
.layout_title:
  xor edi, edi
  call apply_layout
  EPILOG
.layout_body:
  mov edi, 1
  call apply_layout
  EPILOG
.next_font:
  call fontmenu_open
  EPILOG
.serif:
  mov edi, TS_SERIF
  call toggle_text
  EPILOG
.bullets:
  mov edi, TS_BULLET
  call toggle_text
  EPILOG
.background:
  mov [deck_bg], eax
  mov dword [dirty], 1
  EPILOG
.outline_colour:
  lea edi, [rbx - CMD_LINECOL]
  call set_outline
  EPILOG
.no_outline:
  mov edi, -1
  call set_outline
  EPILOG
.slide_new:
  call new_slide
  EPILOG
.slide_dup:
  call duplicate_slide
  EPILOG
.slide_del:
  call delete_slide
  EPILOG
.slide_up:
  mov edi, -1
  call move_slide
  EPILOG
.slide_down:
  mov edi, 1
  call move_slide
  EPILOG
.add_text:
  mov edi, T_TEXT
  call add_object
  EPILOG
.add_rect:
  mov edi, T_RECT
  call add_object
  EPILOG
.bold:
  mov edi, TS_BOLD
  call toggle_text
  EPILOG
.italic:
  mov edi, TS_ITALIC
  call toggle_text
  EPILOG
.underline:
  mov edi, TS_UNDER
  call toggle_text
  EPILOG
.grow:
  mov edi, 1
  call size_step
  EPILOG
.shrink:
  mov edi, -1
  call size_step
  EPILOG
.align_left:
  xor edi, edi
  call set_align
  EPILOG
.align_centre:
  mov edi, 1
  call set_align
  EPILOG
.align_right:
  mov edi, 2
  call set_align
  EPILOG
.add_round:
  mov edi, T_RECT
  call add_object
  call chosen
  test rax, rax
  jz .done
  or dword [rax + O_COLOR], ROUND
  EPILOG
.add_ellipse:
  mov edi, T_ELLIPSE
  call add_object
  EPILOG
.add_line:
  mov edi, T_LINE
  call add_object
  EPILOG
.add_picture:
  call pick_picture
  EPILOG
.add_arrow:
  mov edi, T_ARROW
  call add_object
  EPILOG
.front:
  mov edi, 1
  call reorder
  EPILOG
.backward:
  mov edi, -1
  call reorder
  EPILOG
.export:
  call export_beside
  EPILOG
.present:
  mov edi, 1
  call present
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
.undo:
  xor edi, edi
  call step
  EPILOG
.redo:
  mov edi, 1
  call step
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
  mov dword [pan_y], 0
.zoom_done:
  EPILOG
.zoom_out:
  cmp dword [zoom_index], -1
  jle .zoom_done
  dec dword [zoom_index]
  mov dword [pan_y], 0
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
.done:
  EPILOG
ENDPROC command

; nudge(edi=dx, esi=dy)
PROC nudge
  mov r12d, edi
  mov r13d, esi
  mov edi, KIND_NUDGE
  call checkpoint
  call chosen
  mov ecx, [rax + O_X]
  add ecx, r12d
  mov edx, 3900
  cmp ecx, edx
  cmovg ecx, edx
  neg edx
  cmp ecx, edx
  cmovl ecx, edx
  mov [rax + O_X], ecx
  mov ecx, [rax + O_Y]
  add ecx, r13d
  mov edx, 3900
  cmp ecx, edx
  cmovg ecx, edx
  neg edx
  cmp ecx, edx
  cmovl ecx, edx
  mov [rax + O_Y], ecx
  EPILOG
ENDPROC nudge

; ctrl_command(edi=letter) -> eax=CMD_* or 0
LEAF ctrl_command
  lea r8, [shortcut_letters]
  lea r9, [shortcut_commands]
.next:
  mov al, [r8]
  test al, al
  jz .none
  cmp al, dil
  je .found
  inc r8
  inc r9
  jmp .next
.found:
  movzx eax, byte [r9]
  ret
.none:
  xor eax, eax
  ret

section .rodata
s_nofont:   db "This font is not on this computer: showing Noto Sans", 0
s_noembed:  db "This font may not be embedded: the PDF uses Noto Sans", 0
menu_cut:    db "Cut", 0
menu_copy:   db "Copy", 0
menu_paste:  db "Paste", 0
menu_front:  db "Bring to front", 0
menu_back:   db "Send backward", 0
menu_new:    db "New slide", 0
align 8
object_menu:
  dd CMD_CUT, 0
  dq menu_cut
  dd CMD_COPY, 0
  dq menu_copy
  dd CMD_PASTE, 0
  dq menu_paste
  dd 0, 0
  dq 0
  dd CMD_FRONT, 0
  dq menu_front
  dd CMD_BACKWARD, 0
  dq menu_back
  dd 0, 0
  dq 0
  dd CMD_SLIDE_NEW, 0
  dq menu_new
%define OBJECT_MENU_ITEMS 8
rec_tag:    db "slides", 0
rec_ext:    db ".pptf", 0
s_restored: db "Restored the work that was not saved", 0
s_find_label: db "Find: ", 0
s_repl_label: db "Replace with: ", 0
s_not_found: db "Not found", 0
s_changed:  db " objects changed", 0
s_in_notes: db "Found in the speaker notes of this slide", 0
hint_text:   db "Click to add text"
%define HINT_LEN 17
bullet_glyph: db 0xE2, 0x80, 0xA2    ; U+2022
zoom_steps:  dd 75, 100, 125, 150, 200
shortcut_letters:  db "MDBQLRNOSZYTEPJCXVFH", 0
shortcut_commands: db CMD_SLIDE_NEW, CMD_SLIDE_DEL, CMD_ADD_TEXT, CMD_ADD_RECT, CMD_ADD_ELLIPSE
                   db CMD_PRESENT, CMD_NEW, CMD_OPEN, CMD_SAVE, CMD_UNDO, CMD_REDO, CMD_THEME, CMD_IME, CMD_EXPORT
                   db CMD_SLIDE_DUP, CMD_COPY, CMD_CUT, CMD_PASTE, CMD_FIND, CMD_REPLACE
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
  cmp dword [notes_focus], 0
  je .not_in_notes
  cmp dword [presenting], 0
  jne .not_in_notes
  mov edi, r12d
  mov esi, r13d
  call notes_key
  test eax, eax
  jnz .done
.not_in_notes:
  cmp dword [presenting], 0
  jne .showing
  mov dword [nkeys], 0
  cmp r12d, 0x100
  jae .special
  test r13d, MOD_CTRL
  jz .done
  cmp r12d, 'S'
  jne .letter
  test r13d, MOD_SHIFT
  jz .letter
  mov edi, CMD_SAVEAS
  call command
  EPILOG
.letter:
  mov edi, r12d
  call ctrl_command
  test eax, eax
  jz .done
  mov edi, eax
  call command
  EPILOG

.showing:
  cmp r12d, K_ESCAPE
  jne .not_stop
  xor edi, edi
  call present
  EPILOG
.not_stop:
  mov edi, [current]
  cmp r12d, K_RIGHT
  je .forward
  cmp r12d, K_DOWN
  je .forward
  cmp r12d, K_ENTER
  je .forward
  cmp r12d, K_PGDN
  je .forward
  cmp r12d, K_LEFT
  je .backward
  cmp r12d, K_UP
  je .backward
  cmp r12d, K_BACK
  je .backward
  cmp r12d, K_PGUP
  je .backward
  EPILOG
.forward:
  inc edi
  call show_slide
  EPILOG
.backward:
  dec edi
  call show_slide
  EPILOG

.special:
  mov qword [message], 0
  cmp r12d, K_F5
  jne .not_f5
  mov edi, CMD_PRESENT
  call command
  EPILOG
.not_f5:
  cmp r12d, K_PGUP
  jne .not_pgup
  mov edi, [current]
  dec edi
  call show_slide
  EPILOG
.not_pgup:
  cmp r12d, K_PGDN
  jne .not_pgdn
  mov edi, [current]
  inc edi
  call show_slide
  EPILOG
.not_pgdn:
  cmp dword [selected], -1
  je .no_object
  cmp dword [editing], 0
  jne .in_text
  ; an object is selected but its text is not being edited
  cmp r12d, K_ESCAPE
  jne .o1
  mov dword [selected], -1
  EPILOG
.o1:
  cmp r12d, K_DELETE
  je .remove
  cmp r12d, K_BACK
  je .remove
  cmp r12d, K_ENTER
  jne .o2
  call enter_text
  EPILOG
.o2:
  test r13d, MOD_CTRL
  jz .move
  mov edi, 1
  cmp r12d, K_UP
  je .order
  mov edi, -1
  cmp r12d, K_DOWN
  jne .done
.order:
  call reorder
  EPILOG
.move:
  xor edi, edi
  xor esi, esi
  cmp r12d, K_LEFT
  jne .m1
  mov edi, -8
.m1:
  cmp r12d, K_RIGHT
  jne .m2
  mov edi, 8
.m2:
  cmp r12d, K_UP
  jne .m3
  mov esi, -8
.m3:
  cmp r12d, K_DOWN
  jne .m4
  mov esi, 8
.m4:
  mov eax, edi
  or eax, esi
  jz .done
  call nudge
  EPILOG
.remove:
  call delete_object
  EPILOG
.no_object:                       ; arrows walk through the slides
  mov edi, [current]
  cmp r12d, K_UP
  je .backward
  cmp r12d, K_LEFT
  je .backward
  cmp r12d, K_DOWN
  je .forward
  cmp r12d, K_RIGHT
  je .forward
  EPILOG

.in_text:
  cmp r12d, K_ESCAPE
  jne .t1
  call leave_text
  EPILOG
.t1:
  call chosen
  mov rdi, rax
  call text_of
  mov r14, rax                    ; length
  cmp r12d, K_LEFT
  je .left
  cmp r12d, K_RIGHT
  je .right
  cmp r12d, K_HOME
  je .home
  cmp r12d, K_END
  je .end
  cmp r12d, K_BACK
  je .erase_back
  cmp r12d, K_DELETE
  je .erase
  cmp r12d, K_ENTER
  jne .done
  mov edi, 10
  call type_char
  EPILOG
.left:
  mov dword [last_kind], KIND_OTHER
  lea rdi, [scratch]
  mov rsi, r14
  mov rdx, [caret]
  call grapheme_prev
  mov [caret], rax
  EPILOG
.right:
  mov dword [last_kind], KIND_OTHER
  lea rdi, [scratch]
  mov rsi, r14
  mov rdx, [caret]
  call grapheme_next
  mov [caret], rax
  EPILOG
.home:
  mov rax, [caret]
  lea rcx, [scratch]
.home_back:
  test rax, rax
  jz .set
  cmp byte [rcx + rax - 1], 10
  je .set
  dec rax
  jmp .home_back
.end:
  mov rax, [caret]
  lea rcx, [scratch]
.end_forward:
  cmp rax, r14
  jae .set
  cmp byte [rcx + rax], 10
  je .set
  inc rax
  jmp .end_forward
.set:
  mov [caret], rax
  mov dword [last_kind], KIND_OTHER
  EPILOG
.erase_back:
  mov edi, KIND_TYPING
  call checkpoint
  lea rdi, [scratch]
  mov rsi, r14
  mov rdx, [caret]
  call grapheme_prev
  mov rdi, rax
  mov rsi, [caret]
  call delete_text
  EPILOG
.erase:
  mov edi, KIND_TYPING
  call checkpoint
  lea rdi, [scratch]
  mov rsi, r14
  mov rdx, [caret]
  call grapheme_next
  mov rsi, rax
  mov rdi, [caret]
  call delete_text
.done:
  EPILOG
ENDPROC key

; ---------------------------------------------------------------- geometry
; geometry(): where the slide sits for the current view size
PROC geometry
  cmp dword [presenting], 0
  jne .full
  cmp dword [offscreen], 2
  je .full
  mov eax, [view_w]
  sub eax, PANEL_W + 24
  mov ecx, [view_h]
  sub ecx, RIBBON_H + STATUS_H + 24 + NOTES_H
  mov ebx, PANEL_W
  mov r12d, RIBBON_H
  mov r13d, [view_h]
  sub r13d, RIBBON_H + STATUS_H + NOTES_H   ; height of the area
  mov r14d, [view_w]
  sub r14d, PANEL_W               ; width of the area
  jmp .fit
.full:
  mov eax, [view_w]
  mov ecx, [view_h]
  xor ebx, ebx
  xor r12d, r12d
  mov r13d, ecx
  mov r14d, eax
.fit:                             ; width = min(aw, ah * 16 / 9)
  mov esi, eax
  mov eax, ecx
  shl eax, 4
  xor edx, edx
  mov ecx, 9
  div ecx
  cmp eax, esi
  cmovg eax, esi
  mov ecx, 32
  cmp eax, ecx
  cmovl eax, ecx
  cmp dword [presenting], 0
  jne .zoomed
  cmp dword [offscreen], 2
  je .zoomed
  movsxd rdx, dword [zoom_index]  ; the zoom is relative to the fitted slide
  lea rcx, [zoom_steps]
  imul eax, [rcx + rdx * 4 + 4]
  add eax, 50
  mov ecx, 100
  xor edx, edx
  div ecx
  cmp eax, 32
  jge .zoomed
  mov eax, 32
.zoomed:
  mov [ow], eax
  mov ecx, r14d
  sub ecx, eax
  sar ecx, 1
  add ecx, ebx
  mov [ox], ecx
  cmp eax, r14d
  jle .x_done
  call chosen                     ; wider than the area: centre on the chosen object
  test rax, rax
  jz .x_done
  mov ecx, [rax + O_W]
  sar ecx, 1
  add ecx, [rax + O_X]
  imul ecx, [ow]
  mov eax, ecx
  cdq
  mov ecx, SLIDE_W
  idiv ecx
  mov ecx, r14d
  sar ecx, 1
  add ecx, ebx
  sub ecx, eax
  cmp ecx, ebx
  cmovg ecx, ebx
  mov edx, ebx
  add edx, r14d
  sub edx, [ow]
  cmp ecx, edx
  cmovl ecx, edx
  mov [ox], ecx
.x_done:
  mov eax, [ow]
  imul eax, eax, 9
  sar eax, 4                      ; height
  mov r15d, r13d                  ; the height of the area
  sub r13d, eax
  sar r13d, 1
  add r13d, r12d
  mov [oy], r13d
  cmp eax, r15d
  jle .y_done
  sub eax, r15d                   ; taller than the area: scrolled by pan_y
  mov edx, [pan_y]
  cmp edx, eax
  cmovg edx, eax
  xor ecx, ecx
  test edx, edx
  cmovs edx, ecx
  mov [pan_y], edx
  mov eax, r12d
  sub eax, edx
  mov [oy], eax
.y_done:
  EPILOG
ENDPROC geometry

; scaled(eax=slide units, ecx=slide width on screen) -> eax=pixels
LEAF scaled
  imul eax, ecx
  cdq
  mov r8d, SLIDE_W
  idiv r8d
  ret

; to_units(eax=pixels) -> eax, relative to the slide
LEAF to_units
  imul eax, eax, SLIDE_W
  cdq
  idiv dword [ow]
  ret

; line_ends(rdi=object, rsi=out {tail x, y, head x, y}) in slide units
LEAF line_ends
  mov eax, [rdi + O_X]
  mov edx, eax
  add edx, [rdi + O_W]
  test dword [rdi + O_COLOR], FLIP_H
  jz .x
  xchg eax, edx
.x:
  mov [rsi], eax
  mov [rsi + 8], edx
  mov eax, [rdi + O_Y]
  mov edx, eax
  add edx, [rdi + O_H]
  test dword [rdi + O_COLOR], FLIP_V
  jz .y
  xchg eax, edx
.y:
  mov [rsi + 4], eax
  mov [rsi + 12], edx
  ret

; near_line(rdi=object, esi=x, edx=y) -> eax=1 within 10 units of the line
PROC near_line, 32
  mov r12d, esi
  mov r13d, edx
  lea rsi, [LOC]
  call line_ends
  mov eax, r12d
  sub eax, [LOC]
  cvtsi2sd xmm0, eax              ; point from the tail
  mov eax, r13d
  sub eax, [LOC + 4]
  cvtsi2sd xmm1, eax
  mov eax, [LOC + 8]
  sub eax, [LOC]
  cvtsi2sd xmm2, eax              ; direction
  mov eax, [LOC + 12]
  sub eax, [LOC + 4]
  cvtsi2sd xmm3, eax
  movsd xmm4, xmm2
  mulsd xmm4, xmm2
  movsd xmm5, xmm3
  mulsd xmm5, xmm3
  addsd xmm4, xmm5                ; length squared
  xorpd xmm5, xmm5                ; t
  comisd xmm4, xmm5
  jbe .distance
  movsd xmm5, xmm0
  mulsd xmm5, xmm2
  movsd xmm6, xmm1
  mulsd xmm6, xmm3
  addsd xmm5, xmm6
  divsd xmm5, xmm4
  xorpd xmm6, xmm6
  maxsd xmm5, xmm6
  mov eax, 1
  cvtsi2sd xmm6, eax
  minsd xmm5, xmm6
.distance:
  mulsd xmm2, xmm5
  subsd xmm0, xmm2
  mulsd xmm3, xmm5
  subsd xmm1, xmm3
  mulsd xmm0, xmm0
  mulsd xmm1, xmm1
  addsd xmm0, xmm1
  mov eax, 100
  cvtsi2sd xmm1, eax
  xor eax, eax
  comisd xmm0, xmm1
  setbe al
  EPILOG
ENDPROC near_line

; handle_point(rdi=object, esi=handle) -> eax=x, edx=y in slide units
LEAF handle_point
  lea r8, [handle_x]
  movzx eax, byte [r8 + rsi]
  imul eax, [rdi + O_W]
  sar eax, 1
  add eax, [rdi + O_X]
  lea r8, [handle_y]
  movzx edx, byte [r8 + rsi]
  imul edx, [rdi + O_H]
  sar edx, 1
  add edx, [rdi + O_Y]
  ret

; press(edi=x, esi=y): the left button went down
PROC pointer_down, 16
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
  mov dword [drag], DRAG_NONE
  call fontmenu_is_open
  test eax, eax
  jz .no_font_menu
  lea rcx, [doc_font]             ; a click while the list of fonts is open picks or closes it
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
  cmp dword [presenting], 0
  je .editor
  mov edi, [current]
  inc edi
  call show_slide
  EPILOG
.editor:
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
  jl .not_status
  mov edi, r12d
  mov esi, r13d
  call status_hit                 ; the input method button, the zoom
  test eax, eax
  jz .not_status
  cmp eax, UI_ZOOM_BASE
  jb .status_command
  sub eax, UI_ZOOM_BASE + 1
  mov [zoom_index], eax
  mov dword [pan_y], 0
  EPILOG
.status_command:
  mov edi, eax
  call command
  EPILOG
.not_status:
  mov dword [notes_focus], 0
  mov eax, [view_h]
  sub eax, STATUS_H + NOTES_H
  cmp r13d, eax
  jl .not_notes
  mov eax, [view_h]
  sub eax, STATUS_H
  cmp r13d, eax
  jge .not_notes
  cmp r12d, PANEL_W
  jl .not_notes
  mov dword [notes_focus], 1      ; the notes area
  mov dword [selected], -1
  call leave_text
  EPILOG
.not_notes:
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
  cmp r12d, PANEL_W
  jge .canvas
  mov eax, r13d                   ; a thumbnail
  sub eax, RIBBON_H + 10
  js .done
  xor edx, edx
  mov ecx, THUMB_STEP
  div ecx
  mov ebx, eax
  call first_thumb
  add eax, ebx
  cmp eax, [deck_count]
  jae .done
  mov edi, eax
  call show_slide
  mov dword [drag], DRAG_SLIDE
  mov dword [drag_saved], 0
  EPILOG
.canvas:
  call geometry
  mov eax, r12d
  sub eax, [ox]
  call to_units
  mov r12d, eax                   ; pointer in slide units
  mov eax, r13d
  sub eax, [oy]
  call to_units
  mov r13d, eax
  ; a handle of the current selection comes first
  call chosen
  test rax, rax
  jz .objects
  mov r15, rax
  xor r14d, r14d
  cmp dword [r15 + O_TYPE], T_LINE
  jb .handle
  mov r14d, 1                     ; the head first: it matters for arrows
.end:
  mov rdi, r15
  lea rsi, [LOC]
  call line_ends
  mov eax, r14d
  shl eax, 3
  mov ecx, [LOC + rax]
  sub ecx, r12d
  mov edx, [LOC + rax + 4]
  sub edx, r13d
  cmp ecx, 10
  jg .next_end
  cmp ecx, -10
  jl .next_end
  cmp edx, 10
  jg .next_end
  cmp edx, -10
  jl .next_end
  lea eax, [r14 + DRAG_END]
  mov [drag], eax
  jmp .start
.next_end:
  dec r14d
  jns .end
  jmp .objects
.handle:
  mov rdi, r15
  mov esi, r14d
  call handle_point
  sub eax, r12d
  sub edx, r13d
  cmp eax, 10
  jg .next_handle
  cmp eax, -10
  jl .next_handle
  cmp edx, 10
  jg .next_handle
  cmp edx, -10
  jl .next_handle
  lea eax, [r14 + DRAG_SIZE]
  mov [drag], eax
  jmp .start
.next_handle:
  inc r14d
  cmp r14d, 8
  jb .handle
.objects:                         ; topmost first
  call cur_slide
  mov r14d, [rax + S_COUNT]
.object:
  dec r14d
  js .nothing
  mov edi, r14d
  call object_at
  cmp dword [rax + O_TYPE], T_LINE
  jb .boxed
  mov rdi, rax
  mov esi, r12d
  mov edx, r13d
  call near_line
  test eax, eax
  jz .object
  jmp .hit
.boxed:
  mov ecx, r12d
  sub ecx, [rax + O_X]
  js .object
  cmp ecx, [rax + O_W]
  jg .object
  mov ecx, r13d
  sub ecx, [rax + O_Y]
  js .object
  cmp ecx, [rax + O_H]
  jg .object
.hit:
  cmp r14d, [selected]
  je .same
  call leave_text
  mov [selected], r14d
.same:
  mov dword [drag], DRAG_MOVE
  jmp .start
.nothing:
  call leave_text
  mov dword [selected], -1
  EPILOG
.start:
  mov [drag_x], r12d
  mov [drag_y], r13d
  mov dword [drag_saved], 0
  call chosen
  movups xmm0, [rax + O_X]
  movups [drag_rect], xmm0
  mov ecx, [rax + O_COLOR]
  mov [drag_colour], ecx
.done:
  EPILOG
ENDPROC pointer_down

; drag_to(edi=x, esi=y): the pointer moved with the button held
%macro LIMIT_REG 1                ; keep a coordinate within -2000..2000
  mov r8d, -2000
  cmp %1, r8d
  cmovl %1, r8d
  mov r8d, 2000
  cmp %1, r8d
  cmovg %1, r8d
%endmacro

PROC drag_to, 16
  cmp dword [drag], DRAG_NONE
  je .done
  cmp dword [drag], DRAG_SLIDE
  jne .on_canvas
  mov edi, esi
  call drag_slide
  jmp .done
.on_canvas:
  mov r12d, edi
  mov r13d, esi
  call geometry
  mov eax, r12d
  sub eax, [ox]
  call to_units
  sub eax, [drag_x]
  mov r12d, eax                   ; dx
  mov eax, r13d
  sub eax, [oy]
  call to_units
  sub eax, [drag_y]
  mov r13d, eax                   ; dy
  mov eax, r12d
  or eax, r13d
  jnz .moved
  cmp dword [drag_saved], 0
  je .done
.moved:
  cmp dword [drag_saved], 0
  jne .apply
  mov edi, KIND_OTHER             ; one undo step for the whole drag
  call checkpoint
  mov dword [drag_saved], 1
.apply:
  call chosen
  test rax, rax
  jz .done
  mov rbx, rax
  mov r14d, [drag_rect]           ; x
  mov r15d, [drag_rect + 8]       ; w
  mov ecx, [drag_rect + 4]        ; y
  mov edx, [drag_rect + 12]       ; h
  cmp dword [drag], DRAG_MOVE
  jne .resize
  add r14d, r12d
  add ecx, r13d
  jmp .store
.resize:
  cmp dword [drag], DRAG_END
  jae .drag_end
  mov eax, [drag]
  sub eax, DRAG_SIZE
  lea r8, [handle_x]
  movzx r9d, byte [r8 + rax]
  lea r8, [handle_y]
  movzx r10d, byte [r8 + rax]
  cmp r9d, 1
  je .vertical
  jb .left
  add r15d, r12d                  ; right edge
  jmp .vertical
.left:
  mov eax, r15d                   ; left edge: the right one stays
  sub eax, MIN_SIZE
  cmp r12d, eax
  cmovg r12d, eax
  add r14d, r12d
  sub r15d, r12d
.vertical:
  cmp r10d, 1
  je .store
  jb .top
  add edx, r13d
  jmp .store
.top:
  mov eax, edx
  sub eax, MIN_SIZE
  cmp r13d, eax
  cmovg r13d, eax
  add ecx, r13d
  sub edx, r13d
.store:
  %macro LIMIT 3                  ; register, low, high
    mov eax, %2
    cmp %1, eax
    cmovl %1, eax
    mov eax, %3
    cmp %1, eax
    cmovg %1, eax
  %endmacro
  LIMIT r14d, -3900, 3900
  LIMIT ecx, -3900, 3900
  cmp dword [rbx + O_TYPE], T_LINE
  jb .sizes
  LIMIT r15d, 0, 4000
  LIMIT edx, 0, 4000
  jmp .write
.sizes:
  LIMIT r15d, MIN_SIZE, 4000
  LIMIT edx, MIN_SIZE, 4000
.write:
  mov [rbx + O_X], r14d
  mov [rbx + O_Y], ecx
  mov [rbx + O_W], r15d
  mov [rbx + O_H], edx
.done:
  EPILOG

.drag_end:                        ; one end of a line follows the pointer
  ; where both ends were when the drag began
  mov eax, r14d
  mov r8d, r14d
  add r8d, r15d
  test dword [drag_colour], FLIP_H
  jz .ex
  xchg eax, r8d
.ex:
  mov [LOC], eax                  ; tail x
  mov [LOC + 8], r8d              ; head x
  mov eax, ecx
  mov r8d, ecx
  add r8d, edx
  test dword [drag_colour], FLIP_V
  jz .ey
  xchg eax, r8d
.ey:
  mov [LOC + 4], eax
  mov [LOC + 12], r8d
  mov eax, [drag]
  sub eax, DRAG_END
  shl eax, 3                      ; the moving end
  mov ecx, eax
  xor ecx, 8                      ; the fixed one
  add [LOC + rax], r12d
  add [LOC + rax + 4], r13d
  %assign i 0
  %rep 2                          ; stay on the page; snap when nearly level
    mov edx, [LOC + rax + i * 4]
    LIMIT_REG edx
    mov r8d, edx
    sub r8d, [LOC + rcx + i * 4]
    add r8d, 8
    cmp r8d, 16
    cmovbe edx, [LOC + rcx + i * 4]
    mov [LOC + rax + i * 4], edx
  %assign i i + 1
  %endrep
  mov eax, [rbx + O_COLOR]
  and eax, ~(FLIP_H | FLIP_V)
  mov ecx, [LOC]
  mov edx, [LOC + 8]
  cmp ecx, edx
  jle .wx
  or eax, FLIP_H
  xchg ecx, edx
.wx:
  sub edx, ecx
  mov [rbx + O_X], ecx
  mov [rbx + O_W], edx
  mov ecx, [LOC + 4]
  mov edx, [LOC + 12]
  cmp ecx, edx
  jle .wy
  or eax, FLIP_V
  xchg ecx, edx
.wy:
  sub edx, ecx
  mov [rbx + O_Y], ecx
  mov [rbx + O_H], edx
  mov [rbx + O_COLOR], eax
  EPILOG
ENDPROC drag_to

LEAF release
  mov dword [drag], DRAG_NONE
  ret

; ----------------------------------------------------------------- drawing
%macro RECT 5                     ; x, y, w, h, colour operand
  mov r9d, %5
  mov esi, %1
  mov edx, %2
  mov ecx, %3
  mov r8d, %4
  mov rdi, [cmds]
  call cmd_rect
%endmacro

; match_here(rdi=text) -> eax=1 if the text starts with what is being found, ignoring
; the case of the letters A-Z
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
  xor r14d, r14d
  xor r15d, r15d
  xor ebx, ebx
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
  cmp rax, MAX_TEXT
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
  cmp r15, MAX_TEXT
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

; right_click(edi=x, esi=y): the menu of what is under the pointer on the slide, which is
; chosen first
PROC right_click
  mov r12d, edi
  mov r13d, esi
  cmp r12d, PANEL_W
  jl .done
  cmp r13d, RIBBON_H
  jl .done
  mov eax, [view_h]
  sub eax, STATUS_H + NOTES_H
  cmp r13d, eax
  jge .done
  mov edi, r12d                   ; the same hit test as a left press: it chooses the object
  mov esi, r13d
  call pointer_down
  call release
  mov edi, r12d
  mov esi, r13d
  lea rdx, [object_menu]
  mov ecx, OBJECT_MENU_ITEMS
  mov r8d, [view_w]
  mov r9d, [view_h]
  call popup_open
.done:
  EPILOG
ENDPROC right_click

; set_object_text(rdi=object, rsi=text, rdx=length): all of its text replaced
PROC set_object_text
  mov rbx, rdi
  mov r12, rsi
  mov r13, rdx
  cmp r13, MAX_TEXT
  ja .done
  mov rdi, [rbx + O_TEXT]
  call pt_length
  test rax, rax
  jz .insert
  mov rdx, rax
  mov rdi, [rbx + O_TEXT]
  xor esi, esi
  call pt_delete
.insert:
  test r13, r13
  jz .done
  mov rdi, [rbx + O_TEXT]
  xor esi, esi
  mov rdx, r12
  mov rcx, r13
  xor r8d, r8d
  call pt_insert
.done:
  EPILOG
ENDPROC set_object_text

; find_next() -> eax=1 if it went to the next object, after the chosen one (slide by slide),
; round to the first, whose text has what is being found
PROC find_next, 32
  call leave_text
  cmp dword [find_len], 0
  je .none
  mov eax, [current]
  shl eax, 10
  add eax, [selected]             ; where it is now (the chosen object, -1 for none)
  cmp dword [notes_focus], 0
  je .position
  mov eax, [current]              ; or in the notes of the slide, which come after its objects
  shl eax, 10
  add eax, 1023
.position:
  mov r14d, eax
  mov dword [LOC], 0x7FFFFFFF     ; the first after it
  mov dword [LOC + 4], 0x7FFFFFFF ; the first of all
  xor r12d, r12d                  ; slide
.slide:
  cmp r12d, [deck_count]
  jae .picked
  lea rax, [deck]
  mov r15, [rax + r12 * 8]
  xor r13d, r13d                  ; object
.object:
  cmp r13d, [r15 + S_COUNT]
  jae .next_slide
  mov eax, r13d
  shl eax, 5
  lea rdi, [r15 + rax + S_OBJ]
  cmp dword [rdi + O_TYPE], T_PICTURE
  je .next_object
  call text_of                    ; into scratch
  lea rdi, [scratch]
  mov rsi, rax
  call contains_find
  test eax, eax
  jz .next_object
  mov eax, r12d
  shl eax, 10
  add eax, r13d
  cmp eax, [LOC + 4]
  jge .not_first
  mov [LOC + 4], eax
.not_first:
  cmp eax, r14d
  jle .next_object
  cmp eax, [LOC]
  jge .next_object
  mov [LOC], eax
.next_object:
  inc r13d
  jmp .object
.next_slide:
  lea rdi, [r15 + S_NOTE]         ; the speaker notes of the slide: the last place on it
  mov esi, [r15 + S_NLEN]
  call contains_find
  test eax, eax
  jz .no_notes
  mov eax, r12d
  shl eax, 10
  add eax, 1023
  cmp eax, [LOC + 4]
  jge .notes_not_first
  mov [LOC + 4], eax
.notes_not_first:
  cmp eax, r14d
  jle .no_notes
  cmp eax, [LOC]
  jge .no_notes
  mov [LOC], eax
.no_notes:
  inc r12d
  jmp .slide
.picked:
  mov eax, [LOC]
  cmp eax, 0x7FFFFFFF
  jne .go
  mov eax, [LOC + 4]
  cmp eax, 0x7FFFFFFF
  je .none
.go:
  mov r13d, eax
  and r13d, 1023                  ; the object, or 1023 for the notes
  shr eax, 10
  mov edi, eax
  call show_slide
  cmp r13d, 1023
  je .in_notes
  mov [selected], r13d
  mov dword [notes_focus], 0
  mov qword [message], 0
  mov eax, 1
  EPILOG
.in_notes:
  mov dword [notes_focus], 1
  lea rax, [s_in_notes]
  mov [message], rax
  mov eax, 1
  EPILOG
.none:
  lea rax, [s_not_found]
  mov [message], rax
  xor eax, eax
  EPILOG
ENDPROC find_next

; replace_notes(rdi=slide) -> eax=1 if the words were replaced in its speaker notes
PROC replace_notes
  mov rbx, rdi
  lea rdi, [rbx + S_NOTE]
  mov esi, [rbx + S_NLEN]
  call replace_in
  test edx, edx
  jz .no
  cmp rax, NOTE_MAX
  ja .no
  mov [rbx + S_NLEN], eax
  lea rsi, [find_dst]
  lea rdi, [rbx + S_NOTE]
  mov rcx, rax
  rep movsb
  mov eax, 1
  EPILOG
.no:
  xor eax, eax
  EPILOG
ENDPROC replace_notes

; replace_current(): in the chosen object, then on to the next
PROC replace_current
  call leave_text
  cmp dword [find_len], 0
  je .done
  cmp dword [notes_focus], 0
  je .object
  mov edi, KIND_OTHER             ; the notes have the focus: here
  call checkpoint
  call cur_slide
  mov rdi, rax
  call replace_notes
  jmp .next
.object:
  call chosen
  test rax, rax
  jz .next
  mov rbx, rax
  mov rdi, rax
  call text_of
  mov r12, rax
  lea rdi, [scratch]
  mov rsi, rax
  call contains_find
  test eax, eax
  jz .next
  mov edi, KIND_OTHER
  call checkpoint
  lea rdi, [scratch]
  mov rsi, r12
  call replace_in
  test edx, edx
  jz .next
  mov rdi, rbx
  lea rsi, [find_dst]
  mov rdx, rax
  call set_object_text
.next:
  call find_next
.done:
  EPILOG
ENDPROC replace_current

; replace_all(): in every object, as one undo step
PROC replace_all
  call leave_text
  cmp dword [find_len], 0
  je .done
  mov edi, KIND_OTHER
  call checkpoint
  xor r14d, r14d                  ; objects changed
  xor r12d, r12d
.slide:
  cmp r12d, [deck_count]
  jae .finished
  lea rax, [deck]
  mov r15, [rax + r12 * 8]
  inc r12d
  mov rdi, r15                    ; the speaker notes of the slide
  call replace_notes
  add r14d, eax
  xor r13d, r13d
.object:
  cmp r13d, [r15 + S_COUNT]
  jae .slide
  mov eax, r13d
  shl eax, 5
  lea rbx, [r15 + rax + S_OBJ]
  inc r13d
  cmp dword [rbx + O_TYPE], T_PICTURE
  je .object
  mov rdi, rbx
  call text_of
  mov rsi, rax
  lea rdi, [scratch]
  call replace_in
  test edx, edx
  jz .object
  mov rdi, rbx
  lea rsi, [find_dst]
  mov rdx, rax
  call set_object_text
  inc r14d
  jmp .object
.finished:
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
  lea rdx, [find_text]
  cmp dword [find_field], 0
  je .have
  lea r8, [repl_len]
  lea rdx, [repl_text]
.have:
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
  cmp edi, 'A'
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

; bar_segment(rdi=label, rsi=text, edx=its length, ecx=1 if it has the caret)
PROC bar_segment
  mov r12, rdi
  mov r13, rsi
  mov r14d, edx
  mov r15d, ecx
  xor ebx, ebx
.label_length:
  cmp byte [r12 + rbx], 0
  je .have_label
  inc ebx
  jmp .label_length
.have_label:
  mov rdi, [cmds]
  mov esi, [bar_x]
  mov edx, [view_h]
  sub edx, 7
  mov rcx, r12
  mov r8, rbx
  mov r9d, [g_tokens + TK_STATUS_INK * 4]
  call cmd_text
  mov rdi, r12
  mov rsi, rbx
  mov edx, 12
  call text_measure
  lea eax, [rax + 4]
  add [bar_x], eax
  mov rdi, [cmds]
  mov esi, [bar_x]
  mov edx, [view_h]
  sub edx, 7
  mov rcx, r13
  mov r8d, r14d
  mov r9d, [g_tokens + TK_STATUS_INK * 4]
  call cmd_text
  mov rdi, r13
  mov esi, r14d
  mov edx, 12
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
  mov esi, 12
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
  xor ebx, ebx
.message_length:
  cmp byte [r12 + rbx], 0
  je .message_known
  inc ebx
  jmp .message_length
.message_known:
  mov rdi, [cmds]
  mov esi, [bar_x]
  mov edx, [view_h]
  sub edx, 7
  mov rcx, r12
  mov r8, rbx
  mov r9d, [g_tokens + TK_STATUS_INK * 4]
  call cmd_text
.done:
  EPILOG
ENDPROC draw_find_bar


; draw_text(rdi=params): wrapped text of one object
; params: length, x, y, width, px, colour, caret (-1 none)  (dwords)
%define P_LEN    0
%define P_X      4
%define P_Y      8
%define P_W      12
%define P_PX     16
%define P_COLOUR 20
%define P_CARET  24
%define P_ALIGN  28               ; 0 left, 1 centre, 2 right
%define P_UNDER  32               ; 1: underline
%define P_BULLET 36               ; width kept free at the left for a bullet, 0: none
PROC draw_text, 48
  mov rbx, rdi
  lea rdi, [scratch]
  mov esi, [rbx + P_LEN]
  lea rdx, [breaks]
  call linebreak
  movzx eax, word [rbx + P_PX]   ; (the face is in the upper half)
  imul eax, eax, 13
  xor edx, edx
  mov ecx, 9
  div ecx
  mov [LOC], eax                  ; line height
  mov eax, [rbx + P_Y]
  mov [LOC + 4], eax              ; top of the line
  mov rdi, [cmds]
  mov esi, [rbx + P_PX]
  call cmd_font_size
  xor r12d, r12d                  ; position
  xor r13d, r13d                  ; line start
  xor r14d, r14d                  ; width so far
  xor r15d, r15d                  ; last break opportunity
.next:
  mov eax, [rbx + P_LEN]
  cmp r12, rax
  jae .end
  lea rax, [scratch]
  cmp byte [rax + r12], 10
  jne .glyph
  mov [LOC + 8], r12d             ; line end
  lea eax, [r12 + 1]
  mov [LOC + 12], eax             ; next line start
  jmp .emit
.glyph:
  cmp r12, r13
  jbe .measure
  lea rax, [breaks]
  cmp byte [rax + r12], 0
  je .measure
  mov r15, r12
.measure:
  lea rdi, [scratch]
  mov esi, [rbx + P_LEN]
  mov rdx, r12
  call grapheme_next
  mov [LOC + 16], eax             ; end of this cluster
  lea rdi, [scratch]
  add rdi, r12
  mov rsi, rax
  sub rsi, r12
  mov edx, [rbx + P_PX]
  call text_measure
  add eax, r14d
  cmp eax, [rbx + P_W]
  jle .fits
  lea rcx, [scratch]
  cmp byte [rcx + r12], ' '
  je .fits
  cmp r12, r13
  je .fits
  mov rcx, r12
  cmp r15, r13
  cmova rcx, r15
  mov [LOC + 8], ecx
  mov [LOC + 12], ecx
  jmp .emit
.fits:
  mov r14d, eax
  mov r12d, [LOC + 16]
  jmp .next
.end:
  mov eax, [rbx + P_LEN]
  mov [LOC + 8], eax
  mov dword [LOC + 12], -1
.emit:                            ; the line r13 .. [LOC + 8]
  xor eax, eax
  mov [LOC + 20], eax             ; its width, and how far in it starts
  mov [LOC + 24], eax
  mov eax, [LOC + 8]
  sub eax, r13d
  jz .caret
  cmp dword [rbx + P_ALIGN], 0
  jne .measure_line
  cmp dword [rbx + P_UNDER], 0
  je .draw_line
.measure_line:
  lea rdi, [scratch]
  add rdi, r13
  mov esi, eax
  mov edx, [rbx + P_PX]
  call text_measure
  mov [LOC + 20], eax
  mov ecx, [rbx + P_W]
  sub ecx, eax
  jns .roomy
  xor ecx, ecx
.roomy:
  cmp dword [rbx + P_ALIGN], 1
  jne .not_centre
  shr ecx, 1
  jmp .start
.not_centre:
  cmp dword [rbx + P_ALIGN], 2
  je .start
  xor ecx, ecx
.start:
  mov [LOC + 24], ecx
.draw_line:
  cmp dword [rbx + P_BULLET], 0
  je .no_marker
  test r13d, r13d
  jz .marker
  lea rax, [scratch]
  cmp byte [rax + r13 - 1], 10
  jne .no_marker
.marker:                          ; the first line of a paragraph
  mov rdi, [cmds]
  mov esi, [rbx + P_X]
  sub esi, [rbx + P_BULLET]
  mov edx, [LOC + 4]
  movzx ecx, word [rbx + P_PX]
  add edx, ecx
  lea rcx, [bullet_glyph]
  mov r8d, 3
  mov r9d, [rbx + P_COLOUR]
  call cmd_text
.no_marker:
  mov eax, [LOC + 8]
  sub eax, r13d
  mov rdi, [cmds]
  mov esi, [rbx + P_X]
  add esi, [LOC + 24]
  mov edx, [LOC + 4]
  movzx ecx, word [rbx + P_PX]
  add edx, ecx
  lea rcx, [scratch]
  add rcx, r13
  mov r8d, eax
  mov r9d, [rbx + P_COLOUR]
  call cmd_text
  cmp dword [rbx + P_UNDER], 0
  je .caret
  mov rdi, [cmds]
  mov esi, [rbx + P_X]
  add esi, [LOC + 24]
  mov edx, [LOC + 4]
  movzx ecx, word [rbx + P_PX]
  add edx, ecx
  add edx, 2
  mov ecx, [LOC + 20]
  mov r8d, 2
  mov r9d, [rbx + P_COLOUR]
  call cmd_rect
.caret:
  mov eax, [rbx + P_CARET]
  cmp eax, -1
  je .advance
  cmp eax, r13d
  jl .advance
  cmp eax, [LOC + 8]
  jg .advance
  jne .draw_caret
  cmp dword [LOC + 12], -1        ; at a wrap the caret goes to the next line
  je .draw_caret
  mov ecx, [LOC + 12]
  cmp ecx, [LOC + 8]
  je .advance
.draw_caret:
  cmp dword [caret_off], 0
  jne .advance
  mov eax, [rbx + P_CARET]
  lea rdi, [scratch]
  add rdi, r13
  mov esi, eax
  sub esi, r13d
  mov edx, [rbx + P_PX]
  call text_measure
  add eax, [rbx + P_X]
  add eax, [LOC + 24]
  mov r9d, [g_tokens + TK_ACCENT * 4]
  mov esi, eax
  mov edx, [LOC + 4]
  mov ecx, 2
  mov r8d, [LOC]
  mov rdi, [cmds]
  call cmd_rect
.advance:
  cmp dword [LOC + 12], -1
  je .done
  mov eax, [LOC]
  add [LOC + 4], eax
  mov r13d, [LOC + 12]
  mov r12, r13
  xor r14d, r14d
  xor r15d, r15d
  jmp .next
.done:
  EPILOG
ENDPROC draw_text

; draw_slide(rdi=slide, esi=x, edx=y, ecx=width, r8d=editor decorations)
section .rodata
d_barb_cos: dq -0.8910065241883679      ; the barbs lean back 27 degrees
d_barb_sin: dq 0.45399049973954675
d_head:     dq 28.0                     ; their length in slide units
section .text

; draw_line(rdi=object, esi=slide x, edx=slide y, ecx=slide width, r8d=colour)
PROC draw_line, 80
  %define DL_ENDS  LOC            ; slide units
  %define DL_P     LOC + 16       ; pixels
  %define DL_BARB  LOC + 32
  %define DL_X     LOC + 48
  %define DL_Y     LOC + 52
  %define DL_W     LOC + 56
  mov rbx, rdi
  mov [DL_X], esi
  mov [DL_Y], edx
  mov [DL_W], ecx
  mov r12d, r8d                   ; colour
  mov eax, LINE_UNITS
  call scaled
  mov r13d, 1
  cmp eax, r13d
  cmovg r13d, eax                 ; width in pixels
  mov rdi, rbx
  lea rsi, [DL_ENDS]
  call line_ends
  %assign i 0
  %rep 4
    mov eax, [DL_ENDS + i * 4]
    mov ecx, [DL_W]
    call scaled
    add eax, [DL_X + (i & 1) * 4]
    mov [DL_P + i * 4], eax
  %assign i i + 1
  %endrep
  mov rdi, [cmds]
  lea rsi, [DL_P]
  mov edx, r12d
  mov ecx, r13d
  call cmd_line
  cmp dword [rbx + O_TYPE], T_ARROW
  jne .done
  mov eax, [DL_ENDS + 8]
  sub eax, [DL_ENDS]
  cvtsi2sd xmm0, eax
  mov eax, [DL_ENDS + 12]
  sub eax, [DL_ENDS + 4]
  cvtsi2sd xmm1, eax
  movsd xmm2, xmm0
  mulsd xmm2, xmm0
  movsd xmm3, xmm1
  mulsd xmm3, xmm1
  addsd xmm2, xmm3
  sqrtsd xmm2, xmm2
  xorpd xmm3, xmm3
  comisd xmm2, xmm3
  jbe .done
  movsd xmm3, [d_head]
  divsd xmm3, xmm2
  mulsd xmm0, xmm3                ; direction, head long
  mulsd xmm1, xmm3
  movsd [LOC + 64], xmm0
  movsd [LOC + 72], xmm1
  xor r14d, r14d                  ; barb
.barb:
  movsd xmm2, [d_barb_sin]
  test r14d, r14d
  jz .signed
  xorpd xmm3, xmm3
  subsd xmm3, xmm2
  movsd xmm2, xmm3
.signed:
  movsd xmm0, [LOC + 64]
  movsd xmm1, [LOC + 72]
  movsd xmm4, xmm0                ; rotate: (x c - y s, x s + y c)
  mulsd xmm4, [d_barb_cos]
  movsd xmm5, xmm1
  mulsd xmm5, xmm2
  subsd xmm4, xmm5
  mulsd xmm0, xmm2
  mulsd xmm1, [d_barb_cos]
  addsd xmm0, xmm1
  cvtsd2si eax, xmm4
  add eax, [DL_ENDS + 8]
  cvtsd2si r15d, xmm0
  add r15d, [DL_ENDS + 12]
  mov ecx, [DL_W]
  call scaled
  add eax, [DL_X]
  mov [DL_BARB + 8], eax
  mov eax, r15d
  mov ecx, [DL_W]
  call scaled
  add eax, [DL_Y]
  mov [DL_BARB + 12], eax
  mov rax, [DL_P + 8]             ; from the head
  mov [DL_BARB], rax
  mov rdi, [cmds]
  lea rsi, [DL_BARB]
  mov edx, r12d
  mov ecx, r13d
  call cmd_line
  inc r14d
  cmp r14d, 2
  jb .barb
.done:
  EPILOG
ENDPROC draw_line

PROC draw_slide, 112
  %define DS_X     LOC
  %define DS_Y     LOC + 4
  %define DS_W     LOC + 8
  %define DS_DECOR LOC + 12
  %define DS_BOX   LOC + 16       ; x y w h of the object on screen
  %define DS_P     LOC + 32       ; draw_text parameters
  %define DS_PASS  LOC + 96       ; 1: drawing the outline, the fill follows
  %define DS_FILL  LOC + 100
  mov r12, rdi
  mov [DS_X], esi
  mov [DS_Y], edx
  mov [DS_W], ecx
  mov [DS_DECOR], r8d
  imul eax, ecx, 9
  sar eax, 4
  mov ebx, eax                    ; height
  mov eax, [deck_bg]              ; the same background on every slide
  mov r9d, 0xFFFFFFFF
  test eax, eax
  jz .paper
  lea rcx, [g_fills]
  mov r9d, [rcx + rax * 4]
.paper:
  mov esi, [DS_X]
  mov edx, [DS_Y]
  mov ecx, [DS_W]
  mov r8d, ebx
  mov rdi, [cmds]
  call cmd_rect
  mov rdi, [cmds]
  mov esi, [DS_X]
  mov edx, [DS_Y]
  mov ecx, [DS_W]
  mov r8d, ebx
  call cmd_clip_push
  xor r13d, r13d                  ; object
.object:
  cmp r13d, [r12 + S_COUNT]
  jae .objects_done
  mov rax, r13
  shl rax, 5
  lea r14, [r12 + rax + S_OBJ]
  %assign i 0
  %rep 4
    mov eax, [r14 + O_X + i * 4]
    mov ecx, [DS_W]
    call scaled
    mov [DS_BOX + i * 4], eax
  %assign i i + 1
  %endrep
  mov eax, [DS_X]
  add [DS_BOX], eax
  mov eax, [DS_Y]
  add [DS_BOX + 4], eax
  mov eax, [r14 + O_COLOR]
  and eax, 7
  lea rcx, [g_palette]
  mov r15d, [rcx + rax * 4]       ; colour
  cmp dword [r14 + O_TYPE], T_PICTURE
  jne .not_picture
  mov edi, [r14 + O_COLOR]
  call image_entry
  mov rdx, rax
  lea rsi, [DS_BOX]
  mov rdi, [cmds]
  call cmd_image
  inc r13d
  jmp .object
.not_picture:
  cmp dword [r14 + O_TYPE], T_LINE
  jb .not_line
  mov rdi, r14
  mov esi, [DS_X]
  mov edx, [DS_Y]
  mov ecx, [DS_W]
  mov r8d, r15d
  call draw_line
  inc r13d
  jmp .object
.not_line:
  mov dword [DS_PASS], 0
  cmp dword [r14 + O_TYPE], T_RECT
  jb .shape                       ; a text box has no outline
  test dword [r14 + O_COLOR], OUTLINE
  jz .shape
  mov [DS_FILL], r15d             ; the outline first, the fill smaller on top of it
  mov eax, [r14 + O_COLOR]
  and eax, OUTLINE_C
  shr eax, 15
  lea rcx, [g_palette]
  mov r15d, [rcx + rax * 4]
  mov dword [DS_PASS], 1
.shape:
  cmp dword [r14 + O_TYPE], T_RECT
  jne .not_rect
  test dword [r14 + O_COLOR], ROUND
  jz .square
  mov eax, [DS_BOX + 8]           ; a sixth of the shorter side
  cmp eax, [DS_BOX + 12]
  cmovg eax, [DS_BOX + 12]
  xor edx, edx
  mov ecx, 6
  div ecx
  mov ecx, eax
  mov edx, r15d
  mov rdi, [cmds]
  lea rsi, [DS_BOX]
  call cmd_round_rect
  jmp .shape_done
.square:
  RECT [DS_BOX], [DS_BOX + 4], [DS_BOX + 8], [DS_BOX + 12], r15d
  jmp .shape_done
.not_rect:
  cmp dword [r14 + O_TYPE], T_ELLIPSE
  jne .text
  mov r9d, r15d
  mov esi, [DS_BOX]
  mov edx, [DS_BOX + 4]
  mov ecx, [DS_BOX + 8]
  mov r8d, [DS_BOX + 12]
  mov rdi, [cmds]
  call cmd_ellipse
.shape_done:
  cmp dword [DS_PASS], 0
  je .text
  mov dword [DS_PASS], 0          ; now the fill, two pixels in from the outline
  mov r15d, [DS_FILL]
  cmp dword [DS_BOX + 8], 8
  jl .text
  cmp dword [DS_BOX + 12], 8
  jl .text
  add dword [DS_BOX], 2
  add dword [DS_BOX + 4], 2
  sub dword [DS_BOX + 8], 4
  sub dword [DS_BOX + 12], 4
  jmp .shape
.text:
  mov rdi, r14
  call text_of
  mov [DS_P + P_LEN], eax
  mov eax, PAD_UNITS
  mov ecx, [DS_W]
  call scaled
  mov ecx, eax
  add eax, [DS_BOX]
  mov [DS_P + P_X], eax
  mov eax, [DS_BOX + 4]
  add eax, ecx
  mov [DS_P + P_Y], eax
  mov eax, [DS_BOX + 8]
  sub eax, ecx
  sub eax, ecx
  mov [DS_P + P_W], eax
  cmp dword [r14 + O_TYPE], T_ELLIPSE
  jne .placed
  mov eax, [DS_BOX + 8]           ; keep the words inside the curve
  imul eax, eax, 37
  shr eax, 8                      ; about (1 - 1/sqrt 2) / 2
  add [DS_P + P_X], eax
  sub [DS_P + P_W], eax
  sub [DS_P + P_W], eax
  mov eax, [DS_BOX + 12]
  imul eax, eax, 37
  shr eax, 8
  add [DS_P + P_Y], eax
.placed:
  mov eax, [r14 + O_COLOR]        ; the size this object's text asks for
  shr eax, 11
  and eax, 7
  xor eax, 3
  lea rcx, [size_units]
  mov eax, [rcx + rax * 4]
  mov ecx, [DS_W]
  call scaled
  mov ecx, 2
  cmp eax, ecx
  cmovl eax, ecx
  mov edx, [r14 + O_COLOR]        ; bold and italic choose the face, serif the family
  shr edx, 6
  and edx, 3
  test dword [r14 + O_COLOR], TS_SERIF
  jz .sans
  or edx, 4
  jmp .family
.sans:
  or edx, 8                       ; the document's own family
.family:
  shl edx, 16
  or eax, edx
  mov [DS_P + P_PX], eax
  mov eax, [r14 + O_COLOR]
  shr eax, 9
  and eax, 3
  mov [DS_P + P_ALIGN], eax
  xor eax, eax
  test dword [r14 + O_COLOR], TS_UNDER
  setnz al
  mov [DS_P + P_UNDER], eax
  mov dword [DS_P + P_BULLET], 0
  test dword [r14 + O_COLOR], TS_BULLET
  jz .no_bullet
  movzx eax, word [DS_P + P_PX]   ; the bullet and a gap are as wide as the text is tall
  add [DS_P + P_X], eax
  sub [DS_P + P_W], eax
  mov [DS_P + P_BULLET], eax
.no_bullet:
  mov eax, r15d                   ; text box: its colour, black by default
  cmp dword [r14 + O_TYPE], T_TEXT
  je .ink
  mov eax, 0xFFFFFFFF             ; white on shapes
.ink:
  cmp eax, 0xFF000000
  jne .have_ink
  mov eax, 0xFF1E1E1E
.have_ink:
  mov [DS_P + P_COLOUR], eax
  cmp dword [DS_P + P_LEN], 0     ; an empty text box says what it is for, in the editor only
  jne .no_hint
  cmp dword [DS_DECOR], 0
  je .no_hint
  cmp dword [r14 + O_TYPE], T_TEXT
  jne .no_hint
  cmp r13d, [selected]
  jne .hint
  cmp dword [editing], 0
  jne .no_hint
.hint:
  lea rsi, [hint_text]
  lea rdi, [scratch]
  mov ecx, HINT_LEN
  rep movsb
  mov dword [DS_P + P_LEN], HINT_LEN
  mov dword [DS_P + P_COLOUR], 0xFF9AA0A6
.no_hint:
  mov dword [DS_P + P_CARET], -1
  cmp dword [DS_DECOR], 0
  je .draw_text
  cmp r13d, [selected]
  jne .draw_text
  cmp dword [editing], 0
  je .draw_text
  mov rax, [caret]
  mov [DS_P + P_CARET], eax
.draw_text:
  lea rdi, [DS_P]
  call draw_text
  inc r13d
  jmp .object
.objects_done:
  mov rdi, [cmds]
  call cmd_clip_pop
  cmp dword [DS_DECOR], 0
  je .done
  ; selection frame and handles, outside the slide clip
  mov eax, [selected]
  cmp eax, [r12 + S_COUNT]
  jae .done
  shl rax, 5
  lea r14, [r12 + rax + S_OBJ]
  %assign i 0
  %rep 4
    mov eax, [r14 + O_X + i * 4]
    mov ecx, [DS_W]
    call scaled
    mov [DS_BOX + i * 4], eax
  %assign i i + 1
  %endrep
  mov eax, [DS_X]
  add [DS_BOX], eax
  mov eax, [DS_Y]
  add [DS_BOX + 4], eax
  mov r15d, [g_tokens + TK_ACCENT * 4]
  cmp dword [r14 + O_TYPE], T_LINE
  jb .framed
  mov rdi, r14                    ; a line has two handles, no frame
  lea rsi, [DS_P]
  call line_ends
  xor r13d, r13d
.end_handle:
  mov eax, r13d
  shl eax, 3
  mov ebx, [DS_P + rax + 4]
  mov eax, [DS_P + rax]
  mov ecx, [DS_W]
  call scaled
  add eax, [DS_X]
  sub eax, 4
  mov [DS_BOX], eax
  mov eax, ebx
  mov ecx, [DS_W]
  call scaled
  add eax, [DS_Y]
  sub eax, 4
  mov [DS_BOX + 4], eax
  RECT [DS_BOX], [DS_BOX + 4], 8, 8, r15d
  inc r13d
  cmp r13d, 2
  jb .end_handle
  EPILOG
.framed:
  mov ebx, [DS_BOX + 4]
  add ebx, [DS_BOX + 12]          ; bottom
  RECT [DS_BOX], [DS_BOX + 4], [DS_BOX + 8], 1, r15d
  RECT [DS_BOX], ebx, [DS_BOX + 8], 1, r15d
  mov ebx, [DS_BOX]
  add ebx, [DS_BOX + 8]           ; right
  RECT [DS_BOX], [DS_BOX + 4], 1, [DS_BOX + 12], r15d
  RECT ebx, [DS_BOX + 4], 1, [DS_BOX + 12], r15d
  xor r13d, r13d
.handle:
  mov rdi, r14
  mov esi, r13d
  call handle_point
  mov ebx, edx
  mov ecx, [DS_W]
  call scaled
  add eax, [DS_X]
  sub eax, 4
  mov [DS_BOX], eax
  mov eax, ebx
  mov ecx, [DS_W]
  call scaled
  add eax, [DS_Y]
  sub eax, 4
  mov [DS_BOX + 4], eax
  RECT [DS_BOX], [DS_BOX + 4], 8, 8, r15d
  inc r13d
  cmp r13d, 8
  jb .handle
.done:
  EPILOG
ENDPROC draw_slide

LEAF first_thumb                  ; -> eax: keeps the current slide visible
  mov eax, [view_h]
  sub eax, RIBBON_H + STATUS_H + 10
  jns .positive
  xor eax, eax
.positive:
  xor edx, edx
  mov ecx, THUMB_STEP
  div ecx
  mov ecx, eax                    ; visible thumbnails
  mov eax, [current]
  sub eax, ecx
  inc eax
  jns .done
  xor eax, eax
.done:
  ret

; status(): "Slide 2 / 5   message"
; thumb_number(edi=slide, esi=top of its thumbnail)
PROC thumb_number
  mov r12d, edi
  mov r13d, esi
  mov eax, edi                    ; the text must live until it is painted
  and eax, 31
  shl eax, 3
  lea rbx, [thumb_text]
  add rbx, rax
  mov rdi, rbx
  lea esi, [r12 + 1]
  call fmt_dec
  sub rax, rbx
  mov r14, rax                    ; digits
  mov rdi, [cmds]
  mov esi, 11
  call cmd_font_size
  mov rdi, [cmds]
  mov esi, 3
  lea edx, [r13 + 12]
  mov rcx, rbx
  mov r8, r14
  mov r9d, [g_tokens + TK_MUTED * 4]
  call cmd_text
  EPILOG
ENDPROC thumb_number

; draw_notes(): the speaker notes of the slide, below it (the last three lines)
PROC draw_notes, 64
  %define N_TOP  LOC
  %define N_LINE LOC + 4
  mov eax, [view_h]
  sub eax, STATUS_H + NOTES_H
  mov [N_TOP], eax
  mov rdi, [cmds]
  mov esi, PANEL_W
  mov edx, eax
  mov ecx, [view_w]
  sub ecx, PANEL_W
  mov r8d, NOTES_H
  mov r9d, [g_tokens + TK_PAPER * 4]
  call cmd_rect
  mov rdi, [cmds]
  mov esi, PANEL_W
  mov edx, [N_TOP]
  mov ecx, [view_w]
  sub ecx, PANEL_W
  mov r8d, 1
  mov r9d, [g_tokens + TK_BORDER * 4]
  call cmd_rect
  mov rdi, [cmds]
  mov esi, 13
  call cmd_font_size
  call cur_slide
  mov r12, rax
  mov r13d, [r12 + S_NLEN]
  test r13d, r13d
  jnz .has_text
  cmp dword [notes_focus], 0
  jne .caret_only
  lea rcx, [s_notes_prompt]       ; "Click to add notes"
  mov r8d, 18
  mov rdi, [cmds]
  mov esi, PANEL_W + 8
  mov edx, [N_TOP]
  add edx, 20
  mov r9d, [g_tokens + TK_MUTED * 4]
  call cmd_text
  EPILOG
.caret_only:
  xor r14d, r14d                  ; no line yet
  mov r15d, PANEL_W + 8
  jmp .caret
.has_text:
  lea rbx, [r12 + S_NOTE]
  xor ecx, ecx                    ; lines in all
  xor eax, eax
.count:
  cmp eax, r13d
  jae .counted
  cmp byte [rbx + rax], 10
  jne .c_next
  inc ecx
.c_next:
  inc eax
  jmp .count
.counted:
  xor r14d, r14d                  ; the first line to show
  cmp ecx, 2
  jbe .from
  lea r14d, [rcx - 2]
.from:
  xor r15d, r15d                  ; position
  xor ecx, ecx                    ; the line number
  mov dword [N_LINE], 0           ; row on screen
.line:
  cmp r15d, r13d
  ja .drawn
  mov eax, r15d                   ; this line ends at a newline or the end
.find_end:
  cmp eax, r13d
  jae .end_found
  cmp byte [rbx + rax], 10
  je .end_found
  inc eax
  jmp .find_end
.end_found:
  mov edx, eax
  sub edx, r15d                   ; its length
  cmp ecx, r14d
  jb .skip
  mov [LOC + 8], eax              ; (a push would move LOC)
  mov [LOC + 12], ecx
  mov [LOC + 16], edx
  mov rdi, [cmds]
  mov esi, PANEL_W + 8
  mov eax, [N_LINE]
  imul eax, eax, 17
  add eax, [N_TOP]
  add eax, 17
  mov edx, eax
  lea rcx, [rbx + r15]
  mov r8d, [LOC + 16]
  mov r9d, [g_tokens + TK_INK * 4]
  call cmd_text
  mov eax, [LOC + 8]
  mov ecx, [LOC + 12]
  inc dword [N_LINE]
.skip:
  mov r15d, eax
  inc r15d
  inc ecx
  jmp .line
.drawn:
  ; the caret after the last line
  dec dword [N_LINE]
  mov eax, [N_LINE]
  mov r14d, eax
  mov eax, r13d                   ; where the last line starts
.back:
  test eax, eax
  jz .last_start
  cmp byte [rbx + rax - 1], 10
  je .last_start
  dec eax
  jmp .back
.last_start:
  lea rdi, [rbx + rax]
  mov esi, r13d
  sub esi, eax
  mov edx, 13
  call text_measure
  lea r15d, [rax + PANEL_W + 8]
.caret:
  cmp dword [notes_focus], 0
  je .done
  cmp dword [caret_off], 0
  jne .done
  mov eax, r14d
  imul eax, eax, 17
  add eax, [N_TOP]
  add eax, 5
  mov rdi, [cmds]
  mov esi, r15d
  mov edx, eax
  mov ecx, 2
  mov r8d, 15
  mov r9d, [g_tokens + TK_ACCENT * 4]
  call cmd_rect
.done:
  EPILOG
ENDPROC draw_notes

; notes_key(edi=key, esi=modifiers) -> eax=1 if the notes used it up
PROC notes_key
  mov r12d, edi
  test esi, MOD_CTRL
  jnz .pass
  cmp r12d, K_ESCAPE
  jne .not_escape
  mov dword [notes_focus], 0
  jmp .used
.not_escape:
  cmp r12d, K_BACK
  jne .not_back
  call cur_slide
  mov rbx, rax
  mov ecx, [rbx + S_NLEN]
  test ecx, ecx
  jz .used
  mov edi, KIND_TYPING
  call checkpoint
.back_one:
  mov ecx, [rbx + S_NLEN]
  dec ecx
  mov [rbx + S_NLEN], ecx
  jz .used
  mov al, [rbx + S_NOTE + rcx]
  and al, 0xC0
  cmp al, 0x80                    ; a continuation byte: take the rest of the character
  je .back_one
  jmp .used
.not_back:
  cmp r12d, K_ENTER
  jne .others
  mov edi, 10
  call notes_char
  jmp .used
.others:
  cmp r12d, 0x100                 ; the other special keys do nothing here
  jae .used
.pass:
  xor eax, eax
  EPILOG
.used:
  mov eax, 1
  EPILOG
ENDPROC notes_key

; notes_char(edi=code point): one more character at the end of the notes
PROC notes_char, 16
  mov r12d, edi
  cmp r12d, 10
  je .ok
  cmp r12d, 32
  jb .done
.ok:
  mov edi, r12d
  lea rsi, [LOC]
  call utf8_encode                ; eax=length
  mov r13d, eax
  call cur_slide
  mov rbx, rax
  mov eax, [rbx + S_NLEN]
  add rax, r13
  cmp rax, NOTE_MAX
  ja .done
  mov edi, KIND_TYPING
  call checkpoint
  mov eax, [rbx + S_NLEN]
  lea rdi, [rbx + S_NOTE + rax]
  lea rsi, [LOC]
  mov rcx, r13
  rep movsb
  add [rbx + S_NLEN], r13d
.done:
  EPILOG
ENDPROC notes_char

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

PROC draw_status
  lea rdi, [number]
  lea rsi, [s_slide]
  call str_append
  mov rdi, rax
  mov esi, [current]
  inc esi
  call fmt_dec
  mov rdi, rax
  lea rsi, [s_of]
  call str_append
  mov rdi, rax
  mov esi, [deck_count]
  call fmt_dec
  mov rbx, rax
  mov r12d, [view_h]
  sub r12d, STATUS_H
  RECT 0, r12d, [view_w], STATUS_H, [g_tokens + TK_STATUS * 4]
  mov rdi, [cmds]
  mov esi, 14
  call cmd_font_size
  lea rcx, [number]
  mov r8, rbx
  sub r8, rcx
  mov rdi, [cmds]
  mov esi, 12
  mov edx, [view_h]
  sub edx, 7
  mov r9d, [g_tokens + TK_STATUS_INK * 4]
  call cmd_text
  mov rbx, [message]
  test rbx, rbx
  jz .done
  mov rdi, rbx
  call cstr_len
  mov r8, rax
  mov rcx, rbx
  mov rdi, [cmds]
  mov esi, 150
  mov edx, [view_h]
  sub edx, 7
  mov r9d, [g_tokens + TK_STATUS_INK * 4]
  call cmd_text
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
  call geometry
  mov rdi, [cmds]
  call cmd_reset
  cmp dword [presenting], 0
  jne .show
  cmp dword [offscreen], 2
  je .show

  RECT 0, 0, [view_w], [view_h], [g_tokens + TK_BORDER * 4]
  call cur_slide
  mov rdi, rax
  mov esi, [ox]
  mov edx, [oy]
  mov ecx, [ow]
  mov r8d, 1
  call draw_slide

  ; thumbnails
  mov r15d, [view_h]
  sub r15d, RIBBON_H
  RECT 0, RIBBON_H, PANEL_W, r15d, [g_tokens + TK_RIBBON * 4]
  call first_thumb
  mov r12d, eax                   ; slide
  mov r13d, RIBBON_H + 10         ; y
.thumb:
  cmp r12d, [deck_count]
  jae .thumbs_done
  cmp r13d, [view_h]
  jge .thumbs_done
  cmp r12d, [current]
  jne .plain
  lea r15d, [r13 - 3]
  RECT THUMB_X - 3, r15d, THUMB_W + 6, THUMB_H + 6, [g_tokens + TK_ACCENT * 4]
.plain:
  mov edi, r12d
  mov esi, r13d
  call thumb_number
  lea rax, [deck]
  mov rdi, [rax + r12 * 8]
  mov esi, THUMB_X
  mov edx, r13d
  mov ecx, THUMB_W
  xor r8d, r8d
  call draw_slide
  add r13d, THUMB_STEP
  inc r12d
  jmp .thumb
.thumbs_done:
  call ui_pointer_at
  mov ecx, edx
  mov edx, eax
  mov rdi, [cmds]
  mov esi, [view_w]
  call ui_ribbon
  call draw_status
  call draw_find_bar
  call draw_notes
  call draw_ime_button
  mov rdi, [cmds]
  mov esi, [view_h]
  call fontmenu_draw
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
  jmp .paint

.show:                            ; the slide alone on black
  RECT 0, 0, [view_w], [view_h], 0xFF000000
  call cur_slide
  mov rdi, rax
  mov esi, [ox]
  mov edx, [oy]
  mov ecx, [ow]
  xor r8d, r8d
  call draw_slide
.paint:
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

; ---------------------------------------------------------------- headless
; outline(): every slide's text as Markdown
PROC print_outline
  xor r12d, r12d
.slide:
  cmp r12d, [deck_count]
  jae .done
  test r12d, r12d
  jz .heading
  lea rdi, [number]
  mov byte [rdi], 10
  mov byte [rdi + 1], 0
  call print_line
.heading:
  lea rdi, [number]
  lea rsi, [m_slide]
  call str_append
  mov rdi, rax
  lea esi, [r12 + 1]
  call fmt_dec
  mov word [rax], 10
  lea rdi, [number]
  call print_line
  mov [current], r12d
  xor r13d, r13d                  ; object
.object:
  call cur_slide
  cmp r13d, [rax + S_COUNT]
  jae .next_slide
  mov edi, r13d
  call object_at
  mov rdi, rax
  call text_of
  mov r14, rax                    ; length
  xor r15d, r15d                  ; line start
.line:
  cmp r15, r14
  jae .next_object
  mov rbx, r15                    ; line end
  lea rcx, [scratch]
.find:
  cmp rbx, r14
  jae .found
  cmp byte [rcx + rbx], 10
  je .found
  inc rbx
  jmp .find
.found:
  cmp rbx, r15
  je .empty
  lea rdi, [m_item]
  call print_line
  lea rdi, [scratch]
  add rdi, r15
  mov rsi, rbx
  sub rsi, r15
  call pal_print
  lea rdi, [number]
  mov word [rdi], 10
  call print_line
.empty:
  lea r15, [rbx + 1]
  jmp .line
.next_object:
  inc r13d
  jmp .object
.next_slide:
  call cur_slide
  mov r14d, [rax + S_NLEN]
  test r14d, r14d
  jz .no_notes
  lea rdi, [m_notes]
  call print_line
  call cur_slide
  lea rdi, [rax + S_NOTE]
  mov esi, r14d
  call pal_print
  lea rdi, [number]
  mov word [rdi], 10
  call print_line
.no_notes:
  inc r12d
  jmp .slide
.done:
  EPILOG
ENDPROC print_outline

%macro KEY 1
  lea rdi, [%1]
  call json_text
%endmacro

; print_json(): every slide and what is on it
PROC print_json, 32
  KEY j_slides
  xor r12d, r12d                  ; slide
.slide:
  cmp r12d, [deck_count]
  jae .done
  test r12d, r12d
  jz .first_slide
  KEY j_comma
.first_slide:
  KEY j_objects
  lea rax, [deck]
  mov r13, [rax + r12 * 8]
  xor r14d, r14d                  ; object
.object:
  cmp r14d, [r13 + S_COUNT]
  jae .slide_done
  test r14d, r14d
  jz .first_object
  KEY j_comma
.first_object:
  mov rax, r14
  shl rax, 5
  lea r15, [r13 + rax + S_OBJ]
  KEY j_type
  lea rbx, [kinds]
  mov ecx, [r15 + O_TYPE]
.kind:
  test ecx, ecx
  jz .have_kind
.skip:
  inc rbx
  cmp byte [rbx - 1], 0
  jne .skip
  dec ecx
  jmp .kind
.have_kind:
  mov rdi, rbx
  call json_cstring
  %macro NUMBER_FIELD 2
    KEY %1
    movsxd rsi, dword [r15 + %2]
    call json_int
  %endmacro
  NUMBER_FIELD j_x, O_X
  NUMBER_FIELD j_y, O_Y
  NUMBER_FIELD j_w, O_W
  NUMBER_FIELD j_h, O_H
  KEY j_text
  mov rdi, r15
  call text_of
  mov rsi, rax
  lea rdi, [scratch]
  call json_string
  KEY j_obj_end
  inc r14d
  jmp .object
.slide_done:
  KEY j_slide_end
  inc r12d
  jmp .slide
.done:
  KEY j_close
  call json_flush
  EPILOG
ENDPROC print_json

; render(rdi=path, esi=slide number from 1) -> eax=0 on success
PROC render
  mov r12, rdi
  dec esi
  mov edi, esi
  call show_slide
  mov r14d, SLIDE_W
  mov r15d, SLIDE_H
  mov ebx, 2
  cmp dword [want_window], 0
  je .sized
  mov r14d, 800
  mov r15d, 600
  mov ebx, 1
.sized:
  mov edi, r14d
  imul edi, r15d
  shl edi, 2
  call heap_alloc
  test rax, rax
  jz .fail
  mov [canvas + SF_PIXELS], rax
  mov dword [canvas + SF_W], r14d
  mov dword [canvas + SF_H], r15d
  mov dword [canvas + SF_STRIDE], r14d
  mov dword [offscreen], ebx
  call redraw
  mov edi, r14d
  imul edi, r15d
  lea edi, [rdi * 4 + 54]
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

; parse_number(rdi) -> eax, 1 when empty or not a number
LEAF parse_number
  xor eax, eax
.digit:
  movzx ecx, byte [rdi]
  sub ecx, '0'
  cmp ecx, 9
  ja .done
  imul eax, eax, 10
  add eax, ecx
  inc rdi
  cmp eax, 10000
  jb .digit
.done:
  test eax, eax
  jnz .ok
  inc eax
.ok:
  ret

; run_script(rdi=key file) -> exit code ; the deck is already loaded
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
  cmp eax, 0x17
  jne .not_f5_key
  mov edi, K_F5
  xor esi, esi
  call key
  jmp .next
.not_f5_key:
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
  lea edi, [rax + K_LEFT - 1]     ; 1..7 motions, 8 backspace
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

; app_main(rdi, rsi, rdx, rcx = arguments) -> exit code
PROC app_main, 48
  mov r12, rdi
  mov r13, rsi
  mov r14, rdx
  mov [LOC + 32], rcx
  mov edi, 1
  call ui_set_profile
  lea rdi, [ext_asld]
  call dlg_set_extension
  mov dword [selected], -1
  lea rax, [s_empty]
  mov [filename], rax
  lea rdi, [graph_path]
  call asset_map
  mov rdi, rax
  mov rsi, rdx
  call grapheme_set_table
  lea rdi, [break_path]
  call asset_map
  mov rdi, rax
  mov rsi, rdx
  call linebreak_set_table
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
  mov ebx, 1                      ; bold, italic, bold italic
.face:
  lea rax, [face_paths]
  mov rdi, [rax + rbx * 8 - 8]
  call asset_map
  mov rcx, rbx
  shl rcx, 4
  lea r8, [face_files]
  mov [r8 + rcx], rax
  mov [r8 + rcx + 8], rdx
  mov edi, ebx
  mov rsi, rax
  call text_set_face
  inc ebx
  cmp ebx, 7
  jbe .face
  lea rsi, [face_files]
  lea rdi, [noto_files]
  mov ecx, 8
  rep movsq
  xor ebx, ebx
.family_face:                     ; the document's family starts as the built-in one
  mov ecx, ebx
  shl ecx, 4
  lea rax, [face_files]
  mov rsi, [rax + rcx]
  lea edi, [rbx + 8]
  call text_set_face
  inc ebx
  cmp ebx, 4
  jb .family_face
  call cmd_new
  mov [cmds], rax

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
  lea rsi, [c_outline]
  call str_eq
  test eax, eax
  jnz .outline
  mov rdi, r12
  lea rsi, [c_render]
  call str_eq
  test eax, eax
  jnz .render
  mov rdi, r12
  lea rsi, [c_script]
  call str_eq
  test eax, eax
  jnz .script
  mov rdi, r12
  lea rsi, [c_export]
  call str_eq
  test eax, eax
  jnz .export

  mov rdi, r12                    ; edit
  call load
  test eax, eax
  jnz .opened
  call deck_init                  ; show why, without a name to overwrite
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
  jz .wheel_slides
  mov edi, [LOC + 8]
  call dlg_wheel
  jmp .draw
.wheel_slides:
  call fontmenu_is_open
  test eax, eax
  jz .wheel_slide_or_pan
  mov eax, [LOC + 8]              ; the wheel moves the list of fonts instead
  imul eax, eax, -3
  mov edi, eax
  mov esi, [view_h]
  call fontmenu_wheel
  jmp .draw
.wheel_slide_or_pan:
  cmp dword [zoom_index], 0
  jg .wheel_pan                   ; zoomed in: the wheel scrolls the slide
  mov edi, [current]
  sub edi, [LOC + 8]
  call show_slide
  jmp .draw
.wheel_pan:
  mov eax, [LOC + 8]
  imul eax, eax, -48
  add [pan_y], eax
.draw:
  call redraw
  jmp .loop
.close:
  call dlg_active
  test eax, eax
  jnz .loop
  cmp dword [presenting], 0
  je .ask
  xor edi, edi
  call present
.ask:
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

.outline:
  cmp byte [r13], 0
  je .usage
  mov rdi, r13
  call load_existing
  test eax, eax
  jz .cannot
  mov rdi, r14
  lea rsi, [c_json]
  call str_eq
  test eax, eax
  jz .markdown
  call print_json
  xor eax, eax
  EPILOG
.markdown:
  call print_outline
  xor eax, eax
  EPILOG
.render:
  cmp byte [r14], 0
  je .usage
  mov rdi, r13
  call load_existing
  test eax, eax
  jz .cannot
  mov rdi, [LOC + 32]
  lea rsi, [c_window]
  call str_eq
  mov [want_window], eax
  mov rdi, [LOC + 32]
  call parse_number
  mov esi, eax
  mov rdi, r14
  call render
  test eax, eax
  jz .ok
  lea rdi, [e_write]
  call fail_with
.ok:
  EPILOG
.export:                          ; slides export FILE [-o] OUT.pdf
  mov rdi, r14
  lea rsi, [c_dash_o]
  call str_eq
  test eax, eax
  jz .have_out
  mov r14, [LOC + 32]
.have_out:
  cmp byte [r14], 0
  je .usage
  mov rdi, r13
  call load_existing
  test eax, eax
  jz .cannot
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
