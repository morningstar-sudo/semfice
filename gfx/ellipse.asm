; Filled ellipse inscribed in a rectangle, anti-aliased along each scanline.
%include "inc/abi.inc"
%include "inc/gfx.inc"
extern gfx_fill

section .rodata
f_half: dd 0.5
f_one:  dd 1.0
f_255:  dd 255.0

section .text

; frame
%define E_SURF   LOC
%define E_CLIP   LOC + 8          ; x0 y0 x1 y1 (copied)
%define E_COLOUR LOC + 24
%define E_CX     LOC + 28
%define E_CY     LOC + 32
%define E_RX     LOC + 36
%define E_RY     LOC + 40
%define E_ROW    LOC + 44
%define E_END    LOC + 48
%define E_LEFT   LOC + 52
%define E_RIGHT  LOC + 56
%define E_L      LOC + 60
%define E_R      LOC + 64

; span(edi=x0, esi=x1, edx=alpha 0..255): part of the current row, clipped
PROC span
  ; the caller's frame is reached through r15
  mov ecx, [r15 + OUTGOING + 8]   ; clip x0
  cmp edi, ecx
  cmovl edi, ecx
  mov ecx, [r15 + OUTGOING + 16]  ; clip x1
  cmp esi, ecx
  cmovg esi, ecx
  cmp edi, esi
  jge .done
  test edx, edx
  jle .done
  mov eax, [r15 + OUTGOING + 24]  ; colour
  mov ecx, eax
  shr ecx, 24
  imul ecx, edx
  mov edx, 0
  add ecx, 127
  mov eax, ecx
  mov ecx, 255
  div ecx                         ; alpha scaled by coverage
  shl eax, 24
  mov r9d, [r15 + OUTGOING + 24]
  and r9d, 0x00FFFFFF
  or r9d, eax
  mov ecx, esi                    ; x1
  mov esi, edi                    ; x0
  mov rdi, [r15 + OUTGOING]
  mov edx, [r15 + OUTGOING + 44]  ; row
  lea r8d, [rdx + 1]
  call gfx_fill
.done:
  EPILOG
ENDPROC span

; gfx_ellipse(rdi=surface, rsi={x,y,w,h}, edx=colour, rcx={x0,y0,x1,y1} clip)
PROC gfx_ellipse, 80
  mov [E_SURF], rdi
  mov [E_COLOUR], edx
  mov rax, [rcx]
  mov [E_CLIP], rax
  mov rax, [rcx + 8]
  mov [E_CLIP + 8], rax
  mov eax, [rsi + 8]              ; w
  mov ecx, [rsi + 12]             ; h
  test eax, eax
  jle .done
  test ecx, ecx
  jle .done
  cmp eax, 100000
  jg .done
  cmp ecx, 100000
  jg .done
  cvtsi2ss xmm0, eax
  mulss xmm0, [f_half]
  movss [E_RX], xmm0
  cvtsi2ss xmm1, dword [rsi]
  addss xmm1, xmm0
  movss [E_CX], xmm1
  cvtsi2ss xmm0, ecx
  mulss xmm0, [f_half]
  movss [E_RY], xmm0
  cvtsi2ss xmm1, dword [rsi + 4]
  addss xmm1, xmm0
  movss [E_CY], xmm1
  mov eax, [rsi + 4]
  cmp eax, [E_CLIP + 4]
  cmovl eax, [E_CLIP + 4]
  mov [E_ROW], eax
  mov eax, [rsi + 4]
  add eax, [rsi + 12]
  cmp eax, [E_CLIP + 12]
  cmovg eax, [E_CLIP + 12]
  mov [E_END], eax
  mov r15, rsp                    ; span() reads this frame
.row:
  mov eax, [E_ROW]
  cmp eax, [E_END]
  jge .done
  cvtsi2ss xmm0, eax
  addss xmm0, [f_half]
  subss xmm0, [E_CY]
  divss xmm0, [E_RY]
  mulss xmm0, xmm0
  movss xmm1, [f_one]
  subss xmm1, xmm0
  xorps xmm2, xmm2
  comiss xmm1, xmm2
  jbe .next
  sqrtss xmm1, xmm1
  mulss xmm1, [E_RX]              ; half width on this row
  movss xmm0, [E_CX]
  subss xmm0, xmm1
  movss [E_LEFT], xmm0
  movss xmm2, [E_CX]
  addss xmm2, xmm1
  movss [E_RIGHT], xmm2
  ; l = ceil(left), r = floor(right)
  cvttss2si eax, xmm0
  cvtsi2ss xmm1, eax
  comiss xmm0, xmm1
  jbe .ceiled
  inc eax
.ceiled:
  mov [E_L], eax
  cvttss2si eax, xmm2
  cvtsi2ss xmm1, eax
  comiss xmm1, xmm2
  jbe .floored
  dec eax
.floored:
  mov [E_R], eax
  mov ecx, [E_L]
  cmp eax, ecx
  jl .narrow
  mov edi, ecx
  mov esi, eax
  mov edx, 255
  call span
  ; partial pixel on the left: coverage ceil(left) - left
  cvtsi2ss xmm0, dword [E_L]
  subss xmm0, [E_LEFT]
  mulss xmm0, [f_255]
  cvtss2si edx, xmm0
  mov esi, [E_L]
  lea edi, [rsi - 1]
  call span
  movss xmm0, [E_RIGHT]
  cvtsi2ss xmm1, dword [E_R]
  subss xmm0, xmm1
  mulss xmm0, [f_255]
  cvtss2si edx, xmm0
  mov edi, [E_R]
  lea esi, [rdi + 1]
  call span
  jmp .next
.narrow:                          ; the whole row lies inside one pixel
  movss xmm0, [E_RIGHT]
  subss xmm0, [E_LEFT]
  mulss xmm0, [f_255]
  cvtss2si edx, xmm0
  mov edi, [E_R]
  lea esi, [rdi + 1]
  call span
.next:
  inc dword [E_ROW]
  jmp .row
.done:
  EPILOG
ENDPROC gfx_ellipse
