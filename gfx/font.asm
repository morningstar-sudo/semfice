; TrueType and OpenType/CFF reader: table directory, metrics, character map, glyph data.
; Every offset is checked against the file, so a damaged font fails cleanly.
%include "inc/abi.inc"
%include "inc/font.inc"
extern heap_alloc
extern heap_free
extern cff_open

%define TAG(a,b,c,d) ((a) | ((b) << 8) | ((c) << 16) | ((d) << 24))

section .text

; find_table(rdi=font, esi=tag) -> rax=table pointer or 0, edx=length
LEAF find_table
  mov r8, [rdi + F_DATA]
  movzx ecx, word [r8 + 4]
  rol cx, 8                       ; number of tables
  mov eax, ecx
  shl eax, 4
  add eax, 12
  cmp rax, [rdi + F_LEN]
  ja .none
  lea r9, [r8 + 12]
.next:
  test ecx, ecx
  jz .none
  cmp [r9], esi
  je .found
  add r9, 16
  dec ecx
  jmp .next
.found:
  mov eax, [r9 + 8]
  bswap eax                       ; offset
  mov edx, [r9 + 12]
  bswap edx                       ; length
  lea r10, [rax + rdx]
  cmp r10, [rdi + F_LEN]
  ja .none
  add rax, r8
  ret
.none:
  xor eax, eax
  xor edx, edx
  ret

%macro TABLE 5                    ; four tag chars, minimum length
  mov rdi, rbx
  mov esi, TAG(%1,%2,%3,%4)
  call find_table
  test rax, rax
  jz .fail
  cmp edx, %5
  jb .fail
%endmacro

; font_open(rdi=file data, rsi=length) -> rax=font or 0 (data is borrowed)
PROC font_open
  mov r12, rdi
  mov r13, rsi
  cmp rsi, 12
  jb .bad
  mov eax, [rdi]
  cmp eax, 0x00000100             ; version 1.0
  je .ok_magic
  cmp eax, TAG('t','r','u','e')
  je .ok_magic
  cmp eax, TAG('O','T','T','O')
  jne .bad
.ok_magic:
  mov edi, F_SIZE
  call heap_alloc
  test rax, rax
  jz .bad
  mov rbx, rax
  mov rdi, rax
  mov ecx, F_SIZE / 8
  xor eax, eax
  rep stosq
  mov [rbx + F_DATA], r12
  mov [rbx + F_LEN], r13

  TABLE 'h','e','a','d', 54
  movzx ecx, word [rax + 18]
  rol cx, 8
  test ecx, ecx
  jz .fail
  mov [rbx + F_UPEM], ecx
  movzx ecx, word [rax + 50]
  rol cx, 8
  mov [rbx + F_LOCAFMT], ecx

  TABLE 'm','a','x','p', 6
  movzx ecx, word [rax + 4]
  rol cx, 8
  test ecx, ecx
  jz .fail
  mov [rbx + F_NGLYPHS], ecx

  TABLE 'h','h','e','a', 36
  movzx ecx, word [rax + 4]
  rol cx, 8
  movsx ecx, cx
  mov [rbx + F_ASCENT], ecx
  movzx ecx, word [rax + 6]
  rol cx, 8
  movsx ecx, cx
  mov [rbx + F_DESCENT], ecx
  movzx ecx, word [rax + 8]
  rol cx, 8
  movsx ecx, cx
  mov [rbx + F_LINEGAP], ecx
  movzx ecx, word [rax + 34]
  rol cx, 8
  test ecx, ecx
  jz .fail
  mov [rbx + F_NHMETRICS], ecx

  TABLE 'h','m','t','x', 4
  mov ecx, [rbx + F_NHMETRICS]
  shl ecx, 2
  cmp edx, ecx
  jb .fail
  mov [rbx + F_HMTX], rax

  cmp dword [r12], TAG('O','T','T','O')
  jne .truetype
  TABLE 'C','F','F',' ', 4
  mov rdi, rbx
  mov rsi, rax
  call cff_open
  test eax, eax
  jz .fail
  jmp .outlines_done
.truetype:
  TABLE 'l','o','c','a', 4
  mov ecx, [rbx + F_NGLYPHS]
  inc ecx
  shl ecx, 1
  cmp dword [rbx + F_LOCAFMT], 0
  je .loca_size
  shl ecx, 1
.loca_size:
  cmp edx, ecx
  jb .fail
  mov [rbx + F_LOCA], rax

  TABLE 'g','l','y','f', 0
  mov [rbx + F_GLYF], rax
  mov [rbx + F_GLYFLEN], edx
.outlines_done:

  TABLE 'c','m','a','p', 4
  mov r12, rax                    ; table
  mov r13d, edx                   ; length
  movzx r14d, word [rax + 2]
  rol r14w, 8                     ; subtables
  lea r15, [rax + 4]
.sub:
  test r14d, r14d
  jz .subs_done
  mov rax, r15
  sub rax, r12
  add rax, 8
  cmp rax, r13
  ja .subs_done
  mov eax, [r15 + 4]
  bswap eax
  mov ecx, eax
  add rcx, 16
  cmp rcx, r13
  ja .skip
  lea rdx, [r12 + rax]
  movzx ecx, word [rdx]
  rol cx, 8                       ; format
  cmp ecx, 12
  je .take
  cmp ecx, 4
  jne .skip
  cmp dword [rbx + F_CMAPFMT], 12
  je .skip
.take:
  mov [rbx + F_CMAP], rdx
  mov [rbx + F_CMAPFMT], ecx
  mov ecx, r13d
  sub ecx, eax
  mov [rbx + F_CMAPLEN], ecx
.skip:
  add r15, 8
  dec r14d
  jmp .sub
.subs_done:
  cmp qword [rbx + F_CMAP], 0
  je .fail
  mov rax, rbx
  EPILOG
.fail:
  mov rdi, rbx
  call heap_free
.bad:
  xor eax, eax
  EPILOG
ENDPROC font_open

; font_glyph_index(rdi=font, esi=codepoint) -> eax=glyph id (0 = missing)
PROC font_glyph_index
  mov r8, [rdi + F_CMAP]
  mov r9d, [rdi + F_CMAPLEN]
  cmp dword [rdi + F_CMAPFMT], 12
  je .f12

  cmp esi, 0xFFFF
  ja .none
  movzx ecx, word [r8 + 6]
  rol cx, 8                       ; segCountX2
  lea eax, [rcx * 4 + 16]
  cmp eax, r9d
  ja .none
  xor edx, edx                    ; byte offset of the segment
.seg:
  cmp edx, ecx
  jae .none
  movzx eax, word [r8 + 14 + rdx]
  rol ax, 8                       ; endCode
  cmp esi, eax
  jbe .seg_found
  add edx, 2
  jmp .seg
.seg_found:
  lea r10, [r8 + rcx + 16]        ; startCode[]
  movzx eax, word [r10 + rdx]
  rol ax, 8
  cmp esi, eax
  jb .none
  mov r11d, esi
  sub r11d, eax                   ; code - start
  add r10, rcx                    ; idDelta[]
  movzx eax, word [r10 + rdx]
  rol ax, 8
  mov ebx, eax                    ; delta
  add r10, rcx                    ; idRangeOffset[]
  movzx eax, word [r10 + rdx]
  rol ax, 8
  test eax, eax
  jz .delta
  add r10, rdx
  add r10, rax
  lea r10, [r10 + r11 * 2]
  lea rax, [r10 + 2]
  sub rax, r8
  cmp rax, r9
  ja .none
  movzx eax, word [r10]
  rol ax, 8
  test eax, eax
  jz .none
  add eax, ebx
  jmp .wrap
.delta:
  lea eax, [rsi + rbx]
.wrap:
  and eax, 0xFFFF
  jmp .check

.f12:
  mov ecx, [r8 + 12]
  bswap ecx                       ; number of groups
  mov eax, r9d
  sub eax, 16
  xor edx, edx
  mov ebx, 12
  div ebx
  cmp ecx, eax
  cmova ecx, eax
  lea r10, [r8 + 16]
.group:
  test ecx, ecx
  jz .none
  mov eax, [r10]
  bswap eax
  cmp esi, eax
  jb .none                        ; groups are sorted
  mov edx, [r10 + 4]
  bswap edx
  cmp esi, edx
  jbe .in_group
  add r10, 12
  dec ecx
  jmp .group
.in_group:
  sub esi, eax
  mov eax, [r10 + 8]
  bswap eax
  add eax, esi
.check:
  cmp eax, [rdi + F_NGLYPHS]
  jae .none
  EPILOG
.none:
  xor eax, eax
  EPILOG
ENDPROC font_glyph_index

; font_advance(rdi=font, esi=glyph) -> eax=advance in font units
LEAF font_advance
  mov eax, [rdi + F_NHMETRICS]
  dec eax
  cmp esi, eax
  cmovb eax, esi
  mov rcx, [rdi + F_HMTX]
  movzx eax, word [rcx + rax * 4]
  rol ax, 8
  ret

; font_glyph_data(rdi=font, esi=glyph) -> rax=glyf record or 0, edx=length
LEAF font_glyph_data
  cmp esi, [rdi + F_NGLYPHS]
  jae .none
  mov r8, [rdi + F_LOCA]
  test r8, r8
  jz .none                        ; CFF outlines
  mov eax, esi
  cmp dword [rdi + F_LOCAFMT], 0
  jne .long
  movzx ecx, word [r8 + rax * 2]
  rol cx, 8
  movzx edx, word [r8 + rax * 2 + 2]
  rol dx, 8
  movzx edx, dx
  shl ecx, 1
  shl edx, 1
  jmp .have
.long:
  mov ecx, [r8 + rax * 4]
  bswap ecx
  mov edx, [r8 + rax * 4 + 4]
  bswap edx
.have:
  cmp edx, [rdi + F_GLYFLEN]
  ja .none
  sub edx, ecx
  jbe .none                       ; empty glyph (space)
  cmp edx, 10
  jb .none
  mov rax, [rdi + F_GLYF]
  add rax, rcx
  ret
.none:
  xor eax, eax
  xor edx, edx
  ret

EXPORT of_font_open, font_open
EXPORT of_font_glyph_index, font_glyph_index
EXPORT of_font_advance, font_advance
