; PDF export plugin: A4 pages; the TrueType faces that are used are embedded as
; CID fonts with a ToUnicode map, so text can be selected and searched.
; Faces are subset to the glyphs used (subset.asm). No compression yet.
;
; An add-in (inc/addin.inc): office_plugin_init returns the table below.
;   export_text(UTF-8 text, length, {file, length}[8] faces (only the first is
;               required), one 32-bit style per text byte or 0, &length)
;   draw(render command records, end record of each page, pages, faces,
;        width << 16 | height in points, &length)
;   free(document)
; Style: bit 0 bold, 1 italic, 2 underline, 3-5 size code, 6-7 alignment,
; 8-10 colour, 11-12 list (bullets, numbers), 13-14 line spacing,
; 15-17 indent steps, 18 serif.
; Faces: 0-3 Noto Sans (regular, bold, italic, both), 4-7 Noto Serif.
%include "inc/abi.inc"
%include "inc/font.inc"
%include "inc/gfx.inc"
%include "inc/addin.inc"
extern heap_alloc
extern heap_free
extern heap_realloc
extern utf8_next
extern font_open
extern font_glyph_index
extern font_advance
extern fmt_dec
extern font_name
extern subset_font

%define LINE_MAX   1024
%define PAGE_MAX   20000
%define IMAGE_MAX  256
%define ST_UNDERLINE 4
%define ST_MARK      0x80000
%define ST_LIST      0x1800
%define LIST_PT      20000        ; list indent, thousandths of a point
%define INDENT_PT    24000        ; one indent step

; growable buffer
%define B_PTR  0
%define B_LEN  8
%define B_CAP  16
%define B_SIZE 24

; CFF_TEXT truetype, cff: the text that fits the face in [LOC]
%macro CFF_TEXT 2
  mov eax, [LOC]
  lea rcx, [fonts]
  mov rax, [rcx + rax * 8]
  cmp qword [rax + F_CFF], 0
  jne %%cff
  PUT out, %1
  jmp %%done
%%cff:
  PUT out, %2
%%done:
%endmacro

section .rodata
; point size for each size code (screen 18 px = 11 pt)
size_pt:    db 11, 15, 20, 27, 11, 11, 7, 9
hexdigits:  db "0123456789ABCDEF"
t_header:   db "%PDF-1.7", 10, "%", 0xE2, 0xE3, 0xCF, 0xD3, 10, 0
t_obj:      db " 0 obj", 10, 0
t_endobj:   db 10, "endobj", 10, 0
t_catalog:  db "<< /Type /Catalog /Pages 2 0 R >>", 0
t_pages_a:  db "<< /Type /Pages /Count ", 0
t_pages_b:  db " /Kids [", 0
t_ref:      db " 0 R ", 0
t_pages_c:  db "] >>", 0
; the six letters and "+" mark an embedded subset
t_name0:    db "SEMFIC+NotoSans", 0
t_name1:    db "SEMFIC+NotoSans-Bold", 0
t_name2:    db "SEMFIC+NotoSans-Italic", 0
t_name3:    db "SEMFIC+NotoSans-BoldItalic", 0
t_name4:    db "SEMFIC+NotoSerif", 0
t_name5:    db "SEMFIC+NotoSerif-Bold", 0
t_name6:    db "SEMFIC+NotoSerif-Italic", 0
t_name7:    db "SEMFIC+NotoSerif-BoldItalic", 0
face_names: dd t_name0 - t_name0, t_name1 - t_name0, t_name2 - t_name0, t_name3 - t_name0
            dd t_name4 - t_name0, t_name5 - t_name0, t_name6 - t_name0, t_name7 - t_name0
t_type0_a:  db "<< /Type /Font /Subtype /Type0 /BaseFont /", 0
t_type0_b:  db " /Encoding /Identity-H /DescendantFonts [", 0
t_type0_c:  db " 0 R] /ToUnicode ", 0
t_end_ref:  db " 0 R >>", 0
t_cid_a:    db "<< /Type /Font /Subtype /CIDFontType2 /BaseFont /", 0
t_cid_b:    db " /CIDSystemInfo << /Registry (Adobe) /Ordering (Identity) /Supplement 0 >>"
            db " /CIDToGIDMap /Identity /FontDescriptor ", 0
t_cid_c:    db " 0 R /W [", 0
; CFF outlines are embedded whole, as an OpenType file
t_cff_a:    db "<< /Type /Font /Subtype /CIDFontType0 /BaseFont /", 0
t_cff_b:    db " /CIDSystemInfo << /Registry (Adobe) /Ordering (Identity) /Supplement 0 >>"
            db " /FontDescriptor ", 0
t_cff_d:    db " /FontFile3 ", 0
t_cff_file: db " /Subtype /OpenType", 0
t_open:     db " [", 0
t_close:    db "]", 0
t_cid_d:    db " ] >>", 0
t_desc_a:   db "<< /Type /FontDescriptor /FontName /", 0
t_desc_up:  db " /Flags 4 /ItalicAngle 0", 0
t_desc_it:  db " /Flags 68 /ItalicAngle -12", 0
t_desc_b:   db " /FontBBox [-600 -300 1500 1100] /CapHeight 714 /StemV 80 /Ascent ", 0
t_desc_c:   db " /Descent -", 0
t_desc_d:   db " /FontFile2 ", 0
t_file_a:   db "<< /Length ", 0
t_file_b:   db " /Length1 ", 0
t_stream:   db " >>", 10, "stream", 10, 0
t_endstm:   db 10, "endstream", 0
t_cmap_a:   db "/CIDInit /ProcSet findresource begin 12 dict begin begincmap", 10
            db "/CMapName /Adobe-Identity-UCS def /CMapType 2 def", 10
            db "1 begincodespacerange <0000> <FFFF> endcodespacerange", 10, 0
t_bf_begin: db " beginbfchar", 10, 0
t_bf_end:   db "endbfchar", 10, 0
t_cmap_b:   db "endcmap CMapName currentdict /CMap defineresource pop end end", 10, 0
t_page_a:   db "<< /Type /Page /Parent 2 0 R /MediaBox [0 0 ", 0
t_page_res: db "] /Resources << /Font <<", 0
t_minus:    db "-", 0
paper_w:    dd 595, 612           ; A4, Letter
paper_h:    dd 842, 792
margins:    dd 72, 36, 108        ; normal, narrow, wide
t_xobject:  db " >> /XObject <<", 0
t_im:       db " /Im", 0
t_image_a:  db "<< /Type /XObject /Subtype /Image /Width ", 0
t_image_b:  db " /Height ", 0
t_image_c:  db " /ColorSpace /DeviceRGB /BitsPerComponent 8 /Length ", 0
op_save:    db "q", 0
op_zero:    db " 0 0", 0
op_cm:      db " cm", 0
op_do:      db " Do Q", 10, 0
op_rg:      db " rg", 10, 0
op_RG:      db " RG 1 J", 0
op_w:       db " w", 0
op_m:       db " m", 0
op_l:       db " l S", 10, 0
op_c:       db " c", 0
op_f:       db " f", 10, 0
op_lf:      db " l", 0               ; a line of a path that is filled
op_ref:     db " re f", 10, 0
op_q:       db "q", 0
op_Q:       db "Q", 10, 0
op_clip:    db " re W n", 10, 0
op_bt:      db "BT", 0
op_tf:      db " Tf", 0
op_td:      db " Td <", 0
op_tj:      db "> Tj ET", 10, 0
t_res_f:    db " /F", 0
t_page_b:   db " >> >> /Contents ", 0
t_bt:       db "BT ", 0
t_td:       db " Td", 0
t_tf:       db " Tf [<", 0
t_tj:       db ">] TJ", 0
t_gap:      db "> -", 0
t_resume:   db " <", 0
t_et:       db " ET", 10, 0
t_re:       db " 0.6 re f", 10, 0
t_hl_rg:    db " 1 0.93 0.35 rg ", 0   ; highlight
t_hl_re:    db " re f", 10, 0
t_xref:     db "xref", 10, "0 ", 0
t_free:     db 10, "0000000000 65535 f ", 10, 0
t_entry:    db " 00000 n ", 10, 0
t_trailer:  db "trailer", 10, "<< /Size ", 0
t_root:     db " /Root 1 0 R >>", 10, "startxref", 10, 0
t_eof:      db 10, "%%EOF", 10, 0
t_lt:       db "<", 0
t_gt_lt:    db "> <", 0
t_gt_nl:    db ">", 10, 0
t_space:    db " ", 0
t_dot:      db ".", 0
; fill colours, in the order of the screen palette
c0: db " 0 0 0 rg", 0
c1: db " 0.753 0 0 rg", 0
c2: db " 0.890 0.424 0.035 rg", 0
c3: db " 0 0.502 0.235 rg", 0
c4: db " 0.122 0.435 0.769 rg", 0
c5: db " 0.439 0.188 0.627 rg", 0
c6: db " 0.498 0.498 0.498 rg", 0
c7: db " 0.710 0.537 0 rg", 0
colour_at: dw c0 - c0, c1 - c0, c2 - c0, c3 - c0, c4 - c0, c5 - c0, c6 - c0, c7 - c0
spacing_pct: dd 100, 115, 150, 200
t_mark:     db "BT ", 0

section .bss
alignb 8
out:        resb B_SIZE           ; the document
body:       resb B_SIZE           ; content streams of all pages
cmap:       resb B_SIZE
failed:     resd 1
fonts:      resq 8                ; parsed faces (0 when absent)
files:      resq 16               ; {pointer, length} per face
used:       resq 8                ; u32[65536] per face: code point + 1
present:    resd 8                ; face appears in the document
base_obj:   resd 8                ; first of its five objects
offsets:    resq 1                ; u64 per object
page_start: resq 1                ; u64[PAGE_MAX + 1] into body
break_now:  resd 1                ; the next line starts a page
image_end:  resd 1                ; the last thing on this paragraph was a picture
host_images: resq 1               ; the host's pictures, see PdfApi
host_image_n: resd 1
page_count: resq 1
styles:     resq 1
text_base:  resq 1
ypos:       resd 1
line_len:   resd 1
line_width: resd 1
last_space: resd 1                ; glyphs up to and including the last space
blank_style: resd 1
number:     resb 32
wrapped:    resd 1                ; this line continues the paragraph
indent:     resd 1                ; thousandths of a point
gap_extra:  resd 1                ; added after each space when justifying
gap_end:    resd 1                ; glyphs before the trailing spaces
line_sp:    resb LINE_MAX
line_gid:   resw LINE_MAX
line_adv:   resd LINE_MAX
line_sty:   resd LINE_MAX
max_w:      resd 1                ; room for the text of this paragraph
list_pad:   resd 1                ; its indent
para_first: resd 1                ; the next line starts a paragraph
numbering:  resd 1                ; last number used in the current list
mark_len:   resd 1
mark_gid:   resw 16
page_w:     resd 1
page_h:     resd 1
ps_name:    resb 112
ps_other:   resb 112            ; the name of another face, to tell two apart
setup:      resd 1                ; paper + 2 * margins, for export_text
numbers:    resd 1                ; 1: the number of each page, at the foot
head_text:  resb 208              ; the text over every page, and under it (UTF-8), "" for none
foot_text:  resb 208
page_text:  resb 16
margin:     resd 1                ; in points
margin_m:   resd 1                ; in thousandths
width_m:    resd 1                ; room between the margins, in thousandths
image_n:    resd 1
alignb 8
image_of:   resq IMAGE_MAX        ; images met so far: {pixels, w, h}

section .text

; buf_put(rdi=buffer, rsi=data, rdx=length)
PROC buf_put
  mov rbx, rdi
  mov r12, rsi
  mov r13, rdx
  cmp dword [failed], 0
  jne .done
  mov rax, [rbx + B_LEN]
  add rax, r13
  cmp rax, [rbx + B_CAP]
  jbe .fits
  lea r14, [rax * 2 + 4096]
  mov rdi, [rbx + B_PTR]
  mov rsi, r14
  call heap_realloc
  test rax, rax
  jz .fail
  mov [rbx + B_PTR], rax
  mov [rbx + B_CAP], r14
.fits:
  mov rdi, [rbx + B_PTR]
  add rdi, [rbx + B_LEN]
  mov rsi, r12
  mov rcx, r13
  rep movsb
  add [rbx + B_LEN], r13
.done:
  EPILOG
.fail:
  mov dword [failed], 1
  EPILOG
ENDPROC buf_put

; puts(rdi=buffer, rsi=zero terminated text)
PROC puts
  xor edx, edx
.length:
  cmp byte [rsi + rdx], 0
  je .put
  inc rdx
  jmp .length
.put:
  call buf_put
  EPILOG
ENDPROC puts

; putn(rdi=buffer, rsi=unsigned number)
PROC putn
  mov rbx, rdi
  lea rdi, [number]
  call fmt_dec
  lea rsi, [number]
  mov rdx, rax
  sub rdx, rsi
  mov rdi, rbx
  call buf_put
  EPILOG
ENDPROC putn

; putm(rdi=buffer, esi=thousandths): "123.456"
PROC putm, 16
  mov rbx, rdi
  mov eax, esi
  xor edx, edx
  mov ecx, 1000
  div ecx
  mov r12d, edx
  mov esi, eax
  call putn
  mov rdi, rbx
  lea rsi, [t_dot]
  call puts
  mov eax, r12d                   ; three digits with leading zeros
  mov ecx, 10
  xor edx, edx
  div ecx
  add dl, '0'
  mov [LOC + 2], dl
  xor edx, edx
  div ecx
  add dl, '0'
  mov [LOC + 1], dl
  add al, '0'
  mov [LOC], al
  mov rdi, rbx
  lea rsi, [LOC]
  mov edx, 3
  call buf_put
  EPILOG
ENDPROC putm

; puthex(rdi=buffer, esi=16-bit value): four digits
PROC puthex
  lea r8, [number]
  lea r9, [hexdigits]
  mov ecx, 4
.digit:
  mov eax, esi
  and eax, 15
  mov al, [r9 + rax]
  mov [r8 + rcx - 1], al
  shr esi, 4
  dec ecx
  jnz .digit
  mov rsi, r8
  mov edx, 4
  call buf_put
  EPILOG
ENDPROC puthex

%macro PUT 2                      ; buffer, text
  lea rdi, [%1]
  lea rsi, [%2]
  call puts
%endmacro
%macro NUM 2                      ; buffer, value
  mov rsi, %2
  lea rdi, [%1]
  call putn
%endmacro

; face_of(edi=style) -> eax=face that will draw it
LEAF face_of
  mov eax, edi
  and eax, 3
  test edi, 0x40000               ; serif
  jz .family
  or eax, 4
.family:
  lea rcx, [fonts]
  cmp qword [rcx + rax * 8], 0
  jne .done
  xor eax, eax
.done:
  ret

; pt_of(edi=style) -> eax=point size
LEAF pt_of
  mov eax, edi
  shr eax, 3
  and eax, 7
  lea rcx, [size_pt]
  movzx eax, byte [rcx + rax]
  ret

; name_of(eax=face) -> rsi=PDF name
PROC name_of                      ; "SEMFIC+" and the font's own PostScript name
  mov ebx, eax                    ; face
  lea rcx, [fonts]
  mov rdi, [rcx + rbx * 8]
  mov esi, 6
  lea rdx, [ps_name + 7]
  mov ecx, 90
  call font_name
  test rax, rax
  jz .builtin
  xor r12d, r12d                  ; 1 when a face before this one has the same name
  xor r13d, r13d
.earlier:
  cmp r13d, ebx
  jae .compared
  lea rcx, [fonts]
  mov rdi, [rcx + r13 * 8]
  inc r13d
  test rdi, rdi
  jz .earlier
  mov esi, 6
  lea rdx, [ps_other]
  mov ecx, 90
  call font_name
  test rax, rax
  jz .earlier
  lea rsi, [ps_name + 7]
  lea rdi, [ps_other]
.same:
  mov al, [rsi]
  cmp al, [rdi]
  jne .earlier
  inc rsi
  inc rdi
  test al, al
  jnz .same
  mov r12d, 1
.compared:
  mov dword [ps_name], "SEMF"
  mov word [ps_name + 4], "IC"
  mov byte [ps_name + 6], '+'
  ; keep to characters a PDF name takes; drop a "-Regular" ending
  lea rsi, [ps_name + 7]
  mov rdi, rsi
.filter:
  mov al, [rsi]
  inc rsi
  test al, al
  jz .filtered
  cmp al, '-'
  je .keep
  cmp al, '0'
  jb .filter
  cmp al, '9'
  jbe .keep
  mov ah, al
  or ah, 32
  sub ah, 'a'
  cmp ah, 25
  ja .filter
.keep:
  mov [rdi], al
  inc rdi
  jmp .filter
.filtered:
  mov byte [rdi], 0
  lea rax, [ps_name + 15]
  cmp rdi, rax
  jb .done
  mov rax, "-Regular"
  cmp [rdi - 8], rax
  jne .done
  mov byte [rdi - 8], 0
.done:
  test r12d, r12d
  jz .unique
  lea rdi, [ps_name + 7]          ; two faces of one name: the number of this one tells them apart
.end:
  cmp byte [rdi], 0
  je .at_end
  inc rdi
  jmp .end
.at_end:
  mov byte [rdi], '-'
  inc rdi
  mov eax, ebx
  cmp eax, 10
  jb .one_digit
  mov byte [rdi], '1'
  inc rdi
  sub eax, 10
.one_digit:
  add al, '0'
  mov [rdi], al
  mov byte [rdi + 1], 0
.unique:
  lea rsi, [ps_name]
  jmp .subset_mark
.builtin:
  cmp ebx, 8
  jb .built_in_name
  mov dword [ps_name], "SEMF"     ; a family face without a name of its own
  mov dword [ps_name + 4], "IC+F"
  mov dword [ps_name + 8], "ont-"
  mov eax, ebx
  lea rdi, [ps_name + 12]
  cmp eax, 10
  jb .digit
  mov byte [rdi], '1'
  inc rdi
  sub eax, 10
.digit:
  add al, '0'
  mov [rdi], al
  mov byte [rdi + 1], 0
  lea rsi, [ps_name]
  jmp .subset_mark
.built_in_name:
  lea rsi, [face_names]
  movsxd rsi, dword [rsi + rbx * 4]
  lea rax, [t_name0]
  add rsi, rax
.subset_mark:
  lea rcx, [fonts]
  mov rax, [rcx + rbx * 8]
  cmp qword [rax + F_CFF], 0
  je .named
  add rsi, 7                      ; embedded whole: no subset prefix
.named:
  EPILOG
ENDPROC name_of

; run_end(edi=first glyph, esi=count) -> eax=end of the run with one face,
; size and underline
LEAF run_end
  lea r8, [line_sty]
  mov ecx, [r8 + rdi * 4]
  mov eax, edi
.next:
  inc eax
  cmp eax, esi
  jae .done
  cmp [r8 + rax * 4], ecx
  je .next
.done:
  ret

; put_colour(edi=style): the fill colour operator
PROC put_colour
  shr edi, 8
  and edi, 7
  lea rax, [colour_at]
  movzx eax, word [rax + rdi * 2]
  lea rsi, [c0]
  add rsi, rax
  lea rdi, [body]
  call puts
  EPILOG
ENDPROC put_colour

; place_line(edi=glyphs): set indent and gap from the paragraph's alignment
PROC place_line
  mov r12d, edi
  mov eax, [list_pad]
  mov [indent], eax
  mov dword [gap_extra], 0
  mov ecx, r12d
  lea rax, [line_sp]
.trim:
  test ecx, ecx
  jz .trimmed
  cmp byte [rax + rcx - 1], 0
  je .trimmed
  dec ecx
  jmp .trim
.trimmed:
  mov [gap_end], ecx
  xor edx, edx                    ; width
  xor r8d, r8d                    ; spaces
  xor r9d, r9d
  lea r10, [line_adv]
.sum:
  cmp r9d, ecx
  jae .summed
  add edx, [r10 + r9 * 4]
  cmp byte [rax + r9], 0
  je .not_space
  inc r8d
.not_space:
  inc r9d
  jmp .sum
.summed:
  mov eax, [max_w]
  sub eax, edx
  jle .done                       ; eax = free space
  mov ecx, [line_sty]
  shr ecx, 6
  and ecx, 3
  cmp ecx, 1
  jne .not_centre
  sar eax, 1
  add [indent], eax
  EPILOG
.not_centre:
  cmp ecx, 2
  jne .not_right
  add [indent], eax
  EPILOG
.not_right:
  cmp ecx, 3
  jne .done
  cmp dword [wrapped], 0
  je .done
  test r8d, r8d
  jz .done
  xor edx, edx
  div r8d
  mov [gap_extra], eax
.done:
  EPILOG
ENDPROC place_line

; emit_line(edi=glyphs, esi=baseline in points)
PROC emit_line, 32
  mov r12d, edi
  mov [LOC], esi
  call place_line
  ; highlights go under the text
  mov ebx, [indent]
  add ebx, [margin_m]             ; x
  xor r13d, r13d
.mark:
  cmp r13d, r12d
  jae .marked
  mov edi, r13d
  mov esi, r12d
  call run_end
  mov r14d, eax
  xor r15d, r15d                  ; width of the run
  mov ecx, r13d
.mark_sum:
  lea rax, [line_adv]
  add r15d, [rax + rcx * 4]
  lea rdx, [line_sp]
  cmp byte [rdx + rcx], 0
  je .mark_counted
  cmp ecx, [gap_end]
  jae .mark_counted
  add r15d, [gap_extra]
.mark_counted:
  inc ecx
  cmp ecx, r14d
  jb .mark_sum
  lea rax, [line_sty]
  test dword [rax + r13 * 4], ST_MARK
  jz .mark_next
  PUT body, t_hl_rg
  lea rdi, [body]
  mov esi, ebx
  call putm
  PUT body, t_space
  mov eax, [LOC]
  sub eax, 3
  NUM body, rax
  PUT body, t_space
  lea rdi, [body]
  mov esi, r15d
  call putm
  PUT body, t_space
  lea rax, [line_sty]
  mov edi, [rax + r13 * 4]
  call pt_of
  add eax, 3
  NUM body, rax
  PUT body, t_hl_re
.mark_next:
  add ebx, r15d
  mov r13d, r14d
  jmp .mark
.marked:
  PUT body, t_bt
  lea rdi, [body]
  mov esi, [indent]
  add esi, [margin_m]
  call putm
  PUT body, t_space
  mov eax, [LOC]
  NUM body, rax
  PUT body, t_td
  xor r13d, r13d                  ; glyph
.run:
  mov edi, r13d
  mov esi, r12d
  call run_end
  mov r14d, eax
  lea rax, [line_sty]
  mov r15d, [rax + r13 * 4]
  mov edi, r15d
  call put_colour
  PUT body, t_res_f
  mov edi, r15d
  call face_of
  NUM body, rax
  PUT body, t_space
  mov edi, r15d
  call pt_of
  NUM body, rax
  PUT body, t_tf
.glyph:
  lea rax, [line_gid]
  movzx esi, word [rax + r13 * 2]
  lea rdi, [body]
  call puthex
  cmp dword [gap_extra], 0
  je .no_gap
  lea rax, [line_sp]
  cmp byte [rax + r13], 0
  je .no_gap
  cmp r13d, [gap_end]
  jae .no_gap
  ; TJ moves left by n/1000 of the size, so a negative n widens the space
  mov edi, r15d
  call pt_of
  mov ecx, eax
  mov eax, [gap_extra]
  xor edx, edx
  div ecx
  mov [LOC + 8], eax
  PUT body, t_gap
  mov eax, [LOC + 8]
  NUM body, rax
  PUT body, t_resume
.no_gap:
  inc r13d
  cmp r13d, r14d
  jb .glyph
  PUT body, t_tj
  cmp r13d, r12d
  jb .run
  PUT body, t_et

  ; underlines, outside the text object
  mov ebx, [indent]
  add ebx, [margin_m]             ; x
  xor r13d, r13d
.under:
  mov edi, r13d
  mov esi, r12d
  call run_end
  mov r14d, eax
  xor r15d, r15d                  ; width of the run
  lea rax, [line_adv]
  mov ecx, r13d
.sum:
  add r15d, [rax + rcx * 4]
  lea rdx, [line_sp]
  cmp byte [rdx + rcx], 0
  je .counted
  cmp ecx, [gap_end]
  jae .counted
  add r15d, [gap_extra]
.counted:
  inc ecx
  cmp ecx, r14d
  jb .sum
  lea rax, [line_sty]
  test dword [rax + r13 * 4], ST_UNDERLINE
  jz .no_line
  lea rax, [line_sty]
  mov edi, [rax + r13 * 4]
  call put_colour
  PUT body, t_space
  lea rdi, [body]
  mov esi, ebx
  call putm
  PUT body, t_space
  mov eax, [LOC]
  sub eax, 2
  NUM body, rax
  PUT body, t_space
  lea rdi, [body]
  mov esi, r15d
  call putm
  PUT body, t_re
.no_line:
  add ebx, r15d
  mov r13d, r14d
  cmp r13d, r12d
  jb .under
  EPILOG
ENDPROC emit_line

; pdf_picture(edi=picture number, 1 based): a picture of its own, on the page
; where it fits (the screen's rule: its natural size at 96 dpi, 18 pixels
; for 11 points, cut to the text width and to a page)
PROC pdf_picture, 48
  mov r12d, edi
  cmp dword [line_len], 0
  je .no_line
  mov edi, [line_len]             ; what came before it on this line
  call flush_line
.no_line:
  lea eax, [r12 - 1]
  shl eax, 5
  mov r13, [host_images]
  add r13, rax                    ; the picture
  mov eax, [r13 + 8]
  imul rax, rax, 11000
  xor edx, edx
  mov ecx, 18
  div rcx
  mov r14d, eax                   ; width in thousandths of a point
  mov eax, [r13 + 12]
  imul rax, rax, 11000
  xor edx, edx
  div rcx
  mov r15d, eax                   ; height
  mov ecx, [width_m]
  cmp r14d, ecx
  jbe .narrow_enough
  mov eax, r15d                   ; keep the proportions
  mul rcx
  xor edx, edx
  mov ebx, r14d
  div rbx
  mov r15d, eax
  mov r14d, ecx
.narrow_enough:
  mov eax, [page_h]
  sub eax, [margin]
  sub eax, [margin]
  sub eax, 10                     ; the space above and below
  imul ecx, eax, 1000
  cmp r15d, ecx
  jbe .short_enough
  mov eax, r14d
  mul rcx
  xor edx, edx
  mov ebx, r15d
  div rbx
  mov r14d, eax
  mov r15d, ecx
.short_enough:
  test r14d, r14d
  jnz .wide
  mov r14d, 1
.wide:
  lea eax, [r15 + 999]
  xor edx, edx
  mov ecx, 1000
  div ecx
  add eax, 10
  mov ebx, eax                    ; points it takes
  mov eax, [break_now]
  mov dword [break_now], 0
  cmp qword [page_count], 0
  je .new_page
  test eax, eax
  jnz .new_page
  mov eax, [ypos]
  sub eax, ebx
  cmp eax, [margin]
  jge .placed
.new_page:
  call page_number_done
  mov rax, [page_count]
  cmp rax, PAGE_MAX
  jae .too_long
  mov rcx, [page_start]
  mov rdx, [body + B_LEN]
  mov [rcx + rax * 8], rdx
  inc qword [page_count]
  call page_header_start
  mov eax, [page_h]
  sub eax, [margin]
  mov [ypos], eax
.placed:
  sub [ypos], ebx
  ; its number among the pictures of this file
  xor ebx, ebx
.find:
  cmp ebx, [image_n]
  jae .new
  lea rax, [image_of]
  cmp [rax + rbx * 8], r13
  je .found
  inc ebx
  jmp .find
.new:
  cmp ebx, IMAGE_MAX
  jae .too_long
  lea rax, [image_of]
  mov [rax + rbx * 8], r13
  inc dword [image_n]
.found:
  PUT body, op_save
  mov esi, r14d
  call put_signed
  PUT body, op_zero
  mov esi, r15d
  call put_signed
  mov esi, [margin_m]
  call put_signed
  mov eax, [ypos]
  add eax, 5
  imul esi, eax, 1000
  call put_signed
  PUT body, op_cm
  PUT body, t_im
  NUM body, rbx
  PUT body, op_do
  mov dword [image_end], 1
  EPILOG
.too_long:
  mov dword [failed], 1
  EPILOG
ENDPROC pdf_picture

; flush_line(edi=glyphs to write): emit them and keep the rest
PROC flush_line
  mov r12d, edi
  ; leading follows the largest size on the line (11 pt -> 16, which is the
  ; screen's line height, so pages break where the page view shows them)
  mov edi, [blank_style]
  call pt_of
  test r12d, r12d
  jz .sized
  xor eax, eax
  xor r13d, r13d
.largest:
  lea rcx, [line_sty]
  mov edi, [rcx + r13 * 4]
  mov r14d, eax
  call pt_of
  cmp eax, r14d
  cmovb eax, r14d
  inc r13d
  cmp r13d, r12d
  jb .largest
.sized:
  imul eax, eax, 16
  xor edx, edx
  mov ecx, 11
  div ecx
  mov r15d, eax                   ; leading
  mov ecx, [blank_style]
  test r12d, r12d
  jz .spacing
  mov ecx, [line_sty]
.spacing:
  shr ecx, 13
  and ecx, 3
  mov eax, r15d
  lea rdx, [spacing_pct]
  imul eax, [rdx + rcx * 4]
  xor edx, edx
  mov ecx, 100
  div ecx
  mov r15d, eax

  mov eax, [break_now]
  mov dword [break_now], 0
  cmp qword [page_count], 0
  je .new_page
  test eax, eax
  jnz .new_page
  mov eax, [ypos]
  sub eax, r15d
  cmp eax, [margin]
  jge .placed
.new_page:
  call page_number_done
  mov rax, [page_count]
  cmp rax, PAGE_MAX
  jae .too_long
  mov rcx, [page_start]
  mov rdx, [body + B_LEN]
  mov [rcx + rax * 8], rdx
  inc qword [page_count]
  call page_header_start
  mov eax, [page_h]
  sub eax, [margin]
  mov [ypos], eax
.placed:
  sub [ypos], r15d
  test r12d, r12d
  jz .advance                     ; blank line
  imul eax, r15d, 4
  xor edx, edx
  mov ecx, 15
  div ecx                         ; descent
  add eax, [ypos]
  mov r14d, eax                   ; baseline
  cmp dword [mark_len], 0
  je .text
  mov edi, r14d                   ; before the text, so it is read first
  call emit_marker
.text:
  mov edi, r12d
  mov esi, r14d
  call emit_line
.advance:
  ; move the remaining glyphs to the front
  mov r13d, [line_len]
  sub r13d, r12d
  lea rsi, [line_gid]
  lea rsi, [rsi + r12 * 2]
  lea rdi, [line_gid]
  mov ecx, r13d
  rep movsw
  lea rsi, [line_adv]
  lea rsi, [rsi + r12 * 4]
  lea rdi, [line_adv]
  mov ecx, r13d
  rep movsd
  lea rsi, [line_sty]
  lea rsi, [rsi + r12 * 4]
  lea rdi, [line_sty]
  mov ecx, r13d
  rep movsd
  lea rsi, [line_sp]
  add rsi, r12
  lea rdi, [line_sp]
  mov ecx, r13d
  rep movsb
  mov [line_len], r13d
  mov dword [last_space], 0
  xor eax, eax
  xor ecx, ecx
  lea rdx, [line_adv]
.sum:
  cmp ecx, r13d
  jae .summed
  add eax, [rdx + rcx * 4]
  inc ecx
  jmp .sum
.summed:
  mov [line_width], eax
  EPILOG
.too_long:
  mov dword [failed], 1
  mov dword [line_len], 0
  EPILOG
ENDPROC flush_line

; mark_glyph(edi=code point): append a regular-face glyph to the marker
PROC mark_glyph
  mov r12d, edi
  mov rdi, [fonts]
  mov esi, r12d
  call font_glyph_index
  mov ecx, [mark_len]
  lea rdx, [mark_gid]
  mov [rdx + rcx * 2], ax
  inc dword [mark_len]
  and eax, 0xFFFF
  jz .done
  mov rcx, [used]
  lea edx, [r12 + 1]
  mov [rcx + rax * 4], edx
.done:
  EPILOG
ENDPROC mark_glyph

; begin_paragraph(edi=style of its first character)
PROC begin_paragraph, 32
  mov r12d, edi
  mov dword [mark_len], 0
  mov eax, r12d
  shr eax, 15
  and eax, 7
  imul eax, eax, INDENT_PT
  mov [list_pad], eax
  mov ecx, [width_m]
  sub ecx, eax
  mov [max_w], ecx
  mov eax, r12d
  and eax, ST_LIST
  jnz .list
  mov dword [numbering], 0
  EPILOG
.list:
  add dword [list_pad], LIST_PT
  sub dword [max_w], LIST_PT
  cmp eax, 2 << 11
  je .number
  mov dword [numbering], 0
  mov edi, 0x2022                 ; bullet
  call mark_glyph
  EPILOG
.number:
  inc dword [numbering]
  mov esi, [numbering]
  lea rdi, [LOC]
  call fmt_dec
  mov rbx, rax                    ; end of the digits
  lea r13, [LOC]
.digit:
  cmp r13, rbx
  jae .dot
  movzx edi, byte [r13]
  call mark_glyph
  inc r13
  jmp .digit
.dot:
  mov edi, '.'
  call mark_glyph
  EPILOG
ENDPROC begin_paragraph

; emit_mark(rdi=UTF-8 text, esi=baseline in points, edx=0 centred, 1 at the right margin,
; 2 at the left margin): a line of ten point text into the page contents
PROC emit_mark, 288
  mov r12, rdi
  mov r13d, esi
  mov r14d, edx
  cmp byte [rdi], 0
  je .done
  lea rcx, [fonts]
  mov rbx, [rcx]                  ; the first face: the regular one
  test rbx, rbx
  jz .done
  mov rdi, r12                    ; its length
  xor ecx, ecx
.length:
  cmp byte [rdi + rcx], 0
  je .have_length
  inc ecx
  jmp .length
.have_length:
  lea r15, [r12 + rcx]            ; end
  xor eax, eax
  mov [LOC + 256], eax            ; glyphs so far
  mov [LOC + 260], eax            ; width so far, thousandths of a point
.char:
  cmp r12, r15
  jae .measured
  cmp dword [LOC + 256], 100
  jae .measured
  mov rdi, r12
  mov rsi, r15
  call utf8_next
  add r12, rdx
  cmp eax, 32
  jb .char
  mov [LOC + 264], eax            ; code point
  mov rdi, rbx
  mov esi, eax
  call font_glyph_index
  and eax, 0xFFFF
  mov [LOC + 268], eax            ; glyph
  mov ecx, [LOC + 256]
  lea rdx, [LOC]
  mov [rdx + rcx * 2], ax
  inc dword [LOC + 256]
  mov rdi, rbx
  mov esi, eax
  call font_advance
  imul eax, eax, 10 * 1000        ; ten points
  xor edx, edx
  mov ecx, [rbx + F_UPEM]
  div rcx
  add [LOC + 260], eax
  lea rax, [present]
  mov dword [rax], 1
  mov ecx, [LOC + 268]
  test ecx, ecx
  jz .char
  lea rax, [used]
  mov rax, [rax]
  mov edx, [LOC + 264]
  inc edx
  mov [rax + rcx * 4], edx
  jmp .char
.measured:
  cmp dword [LOC + 256], 0
  je .done
  mov eax, [page_w]               ; where it starts
  imul eax, eax, 1000
  sub eax, [LOC + 260]
  cmp r14d, 1
  je .at_right
  cmp r14d, 2
  je .at_left
  shr eax, 1
  jmp .have_x
.at_right:
  sub eax, [margin_m]
  jmp .have_x
.at_left:
  mov eax, [margin_m]
.have_x:
  mov r14d, eax
  PUT body, t_mark
  mov esi, r14d
  lea rdi, [body]
  call putm
  PUT body, t_space
  NUM body, r13
  PUT body, t_td
  PUT body, c0
  PUT body, t_res_f
  NUM body, 0
  PUT body, t_space
  mov eax, 10
  NUM body, rax
  PUT body, t_tf
  xor r15d, r15d
.hex:
  cmp r15d, [LOC + 256]
  jae .shown
  lea rcx, [LOC]
  movzx esi, word [rcx + r15 * 2]
  lea rdi, [body]
  call puthex
  inc r15d
  jmp .hex
.shown:
  PUT body, t_tj
  PUT body, t_et
.done:
  EPILOG
ENDPROC emit_mark

; page_number_done(): the foot of the page that is full or last: its text, then its number
PROC page_number_done
  mov r12, [page_count]
  test r12, r12
  jz .done
  mov esi, [margin]
  shr esi, 1
  lea rdi, [foot_text]
  xor edx, edx
  call emit_mark
  cmp dword [numbers], 0
  je .done
  lea rdi, [page_text]            ; the number, as text
  mov rsi, r12
  call fmt_dec
  mov byte [rax], 0
  mov esi, [margin]
  shr esi, 1
  lea rdi, [page_text]
  xor edx, edx
  cmp byte [foot_text], 0
  je .centred
  mov edx, 1                      ; beside a footer: at the right
.centred:
  call emit_mark
.done:
  EPILOG
ENDPROC page_number_done

; page_header_start(): the text over the page that has just begun
PROC page_header_start
  mov esi, [page_h]
  mov eax, [margin]
  shr eax, 1
  sub esi, eax
  lea rdi, [head_text]
  xor edx, edx
  call emit_mark
  EPILOG
ENDPROC page_header_start

; emit_marker(edi=baseline): once, on the first line of a list item
PROC emit_marker
  mov r12d, edi
  PUT body, t_mark
  lea rdi, [body]
  mov esi, [list_pad]             ; the marker sits before the indented text
  add esi, [margin_m]
  add esi, 4000 - LIST_PT
  call putm
  PUT body, t_space
  NUM body, r12
  PUT body, t_td
  PUT body, c0
  PUT body, t_res_f
  NUM body, 0
  PUT body, t_space
  mov edi, [line_sty]
  call pt_of
  NUM body, rax
  PUT body, t_tf
  xor r13d, r13d
.glyph:
  lea rax, [mark_gid]
  movzx esi, word [rax + r13 * 2]
  lea rdi, [body]
  call puthex
  inc r13d
  cmp r13d, [mark_len]
  jb .glyph
  PUT body, t_tj
  PUT body, t_et
  mov dword [mark_len], 0
  EPILOG
ENDPROC emit_marker

; add_char(edi=code point, esi=style): into the line, wrapping when full
PROC add_char, 16
  mov dword [image_end], 0
  mov r12d, edi
  mov [LOC], esi                  ; style
  mov edi, esi
  call face_of
  mov r15d, eax                   ; face
  lea rcx, [fonts]
  mov rbx, [rcx + rax * 8]
  mov rdi, rbx
  mov esi, r12d
  call font_glyph_index
  mov r13d, eax
  and r13d, 0xFFFF
  mov rdi, rbx
  mov esi, r13d
  call font_advance
  mov r14d, eax                   ; advance in font units
  mov edi, [LOC]
  call pt_of
  imul eax, eax, 1000
  imul rax, r14
  xor edx, edx
  mov ecx, [rbx + F_UPEM]
  div rcx
  mov r14d, eax                   ; width in thousandths of a point
  lea rax, [present]
  mov dword [rax + r15 * 4], 1
  test r13d, r13d
  jz .fit
  lea rax, [used]
  mov rax, [rax + r15 * 8]
  lea ecx, [r12 + 1]
  mov [rax + r13 * 4], ecx
.fit:
  cmp dword [line_len], 0
  je .append
  cmp dword [line_len], LINE_MAX
  jae .wrap
  mov eax, [line_width]
  add eax, r14d
  cmp eax, [max_w]
  jle .append
.wrap:
  mov edi, [last_space]
  test edi, edi
  jnz .break
  mov edi, [line_len]
.break:
  mov dword [wrapped], 1
  call flush_line
  mov dword [wrapped], 0
  jmp .fit
.append:
  mov eax, [line_len]
  lea rcx, [line_gid]
  mov [rcx + rax * 2], r13w
  lea rcx, [line_adv]
  mov [rcx + rax * 4], r14d
  lea rcx, [line_sty]
  mov edx, [LOC]
  mov [rcx + rax * 4], edx
  cmp r12d, ' '
  sete dl
  lea rcx, [line_sp]
  mov [rcx + rax], dl
  inc eax
  mov [line_len], eax
  add [line_width], r14d
  cmp r12d, ' '
  jne .done
  mov [last_space], eax
.done:
  EPILOG
ENDPROC add_char

; lay_out(rdi=text, rsi=length)
PROC lay_out, 16
  mov r12, rdi
  lea r13, [rdi + rsi]
.next:
  cmp r12, r13
  jae .end
  xor ebx, ebx                    ; style of this character
  mov rax, [styles]
  test rax, rax
  jz .decode
  mov rcx, r12
  sub rcx, [text_base]
  mov ebx, [rax + rcx * 4]
.decode:
  mov rdi, r12
  mov rsi, r13
  call utf8_next
  add r12, rdx
  cmp dword [para_first], 0
  je .started
  mov dword [para_first], 0
  mov [LOC], eax
  mov edi, ebx
  call begin_paragraph
  mov eax, [LOC]
.started:
  cmp eax, 0xFFFC                 ; a picture of the host
  jne .not_picture
  mov edi, ebx
  shr edi, 20
  jz .not_picture
  cmp edi, [host_image_n]
  ja .not_picture
  call pdf_picture
  jmp .next
.not_picture:
  cmp eax, 10
  je .newline
  cmp eax, 12                     ; form feed: what follows starts a page
  jne .not_break
  mov dword [break_now], 1
  jmp .next
.not_break:
  cmp eax, 9
  je .tab
  cmp eax, 32
  jb .next                        ; other control characters
  cmp eax, -1
  jne .char
  mov eax, 0xFFFD
.char:
  mov edi, eax
  mov esi, ebx
  call add_char
  jmp .next
.tab:
  mov r14d, 4
.space:
  mov edi, ' '
  mov esi, ebx
  call add_char
  dec r14d
  jnz .space
  jmp .next
.newline:
  cmp dword [image_end], 0        ; a paragraph that ended with a picture has
  je .not_after_picture           ; no empty line of its own
  cmp dword [line_len], 0
  jne .not_after_picture
  mov dword [image_end], 0
  mov dword [para_first], 1
  jmp .next
.not_after_picture:
  mov [blank_style], ebx          ; height of an empty line
  ; an empty list item still shows its marker
  cmp dword [line_len], 0
  jne .end_paragraph
  cmp dword [mark_len], 0
  je .end_paragraph
  mov edi, ' '
  mov esi, ebx
  call add_char
.end_paragraph:
  mov edi, [line_len]
  call flush_line
  mov dword [para_first], 1
  jmp .next
.end:
  cmp dword [line_len], 0
  jne .last
  cmp qword [page_count], 0
  jne .done
.last:
  mov edi, [line_len]             ; an empty document still has a page
  call flush_line
.done:
  EPILOG
ENDPROC lay_out

; begin_object(edi=number): remember where it starts
PROC begin_object
  mov r12d, edi
  mov rax, [offsets]
  mov rcx, [out + B_LEN]
  mov [rax + r12 * 8], rcx
  NUM out, r12
  PUT out, t_obj
  EPILOG
ENDPROC begin_object

%macro OBJECT 1
  mov edi, %1
  call begin_object
%endmacro
%macro END_OBJECT 0
  PUT out, t_endobj
%endmacro

; write_cmap(rdi=glyph table): ToUnicode text into the cmap buffer
PROC write_cmap, 16
  mov [LOC], rdi
  mov qword [cmap + B_LEN], 0
  PUT cmap, t_cmap_a
  xor r12d, r12d                  ; next glyph to look at
.group:
  mov rax, [LOC]                  ; count up to 100 used glyphs from here
  mov ecx, r12d
  xor r13d, r13d
.count:
  cmp ecx, 65536
  jae .counted
  cmp dword [rax + rcx * 4], 0
  je .count_next
  inc r13d
  cmp r13d, 100
  je .counted
.count_next:
  inc ecx
  jmp .count
.counted:
  test r13d, r13d
  jz .done
  NUM cmap, r13
  PUT cmap, t_bf_begin
.entry:
  mov rax, [LOC]
  mov r14d, [rax + r12 * 4]
  test r14d, r14d
  jz .entry_next
  PUT cmap, t_lt
  lea rdi, [cmap]
  mov esi, r12d
  call puthex
  PUT cmap, t_gt_lt
  dec r14d                        ; code point
  cmp r14d, 0x10000
  jb .bmp
  sub r14d, 0x10000
  mov esi, r14d
  shr esi, 10
  add esi, 0xD800
  lea rdi, [cmap]
  call puthex
  and r14d, 0x3FF
  add r14d, 0xDC00
.bmp:
  lea rdi, [cmap]
  mov esi, r14d
  call puthex
  PUT cmap, t_gt_nl
  dec r13d
.entry_next:
  inc r12d
  test r13d, r13d
  jnz .entry
  PUT cmap, t_bf_end
  jmp .group
.done:
  PUT cmap, t_cmap_b
  EPILOG
ENDPROC write_cmap

; milli_em(edi=face, eax=font units) -> eax=1/1000 em
LEAF milli_em
  lea rcx, [fonts]
  mov rcx, [rcx + rdi * 8]
  imul eax, eax, 1000
  cdq
  idiv dword [rcx + F_UPEM]
  ret

; write_face(edi=face): its five objects
PROC write_face, 32
  mov [LOC], edi                  ; face
  lea rax, [base_obj]
  mov r15d, [rax + rdi * 4]       ; Type0, CIDFont, descriptor, file, cmap

  OBJECT r15d
  PUT out, t_type0_a
  mov eax, [LOC]
  call name_of
  lea rdi, [out]
  call puts
  PUT out, t_type0_b
  lea eax, [r15 + 1]
  NUM out, rax
  PUT out, t_type0_c
  lea eax, [r15 + 4]
  NUM out, rax
  PUT out, t_end_ref
  END_OBJECT

  lea eax, [r15 + 1]
  OBJECT eax
  CFF_TEXT t_cid_a, t_cff_a
  mov eax, [LOC]
  call name_of
  lea rdi, [out]
  call puts
  CFF_TEXT t_cid_b, t_cff_b
  lea eax, [r15 + 2]
  NUM out, rax
  PUT out, t_cid_c
  xor r12d, r12d
.width:
  mov eax, [LOC]
  lea rcx, [used]
  mov rax, [rcx + rax * 8]
  cmp dword [rax + r12 * 4], 0
  je .width_next
  PUT out, t_space
  NUM out, r12
  PUT out, t_open
  mov eax, [LOC]
  lea rcx, [fonts]
  mov rdi, [rcx + rax * 8]
  mov esi, r12d
  call font_advance
  mov edi, [LOC]
  call milli_em
  mov eax, eax
  NUM out, rax
  PUT out, t_close
.width_next:
  inc r12d
  cmp r12d, 65536
  jb .width
  PUT out, t_cid_d
  END_OBJECT

  lea eax, [r15 + 2]
  OBJECT eax
  PUT out, t_desc_a
  mov eax, [LOC]
  call name_of
  lea rdi, [out]
  call puts
  lea rsi, [t_desc_up]
  test dword [LOC], 2
  jz .upright
  lea rsi, [t_desc_it]
.upright:
  lea rdi, [out]
  call puts
  PUT out, t_desc_b
  mov edi, [LOC]
  lea rcx, [fonts]
  mov rcx, [rcx + rdi * 8]
  mov eax, [rcx + F_ASCENT]
  call milli_em
  mov eax, eax
  NUM out, rax
  PUT out, t_desc_c
  mov edi, [LOC]
  lea rcx, [fonts]
  mov rcx, [rcx + rdi * 8]
  mov eax, [rcx + F_DESCENT]
  neg eax
  call milli_em
  mov eax, eax
  NUM out, rax
  CFF_TEXT t_desc_d, t_cff_d
  lea eax, [r15 + 3]
  NUM out, rax
  PUT out, t_end_ref
  END_OBJECT

  lea eax, [r15 + 3]
  OBJECT eax
  mov eax, [LOC]
  shl eax, 4
  lea rcx, [files]
  mov r13, [rcx + rax]            ; font file
  mov r14, [rcx + rax + 8]
  mov qword [LOC + 8], 0          ; subset to free afterwards
  mov eax, [LOC]
  lea rcx, [fonts]
  mov rdi, [rcx + rax * 8]
  cmp qword [rdi + F_CFF], 0
  jne .embed
  lea rcx, [used]
  mov rsi, [rcx + rax * 8]
  call subset_font
  test rax, rax
  jz .embed                       ; fall back to the whole file
  mov [LOC + 8], rax
  mov r13, rax
  mov r14, rdx
.embed:
  PUT out, t_file_a
  NUM out, r14
  mov eax, [LOC]
  lea rcx, [fonts]
  mov rax, [rcx + rax * 8]
  cmp qword [rax + F_CFF], 0
  jne .opentype
  PUT out, t_file_b
  NUM out, r14
  jmp .file_data
.opentype:
  PUT out, t_cff_file
.file_data:
  PUT out, t_stream
  lea rdi, [out]
  mov rsi, r13
  mov rdx, r14
  call buf_put
  PUT out, t_endstm
  END_OBJECT
  mov rdi, [LOC + 8]
  call heap_free

  mov eax, [LOC]
  lea rcx, [used]
  mov rdi, [rcx + rax * 8]
  call write_cmap
  lea eax, [r15 + 4]
  OBJECT eax
  PUT out, t_file_a
  NUM out, [cmap + B_LEN]
  PUT out, t_stream
  lea rdi, [out]
  mov rsi, [cmap + B_PTR]
  mov rdx, [cmap + B_LEN]
  call buf_put
  PUT out, t_endstm
  END_OBJECT
  EPILOG
ENDPROC write_face

; write_image(edi=object number, esi=image): raw RGB
PROC write_image, 16
  mov r12d, edi
  lea rax, [image_of]
  mov r13, [rax + rsi * 8]        ; {pixels, w, h}
  OBJECT r12d
  PUT out, t_image_a
  mov eax, [r13 + 8]
  NUM out, rax
  PUT out, t_image_b
  mov eax, [r13 + 12]
  NUM out, rax
  PUT out, t_image_c
  mov eax, [r13 + 8]
  mov ecx, [r13 + 12]
  imul rax, rcx
  mov r14, rax                    ; pixels
  lea rax, [rax + rax * 2]
  NUM out, rax
  PUT out, t_stream
  mov r15, [r13]
.pixel:
  test r14, r14
  jz .done
  mov eax, [r15]
  bswap eax                       ; 0x00RRGGBB -> bytes 00 RR GG BB
  shr eax, 8
  mov [LOC], eax
  lea rdi, [out]
  lea rsi, [LOC]
  mov edx, 3
  call buf_put
  add r15, 4
  dec r14
  jmp .pixel
.done:
  PUT out, t_endstm
  END_OBJECT
  EPILOG
ENDPROC write_image

; write_document()
PROC write_document, 16
  mov r15, [page_count]
  ; number the objects: 1 catalog, 2 pages, five per face, two per page
  mov eax, 3
  xor ecx, ecx
  lea rdx, [present]
  lea r8, [base_obj]
.number:
  cmp dword [rdx + rcx * 4], 0
  je .unused
  mov [r8 + rcx * 4], eax
  add eax, 5
.unused:
  inc ecx
  cmp ecx, 8
  jb .number
  mov [LOC], eax                  ; first page object

  PUT out, t_header
  OBJECT 1
  PUT out, t_catalog
  END_OBJECT

  OBJECT 2
  PUT out, t_pages_a
  NUM out, r15
  PUT out, t_pages_b
  xor r12d, r12d
.kid:
  mov eax, [LOC]
  lea rax, [rax + r12 * 2]
  NUM out, rax
  PUT out, t_ref
  inc r12
  cmp r12, r15
  jb .kid
  PUT out, t_pages_c
  END_OBJECT

  xor ebx, ebx
.face:
  lea rax, [present]
  cmp dword [rax + rbx * 4], 0
  je .face_next
  mov edi, ebx
  call write_face
.face_next:
  inc ebx
  cmp ebx, 8
  jb .face

  xor r12d, r12d                  ; page
.page:
  mov eax, [LOC]
  lea r13, [rax + r12 * 2]        ; page object, content is the next one
  OBJECT r13d
  PUT out, t_page_a
  mov eax, [page_w]
  NUM out, rax
  PUT out, t_space
  mov eax, [page_h]
  NUM out, rax
  PUT out, t_page_res
  xor ebx, ebx
.resource:
  lea rax, [present]
  cmp dword [rax + rbx * 4], 0
  je .resource_next
  PUT out, t_res_f
  NUM out, rbx
  PUT out, t_space
  lea rax, [base_obj]
  mov eax, [rax + rbx * 4]
  NUM out, rax
  PUT out, t_ref
.resource_next:
  inc ebx
  cmp ebx, 8
  jb .resource
  cmp dword [image_n], 0
  je .no_images
  PUT out, t_xobject
  xor ebx, ebx
.image_resource:
  PUT out, t_im
  NUM out, rbx
  PUT out, t_space
  mov eax, [LOC]                  ; images come after the pages
  lea rax, [rax + r15 * 2]
  add rax, rbx
  NUM out, rax
  PUT out, t_ref
  inc ebx
  cmp ebx, [image_n]
  jb .image_resource
.no_images:
  PUT out, t_page_b
  lea rax, [r13 + 1]
  NUM out, rax
  PUT out, t_end_ref
  END_OBJECT
  lea eax, [r13 + 1]
  OBJECT eax
  mov rax, [page_start]
  mov r13, [rax + r12 * 8]        ; start in body
  mov r14, [body + B_LEN]
  lea rcx, [r12 + 1]
  cmp rcx, r15
  jae .last_page
  mov r14, [rax + r12 * 8 + 8]
.last_page:
  sub r14, r13
  PUT out, t_file_a
  NUM out, r14
  PUT out, t_stream
  lea rdi, [out]
  mov rsi, [body + B_PTR]
  add rsi, r13
  mov rdx, r14
  call buf_put
  PUT out, t_endstm
  END_OBJECT
  inc r12
  cmp r12, r15
  jb .page

  xor ebx, ebx
.image:
  cmp ebx, [image_n]
  jae .images_done
  mov eax, [LOC]
  lea rdi, [rax + r15 * 2]
  add rdi, rbx
  mov esi, ebx
  call write_image
  inc ebx
  jmp .image
.images_done:

  ; cross reference table
  mov r13, [out + B_LEN]          ; its position
  mov eax, [LOC]
  lea r14, [rax + r15 * 2]
  mov eax, [image_n]
  add r14, rax                    ; number of objects
  PUT out, t_xref
  NUM out, r14
  PUT out, t_free
  mov r12d, 1
.xref:
  mov rax, [offsets]
  mov rax, [rax + r12 * 8]
  lea r8, [number]                ; ten digits, zero padded
  mov ecx, 10
  mov r9d, 10
.digit:
  xor edx, edx
  div r9
  add dl, '0'
  mov [r8 + rcx - 1], dl
  dec ecx
  jnz .digit
  lea rdi, [out]
  lea rsi, [number]
  mov edx, 10
  call buf_put
  PUT out, t_entry
  inc r12
  cmp r12, r14
  jb .xref
  PUT out, t_trailer
  NUM out, r14
  PUT out, t_root
  NUM out, r13
  PUT out, t_eof
  EPILOG
ENDPROC write_document

; release(): everything but the finished document
PROC release
  xor ebx, ebx
.face:
  lea r12, [fonts]
  mov rdi, [r12 + rbx * 8]
  call heap_free
  mov qword [r12 + rbx * 8], 0
  lea r12, [used]
  mov rdi, [r12 + rbx * 8]
  call heap_free
  mov qword [r12 + rbx * 8], 0
  inc ebx
  cmp ebx, 8
  jb .face
  mov rdi, [offsets]
  call heap_free
  mov qword [offsets], 0
  mov rdi, [page_start]
  call heap_free
  mov qword [page_start], 0
  EPILOG
ENDPROC release

PLUGIN_EXPORT office_plugin_init, plugin_init_entry

; the C ABI faces of the functions
EXPORT addin_pdf_init, plugin_init
EXPORT addin_pdf_text, pdf_text_call
EXPORT addin_pdf_draw, pdf_draw_call
EXPORT addin_pdf_free, plugin_free
EXPORT addin_pdf_page, set_page
EXPORT addin_pdf_images, set_images
EXPORT addin_pdf_marks, set_marks

section .rodata
a_name:    db "pdf", 0
a_version: db "1", 0
section .bss
alignb 8
a_info:    resb PI_BYTES
a_api:     resb PDF_BYTES
section .text

; (kept as its own label: the export list names it)
plugin_init_entry:
  jmp addin_pdf_init

; plugin_init(rdi=HostAPI) -> rax=PluginInfo or 0
LEAF plugin_init
  xor eax, eax
  test rdi, rdi
  jz .done
  cmp dword [rdi + HOST_SIZE], HOST_BASIC
  jb .done
  cmp dword [rdi + HOST_ABI], ADDIN_ABI
  jne .done
  mov dword [a_api + PDF_SIZE], PDF_BYTES
  lea rax, [addin_pdf_text]
  mov [a_api + PDF_TEXT], rax
  lea rax, [addin_pdf_draw]
  mov [a_api + PDF_DRAW], rax
  lea rax, [addin_pdf_free]
  mov [a_api + PDF_FREE], rax
  lea rax, [addin_pdf_page]
  mov [a_api + PDF_PAGE], rax
  lea rax, [addin_pdf_images]
  mov [a_api + PDF_IMAGES], rax
  lea rax, [addin_pdf_marks]
  mov [a_api + PDF_MARKS], rax
  mov dword [a_info + PI_SIZE], PI_BYTES
  mov dword [a_info + PI_ABI], ADDIN_ABI
  lea rax, [a_name]
  mov [a_info + PI_NAME], rax
  lea rax, [a_version]
  mov [a_info + PI_VERSION], rax
  lea rax, [a_api]
  mov [a_info + PI_API], rax
  lea rax, [a_info]
.done:
  ret

; the length comes back through a pointer, as C wants it
PROC pdf_text_call
  mov rbx, r8
  call pdf_export
  mov [rbx], rdx
  EPILOG
ENDPROC pdf_text_call

PROC pdf_draw_call
  mov rbx, r9
  call pdf_draw
  mov [rbx], rdx
  EPILOG
ENDPROC pdf_draw_call

; page_setup(): the sizes `setup` stands for
LEAF page_setup
  mov eax, [setup]
  mov ecx, eax
  and ecx, 1                      ; paper
  lea r8, [paper_w]
  mov r9d, [r8 + rcx * 4]
  mov [page_w], r9d
  lea r8, [paper_h]
  mov r10d, [r8 + rcx * 4]
  mov [page_h], r10d
  shr eax, 1
  cmp eax, 2
  jbe .known
  xor eax, eax
.known:
  lea r8, [margins]
  mov eax, [r8 + rax * 4]
  mov [margin], eax
  imul ecx, eax, 1000
  mov [margin_m], ecx
  sub r9d, eax
  sub r9d, eax
  imul r9d, r9d, 1000
  mov [width_m], r9d
  ret

LEAF set_page                     ; edi=paper + 2 * margins, and above bit 16: 1 for page numbers
  movzx eax, di
  mov [setup], eax
  shr edi, 16
  mov [numbers], edi
  ret

LEAF set_marks                    ; rdi=header, rsi=footer: UTF-8, NUL ended, or 0
  lea r8, [head_text]
  mov r9d, 200
  call copy_mark
  mov rdi, rsi
  lea r8, [foot_text]
  mov r9d, 200
  call copy_mark
  ret

LEAF copy_mark                    ; rdi=text or 0, r8=where, r9d=most bytes
  test rdi, rdi
  jz .none
.byte:
  mov al, [rdi]
  test al, al
  jz .end
  test r9d, r9d
  jz .end
  mov [r8], al
  inc rdi
  inc r8
  dec r9d
  jmp .byte
.none:
.end:
  mov byte [r8], 0
  ret

LEAF set_images                   ; rdi=table, esi=count
  mov [host_images], rdi
  mov [host_image_n], esi
  ret

; prepare(rdi=face table) -> eax=1: fresh state, fonts open
PROC prepare
  mov rsi, rdi                    ; keep a copy of the face table
  lea rdi, [files]
  mov ecx, 16
  rep movsq
  xor eax, eax
  mov [out + B_LEN], rax
  mov [body + B_LEN], rax
  mov [failed], eax
  mov [page_count], rax
  mov [line_len], eax
  mov [line_width], eax
  mov [last_space], eax
  mov [blank_style], eax
  mov [wrapped], eax
  mov [numbering], eax
  mov [mark_len], eax
  mov [break_now], eax
  mov [image_end], eax
  mov [list_pad], eax
  mov eax, [width_m]
  mov [max_w], eax
  xor eax, eax
  mov dword [para_first], 1
  mov [present], rax
  mov [present + 8], rax
  mov [present + 16], rax
  mov [present + 24], rax
  mov dword [present], 1          ; the regular face is always there

  xor ebx, ebx
.open:
  mov eax, ebx
  shl eax, 4
  lea rcx, [files]
  mov rdi, [rcx + rax]
  mov rsi, [rcx + rax + 8]
  test rdi, rdi
  jz .opened
  call font_open
  lea rcx, [fonts]
  mov [rcx + rbx * 8], rax
  test rax, rax
  jz .opened
  mov edi, 65536 * 4
  call heap_alloc
  test rax, rax
  jz .fail
  lea rcx, [used]
  mov [rcx + rbx * 8], rax
  mov rdi, rax
  mov ecx, 65536
  xor eax, eax
  rep stosd
.opened:
  inc ebx
  cmp ebx, 8
  jb .open
  cmp qword [fonts], 0
  je .fail
  mov edi, (PAGE_MAX + 1) * 8
  call heap_alloc
  test rax, rax
  jz .fail
  mov [page_start], rax
  mov edi, (PAGE_MAX * 2 + IMAGE_MAX + 32) * 8
  call heap_alloc
  test rax, rax
  jz .fail
  mov [offsets], rax

  mov eax, 1
  EPILOG
.fail:
  xor eax, eax
  EPILOG
ENDPROC prepare

; finish() -> rax=document or 0, rdx=length
PROC finish
  cmp dword [failed], 0
  jne .fail
  call write_document
  cmp dword [failed], 0
  jne .fail
  call release
  mov rax, [out + B_PTR]
  mov rdx, [out + B_LEN]
  mov qword [out + B_PTR], 0      ; handed to the caller
  mov qword [out + B_CAP], 0
  EPILOG
.fail:
  call release
  xor eax, eax
  xor edx, edx
  EPILOG
ENDPROC finish

PROC pdf_export, 32
  mov [LOC], rdi                  ; text
  mov [LOC + 8], rsi
  mov [text_base], rdi
  mov [styles], rcx
  call page_setup
  mov dword [image_n], 0
  mov rdi, rdx
  call prepare
  test eax, eax
  jz .fail
  mov rdi, [LOC]
  mov rsi, [LOC + 8]
  call lay_out
  call page_number_done            ; the last page
  call finish
  EPILOG
.fail:
  call release
  xor eax, eax
  xor edx, edx
  EPILOG
ENDPROC pdf_export

; ---------------------------------------------------------------- drawn pages
; The records of a render command buffer, one point per pixel.

; put_signed(esi=thousandths): " -12.345" into the page contents
PROC put_signed
  mov ebx, esi
  PUT body, t_space
  test ebx, ebx
  jns .plain
  PUT body, t_minus
  neg ebx
.plain:
  lea rdi, [body]
  mov esi, ebx
  call putm
  EPILOG
ENDPROC put_signed

%macro NUMBER 1                   ; thousandths operand
  mov esi, %1
  call put_signed
%endmacro

; put_rgb(edi=0xAARRGGBB, rsi=operator)
PROC put_rgb
  mov r12d, edi
  mov r13, rsi
  mov r14d, 16
.component:
  mov eax, r12d
  mov ecx, r14d
  shr eax, cl
  and eax, 255
  imul eax, eax, 1000
  xor edx, edx
  mov ecx, 255
  div ecx
  mov esi, eax
  call put_signed
  sub r14d, 8
  jns .component
  lea rdi, [body]
  mov rsi, r13
  call puts
  EPILOG
ENDPROC put_rgb

; flip(eax=y from the top, in points) -> eax=thousandths from the bottom
LEAF flip
  neg eax
  add eax, [page_h]
  imul eax, eax, 1000
  ret

; draw_box(rdi=record): x y width height with y turned over
PROC draw_box
  mov rbx, rdi
  imul eax, dword [rbx + 8], 1000
  NUMBER eax
  mov eax, [rbx + 12]
  add eax, [rbx + 20]
  call flip
  NUMBER eax
  imul eax, dword [rbx + 16], 1000
  NUMBER eax
  imul eax, dword [rbx + 20], 1000
  NUMBER eax
  EPILOG
ENDPROC draw_box

; draw_ellipse(rdi=record): four Bezier quarters
; draw_round(rdi=record): a filled rectangle with rounded corners; x y w h at +8,
; the radius at +24, the colour at +4
PROC draw_round, 48
  %define Q_X0 LOC
  %define Q_X1 LOC + 4
  %define Q_Y0 LOC + 8
  %define Q_Y1 LOC + 12
  %define Q_R  LOC + 16
  %define Q_K  LOC + 20
  mov rbx, rdi
  mov edi, [rbx + 4]
  lea rsi, [op_rg]
  call put_rgb
  imul eax, dword [rbx + 8], 1000
  mov [Q_X0], eax
  imul ecx, dword [rbx + 16], 1000
  add eax, ecx
  mov [Q_X1], eax
  mov eax, [rbx + 12]
  add eax, [rbx + 20]
  call flip
  mov [Q_Y0], eax                 ; the bottom edge
  imul ecx, dword [rbx + 20], 1000
  add eax, ecx
  mov [Q_Y1], eax
  imul eax, dword [rbx + 24], 1000
  mov [Q_R], eax
  imul rax, rax, 448              ; control points lie 0.448 of the radius short
  mov ecx, 1000
  cqo
  idiv rcx
  mov [Q_K], eax
; PT x-base, +r or -r from it, y-base, +r or -r, then 'k' short of the corner
%macro PT 6                       ; xbase, xr, xk, ybase, yr, yk (each -1, 0, 1)
  mov eax, [%1]
  %if %2 > 0
    add eax, [Q_R]
  %elif %2 < 0
    sub eax, [Q_R]
  %endif
  %if %3 > 0
    add eax, [Q_K]
  %elif %3 < 0
    sub eax, [Q_K]
  %endif
  NUMBER eax
  mov eax, [%4]
  %if %5 > 0
    add eax, [Q_R]
  %elif %5 < 0
    sub eax, [Q_R]
  %endif
  %if %6 > 0
    add eax, [Q_K]
  %elif %6 < 0
    sub eax, [Q_K]
  %endif
  NUMBER eax
%endmacro
  PT Q_X0, 1, 0, Q_Y0, 0, 0
  PUT body, op_m
  PT Q_X1, -1, 0, Q_Y0, 0, 0
  PUT body, op_lf
  PT Q_X1, 0, -1, Q_Y0, 0, 0      ; bottom right corner
  PT Q_X1, 0, 0, Q_Y0, 0, 1
  PT Q_X1, 0, 0, Q_Y0, 1, 0
  PUT body, op_c
  PT Q_X1, 0, 0, Q_Y1, -1, 0
  PUT body, op_lf
  PT Q_X1, 0, 0, Q_Y1, 0, -1      ; top right
  PT Q_X1, 0, -1, Q_Y1, 0, 0
  PT Q_X1, -1, 0, Q_Y1, 0, 0
  PUT body, op_c
  PT Q_X0, 1, 0, Q_Y1, 0, 0
  PUT body, op_lf
  PT Q_X0, 0, 1, Q_Y1, 0, 0       ; top left
  PT Q_X0, 0, 0, Q_Y1, 0, -1
  PT Q_X0, 0, 0, Q_Y1, -1, 0
  PUT body, op_c
  PT Q_X0, 0, 0, Q_Y0, 1, 0
  PUT body, op_lf
  PT Q_X0, 0, 0, Q_Y0, 0, 1       ; bottom left
  PT Q_X0, 0, 1, Q_Y0, 0, 0
  PT Q_X0, 1, 0, Q_Y0, 0, 0
  PUT body, op_c
  PUT body, op_f
  EPILOG
ENDPROC draw_round

PROC draw_ellipse, 32
  mov rbx, rdi
  mov edi, [rbx + 4]
  lea rsi, [op_rg]
  call put_rgb
  imul r12d, dword [rbx + 16], 500          ; rx
  imul r13d, dword [rbx + 20], 500          ; ry
  imul r14d, dword [rbx + 8], 1000
  add r14d, r12d                            ; cx
  mov eax, [rbx + 12]
  call flip
  sub eax, r13d
  mov r15d, eax                             ; cy
  movsxd rax, r12d
  imul rax, rax, 552
  mov ecx, 1000
  cqo
  idiv rcx
  mov [LOC], eax                            ; kx
  movsxd rax, r13d
  imul rax, rax, 552
  cqo
  idiv rcx
  mov [LOC + 4], eax                        ; ky
  ; points as (x = cx + a*rx + b*kx, y = cy + c*ry + d*ky)
%macro POINT 4
  mov eax, r14d
  %if %1 > 0
    add eax, r12d
  %elif %1 < 0
    sub eax, r12d
  %endif
  %if %2 > 0
    add eax, [LOC]
  %elif %2 < 0
    sub eax, [LOC]
  %endif
  NUMBER eax
  mov eax, r15d
  %if %3 > 0
    add eax, r13d
  %elif %3 < 0
    sub eax, r13d
  %endif
  %if %4 > 0
    add eax, [LOC + 4]
  %elif %4 < 0
    sub eax, [LOC + 4]
  %endif
  NUMBER eax
%endmacro
  POINT 1, 0, 0, 0
  PUT body, op_m
  POINT 1, 0, 0, 1
  POINT 0, 1, 1, 0
  POINT 0, 0, 1, 0
  PUT body, op_c
  POINT 0, -1, 1, 0
  POINT -1, 0, 0, 1
  POINT -1, 0, 0, 0
  PUT body, op_c
  POINT -1, 0, 0, -1
  POINT 0, -1, -1, 0
  POINT 0, 0, -1, 0
  PUT body, op_c
  POINT 0, 1, -1, 0
  POINT 1, 0, 0, -1
  POINT 1, 0, 0, 0
  PUT body, op_c
  PUT body, op_f
  EPILOG
ENDPROC draw_ellipse

PROC draw_segment
  mov rbx, rdi
  mov edi, [rbx + 4]
  lea rsi, [op_RG]
  call put_rgb
  imul eax, dword [rbx + 24], 1000
  NUMBER eax
  PUT body, op_w
  imul eax, dword [rbx + 8], 1000
  NUMBER eax
  mov eax, [rbx + 12]
  call flip
  NUMBER eax
  PUT body, op_m
  imul eax, dword [rbx + 16], 1000
  NUMBER eax
  mov eax, [rbx + 20]
  call flip
  NUMBER eax
  PUT body, op_l
  EPILOG
ENDPROC draw_segment

; draw_words(rdi=record): one run of text in the regular face
PROC draw_words, 32
  mov rbx, rdi
  cmp dword [rbx + 16], 0
  je .done
  movzx eax, word [rbx + 22]      ; face, regular when that one is missing
  and eax, 7
  lea rcx, [fonts]
  cmp qword [rcx + rax * 8], 0
  jne .face
  xor eax, eax
.face:
  mov [LOC], eax
  lea rcx, [present]
  mov dword [rcx + rax * 4], 1
  mov edi, [rbx + 4]
  lea rsi, [op_rg]
  call put_rgb
  PUT body, op_bt
  PUT body, t_res_f
  mov eax, [LOC]
  NUM body, rax
  PUT body, t_space
  movzx eax, word [rbx + 20]      ; size in pixels
  NUM body, rax
  PUT body, op_tf
  imul eax, dword [rbx + 8], 1000
  NUMBER eax
  mov eax, [rbx + 12]
  call flip
  NUMBER eax
  PUT body, op_td
  mov r12, [rbx + 24]             ; cursor
  mov eax, [rbx + 16]
  lea r13, [r12 + rax]            ; end
.char:
  cmp r12, r13
  jae .shown
  mov rdi, r12
  mov rsi, r13
  call utf8_next
  add r12, rdx
  cmp eax, 32
  jb .char
  mov r14d, eax                   ; code point
  mov ecx, [LOC]
  lea rdi, [fonts]
  mov rdi, [rdi + rcx * 8]
  mov esi, eax
  call font_glyph_index
  movzx r15d, ax
  test r15d, r15d
  jz .put
  mov ecx, [LOC]
  lea rax, [used]
  mov rax, [rax + rcx * 8]
  lea ecx, [r14 + 1]
  mov [rax + r15 * 4], ecx
.put:
  lea rdi, [body]
  mov esi, r15d
  call puthex
  jmp .char
.shown:
  PUT body, op_tj
.done:
  EPILOG
ENDPROC draw_words

; draw_picture(rdi=record): "q w 0 0 h x y cm /ImN Do Q"
PROC draw_picture
  mov rbx, rdi
  mov r12, [rbx + 24]
  xor r13d, r13d
.find:
  cmp r13d, [image_n]
  jae .new
  lea rax, [image_of]
  cmp [rax + r13 * 8], r12
  je .found
  inc r13d
  jmp .find
.new:
  cmp r13d, IMAGE_MAX
  jae .done
  lea rax, [image_of]
  mov [rax + r13 * 8], r12
  inc dword [image_n]
.found:
  PUT body, op_save
  imul eax, dword [rbx + 16], 1000
  NUMBER eax
  PUT body, op_zero
  imul eax, dword [rbx + 20], 1000
  NUMBER eax
  imul eax, dword [rbx + 8], 1000
  NUMBER eax
  mov eax, [rbx + 12]
  add eax, [rbx + 20]
  call flip
  NUMBER eax
  PUT body, op_cm
  PUT body, t_im
  NUM body, r13
  PUT body, op_do
.done:
  EPILOG
ENDPROC draw_picture

; draw_record(rdi=record)
PROC draw_record
  mov rbx, rdi
  mov eax, [rbx]
  cmp eax, CMD_RECT
  je .rect
  cmp eax, CMD_ELLIPSE
  je .ellipse
  cmp eax, CMD_ROUND
  je .round
  cmp eax, CMD_LINE
  je .line
  cmp eax, CMD_IMAGE
  je .picture
  cmp eax, CMD_TEXT
  je .text
  cmp eax, CMD_CLIP_PUSH
  je .push
  cmp eax, CMD_CLIP_POP
  jne .done
  PUT body, op_Q
  EPILOG
.rect:
  mov edi, [rbx + 4]
  lea rsi, [op_rg]
  call put_rgb
  mov rdi, rbx
  call draw_box
  PUT body, op_ref
  EPILOG
.push:
  PUT body, op_q
  mov rdi, rbx
  call draw_box
  PUT body, op_clip
  EPILOG
.ellipse:
  mov rdi, rbx
  call draw_ellipse
  EPILOG
.round:
  mov rdi, rbx
  call draw_round
  EPILOG
.line:
  mov rdi, rbx
  call draw_segment
  EPILOG
.picture:
  mov rdi, rbx
  call draw_picture
  EPILOG
.text:
  mov rdi, rbx
  call draw_words
.done:
  EPILOG
ENDPROC draw_record

; pdf_draw(rdi=records, rsi=u32 end record of each page, rdx=pages,
;          rcx={file, length}[4] faces, r8d=width << 16 | height in points)
;     -> rax=document or 0, rdx=its length
PROC pdf_draw, 32
  mov r12, rdi
  mov r13, rsi
  mov r14, rdx
  test r14, r14
  jz .fail_early
  cmp r14, PAGE_MAX
  ja .fail_early
  mov eax, r8d
  shr eax, 16
  mov [page_w], eax
  movzx eax, r8w
  mov [page_h], eax
  mov dword [image_n], 0
  mov rdi, rcx
  call prepare
  test eax, eax
  jz .fail
  xor r15d, r15d                  ; page
  xor ebx, ebx                    ; record
.page:
  mov rax, [page_start]
  mov rcx, [body + B_LEN]
  mov [rax + r15 * 8], rcx
.record:
  cmp ebx, [r13 + r15 * 4]
  jae .page_done
  mov eax, ebx
  imul rdi, rax, CMD_SIZE
  add rdi, r12
  call draw_record
  inc ebx
  jmp .record
.page_done:
  inc r15
  mov [page_count], r15
  cmp r15, r14
  jb .page
  call finish
  EPILOG
.fail:
  call release
.fail_early:
  xor eax, eax
  xor edx, edx
  EPILOG
ENDPROC pdf_draw

PROC plugin_free
  call heap_free
  EPILOG
ENDPROC plugin_free
