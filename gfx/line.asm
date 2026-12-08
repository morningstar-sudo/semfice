; Thick anti-aliased line with round ends: a pixel's coverage comes from the
; distance between its centre and the segment.
%include "inc/abi.inc"
%include "inc/gfx.inc"
extern gfx_fill

section .rodata
d_half: dq 0.5
d_one:  dq 1.0
d_255:  dq 255.0

section .text

%define L_SURF   LOC
%define L_X0     LOC + 8          ; box of pixels to visit
%define L_Y0     LOC + 12
%define L_X1     LOC + 16
%define L_Y1     LOC + 20
%define L_COLOUR LOC + 24
%define L_ALPHA  LOC + 28
%define L_AX     LOC + 32         ; doubles: start, direction, length², reach
%define L_AY     LOC + 40
%define L_DX     LOC + 48
%define L_DY     LOC + 56
%define L_LEN2   LOC + 64
%define L_REACH  LOC + 72         ; half width + 0.5

; gfx_line(rdi=surface, rsi={x0, y0, x1, y1}, edx=colour,
;          rcx=clip {x0, y0, x1, y1}, r8d=width in pixels)
PROC gfx_line, 96
  mov [L_SURF], rdi
  mov [L_COLOUR], edx
  mov eax, edx
  shr eax, 24
  mov [L_ALPHA], eax
  mov r9d, r8d
  test r9d, r9d
  jg .wide
  mov r9d, 1
.wide:
  cvtsi2sd xmm0, r9d
  mulsd xmm0, [d_half]
  addsd xmm0, [d_half]
  movsd [L_REACH], xmm0
  cvtsi2sd xmm0, dword [rsi]
  movsd [L_AX], xmm0
  cvtsi2sd xmm1, dword [rsi + 8]
  subsd xmm1, xmm0
  movsd [L_DX], xmm1
  cvtsi2sd xmm2, dword [rsi + 4]
  movsd [L_AY], xmm2
  cvtsi2sd xmm3, dword [rsi + 12]
  subsd xmm3, xmm2
  movsd [L_DY], xmm3
  mulsd xmm1, xmm1
  mulsd xmm3, xmm3
  addsd xmm1, xmm3
  movsd [L_LEN2], xmm1
  ; box: the segment grown by the width, cut to the clip
  mov eax, [rsi]
  mov edx, [rsi + 8]
  mov edi, eax
  cmp eax, edx
  cmovg eax, edx
  cmovl edi, edx
  sub eax, r9d
  add edi, r9d
  cmp eax, [rcx]
  cmovl eax, [rcx]
  cmp edi, [rcx + 8]
  cmovg edi, [rcx + 8]
  mov [L_X0], eax
  mov [L_X1], edi
  mov eax, [rsi + 4]
  mov edx, [rsi + 12]
  mov edi, eax
  cmp eax, edx
  cmovg eax, edx
  cmovl edi, edx
  sub eax, r9d
  add edi, r9d
  cmp eax, [rcx + 4]
  cmovl eax, [rcx + 4]
  cmp edi, [rcx + 12]
  cmovg edi, [rcx + 12]
  mov [L_Y0], eax
  mov [L_Y1], edi

  mov r13d, [L_Y0]
.row:
  cmp r13d, [L_Y1]
  jge .done
  mov r12d, [L_X0]
.pixel:
  cmp r12d, [L_X1]
  jge .next_row
  cvtsi2sd xmm0, r12d
  addsd xmm0, [d_half]
  subsd xmm0, [L_AX]              ; px
  cvtsi2sd xmm1, r13d
  addsd xmm1, [d_half]
  subsd xmm1, [L_AY]              ; py
  xorpd xmm2, xmm2                ; t
  movsd xmm3, [L_LEN2]
  comisd xmm3, xmm2
  jbe .distance                   ; a point
  movsd xmm2, xmm0
  mulsd xmm2, [L_DX]
  movsd xmm4, xmm1
  mulsd xmm4, [L_DY]
  addsd xmm2, xmm4
  divsd xmm2, xmm3
  xorpd xmm4, xmm4
  maxsd xmm2, xmm4
  minsd xmm2, [d_one]
.distance:
  movsd xmm4, xmm2
  mulsd xmm4, [L_DX]
  subsd xmm0, xmm4
  mulsd xmm2, [L_DY]
  subsd xmm1, xmm2
  mulsd xmm0, xmm0
  mulsd xmm1, xmm1
  addsd xmm0, xmm1
  sqrtsd xmm0, xmm0
  movsd xmm1, [L_REACH]
  subsd xmm1, xmm0                ; coverage
  xorpd xmm0, xmm0
  comisd xmm1, xmm0
  jbe .skip
  minsd xmm1, [d_one]
  cvtsi2sd xmm0, dword [L_ALPHA]
  mulsd xmm1, xmm0
  cvtsd2si eax, xmm1
  test eax, eax
  jle .skip
  shl eax, 24
  mov r9d, [L_COLOUR]
  and r9d, 0x00FFFFFF
  or r9d, eax
  mov rdi, [L_SURF]
  mov esi, r12d
  mov edx, r13d
  lea ecx, [r12 + 1]
  lea r8d, [r13 + 1]
  call gfx_fill
.skip:
  inc r12d
  jmp .pixel
.next_row:
  inc r13d
  jmp .row
.done:
  EPILOG
ENDPROC gfx_line
