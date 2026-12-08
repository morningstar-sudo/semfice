; Text drawing with a glyph cache. One UI font for now.
%include "inc/abi.inc"
%include "inc/gfx.inc"
%include "inc/font.inc"
extern heap_free
extern utf8_next
extern font_open
extern font_glyph_index
extern font_advance
extern font_render

%define SLOTS     2048            ; power of two
%define MAX_USED  1536

section .bss
alignb 16
g_font:  resq 1
used:    resd 1
cache:   resq SLOTS * 2           ; key (glyph << 16 | size) + 1, bitmap

section .text

PROC cache_flush
  xor ebx, ebx
  lea r12, [cache]
.slot:
  mov rdi, [r12 + 8]
  call heap_free
  mov qword [r12], 0
  mov qword [r12 + 8], 0
  add r12, 16
  inc ebx
  cmp ebx, SLOTS
  jb .slot
  mov dword [used], 0
  EPILOG
ENDPROC cache_flush

; text_set_font(rdi=file data or 0, rsi=length) -> eax=1 if usable
PROC text_set_font
  mov r12, rdi
  mov r13, rsi
  call cache_flush
  mov rdi, [g_font]
  call heap_free
  mov qword [g_font], 0
  xor eax, eax
  test r12, r12
  jz .done
  mov rdi, r12
  mov rsi, r13
  call font_open
  mov [g_font], rax
  test rax, rax
  setnz al
  movzx eax, al
.done:
  EPILOG
ENDPROC text_set_font

; glyph_bitmap(edi=glyph, esi=size) -> rax=cached bitmap or 0
PROC glyph_bitmap
  mov r12d, edi
  mov r13d, esi
  mov rbx, rdi
  shl rbx, 16
  or rbx, rsi
  inc rbx                         ; key, never zero
.lookup:
  mov rax, rbx
  mov rcx, 0x9E3779B97F4A7C15
  imul rax, rcx
  shr rax, 53                     ; 11 bits
  lea r14, [cache]
.probe:
  mov rcx, rax
  shl rcx, 4
  cmp [r14 + rcx], rbx
  je .hit
  cmp qword [r14 + rcx], 0
  je .miss
  inc eax
  and eax, SLOTS - 1
  jmp .probe
.hit:
  mov rax, [r14 + rcx + 8]
  EPILOG
.miss:
  cmp dword [used], MAX_USED
  jb .render
  call cache_flush
  jmp .lookup
.render:
  lea r15, [r14 + rcx]
  mov rdi, [g_font]
  mov esi, r12d
  mov edx, r13d
  call font_render
  test rax, rax
  jz .done
  mov [r15], rbx
  mov [r15 + 8], rax
  inc dword [used]
.done:
  EPILOG
ENDPROC glyph_bitmap

; advance_px(edi=glyph, esi=size) -> eax=rounded advance in pixels
PROC advance_px
  mov r12d, esi
  mov esi, edi
  mov rdi, [g_font]
  call font_advance
  imul eax, r12d
  mov rcx, [g_font]
  mov ebx, [rcx + F_UPEM]
  mov ecx, ebx
  shr ecx, 1
  add eax, ecx
  xor edx, edx
  div ebx
  EPILOG
ENDPROC advance_px

; blit_mask(rdi=surface, rsi=bitmap, edx=x, ecx=y, r8d=colour, r9=clip x0y0x1y1)
; (x, y) is the top-left corner of the bitmap.
PROC blit_mask, 48
  mov rbx, rdi
  mov r12, rsi
  mov [LOC], edx                  ; x
  mov [LOC + 4], ecx              ; y
  mov eax, r8d
  and eax, 0x00FFFFFF
  mov [LOC + 8], eax              ; rgb
  shr r8d, 24
  mov [LOC + 12], r8d             ; colour alpha
  ; columns [c0, c1) and rows [r0, r1) of the bitmap inside the clip
  mov eax, [r9]
  sub eax, edx
  xor r10d, r10d
  cmp eax, r10d
  cmovl eax, r10d
  mov [LOC + 16], eax             ; c0
  mov eax, [r9 + 8]
  sub eax, edx
  cmp eax, [r12 + GB_W]
  cmovg eax, [r12 + GB_W]
  mov r14d, eax                   ; c1
  mov eax, [r9 + 4]
  sub eax, ecx
  cmp eax, r10d
  cmovl eax, r10d
  mov r13d, eax                   ; row
  mov eax, [r9 + 12]
  sub eax, ecx
  cmp eax, [r12 + GB_H]
  cmovg eax, [r12 + GB_H]
  mov r15d, eax                   ; r1
  pxor xmm7, xmm7
  movd xmm1, [LOC + 8]
  punpcklbw xmm1, xmm7            ; source channels
  mov eax, 128
  movd xmm4, eax
  pshuflw xmm4, xmm4, 0
.row:
  cmp r13d, r15d
  jge .done
  mov eax, [r12 + GB_W]
  imul eax, r13d
  cdqe
  lea rsi, [r12 + rax + GB_PIXELS]
  mov eax, [LOC + 4]
  add eax, r13d
  imul eax, [rbx + SF_STRIDE]
  add eax, [LOC]
  movsxd rax, eax
  mov rdi, [rbx + SF_PIXELS]
  lea rdi, [rdi + rax * 4]        ; pixel of column 0
  mov ecx, [LOC + 16]
.pixel:
  cmp ecx, r14d
  jge .next_row
  movzx eax, byte [rsi + rcx]
  imul eax, [LOC + 12]
  add eax, 128
  mov edx, eax
  shr edx, 8
  add eax, edx
  shr eax, 8                      ; alpha = coverage * colour alpha
  jz .skip
  movd xmm2, eax
  pshuflw xmm2, xmm2, 0
  mov edx, 255
  sub edx, eax
  movd xmm3, edx
  pshuflw xmm3, xmm3, 0
  movd xmm0, [rdi + rcx * 4]
  punpcklbw xmm0, xmm7
  pmullw xmm0, xmm3
  pmullw xmm2, xmm1
  paddw xmm0, xmm2
  paddw xmm0, xmm4
  movdqa xmm5, xmm0
  psrlw xmm5, 8
  paddw xmm0, xmm5
  psrlw xmm0, 8
  packuswb xmm0, xmm7
  movd eax, xmm0
  and eax, 0x00FFFFFF
  mov [rdi + rcx * 4], eax
.skip:
  inc ecx
  jmp .pixel
.next_row:
  inc r13d
  jmp .row
.done:
  EPILOG
ENDPROC blit_mask

; text_walk(rdi=utf8, rsi=length, edx=size, rcx=draw state or 0) -> eax=width
; draw state: surface*, clip x0 y0 x1 y1, pen x, baseline y, colour
%define D_SURF   0
%define D_CLIP   8
%define D_X      24
%define D_Y      28
%define D_COLOUR 32
PROC text_walk, 48
  mov r12, rdi                    ; cursor
  lea r13, [rdi + rsi]            ; end
  mov [LOC], edx                  ; size
  mov r14, rcx                    ; state
  xor r15d, r15d                  ; width
  cmp qword [g_font], 0
  je .done
.next:
  cmp r12, r13
  jae .done
  mov rdi, r12
  mov rsi, r13
  call utf8_next
  add r12, rdx
  cmp eax, -1
  jne .have_cp
  mov eax, 0xFFFD
.have_cp:
  mov rdi, [g_font]
  mov esi, eax
  call font_glyph_index
  mov ebx, eax                    ; glyph
  test r14, r14
  jz .advance
  mov edi, ebx
  mov esi, [LOC]
  call glyph_bitmap
  test rax, rax
  jz .advance
  mov edx, [r14 + D_X]
  add edx, r15d
  add edx, [rax + GB_LEFT]
  mov ecx, [r14 + D_Y]
  sub ecx, [rax + GB_TOP]
  mov rsi, rax
  mov rdi, [r14 + D_SURF]
  mov r8d, [r14 + D_COLOUR]
  lea r9, [r14 + D_CLIP]
  call blit_mask
.advance:
  mov edi, ebx
  mov esi, [LOC]
  call advance_px
  add r15d, eax
  jmp .next
.done:
  mov eax, r15d
  EPILOG
ENDPROC text_walk

; text_measure(rdi=utf8, rsi=length, edx=size) -> eax=width in pixels
PROC text_measure
  xor ecx, ecx
  call text_walk
  EPILOG
ENDPROC text_measure

EXPORT of_text_set_font, text_set_font
EXPORT of_text_measure, text_measure
