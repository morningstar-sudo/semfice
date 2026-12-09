; Glyph outline -> 8-bit coverage, by signed-area accumulation.
%include "inc/abi.inc"
%include "inc/font.inc"
extern heap_alloc
extern heap_free
extern font_glyph_data
extern cff_bounds
extern cff_draw

; raster context
%define R_ACC    0                ; float[w*h + spare]
%define R_W      8
%define R_H      12
%define R_SCALE  16               ; pixels per font unit
%define R_LEFT   20               ; float
%define R_TOP    24               ; float
%define R_FONT   32
%define R_SIZE   40

; affine transform in font units: X = a*x + c*y + e, Y = b*x + d*y + f
%define M_A 0
%define M_B 4
%define M_C 8
%define M_D 12
%define M_E 16
%define M_F 20

%define MAX_DEPTH 4

section .rodata
align 16
abs_mask:  dd 0x7FFFFFFF, 0x7FFFFFFF, 0x7FFFFFFF, 0x7FFFFFFF
f_half:    dd 0.5
f_one:     dd 1.0
f_onehalf: dd 1.5
f_zero:    dd 0.0
f_255:     dd 255.0
f_two:     dd 2.0
f_eight:   dd 8.0
f_2_14:    dd 0.00006103515625    ; 1 / 16384

section .text

; clamp %1 to [0, %2]
%macro CLAMP 2
  maxss %1, [f_zero]
  minss %1, %2
%endmacro

; line(rdi=ctx, xmm0=x0, xmm1=y0, xmm2=x1, xmm3=y1) in bitmap pixels
PROC line, 48
  %define L_DIR   LOC
  %define L_DXDY  LOC + 4
  %define L_X     LOC + 8
  %define L_Y0    LOC + 12
  %define L_Y1    LOC + 16
  %define L_XN    LOC + 20
  ; keep every access inside the buffer, whatever the font says
  mov eax, [rdi + R_W]
  sub eax, 2
  cvtsi2ss xmm4, eax
  cvtsi2ss xmm5, dword [rdi + R_H]
  CLAMP xmm0, xmm4
  CLAMP xmm2, xmm4
  CLAMP xmm1, xmm5
  CLAMP xmm3, xmm5
  ucomiss xmm1, xmm3
  je .done
  mov eax, [f_one]
  mov [L_DIR], eax
  jb .ordered
  mov dword [L_DIR], 0xBF800000   ; -1.0
  movaps xmm4, xmm0
  movaps xmm0, xmm2
  movaps xmm2, xmm4
  movaps xmm4, xmm1
  movaps xmm1, xmm3
  movaps xmm3, xmm4
.ordered:
  movss [L_X], xmm0
  movss [L_Y0], xmm1
  movss [L_Y1], xmm3
  subss xmm2, xmm0
  movaps xmm4, xmm3
  subss xmm4, xmm1
  divss xmm2, xmm4
  movss [L_DXDY], xmm2
  cvttss2si r12d, xmm1            ; current row
  cvttss2si r13d, xmm3
  cvtsi2ss xmm4, r13d
  ucomiss xmm4, xmm3
  jae .row
  inc r13d                        ; ceil(y1)
.row:
  cmp r12d, r13d
  jge .done
  ; dy = min(y+1, y1) - max(y, y0)
  cvtsi2ss xmm0, r12d
  movaps xmm1, xmm0
  addss xmm1, [f_one]
  minss xmm1, [L_Y1]
  maxss xmm0, [L_Y0]
  subss xmm1, xmm0                ; dy
  movss xmm0, [L_DXDY]
  mulss xmm0, xmm1
  addss xmm0, [L_X]               ; xnext
  mov eax, [rdi + R_W]            ; rounding may step a hair outside
  sub eax, 2
  cvtsi2ss xmm4, eax
  CLAMP xmm0, xmm4
  movss [L_XN], xmm0
  mulss xmm1, [L_DIR]             ; d
  movss xmm2, [L_X]
  movaps xmm3, xmm2
  minss xmm2, xmm0                ; xa
  maxss xmm3, xmm0                ; xb
  cvttss2si r14d, xmm2            ; x0i = floor(xa)
  cvttss2si r15d, xmm3
  cvtsi2ss xmm4, r15d
  ucomiss xmm4, xmm3
  jae .ceil_ok
  inc r15d                        ; x1i = ceil(xb)
.ceil_ok:
  mov eax, r12d
  imul eax, [rdi + R_W]
  add eax, r14d
  movsxd rax, eax
  mov rbx, [rdi + R_ACC]
  lea rbx, [rbx + rax * 4]        ; &acc[row][x0i]
  lea eax, [r14 + 1]
  cmp r15d, eax
  jg .wide
  ; both ends in one pixel
  movss xmm4, [L_X]
  addss xmm4, xmm0
  mulss xmm4, [f_half]
  cvtsi2ss xmm5, r14d
  subss xmm4, xmm5                ; xmf
  mulss xmm4, xmm1                ; d * xmf
  movaps xmm5, xmm1
  subss xmm5, xmm4
  addss xmm5, [rbx]
  movss [rbx], xmm5
  addss xmm4, [rbx + 4]
  movss [rbx + 4], xmm4
  jmp .advance
.wide:
  movss xmm4, [f_one]
  movaps xmm5, xmm3
  subss xmm5, xmm2
  divss xmm4, xmm5                ; s = 1 / (xb - xa)
  cvtsi2ss xmm5, r14d
  subss xmm2, xmm5                ; x0f
  cvtsi2ss xmm5, r15d
  subss xmm3, xmm5
  addss xmm3, [f_one]             ; x1f
  movss xmm5, [f_one]
  subss xmm5, xmm2
  mulss xmm5, xmm5
  mulss xmm5, xmm4
  mulss xmm5, [f_half]            ; a0
  mulss xmm3, xmm3
  mulss xmm3, xmm4
  mulss xmm3, [f_half]            ; am
  movaps xmm0, xmm5
  mulss xmm0, xmm1
  addss xmm0, [rbx]
  movss [rbx], xmm0
  lea eax, [r14 + 2]
  cmp r15d, eax
  jne .many
  movss xmm0, [f_one]
  subss xmm0, xmm5
  subss xmm0, xmm3
  mulss xmm0, xmm1
  addss xmm0, [rbx + 4]
  movss [rbx + 4], xmm0
  jmp .last
.many:
  movss xmm0, [f_onehalf]
  subss xmm0, xmm2
  mulss xmm0, xmm4                ; a1
  movaps xmm2, xmm0               ; keep a1
  subss xmm0, xmm5
  mulss xmm0, xmm1
  addss xmm0, [rbx + 4]
  movss [rbx + 4], xmm0
  movaps xmm5, xmm1
  mulss xmm5, xmm4                ; d * s
  mov ecx, r15d
  sub ecx, r14d
  sub ecx, 3                      ; interior pixels
  cvtsi2ss xmm0, ecx
  mulss xmm0, xmm4
  addss xmm2, xmm0                ; a2
  mov eax, 2
.interior:
  test ecx, ecx
  jle .interior_done
  movaps xmm0, xmm5
  addss xmm0, [rbx + rax * 4]
  movss [rbx + rax * 4], xmm0
  inc eax
  dec ecx
  jmp .interior
.interior_done:
  movss xmm0, [f_one]
  subss xmm0, xmm2
  subss xmm0, xmm3
  mulss xmm0, xmm1
  mov eax, r15d
  sub eax, r14d
  addss xmm0, [rbx + rax * 4 - 4]
  movss [rbx + rax * 4 - 4], xmm0
.last:
  mulss xmm3, xmm1                ; d * am
  mov eax, r15d
  sub eax, r14d
  addss xmm3, [rbx + rax * 4]
  movss [rbx + rax * 4], xmm3
.advance:
  mov eax, [L_XN]
  mov [L_X], eax
  inc r12d
  jmp .row
.done:
  EPILOG
ENDPROC line

; quad(rdi=ctx, rsi=float[6] {x0,y0,cx,cy,x1,y1}) in bitmap pixels
PROC quad, 16
  mov rbx, rdi
  mov r12, rsi
  ; segment count from the deviation of the control point
  movss xmm0, [r12]
  addss xmm0, [r12 + 16]
  movss xmm1, [r12 + 8]
  mulss xmm1, [f_two]
  subss xmm0, xmm1
  andps xmm0, [abs_mask]
  movss xmm2, [r12 + 4]
  addss xmm2, [r12 + 20]
  movss xmm1, [r12 + 12]
  mulss xmm1, [f_two]
  subss xmm2, xmm1
  andps xmm2, [abs_mask]
  addss xmm0, xmm2
  mulss xmm0, [f_eight]
  sqrtss xmm0, xmm0
  cvttss2si r13d, xmm0
  add r13d, 2
  mov eax, 32
  cmp r13d, eax
  cmova r13d, eax
  mov eax, [r12]
  mov [LOC], eax                  ; previous point
  mov eax, [r12 + 4]
  mov [LOC + 4], eax
  mov r14d, 1
.seg:
  cvtsi2ss xmm4, r14d
  cvtsi2ss xmm5, r13d
  divss xmm4, xmm5                ; t
  movss xmm5, [f_one]
  subss xmm5, xmm4                ; u = 1 - t
  movaps xmm1, xmm5
  mulss xmm1, xmm5                ; u*u
  mulss xmm5, xmm4
  mulss xmm5, [f_two]             ; 2ut
  mulss xmm4, xmm4                ; t*t
  movss xmm2, [r12]
  mulss xmm2, xmm1
  movss xmm0, [r12 + 8]
  mulss xmm0, xmm5
  addss xmm2, xmm0
  movss xmm0, [r12 + 16]
  mulss xmm0, xmm4
  addss xmm2, xmm0                ; new x
  movss xmm3, [r12 + 4]
  mulss xmm3, xmm1
  movss xmm0, [r12 + 12]
  mulss xmm0, xmm5
  addss xmm3, xmm0
  movss xmm0, [r12 + 20]
  mulss xmm0, xmm4
  addss xmm3, xmm0                ; new y
  movss xmm0, [LOC]
  movss xmm1, [LOC + 4]
  movss [LOC], xmm2
  movss [LOC + 4], xmm3
  mov rdi, rbx
  call line
  inc r14d
  cmp r14d, r13d
  jbe .seg
  EPILOG
ENDPROC quad

; to_pixel(rdi=ctx, rsi=matrix, rdx=out float[2], xmm0=x, xmm1=y)
LEAF to_pixel
  movaps xmm2, xmm0
  mulss xmm2, [rsi + M_A]
  movaps xmm3, xmm1
  mulss xmm3, [rsi + M_C]
  addss xmm2, xmm3
  addss xmm2, [rsi + M_E]
  mulss xmm0, [rsi + M_B]
  mulss xmm1, [rsi + M_D]
  addss xmm0, xmm1
  addss xmm0, [rsi + M_F]
  mulss xmm2, [rdi + R_SCALE]
  subss xmm2, [rdi + R_LEFT]
  movss [rdx], xmm2
  mulss xmm0, [rdi + R_SCALE]
  movss xmm1, [rdi + R_TOP]
  subss xmm1, xmm0
  movss [rdx + 4], xmm1
  ret

; Decode one coordinate stream (simple_glyph frame).
%macro COORDS 3                   ; short bit, same/positive bit, byte offset
  xor edx, edx                    ; running value
  xor ecx, ecx                    ; point index
%%point:
  mov r8, [SG_FLAGS]
  mov al, [r8 + rcx]
  test al, %1
  jz %%long
  cmp r15, [SG_END]
  jae .free
  movzx r9d, byte [r15]
  inc r15
  test al, %2
  jnz %%add
  neg r9d
  jmp %%add
%%long:
  xor r9d, r9d
  test al, %2
  jnz %%add                       ; same as the previous point
  lea r10, [r15 + 2]
  cmp r10, [SG_END]
  ja .free
  movzx r9d, word [r15]
  rol r9w, 8
  movsx r9d, r9w
  add r15, 2
%%add:
  add edx, r9d
  cvtsi2ss xmm0, edx
  mov r8, [SG_PTS]
  movss [r8 + rcx * 8 + %3], xmm0
  inc ecx
  cmp ecx, r14d
  jb %%point
%endmacro

%macro MIDPOINT 0                 ; xmm0 = (xmm0 + xmm1) / 2, two lanes
  addps xmm0, xmm1
  movss xmm1, [f_half]
  shufps xmm1, xmm1, 0
  mulps xmm0, xmm1
%endmacro

; simple_glyph(rdi=ctx, rsi=glyph record, edx=length, rcx=matrix)
; Points are decoded into one block: float xy pairs, then flag bytes.
PROC simple_glyph, 112
  %define SG_CUR    LOC           ; 6 floats: current, control, end
  %define SG_START  LOC + 24
  %define SG_PEND   LOC + 32
  %define SG_NCONT  LOC + 36
  %define SG_MAT    LOC + 40
  %define SG_END    LOC + 48      ; end of the glyph record
  %define SG_NPTS   LOC + 56
  %define SG_CONT   LOC + 60
  %define SG_ENDPTS LOC + 64
  %define SG_PTS    LOC + 72
  %define SG_FLAGS  LOC + 80
  %define SG_FIRST  LOC + 88
  %define SG_LAST   LOC + 92
  mov rbx, rdi
  mov [SG_MAT], rcx
  mov r12, rsi
  mov eax, edx
  add rax, rsi
  mov [SG_END], rax
  movzx eax, word [r12]
  rol ax, 8
  movsx eax, ax
  test eax, eax
  jle .done
  mov [SG_NCONT], eax
  lea r13, [r12 + 10]             ; endPtsOfContours
  mov [SG_ENDPTS], r13
  lea rcx, [r13 + rax * 2 + 2]
  cmp rcx, [SG_END]
  ja .done
  movzx r14d, word [r13 + rax * 2 - 2]
  rol r14w, 8
  inc r14d                        ; number of points
  mov [SG_NPTS], r14d
  movzx ecx, word [r13 + rax * 2]
  rol cx, 8                       ; instruction length
  lea r15, [r13 + rax * 2 + 2]
  add r15, rcx                    ; flag stream
  cmp r15, [SG_END]
  jae .done
  imul edi, r14d, 9
  call heap_alloc
  test rax, rax
  jz .done
  mov [SG_PTS], rax
  lea rax, [rax + r14 * 8]
  mov [SG_FLAGS], rax

  ; flags, with run-length repeats
  mov rdi, rax
  mov ecx, r14d
.flag:
  cmp r15, [SG_END]
  jae .free
  mov al, [r15]
  inc r15
  mov [rdi], al
  inc rdi
  dec ecx
  jz .flags_done
  test al, 8
  jz .flag
  cmp r15, [SG_END]
  jae .free
  movzx edx, byte [r15]
  inc r15
.repeat:
  test edx, edx
  jz .flag
  mov [rdi], al
  inc rdi
  dec edx
  dec ecx
  jnz .repeat
.flags_done:

  ; x then y deltas -> absolute font units
  COORDS 0x02, 0x10, 0
  COORDS 0x04, 0x20, 4

  ; transform all points to bitmap space
  xor r12d, r12d
.xform:
  mov rax, [SG_PTS]
  movss xmm0, [rax + r12 * 8]
  movss xmm1, [rax + r12 * 8 + 4]
  lea rdx, [rax + r12 * 8]
  mov rdi, rbx
  mov rsi, [SG_MAT]
  call to_pixel
  inc r12d
  cmp r12d, r14d
  jb .xform

  mov dword [SG_CONT], 0
  mov dword [SG_FIRST], 0
.contour:
  mov eax, [SG_CONT]
  cmp eax, [SG_NCONT]
  jae .free
  mov rcx, [SG_ENDPTS]
  movzx r13d, word [rcx + rax * 2]
  rol r13w, 8                     ; last point of this contour
  movzx r13d, r13w
  mov r12d, [SG_FIRST]
  cmp r13d, [SG_NPTS]
  jae .free
  cmp r13d, r12d
  jl .free
  mov [SG_LAST], r13d
  ; choose an on-curve starting point
  mov rax, [SG_PTS]
  mov rdx, [SG_FLAGS]
  test byte [rdx + r12], 1
  jz .first_off
  mov rcx, [rax + r12 * 8]
  inc r12d
  jmp .start
.first_off:
  test byte [rdx + r13], 1
  jz .both_off
  mov rcx, [rax + r13 * 8]
  dec r13d
  jmp .start
.both_off:
  movq xmm0, [rax + r12 * 8]
  movq xmm1, [rax + r13 * 8]
  MIDPOINT
  movq rcx, xmm0
.start:
  mov [SG_START], rcx
  mov [SG_CUR], rcx
  mov dword [SG_PEND], 0
.point:
  cmp r12d, r13d
  jg .close
  mov rax, [SG_PTS]
  mov rcx, [rax + r12 * 8]
  mov rdx, [SG_FLAGS]
  test byte [rdx + r12], 1
  jz .off
  cmp dword [SG_PEND], 0
  je .straight
  mov [SG_CUR + 16], rcx
  mov rdi, rbx
  lea rsi, [SG_CUR]
  call quad
  mov rax, [SG_CUR + 16]
  mov [SG_CUR], rax
  mov dword [SG_PEND], 0
  inc r12d
  jmp .point
.straight:
  movss xmm0, [SG_CUR]
  movss xmm1, [SG_CUR + 4]
  mov [SG_CUR], rcx
  movss xmm2, [SG_CUR]
  movss xmm3, [SG_CUR + 4]
  mov rdi, rbx
  call line
  inc r12d
  jmp .point
.off:
  cmp dword [SG_PEND], 0
  je .set_control
  ; two controls in a row: the on-curve point is their midpoint
  movq xmm0, rcx
  movq xmm1, [SG_CUR + 8]
  MIDPOINT
  movq [SG_CUR + 16], xmm0
  mov rdi, rbx
  lea rsi, [SG_CUR]
  call quad
  mov rax, [SG_CUR + 16]
  mov [SG_CUR], rax
  mov rax, [SG_PTS]
  mov rcx, [rax + r12 * 8]
.set_control:
  mov [SG_CUR + 8], rcx
  mov dword [SG_PEND], 1
  inc r12d
  jmp .point
.close:
  cmp dword [SG_PEND], 0
  je .close_line
  mov rax, [SG_START]
  mov [SG_CUR + 16], rax
  mov rdi, rbx
  lea rsi, [SG_CUR]
  call quad
  jmp .next_contour
.close_line:
  movss xmm0, [SG_CUR]
  movss xmm1, [SG_CUR + 4]
  movss xmm2, [SG_START]
  movss xmm3, [SG_START + 4]
  mov rdi, rbx
  call line
.next_contour:
  mov eax, [SG_LAST]
  inc eax
  mov [SG_FIRST], eax
  inc dword [SG_CONT]
  jmp .contour
.free:
  mov rdi, [SG_PTS]
  call heap_free
.done:
  EPILOG
ENDPROC simple_glyph

%macro F2DOT14 1                  ; read a 2.14 number into O_TMP + %1
  lea rcx, [r12 + 2]
  cmp rcx, [O_END]
  ja .done
  movzx ecx, word [r12]
  rol cx, 8
  movsx ecx, cx
  cvtsi2ss xmm0, ecx
  mulss xmm0, [f_2_14]
  movss [O_TMP + %1], xmm0
  add r12, 2
%endmacro

%macro MUL_COL 3                  ; component x, component y, out offset
  movss xmm0, [O_TMP + %1]
  mulss xmm0, [rsi + M_A]
  movss xmm1, [O_TMP + %2]
  mulss xmm1, [rsi + M_C]
  addss xmm0, xmm1
  movss xmm2, [O_TMP + %1]
  mulss xmm2, [rsi + M_B]
  movss xmm1, [O_TMP + %2]
  mulss xmm1, [rsi + M_D]
  addss xmm2, xmm1
  %if %3 == M_E
    addss xmm0, [rsi + M_E]
    addss xmm2, [rsi + M_F]
  %endif
  movss [O_CHILD + %3], xmm0
  movss [O_CHILD + %3 + 4], xmm2
%endmacro

; outline(rdi=ctx, esi=glyph id, rdx=matrix, ecx=depth)
PROC outline, 96
  %define O_CHILD  LOC            ; matrix of a component
  %define O_PARENT LOC + 24
  %define O_END    LOC + 32
  %define O_FLAGS  LOC + 40
  %define O_GID    LOC + 44
  %define O_DEPTH  LOC + 48
  %define O_TMP    LOC + 52       ; a b c d dx dy of the component
  mov rbx, rdi
  mov [O_PARENT], rdx
  mov [O_DEPTH], ecx
  mov rdi, [rbx + R_FONT]
  call font_glyph_data
  test rax, rax
  jz .done
  test byte [rax], 0x80           ; negative contour count: composite
  jnz .composite
  mov rsi, rax
  mov rdi, rbx
  mov rcx, [O_PARENT]
  call simple_glyph
  jmp .done
.composite:
  cmp dword [O_DEPTH], MAX_DEPTH
  jae .done
  lea r12, [rax + 10]
  mov ecx, edx
  add rcx, rax
  mov [O_END], rcx
.component:
  lea rax, [r12 + 4]
  cmp rax, [O_END]
  ja .done
  movzx eax, word [r12]
  rol ax, 8
  mov [O_FLAGS], eax
  movzx ecx, word [r12 + 2]
  rol cx, 8
  mov [O_GID], ecx
  add r12, 4
  test eax, 1                     ; word arguments
  jz .bytes
  lea rcx, [r12 + 4]
  cmp rcx, [O_END]
  ja .done
  movzx r13d, word [r12]
  rol r13w, 8
  movsx r13d, r13w
  movzx r14d, word [r12 + 2]
  rol r14w, 8
  movsx r14d, r14w
  add r12, 4
  jmp .args
.bytes:
  lea rcx, [r12 + 2]
  cmp rcx, [O_END]
  ja .done
  movsx r13d, byte [r12]
  movsx r14d, byte [r12 + 1]
  add r12, 2
.args:
  test eax, 2                     ; point matching is not supported
  jnz .xy
  xor r13d, r13d
  xor r14d, r14d
.xy:
  cvtsi2ss xmm0, r13d
  movss [O_TMP + 16], xmm0
  cvtsi2ss xmm0, r14d
  movss [O_TMP + 20], xmm0
  mov ecx, [f_one]
  mov [O_TMP], ecx
  mov dword [O_TMP + 4], 0
  mov dword [O_TMP + 8], 0
  mov [O_TMP + 12], ecx
  test eax, 8                     ; one scale
  jz .not_one
  F2DOT14 0
  mov ecx, [O_TMP]
  mov [O_TMP + 12], ecx
  jmp .matrix
.not_one:
  test eax, 0x40                  ; x and y scale
  jz .not_xy
  F2DOT14 0
  F2DOT14 12
  jmp .matrix
.not_xy:
  test eax, 0x80                  ; 2x2
  jz .matrix
  F2DOT14 0
  F2DOT14 4
  F2DOT14 8
  F2DOT14 12
.matrix:
  mov rsi, [O_PARENT]             ; child = parent * component
  MUL_COL 0, 4, M_A
  MUL_COL 8, 12, M_C
  MUL_COL 16, 20, M_E
  mov rdi, rbx
  mov esi, [O_GID]
  lea rdx, [O_CHILD]
  mov ecx, [O_DEPTH]
  inc ecx
  call outline
  test dword [O_FLAGS], 0x20      ; more components
  jnz .component
.done:
  EPILOG
ENDPROC outline

; Scale one glyph bound: floor of minima, ceil of maxima (rax=glyph record)
%macro BOUND 3                    ; byte offset, round up?, register
  movzx ecx, word [rax + %1]
  rol cx, 8
  movsx ecx, cx
  cvtsi2ss xmm0, ecx
  mulss xmm0, [FR_CTX + R_SCALE]
  cvttss2si %3, xmm0
  cvtsi2ss xmm1, %3
  %if %2
    comiss xmm1, xmm0
    jae %%ok
    inc %3
  %else
    comiss xmm0, xmm1
    jae %%ok
    dec %3
  %endif
%%ok:
%endmacro

; font_render(rdi=font, esi=glyph, edx=pixel size) -> rax=glyph bitmap or 0
; The bitmap is empty (0x0) for blank glyphs. Free with heap_free.
PROC font_render, 128
  %define FR_CTX LOC
  %define FR_MAT LOC + 48
  %define FR_GID LOC + 72
  %define FR_L   LOC + 76
  %define FR_T   LOC + 80
  %define FR_W   LOC + 84
  %define FR_H   LOC + 88
  %define FR_OUT LOC + 96
  %define FR_BOX LOC + 104         ; CFF: 10 bytes like a glyf header
  mov rbx, rdi
  mov [FR_GID], esi
  mov r12d, edx
  cmp r12d, 1
  jl .fail
  cmp r12d, 512
  jg .fail
  mov [FR_CTX + R_FONT], rbx
  cvtsi2ss xmm0, r12d
  cvtsi2ss xmm1, dword [rbx + F_UPEM]
  divss xmm0, xmm1
  movss [FR_CTX + R_SCALE], xmm0
  xor eax, eax
  mov [FR_L], eax
  mov [FR_T], eax
  mov [FR_W], eax
  mov [FR_H], eax
  mov rdi, rbx
  cmp qword [rbx + F_CFF], 0
  je .glyf_bounds
  mov esi, [FR_GID]
  lea rdx, [FR_BOX]
  call cff_bounds
  jmp .bounds
.glyf_bounds:
  mov esi, [FR_GID]
  call font_glyph_data
.bounds:
  test rax, rax
  jz .alloc
  BOUND 2, 0, r12d                ; left
  BOUND 4, 0, r13d                ; bottom
  BOUND 6, 1, r14d                ; right
  BOUND 8, 1, r15d                ; top
  sub r14d, r12d                  ; width
  mov eax, r15d
  sub eax, r13d                   ; height
  test r14d, r14d
  jle .alloc
  test eax, eax
  jle .alloc
  cmp r14d, 2048
  ja .fail
  cmp eax, 2048
  ja .fail
  mov [FR_L], r12d
  mov [FR_T], r15d
  mov [FR_W], r14d
  mov [FR_H], eax

.alloc:
  mov edi, [FR_W]
  imul edi, [FR_H]
  add edi, GB_PIXELS
  call heap_alloc
  test rax, rax
  jz .fail
  mov [FR_OUT], rax
  mov ecx, [FR_W]
  mov [rax + GB_W], ecx
  mov ecx, [FR_H]
  mov [rax + GB_H], ecx
  mov ecx, [FR_L]
  mov [rax + GB_LEFT], ecx
  mov ecx, [FR_T]
  mov [rax + GB_TOP], ecx
  cmp dword [FR_W], 0
  je .done

  ; accumulation buffer: two spare columns, one spare row
  mov eax, [FR_W]
  add eax, 2
  mov [FR_CTX + R_W], eax
  mov ecx, [FR_H]
  mov [FR_CTX + R_H], ecx
  inc ecx
  imul eax, ecx
  add eax, 4
  mov r13d, eax                   ; floats
  lea edi, [rax * 4]
  call heap_alloc
  test rax, rax
  jz .fail_out
  mov [FR_CTX + R_ACC], rax
  mov rdi, rax
  mov ecx, r13d
  xor eax, eax
  rep stosd
  cvtsi2ss xmm0, dword [FR_L]
  movss [FR_CTX + R_LEFT], xmm0
  cvtsi2ss xmm0, dword [FR_T]
  movss [FR_CTX + R_TOP], xmm0
  mov eax, [f_one]
  mov [FR_MAT + M_A], eax
  mov [FR_MAT + M_D], eax
  xor eax, eax
  mov [FR_MAT + M_B], eax
  mov [FR_MAT + M_C], eax
  mov [FR_MAT + M_E], eax
  mov [FR_MAT + M_F], eax
  lea rdi, [FR_CTX]
  mov esi, [FR_GID]
  cmp qword [rbx + F_CFF], 0
  je .glyf_outline
  call cff_draw
  jmp .sum
.glyf_outline:
  lea rdx, [FR_MAT]
  xor ecx, ecx
  call outline
.sum:

  ; running sum per row gives the coverage
  mov rsi, [FR_CTX + R_ACC]
  mov rdi, [FR_OUT]
  add rdi, GB_PIXELS
  mov r12d, [FR_H]
.row:
  xorps xmm0, xmm0
  xor ecx, ecx
.pixel:
  addss xmm0, [rsi + rcx * 4]
  movss xmm1, xmm0
  andps xmm1, [abs_mask]
  minss xmm1, [f_one]
  mulss xmm1, [f_255]
  addss xmm1, [f_half]
  cvttss2si eax, xmm1
  mov [rdi + rcx], al
  inc ecx
  cmp ecx, [FR_W]
  jb .pixel
  mov eax, [FR_CTX + R_W]
  lea rsi, [rsi + rax * 4]
  mov eax, [FR_W]
  add rdi, rax
  dec r12d
  jnz .row
  mov rdi, [FR_CTX + R_ACC]
  call heap_free
.done:
  mov rax, [FR_OUT]
  EPILOG
.fail_out:
  mov rdi, [FR_OUT]
  call heap_free
.fail:
  xor eax, eax
  EPILOG
ENDPROC font_render

EXPORT of_font_render, font_render
