; PDF export plugin: A4 pages, the TrueType font embedded as a CID font with
; a ToUnicode map so text can be selected and searched. No subsetting or
; compression yet.
;
; sf_abi() -> 1
; sf_pdf_export(rdi=UTF-8 text, rsi=length, rdx=font file, rcx=font length)
;     -> rax=document or 0, rdx=its length
; sf_free(rdi)   releases the document
%include "inc/abi.inc"
%include "inc/font.inc"
extern heap_alloc
extern heap_free
extern heap_realloc
extern utf8_next
extern font_open
extern font_glyph_index
extern font_advance
extern fmt_dec

%define PAGE_W     595
%define PAGE_H     842
%define MARGIN     72
%define SIZE_PT    11
%define LEADING    15
%define ROWS       ((PAGE_H - MARGIN * 2) / LEADING)
%define FIRST_Y    (PAGE_H - MARGIN - SIZE_PT)
%define LINE_MAX   512
%define PAGE_MAX   20000
%define FIXED      8              ; objects before the first page (0..7)

; growable buffer
%define B_PTR  0
%define B_LEN  8
%define B_CAP  16
%define B_SIZE 24

section .rodata
hexdigits:  db "0123456789ABCDEF"
t_header:   db "%PDF-1.7", 10, "%", 0xE2, 0xE3, 0xCF, 0xD3, 10, 0
t_obj:      db " 0 obj", 10, 0
t_endobj:   db 10, "endobj", 10, 0
t_catalog:  db "<< /Type /Catalog /Pages 2 0 R >>", 0
t_pages_a:  db "<< /Type /Pages /Count ", 0
t_pages_b:  db " /Kids [", 0
t_ref:      db " 0 R ", 0
t_pages_c:  db "] >>", 0
t_type0:    db "<< /Type /Font /Subtype /Type0 /BaseFont /NotoSans /Encoding /Identity-H"
            db " /DescendantFonts [4 0 R] /ToUnicode 7 0 R >>", 0
t_cid_a:    db "<< /Type /Font /Subtype /CIDFontType2 /BaseFont /NotoSans /CIDSystemInfo"
            db " << /Registry (Adobe) /Ordering (Identity) /Supplement 0 >>"
            db " /FontDescriptor 5 0 R /CIDToGIDMap /Identity /W [", 0
t_open:     db " [", 0
t_close:    db "]", 0
t_cid_b:    db " ] >>", 0
t_desc_a:   db "<< /Type /FontDescriptor /FontName /NotoSans /Flags 4"
            db " /FontBBox [-600 -300 1500 1100] /ItalicAngle 0 /CapHeight 714 /StemV 80"
            db " /Ascent ", 0
t_desc_b:   db " /Descent -", 0
t_desc_c:   db " /FontFile2 6 0 R >>", 0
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
t_page_a:   db "<< /Type /Page /Parent 2 0 R /MediaBox [0 0 595 842]"
            db " /Resources << /Font << /F1 3 0 R >> >> /Contents ", 0
t_page_b:   db " 0 R >>", 0
t_bt:       db "BT /F1 11 Tf 72 ", 0
t_td:       db " Td <", 0
t_tj:       db "> Tj ET", 10, 0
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
t_nl:       db 10, 0

section .bss
alignb 8
out:        resb B_SIZE           ; the document
body:       resb B_SIZE           ; content streams of all pages
cmap:       resb B_SIZE
failed:     resd 1
font:       resq 1
used:       resq 1                ; u32[65536]: code point + 1 per glyph
offsets:    resq 1                ; u64 per object
page_start: resq 1                ; u64[PAGE_MAX + 1] into body
page_count: resq 1
row:        resq 1
line_len:   resd 1
line_width: resd 1
max_width:  resd 1
last_space: resd 1                ; glyphs up to and including the last space
number:     resb 32
line_gid:   resw LINE_MAX
line_adv:   resd LINE_MAX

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

; to_milli(eax=font units) -> eax=units of 1/1000 em
LEAF to_milli
  mov rcx, [font]
  imul eax, eax, 1000
  cdq
  idiv dword [rcx + F_UPEM]
  ret

; flush_line(edi=glyphs to write): emit them and keep the rest
PROC flush_line
  mov r12d, edi
  cmp qword [row], ROWS
  jb .room
  mov rax, [page_count]
  cmp rax, PAGE_MAX
  jae .too_long
  mov rcx, [page_start]
  mov rdx, [body + B_LEN]
  mov [rcx + rax * 8], rdx
  inc qword [page_count]
  mov qword [row], 0
.room:
  test r12d, r12d
  jz .advance                     ; blank line
  PUT body, t_bt
  mov rax, [row]
  imul rax, rax, -LEADING
  add rax, FIRST_Y
  NUM body, rax
  PUT body, t_td
  xor r13d, r13d
.glyph:
  lea rax, [line_gid]
  movzx esi, word [rax + r13 * 2]
  lea rdi, [body]
  call puthex
  inc r13d
  cmp r13d, r12d
  jb .glyph
  PUT body, t_tj
.advance:
  inc qword [row]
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

; add_char(edi=code point): into the current line, wrapping when full
PROC add_char
  mov r12d, edi
  mov rdi, [font]
  mov esi, r12d
  call font_glyph_index
  mov r13d, eax                   ; glyph
  and r13d, 0xFFFF
  mov rdi, [font]
  mov esi, r13d
  call font_advance
  mov r14d, eax                   ; advance
  test r13d, r13d
  jz .fit
  mov rax, [used]
  lea ecx, [r12 + 1]
  mov [rax + r13 * 4], ecx
.fit:
  cmp dword [line_len], 0
  je .append
  cmp dword [line_len], LINE_MAX
  jae .wrap
  mov eax, [line_width]
  add eax, r14d
  cmp eax, [max_width]
  jle .append
.wrap:
  mov edi, [last_space]
  test edi, edi
  jnz .break
  mov edi, [line_len]
.break:
  call flush_line
  jmp .fit
.append:
  mov eax, [line_len]
  lea rcx, [line_gid]
  mov [rcx + rax * 2], r13w
  lea rcx, [line_adv]
  mov [rcx + rax * 4], r14d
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
PROC lay_out
  mov r12, rdi
  lea r13, [rdi + rsi]
.next:
  cmp r12, r13
  jae .end
  mov rdi, r12
  mov rsi, r13
  call utf8_next
  add r12, rdx
  cmp eax, 10
  je .newline
  cmp eax, 9
  je .tab
  cmp eax, 32
  jb .next                        ; other control characters
  cmp eax, -1
  jne .char
  mov eax, 0xFFFD
.char:
  mov edi, eax
  call add_char
  jmp .next
.tab:
  mov r14d, 4
.space:
  mov edi, ' '
  call add_char
  dec r14d
  jnz .space
  jmp .next
.newline:
  mov edi, [line_len]
  call flush_line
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

; write_cmap(): ToUnicode text into the cmap buffer
PROC write_cmap
  PUT cmap, t_cmap_a
  xor r12d, r12d                  ; next glyph to look at
.group:
  ; count up to 100 used glyphs from here
  mov rax, [used]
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
  mov rax, [used]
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

; write_document(rdi=font file, rsi=font length)
PROC write_document, 16
  mov [LOC], rdi
  mov [LOC + 8], rsi
  mov r15, [page_count]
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
  lea rax, [r12 * 2 + FIXED]
  NUM out, rax
  PUT out, t_ref
  inc r12
  cmp r12, r15
  jb .kid
  PUT out, t_pages_c
  END_OBJECT

  OBJECT 3
  PUT out, t_type0
  END_OBJECT

  OBJECT 4
  PUT out, t_cid_a
  xor r12d, r12d
.width:
  mov rax, [used]
  cmp dword [rax + r12 * 4], 0
  je .width_next
  PUT out, t_space
  NUM out, r12
  PUT out, t_open
  mov rdi, [font]
  mov esi, r12d
  call font_advance
  call to_milli
  mov eax, eax
  NUM out, rax
  PUT out, t_close
.width_next:
  inc r12d
  cmp r12d, 65536
  jb .width
  PUT out, t_cid_b
  END_OBJECT

  OBJECT 5
  PUT out, t_desc_a
  mov rax, [font]
  mov eax, [rax + F_ASCENT]
  call to_milli
  mov eax, eax
  NUM out, rax
  PUT out, t_desc_b
  mov rax, [font]
  mov eax, [rax + F_DESCENT]
  neg eax
  call to_milli
  mov eax, eax
  NUM out, rax
  PUT out, t_desc_c
  END_OBJECT

  OBJECT 6
  PUT out, t_file_a
  NUM out, [LOC + 8]
  PUT out, t_file_b
  NUM out, [LOC + 8]
  PUT out, t_stream
  lea rdi, [out]
  mov rsi, [LOC]
  mov rdx, [LOC + 8]
  call buf_put
  PUT out, t_endstm
  END_OBJECT

  call write_cmap
  OBJECT 7
  PUT out, t_file_a
  NUM out, [cmap + B_LEN]
  PUT out, t_stream
  lea rdi, [out]
  mov rsi, [cmap + B_PTR]
  mov rdx, [cmap + B_LEN]
  call buf_put
  PUT out, t_endstm
  END_OBJECT

  xor r12d, r12d                  ; page
.page:
  lea r13, [r12 * 2 + FIXED]      ; page object, content is the next one
  OBJECT r13d
  PUT out, t_page_a
  lea rax, [r13 + 1]
  NUM out, rax
  PUT out, t_page_b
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

  ; cross reference table
  mov r13, [out + B_LEN]          ; its position
  lea r14, [r15 * 2 + FIXED]      ; number of objects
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

PLUGIN_EXPORT sf_abi, plugin_abi
PLUGIN_EXPORT sf_pdf_export, pdf_export
PLUGIN_EXPORT sf_free, plugin_free

LEAF plugin_abi
  mov eax, 1
  ret

PROC pdf_export
  mov r12, rdi                    ; text
  mov r13, rsi
  mov r14, rdx                    ; font
  mov r15, rcx
  xor eax, eax
  mov [out + B_LEN], rax
  mov [body + B_LEN], rax
  mov [cmap + B_LEN], rax
  mov [failed], eax
  mov [page_count], rax
  mov [line_len], eax
  mov [line_width], eax
  mov [last_space], eax
  mov qword [row], ROWS           ; the first line opens the first page
  mov rdi, r14
  mov rsi, r15
  call font_open
  test rax, rax
  jz .fail
  mov [font], rax
  mov eax, [rax + F_UPEM]
  imul eax, eax, PAGE_W - MARGIN * 2
  xor edx, edx
  mov ecx, SIZE_PT
  div ecx
  mov [max_width], eax

  mov edi, 65536 * 4
  call heap_alloc
  test rax, rax
  jz .free_font
  mov [used], rax
  mov rdi, rax
  mov ecx, 65536
  xor eax, eax
  rep stosd
  mov edi, (PAGE_MAX + 1) * 8
  call heap_alloc
  test rax, rax
  jz .free_used
  mov [page_start], rax
  mov edi, (PAGE_MAX * 2 + FIXED) * 8
  call heap_alloc
  test rax, rax
  jz .free_pages
  mov [offsets], rax

  mov rdi, r12
  mov rsi, r13
  call lay_out
  cmp dword [failed], 0
  jne .free_all
  mov rdi, r14
  mov rsi, r15
  call write_document
.free_all:
  mov rdi, [offsets]
  call heap_free
.free_pages:
  mov rdi, [page_start]
  call heap_free
.free_used:
  mov rdi, [used]
  call heap_free
.free_font:
  mov rdi, [font]
  call heap_free
  cmp dword [failed], 0
  jne .fail
  mov rax, [out + B_PTR]
  mov rdx, [out + B_LEN]
  test rdx, rdx
  jz .fail
  mov qword [out + B_PTR], 0      ; handed to the caller
  mov qword [out + B_CAP], 0
  EPILOG
.fail:
  xor eax, eax
  xor edx, edx
  EPILOG
ENDPROC pdf_export

PROC plugin_free
  call heap_free
  EPILOG
ENDPROC plugin_free
