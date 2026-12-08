; Anti-aliased Bezier strokes and rounded rectangles. Coverage is worked out
; once per pixel, so translucent colours do not darken where parts meet.
%include "inc/abi.inc"
%include "inc/gfx.inc"
extern gfx_fill

%define STEPS 48                  ; segments of a flattened curve

section .rodata
p_half:      dq 0.5
p_one:       dq 1.0
p_sixteenth: dq 0.0625
p_sixteen:   dq 16.0
p_steps:     dq 48.0
p_two:       dq 2.0
p_three:     dq 3.0

section .text

; ----------------------------------------------------------------- flatten
; bezier_flatten(rdi=control points as int x, y pairs, esi=3 or 4,
;                rdx=out: (STEPS + 1) int pairs in 1/16 pixel)
PROC bezier_flatten, 32
  xor r8d, r8d                    ; step
.step:
  cvtsi2sd xmm7, r8d
  divsd xmm7, [p_steps]           ; t
  movsd xmm6, [p_one]
  subsd xmm6, xmm7                ; 1 - t
  xor r9d, r9d                    ; 0 x, 1 y
.axis:
  cvtsi2sd xmm0, dword [rdi + r9 * 4]
  cvtsi2sd xmm1, dword [rdi + r9 * 4 + 8]
  cvtsi2sd xmm2, dword [rdi + r9 * 4 + 16]
  cmp esi, 4
  je .cubic
  mulsd xmm0, xmm6                ; (1-t)^2 a + 2 (1-t) t b + t^2 c
  mulsd xmm0, xmm6
  mulsd xmm1, [p_two]
  mulsd xmm1, xmm6
  mulsd xmm1, xmm7
  mulsd xmm2, xmm7
  mulsd xmm2, xmm7
  addsd xmm0, xmm1
  addsd xmm0, xmm2
  jmp .store
.cubic:
  cvtsi2sd xmm3, dword [rdi + r9 * 4 + 24]
  mulsd xmm0, xmm6                ; (1-t)^3 a + 3 (1-t)^2 t b + ...
  mulsd xmm0, xmm6
  mulsd xmm0, xmm6
  mulsd xmm1, [p_three]
  mulsd xmm1, xmm6
  mulsd xmm1, xmm6
  mulsd xmm1, xmm7
  mulsd xmm2, [p_three]
  mulsd xmm2, xmm6
  mulsd xmm2, xmm7
  mulsd xmm2, xmm7
  mulsd xmm3, xmm7
  mulsd xmm3, xmm7
  mulsd xmm3, xmm7
  addsd xmm0, xmm1
  addsd xmm0, xmm2
  addsd xmm0, xmm3
.store:
  mulsd xmm0, [p_sixteen]
  cvtsd2si eax, xmm0
  lea ecx, [r8 * 2 + r9]
  mov [rdx + rcx * 4], eax
  inc r9d
  cmp r9d, 2
  jb .axis
  inc r8d
  cmp r8d, STEPS
  jbe .step
  EPILOG
ENDPROC bezier_flatten

; ------------------------------------------------------------------ stroke
%define K_SURF   LOC
%define K_POINTS LOC + 8
%define K_COLOUR LOC + 16
%define K_ALPHA  LOC + 20
%define K_X0     LOC + 24
%define K_Y0     LOC + 28
%define K_X1     LOC + 32
%define K_Y1     LOC + 36
%define K_REACH  LOC + 40         ; half width + 0.5

; gfx_stroke(rdi=surface, rsi=STEPS + 1 points in 1/16 pixel, edx=colour,
;            rcx=clip {x0, y0, x1, y1}, r8d=width in pixels)
PROC gfx_stroke, 64
  mov [K_SURF], rdi
  mov [K_POINTS], rsi
  mov [K_COLOUR], edx
  shr edx, 24
  mov [K_ALPHA], edx
  mov eax, 1
  cmp r8d, eax
  cmovl r8d, eax
  cvtsi2sd xmm0, r8d
  mulsd xmm0, [p_half]
  addsd xmm0, [p_half]
  movsd [K_REACH], xmm0
  ; the box around the curve, cut to the clip
  mov r9d, 0x7FFFFFFF             ; min x
  mov r10d, 0x7FFFFFFF            ; min y
  mov r11d, 0x80000000            ; max x
  mov r12d, 0x80000000            ; max y
  xor eax, eax
.bounds:
  mov edx, [rsi + rax * 8]
  cmp edx, r9d
  cmovl r9d, edx
  cmp edx, r11d
  cmovg r11d, edx
  mov edx, [rsi + rax * 8 + 4]
  cmp edx, r10d
  cmovl r10d, edx
  cmp edx, r12d
  cmovg r12d, edx
  inc eax
  cmp eax, STEPS
  jbe .bounds
  sar r9d, 4
  sub r9d, r8d
  sar r10d, 4
  sub r10d, r8d
  sar r11d, 4
  lea r11d, [r11 + r8 + 1]
  sar r12d, 4
  lea r12d, [r12 + r8 + 1]
  cmp r9d, [rcx]
  cmovl r9d, [rcx]
  cmp r10d, [rcx + 4]
  cmovl r10d, [rcx + 4]
  cmp r11d, [rcx + 8]
  cmovg r11d, [rcx + 8]
  cmp r12d, [rcx + 12]
  cmovg r12d, [rcx + 12]
  mov [K_X0], r9d
  mov [K_Y0], r10d
  mov [K_X1], r11d
  mov [K_Y1], r12d

  mov r13d, [K_Y0]
.row:
  cmp r13d, [K_Y1]
  jge .done
  mov r12d, [K_X0]
.pixel:
  cmp r12d, [K_X1]
  jge .next_row
  cvtsi2sd xmm8, r12d
  addsd xmm8, [p_half]            ; px
  cvtsi2sd xmm9, r13d
  addsd xmm9, [p_half]            ; py
  mov rax, 0x7FEFFFFFFFFFFFFF
  movq xmm10, rax                 ; nearest distance squared
  mov rsi, [K_POINTS]
  xor ecx, ecx
.segment:
  cvtsi2sd xmm0, dword [rsi + rcx * 8]
  mulsd xmm0, [p_sixteenth]       ; ax
  cvtsi2sd xmm1, dword [rsi + rcx * 8 + 4]
  mulsd xmm1, [p_sixteenth]
  cvtsi2sd xmm2, dword [rsi + rcx * 8 + 8]
  mulsd xmm2, [p_sixteenth]
  cvtsi2sd xmm3, dword [rsi + rcx * 8 + 12]
  mulsd xmm3, [p_sixteenth]
  subsd xmm2, xmm0                ; direction
  subsd xmm3, xmm1
  movsd xmm4, xmm8
  subsd xmm4, xmm0                ; from the start
  movsd xmm5, xmm9
  subsd xmm5, xmm1
  movsd xmm0, xmm2
  mulsd xmm0, xmm2
  movsd xmm1, xmm3
  mulsd xmm1, xmm3
  addsd xmm0, xmm1                ; length squared
  xorpd xmm1, xmm1                ; t
  comisd xmm0, xmm1
  jbe .nearest
  movsd xmm1, xmm4
  mulsd xmm1, xmm2
  movsd xmm6, xmm5
  mulsd xmm6, xmm3
  addsd xmm1, xmm6
  divsd xmm1, xmm0
  xorpd xmm6, xmm6
  maxsd xmm1, xmm6
  minsd xmm1, [p_one]
.nearest:
  mulsd xmm2, xmm1
  subsd xmm4, xmm2
  mulsd xmm3, xmm1
  subsd xmm5, xmm3
  mulsd xmm4, xmm4
  mulsd xmm5, xmm5
  addsd xmm4, xmm5
  minsd xmm10, xmm4
  inc ecx
  cmp ecx, STEPS
  jb .segment
  sqrtsd xmm10, xmm10
  movsd xmm1, [K_REACH]
  subsd xmm1, xmm10               ; coverage
  xorpd xmm0, xmm0
  comisd xmm1, xmm0
  jbe .skip
  minsd xmm1, [p_one]
  cvtsi2sd xmm0, dword [K_ALPHA]
  mulsd xmm1, xmm0
  cvtsd2si eax, xmm1
  test eax, eax
  jle .skip
  shl eax, 24
  mov r9d, [K_COLOUR]
  and r9d, 0x00FFFFFF
  or r9d, eax
  mov rdi, [K_SURF]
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
ENDPROC gfx_stroke

; ------------------------------------------------------- rounded rectangle
%define O_SURF   LOC
%define O_CLIP   LOC + 8
%define O_BOX    LOC + 16         ; x y w h
%define O_RADIUS LOC + 32
%define O_COLOUR LOC + 36
%define O_ALPHA  LOC + 40
%define O_X0     LOC + 44
%define O_Y0     LOC + 48
%define O_X1     LOC + 52
%define O_Y1     LOC + 56

; gfx_round(rdi=surface, rsi={x, y, w, h}, edx=colour,
;           rcx=clip {x0, y0, x1, y1}, r8d=corner radius)
PROC gfx_round, 80
  mov [O_SURF], rdi
  mov [O_CLIP], rcx
  movups xmm0, [rsi]
  movups [O_BOX], xmm0
  mov [O_COLOUR], edx
  shr edx, 24
  mov [O_ALPHA], edx
  mov eax, [O_BOX + 8]            ; at most half of the shorter side
  cmp eax, [O_BOX + 12]
  cmovg eax, [O_BOX + 12]
  sar eax, 1
  cmp r8d, eax
  cmovg r8d, eax
  xor eax, eax
  test r8d, r8d
  cmovs r8d, eax
  mov [O_RADIUS], r8d
  mov eax, [O_BOX]
  cmp eax, [rcx]
  cmovl eax, [rcx]
  mov [O_X0], eax
  mov eax, [O_BOX + 4]
  cmp eax, [rcx + 4]
  cmovl eax, [rcx + 4]
  mov [O_Y0], eax
  mov eax, [O_BOX]
  add eax, [O_BOX + 8]
  cmp eax, [rcx + 8]
  cmovg eax, [rcx + 8]
  mov [O_X1], eax
  mov eax, [O_BOX + 4]
  add eax, [O_BOX + 12]
  cmp eax, [rcx + 12]
  cmovg eax, [rcx + 12]
  mov [O_Y1], eax

  mov r13d, [O_Y0]
.row:
  cmp r13d, [O_Y1]
  jge .done
  mov r12d, [O_X0]
.pixel:
  cmp r12d, [O_X1]
  jge .next_row
  mov ebx, 255                    ; coverage unless in a corner square
  mov eax, r12d                   ; distance into a corner, horizontally
  sub eax, [O_BOX]
  cmp eax, [O_RADIUS]
  jl .left
  mov ecx, [O_BOX + 8]
  sub ecx, eax
  dec ecx
  cmp ecx, [O_RADIUS]
  jge .paint
  mov eax, ecx
.left:
  mov r14d, eax                   ; pixels from the side edge
  mov eax, r13d
  sub eax, [O_BOX + 4]
  cmp eax, [O_RADIUS]
  jl .top
  mov ecx, [O_BOX + 12]
  sub ecx, eax
  dec ecx
  cmp ecx, [O_RADIUS]
  jge .paint
  mov eax, ecx
.top:
  mov r15d, eax                   ; pixels from the top or bottom edge
  cvtsi2sd xmm0, dword [O_RADIUS]
  cvtsi2sd xmm1, r14d
  addsd xmm1, [p_half]
  movsd xmm2, xmm0
  subsd xmm2, xmm1                ; dx from the corner's centre
  cvtsi2sd xmm1, r15d
  addsd xmm1, [p_half]
  movsd xmm3, xmm0
  subsd xmm3, xmm1
  mulsd xmm2, xmm2
  mulsd xmm3, xmm3
  addsd xmm2, xmm3
  sqrtsd xmm2, xmm2
  addsd xmm0, [p_half]
  subsd xmm0, xmm2                ; coverage
  xorpd xmm1, xmm1
  maxsd xmm0, xmm1
  minsd xmm0, [p_one]
  mov eax, 255
  cvtsi2sd xmm1, eax
  mulsd xmm0, xmm1
  cvtsd2si ebx, xmm0
.paint:
  mov eax, [O_ALPHA]
  imul eax, ebx
  add eax, 127
  xor edx, edx
  mov ecx, 255
  div ecx
  test eax, eax
  jz .skip
  shl eax, 24
  mov r9d, [O_COLOUR]
  and r9d, 0x00FFFFFF
  or r9d, eax
  mov rdi, [O_SURF]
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
ENDPROC gfx_round
