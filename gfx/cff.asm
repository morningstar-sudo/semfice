; OpenType outlines in a CFF table: the table's indexes and dictionaries, and
; the Type 2 charstring interpreter. Every read is checked against the table,
; and a glyph has a budget of operators, so a damaged font cannot loop for
; ever. CID-keyed fonts and CFF2 are refused.
%include "inc/abi.inc"
%include "inc/font.inc"
extern line

; raster context (see raster.asm)
%define R_SCALE  16
%define R_LEFT   20
%define R_TOP    24
%define R_FONT   32

%define MAX_STACK  48
%define MAX_CALLS  10
%define BUDGET     200000         ; operators and numbers in one glyph

; interpreter state
%define T_FONT    0
%define T_CTX     8               ; raster context, or 0 to measure
%define T_N       16              ; values on the stack
%define T_X       20              ; current point, 16.16
%define T_Y       24
%define T_SX      28              ; start of the contour
%define T_SY      32
%define T_OPEN    36
%define T_STEMS   40
%define T_BUDGET  44
%define T_DEPTH   48
%define T_MINX    52
%define T_MINY    56
%define T_MAXX    60
%define T_MAXY    64
%define T_ARGS    68              ; dx1 dy1 dx2 dy2 dx3 dy3 of one curve
%define T_STACK   92
%define T_SIZE    (T_STACK + MAX_STACK * 4)

section .rodata
c_unit:    dd 0.0000152587890625  ; 1 / 65536
c_one:     dd 1.0
c_two:     dd 2.0
c_three:   dd 3.0
c_eight:   dd 8.0
align 16
c_abs:     dd 0x7FFFFFFF, 0x7FFFFFFF, 0x7FFFFFFF, 0x7FFFFFFF

section .text

; ------------------------------------------------------------------ indexes
; cff_offset(rdi=first byte, ecx=size 1..4) -> eax=big-endian value
LEAF cff_offset
  xor eax, eax
  xor edx, edx
.byte:
  shl eax, 8
  mov al, [rdi + rdx]
  inc edx
  cmp edx, ecx
  jb .byte
  ret

; cff_index(rdi=index, rsi=table end) -> eax=count, ecx=offset size,
; r8=byte before the data; eax=-1 if it does not fit
LEAF cff_index
  lea rax, [rdi + 2]
  cmp rax, rsi
  ja .bad
  movzx eax, word [rdi]
  rol ax, 8
  xor ecx, ecx
  xor r8d, r8d
  test eax, eax
  jz .done
  lea rdx, [rdi + 3]
  cmp rdx, rsi
  ja .bad
  movzx ecx, byte [rdi + 2]
  cmp ecx, 1
  jb .bad
  cmp ecx, 4
  ja .bad
  mov edx, eax
  inc edx
  imul edx, ecx
  lea r8, [rdi + rdx + 2]
  lea rdx, [r8 + 1]
  cmp rdx, rsi
  ja .bad
.done:
  ret
.bad:
  mov eax, -1
  ret

; cff_item(rdi=index, rsi=table end, edx=item) -> rax=item or 0, rdx=its end
PROC cff_item
  mov r12, rdi
  mov r13, rsi
  mov r14d, edx
  call cff_index
  cmp eax, -1
  je .none
  cmp r14d, eax
  jae .none                       ; also a negative item number
  mov r15, r8
  mov ebx, ecx
  mov eax, r14d
  imul eax, ebx
  lea rdi, [r12 + rax + 3]
  mov ecx, ebx
  call cff_offset
  mov r12d, eax                   ; start
  add rdi, rbx
  mov ecx, ebx
  call cff_offset                  ; end
  test r12d, r12d
  jz .none
  cmp eax, r12d
  jb .none
  lea rdx, [r15 + rax]
  cmp rdx, r13
  ja .none
  lea rax, [r15 + r12]
  EPILOG
.none:
  xor eax, eax
  xor edx, edx
  EPILOG
ENDPROC cff_item

; cff_skip(rdi=index, rsi=table end) -> rax=first byte after it or 0
PROC cff_skip
  mov r12, rdi
  mov r13, rsi
  call cff_index
  cmp eax, -1
  je .none
  test eax, eax
  jz .empty
  mov r14, r8
  imul eax, ecx
  lea rdi, [r12 + rax + 3]        ; the last offset
  call cff_offset
  test eax, eax
  jz .none
  add rax, r14
  cmp rax, r13
  ja .none
  EPILOG
.empty:
  lea rax, [r12 + 2]
  EPILOG
.none:
  xor eax, eax
  EPILOG
ENDPROC cff_skip

; cff_dict(rdi=dictionary, rsi=its end, edx=operator; 0x0Cxx for two bytes)
; -> eax=1 found, r8d=the value before the last, r9d=the last value
LEAF cff_dict
  xor r8d, r8d
  xor r9d, r9d
.next:
  cmp rdi, rsi
  jae .none
  movzx eax, byte [rdi]
  inc rdi
  cmp eax, 21
  ja .number
  cmp eax, 12
  jne .operator
  cmp rdi, rsi
  jae .none
  mov ah, 12
  mov al, [rdi]
  inc rdi
.operator:
  cmp eax, edx
  je .found
  xor r8d, r8d
  xor r9d, r9d
  jmp .next
.number:
  cmp eax, 28
  jne .not_short
  lea rcx, [rdi + 2]
  cmp rcx, rsi
  ja .none
  movzx eax, word [rdi]
  rol ax, 8
  movsx eax, ax
  add rdi, 2
  jmp .push
.not_short:
  cmp eax, 29
  jne .not_long
  lea rcx, [rdi + 4]
  cmp rcx, rsi
  ja .none
  mov eax, [rdi]
  bswap eax
  add rdi, 4
  jmp .push
.not_long:
  cmp eax, 30                     ; a real: nibbles up to 0xF
  jne .small
.real:
  cmp rdi, rsi
  jae .none
  movzx eax, byte [rdi]
  inc rdi
  mov ecx, eax
  and ecx, 15
  cmp ecx, 15
  je .real_done
  shr eax, 4
  cmp eax, 15
  jne .real
.real_done:
  xor eax, eax
  jmp .push
.small:
  cmp eax, 32
  jb .none
  cmp eax, 246
  ja .two
  sub eax, 139
  jmp .push
.two:
  cmp eax, 254
  ja .none
  cmp rdi, rsi
  jae .none
  movzx ecx, byte [rdi]
  inc rdi
  cmp eax, 251
  jae .negative
  sub eax, 247
  shl eax, 8
  lea eax, [rax + rcx + 108]
  jmp .push
.negative:
  sub eax, 251
  shl eax, 8
  lea eax, [rax + rcx + 108]
  neg eax
.push:
  mov r8d, r9d
  mov r9d, eax
  jmp .next
.found:
  mov eax, 1
  ret
.none:
  xor eax, eax
  ret

; cff_open(rdi=font, rsi=CFF table, edx=length) -> eax=1 usable
PROC cff_open, 32
  mov rbx, rdi
  mov r12, rsi                    ; table
  mov eax, edx
  lea r13, [rsi + rax]            ; end
  cmp edx, 4
  jb .fail
  cmp byte [r12], 1               ; major version
  jne .fail
  mov [rbx + F_CFF], r12
  mov [rbx + F_CFFEND], r13
  movzx edi, byte [r12 + 2]       ; header size
  add rdi, r12
  mov rsi, r13
  call cff_skip                  ; names
  test rax, rax
  jz .fail
  mov r14, rax                    ; top dictionaries
  mov rdi, rax
  mov rsi, r13
  xor edx, edx
  call cff_item
  test rax, rax
  jz .fail
  mov [LOC], rax                  ; the first dictionary
  mov [LOC + 8], rdx
  mov rdi, r14
  mov rsi, r13
  call cff_skip
  test rax, rax
  jz .fail
  mov rdi, rax                    ; strings
  mov rsi, r13
  call cff_skip
  test rax, rax
  jz .fail
  mov [rbx + F_GSUBRS], rax
  mov rdi, rax
  mov rsi, r13
  call cff_skip
  test rax, rax
  jz .fail

  mov rdi, [LOC]
  mov rsi, [LOC + 8]
  mov edx, 0x0C1E                 ; ROS: CID-keyed
  call cff_dict
  test eax, eax
  jnz .fail
  mov rdi, [LOC]
  mov rsi, [LOC + 8]
  mov edx, 0x0C06                 ; charstring type
  call cff_dict
  test eax, eax
  jz .type_two
  cmp r9d, 2
  jne .fail
.type_two:
  mov rdi, [LOC]
  mov rsi, [LOC + 8]
  mov edx, 17                     ; CharStrings
  call cff_dict
  test eax, eax
  jz .fail
  mov eax, r9d                    ; negative offsets become huge
  lea rdi, [r12 + rax]
  cmp rdi, r13
  jae .fail
  mov [rbx + F_CHARSTRINGS], rdi
  mov rsi, r13
  call cff_index
  cmp eax, 0
  jle .fail

  mov rdi, [LOC]
  mov rsi, [LOC + 8]
  mov edx, 18                     ; Private: size, offset
  call cff_dict
  test eax, eax
  jz .done
  mov r14d, r9d                   ; offset
  mov eax, r8d                    ; size
  mov ecx, r9d
  lea r15, [r12 + rcx]
  add rax, r15
  cmp rax, r13
  ja .fail
  mov rdi, r15
  mov rsi, rax
  mov edx, 19                     ; local subroutines, from the dictionary
  call cff_dict
  test eax, eax
  jz .done
  mov eax, r9d
  add rax, r15
  cmp rax, r13
  jae .fail
  mov [rbx + F_LSUBRS], rax
.done:
  mov eax, 1
  EPILOG
.fail:
  xor eax, eax
  EPILOG
ENDPROC cff_open

; --------------------------------------------------------------------- path
; cff_reach(rbx=state, eax=x, edx=y): the box takes in a point
LEAF cff_reach
  cmp eax, [rbx + T_MINX]
  jge .min_x
  mov [rbx + T_MINX], eax
.min_x:
  cmp eax, [rbx + T_MAXX]
  jle .max_x
  mov [rbx + T_MAXX], eax
.max_x:
  cmp edx, [rbx + T_MINY]
  jge .min_y
  mov [rbx + T_MINY], edx
.min_y:
  cmp edx, [rbx + T_MAXY]
  jle .max_y
  mov [rbx + T_MAXY], edx
.max_y:
  ret

; cff_pixel(rbx=state with a raster context, eax=x, edx=y) -> xmm0, xmm1
LEAF cff_pixel
  mov rcx, [rbx + T_CTX]
  cvtsi2ss xmm0, eax
  mulss xmm0, [c_unit]
  mulss xmm0, [rcx + R_SCALE]
  subss xmm0, [rcx + R_LEFT]
  cvtsi2ss xmm2, edx
  mulss xmm2, [c_unit]
  mulss xmm2, [rcx + R_SCALE]
  movss xmm1, [rcx + R_TOP]
  subss xmm1, xmm2
  ret

; cff_edge(rbx=state, edi=x0, esi=y0, edx=x1, ecx=y1)
PROC cff_edge, 32
  mov r12d, edx
  mov r13d, ecx
  cmp qword [rbx + T_CTX], 0
  jne .draw
  mov eax, edi
  mov edx, esi
  call cff_reach
  mov eax, r12d
  mov edx, r13d
  call cff_reach
  EPILOG
.draw:
  mov eax, edi
  mov edx, esi
  call cff_pixel
  movss [LOC], xmm0
  movss [LOC + 4], xmm1
  mov eax, r12d
  mov edx, r13d
  call cff_pixel
  movaps xmm2, xmm0
  movaps xmm3, xmm1
  movss xmm0, [LOC]
  movss xmm1, [LOC + 4]
  mov rdi, [rbx + T_CTX]
  call line
  EPILOG
ENDPROC cff_edge

; cff_close(rbx=state)
PROC cff_close
  cmp dword [rbx + T_OPEN], 0
  je .done
  mov dword [rbx + T_OPEN], 0
  mov edi, [rbx + T_X]
  mov esi, [rbx + T_Y]
  mov edx, [rbx + T_SX]
  mov ecx, [rbx + T_SY]
  cmp edi, edx
  jne .back
  cmp esi, ecx
  je .done
.back:
  call cff_edge
.done:
  EPILOG
ENDPROC cff_close

; cff_move(rbx=state, edi=dx, esi=dy)
PROC cff_move
  mov r12d, edi
  mov r13d, esi
  call cff_close
  add r12d, [rbx + T_X]
  add r13d, [rbx + T_Y]
  mov [rbx + T_X], r12d
  mov [rbx + T_Y], r13d
  mov [rbx + T_SX], r12d
  mov [rbx + T_SY], r13d
  EPILOG
ENDPROC cff_move

; cff_line(rbx=state, edi=dx, esi=dy)
PROC cff_line
  mov dword [rbx + T_OPEN], 1
  mov edx, [rbx + T_X]
  mov ecx, [rbx + T_Y]
  add edi, edx
  add esi, ecx
  mov [rbx + T_X], edi
  mov [rbx + T_Y], esi
  xchg edi, edx
  xchg esi, ecx
  call cff_edge
  EPILOG
ENDPROC cff_line

; cff_curve(rbx=state): a cubic from the six relative values in T_ARGS
PROC cff_curve, 96
  %define Q_PT  LOC               ; four points, int x y
  %define Q_F   LOC + 32          ; the same in pixels
  %define Q_PRE LOC + 64          ; previous point of the flattening
  mov dword [rbx + T_OPEN], 1
  mov eax, [rbx + T_X]
  mov edx, [rbx + T_Y]
  mov [Q_PT], eax
  mov [Q_PT + 4], edx
  add eax, [rbx + T_ARGS]
  add edx, [rbx + T_ARGS + 4]
  mov [Q_PT + 8], eax
  mov [Q_PT + 12], edx
  add eax, [rbx + T_ARGS + 8]
  add edx, [rbx + T_ARGS + 12]
  mov [Q_PT + 16], eax
  mov [Q_PT + 20], edx
  add eax, [rbx + T_ARGS + 16]
  add edx, [rbx + T_ARGS + 20]
  mov [Q_PT + 24], eax
  mov [Q_PT + 28], edx
  mov [rbx + T_X], eax
  mov [rbx + T_Y], edx
  cmp qword [rbx + T_CTX], 0
  jne .draw
  xor r12d, r12d                  ; the control points bound the curve
.measure:
  mov eax, [Q_PT + r12 * 8]
  mov edx, [Q_PT + r12 * 8 + 4]
  call cff_reach
  inc r12d
  cmp r12d, 4
  jb .measure
  EPILOG
.draw:
  xor r12d, r12d
.convert:
  mov eax, [Q_PT + r12 * 8]
  mov edx, [Q_PT + r12 * 8 + 4]
  call cff_pixel
  movss [Q_F + r12 * 8], xmm0
  movss [Q_F + r12 * 8 + 4], xmm1
  inc r12d
  cmp r12d, 4
  jb .convert
  ; pieces: from how far the control points leave the chord
  xorps xmm2, xmm2
  xor r12d, r12d                  ; x then y, for both control points
.bend:
  movss xmm0, [Q_F + r12 * 4]
  addss xmm0, [Q_F + r12 * 4 + 16]
  movss xmm1, [Q_F + r12 * 4 + 8]
  mulss xmm1, [c_two]
  subss xmm0, xmm1
  andps xmm0, [c_abs]
  addss xmm2, xmm0
  inc r12d
  cmp r12d, 4
  jb .bend
  mulss xmm2, [c_eight]
  sqrtss xmm2, xmm2
  cvttss2si r13d, xmm2
  add r13d, 2
  mov eax, 48
  cmp r13d, eax
  cmova r13d, eax                 ; unsigned: an overflow is also capped
  mov eax, [Q_F]
  mov [Q_PRE], eax
  mov eax, [Q_F + 4]
  mov [Q_PRE + 4], eax
  mov r14d, 1
.piece:
  cvtsi2ss xmm4, r14d
  cvtsi2ss xmm5, r13d
  divss xmm4, xmm5                ; t
  movss xmm5, [c_one]
  subss xmm5, xmm4                ; u
  movaps xmm6, xmm5
  mulss xmm6, xmm5
  mulss xmm6, xmm5                ; u^3
  movaps xmm7, xmm5
  mulss xmm7, xmm5
  mulss xmm7, xmm4
  mulss xmm7, [c_three]           ; 3 u^2 t
  mulss xmm5, xmm4
  mulss xmm5, xmm4
  mulss xmm5, [c_three]           ; 3 u t^2
  movaps xmm3, xmm4
  mulss xmm3, xmm4
  mulss xmm4, xmm3                ; t^3
%macro CUBIC_AXIS 2               ; destination, axis
  movss %1, [Q_F + %2]
  mulss %1, xmm6
  movss xmm0, [Q_F + 8 + %2]
  mulss xmm0, xmm7
  addss %1, xmm0
  movss xmm0, [Q_F + 16 + %2]
  mulss xmm0, xmm5
  addss %1, xmm0
  movss xmm0, [Q_F + 24 + %2]
  mulss xmm0, xmm4
  addss %1, xmm0
%endmacro
  CUBIC_AXIS xmm2, 0
  CUBIC_AXIS xmm3, 4
  movss xmm0, [Q_PRE]
  movss xmm1, [Q_PRE + 4]
  movss [Q_PRE], xmm2
  movss [Q_PRE + 4], xmm3
  mov rdi, [rbx + T_CTX]
  call line
  inc r14d
  cmp r14d, r13d
  jbe .piece
  EPILOG
ENDPROC cff_curve

; ------------------------------------------------------------- interpreter
%macro NEED 1                     ; at least %1 values from index r14d
  lea eax, [r14 + %1]
  cmp eax, [rbx + T_N]
  jg .cleared
%endmacro

%macro VAL 2                      ; register, offset from index r14d
  mov %1, [rbx + r14 * 4 + T_STACK + (%2) * 4]
%endmacro

%macro ARG 2                      ; curve argument number, value or register
  mov [rbx + T_ARGS + (%1) * 4], %2
%endmacro

%macro ARGV 2                     ; curve argument number, stack offset
  VAL eax, %2
  ARG %1, eax
%endmacro

; cs_run(rbx=state, rdi=charstring, rsi=its end) -> eax=1 to carry on, 0 when
; the glyph has ended or cannot be read
PROC cs_run, 32
  mov r12, rdi                    ; cursor
  mov r13, rsi
.next:
  cmp r12, r13
  jae .returned
  dec dword [rbx + T_BUDGET]
  js .stop
  movzx eax, byte [r12]
  inc r12
  cmp eax, 32
  jae .number
  cmp eax, 28
  je .short
  xor r14d, r14d                  ; first value not yet used
  mov r15d, eax                   ; operator
  cmp eax, 1
  je .stems
  cmp eax, 3
  je .stems
  cmp eax, 18
  je .stems
  cmp eax, 23
  je .stems
  cmp eax, 19
  je .mask
  cmp eax, 20
  je .mask
  cmp eax, 21
  je .rmoveto
  cmp eax, 22
  je .hmoveto
  cmp eax, 4
  je .vmoveto
  cmp eax, 5
  je .rlineto
  cmp eax, 6
  je .hlineto
  cmp eax, 7
  je .vlineto
  cmp eax, 8
  je .rrcurveto
  cmp eax, 24
  je .rcurveline
  cmp eax, 25
  je .rlinecurve
  cmp eax, 26
  je .vvcurveto
  cmp eax, 27
  je .hhcurveto
  cmp eax, 30
  je .vhcurveto
  cmp eax, 31
  je .hvcurveto
  cmp eax, 10
  je .callsubr
  cmp eax, 29
  je .callgsubr
  cmp eax, 11
  je .returned
  cmp eax, 14
  je .stop                        ; endchar
  cmp eax, 12
  je .escape
  jmp .stop

.number:
  cmp eax, 255
  je .fixed
  cmp eax, 246
  ja .two
  sub eax, 139
  jmp .push_int
.two:
  cmp r12, r13
  jae .stop
  movzx ecx, byte [r12]
  inc r12
  cmp eax, 251
  jae .minus
  sub eax, 247
  shl eax, 8
  lea eax, [rax + rcx + 108]
  jmp .push_int
.minus:
  sub eax, 251
  shl eax, 8
  lea eax, [rax + rcx + 108]
  neg eax
  jmp .push_int
.short:
  lea rcx, [r12 + 2]
  cmp rcx, r13
  ja .stop
  movzx eax, word [r12]
  rol ax, 8
  movsx eax, ax
  add r12, 2
.push_int:
  shl eax, 16
  jmp .push
.fixed:
  lea rcx, [r12 + 4]
  cmp rcx, r13
  ja .stop
  mov eax, [r12]
  bswap eax
  add r12, 4
.push:
  mov ecx, [rbx + T_N]
  cmp ecx, MAX_STACK
  jae .stop
  mov [rbx + rcx * 4 + T_STACK], eax
  inc dword [rbx + T_N]
  jmp .next

.stems:                           ; an odd value is the glyph's width
  mov eax, [rbx + T_N]
  shr eax, 1
  add [rbx + T_STEMS], eax
  jmp .cleared
.mask:                            ; values left over are vertical stems
  mov eax, [rbx + T_N]
  shr eax, 1
  add eax, [rbx + T_STEMS]
  mov ecx, 4096
  cmp eax, ecx
  cmova eax, ecx
  mov [rbx + T_STEMS], eax
  add eax, 7
  shr eax, 3
  add r12, rax                    ; the mask bytes
  jmp .cleared

.rmoveto:                         ; a width may come first: use the last two
  mov ecx, [rbx + T_N]
  sub ecx, 2
  js .cleared
  mov edi, [rbx + rcx * 4 + T_STACK]
  mov esi, [rbx + rcx * 4 + T_STACK + 4]
  call cff_move
  jmp .cleared
.hmoveto:
  mov ecx, [rbx + T_N]
  dec ecx
  js .cleared
  mov edi, [rbx + rcx * 4 + T_STACK]
  xor esi, esi
  call cff_move
  jmp .cleared
.vmoveto:
  mov ecx, [rbx + T_N]
  dec ecx
  js .cleared
  mov esi, [rbx + rcx * 4 + T_STACK]
  xor edi, edi
  call cff_move
  jmp .cleared

.rlineto:
  NEED 2
  VAL edi, 0
  VAL esi, 1
  call cff_line
  add r14d, 2
  jmp .rlineto

.hlineto:
  xor r15d, r15d                  ; 0 horizontal, 1 vertical
  jmp .turns
.vlineto:
  mov r15d, 1
.turns:
  NEED 1
  VAL edi, 0
  xor esi, esi
  test r15d, r15d
  jz .turn
  xchg edi, esi
.turn:
  call cff_line
  inc r14d
  xor r15d, 1
  jmp .turns

.rrcurveto:
  NEED 6
  ARGV 0, 0
  ARGV 1, 1
  ARGV 2, 2
  ARGV 3, 3
  ARGV 4, 4
  ARGV 5, 5
  call cff_curve
  add r14d, 6
  jmp .rrcurveto

.rcurveline:
  NEED 8
.curve_then:
  ARGV 0, 0
  ARGV 1, 1
  ARGV 2, 2
  ARGV 3, 3
  ARGV 4, 4
  ARGV 5, 5
  call cff_curve
  add r14d, 6
  lea eax, [r14 + 8]
  cmp eax, [rbx + T_N]
  jle .curve_then
  NEED 2
  VAL edi, 0
  VAL esi, 1
  call cff_line
  jmp .cleared

.rlinecurve:
  NEED 8
  VAL edi, 0
  VAL esi, 1
  call cff_line
  add r14d, 2
  lea eax, [r14 + 8]
  cmp eax, [rbx + T_N]
  jle .rlinecurve
.last_curve:
  NEED 6
  ARGV 0, 0
  ARGV 1, 1
  ARGV 2, 2
  ARGV 3, 3
  ARGV 4, 4
  ARGV 5, 5
  call cff_curve
  jmp .cleared

.vvcurveto:
  xor r15d, r15d                  ; the odd first value: dx of the first
  test dword [rbx + T_N], 1
  jz .vv
  VAL r15d, 0
  inc r14d
.vv:
  NEED 4
  ARG 0, r15d
  ARGV 1, 0
  ARGV 2, 1
  ARGV 3, 2
  ARG 4, dword 0
  ARGV 5, 3
  call cff_curve
  add r14d, 4
  xor r15d, r15d
  jmp .vv
.hhcurveto:
  xor r15d, r15d
  test dword [rbx + T_N], 1
  jz .hh
  VAL r15d, 0
  inc r14d
.hh:
  NEED 4
  ARGV 0, 0
  ARG 1, r15d
  ARGV 2, 1
  ARGV 3, 2
  ARGV 4, 3
  ARG 5, dword 0
  call cff_curve
  add r14d, 4
  xor r15d, r15d
  jmp .hh

.hvcurveto:
  xor r15d, r15d                  ; 0 starts horizontal
  jmp .hv
.vhcurveto:
  mov r15d, 1
.hv:
  NEED 4
  mov ecx, [rbx + T_N]
  sub ecx, r14d                   ; values left
  xor edx, edx                    ; the extra last value, if five are left
  cmp ecx, 5
  jne .no_extra
  VAL edx, 4
.no_extra:
  ARGV 2, 1
  ARGV 3, 2
  VAL eax, 0
  VAL ecx, 3
  test r15d, r15d
  jnz .from_vertical
  ARG 0, eax
  ARG 1, dword 0
  ARG 4, edx
  ARG 5, ecx
  jmp .hv_draw
.from_vertical:
  ARG 0, dword 0
  ARG 1, eax
  ARG 4, ecx
  ARG 5, edx
.hv_draw:
  call cff_curve
  add r14d, 4
  xor r15d, 1
  jmp .hv

.escape:
  cmp r12, r13
  jae .stop
  movzx eax, byte [r12]
  inc r12
  cmp eax, 34
  je .hflex
  cmp eax, 35
  je .flex
  cmp eax, 36
  je .hflex1
  cmp eax, 37
  je .flex1
  jmp .stop                       ; arithmetic operators are not used
.flex:                            ; two curves and a depth
  NEED 12
  ARGV 0, 0
  ARGV 1, 1
  ARGV 2, 2
  ARGV 3, 3
  ARGV 4, 4
  ARGV 5, 5
  call cff_curve
  add r14d, 6
  jmp .last_curve
.hflex:                           ; dx1 dx2 dy2 dx3 dx4 dx5 dx6
  NEED 7
  ARGV 0, 0
  ARG 1, dword 0
  ARGV 2, 1
  ARGV 3, 2
  ARGV 4, 3
  ARG 5, dword 0
  call cff_curve
  ARGV 0, 4
  ARG 1, dword 0
  ARGV 2, 5
  VAL eax, 2
  neg eax
  ARG 3, eax
  ARGV 4, 6
  ARG 5, dword 0
  call cff_curve
  jmp .cleared
.hflex1:                          ; dx1 dy1 dx2 dy2 dx3 dx4 dx5 dy5 dx6
  NEED 9
  ARGV 0, 0
  ARGV 1, 1
  ARGV 2, 2
  ARGV 3, 3
  ARGV 4, 4
  ARG 5, dword 0
  call cff_curve
  ARGV 0, 5
  ARG 1, dword 0
  ARGV 2, 6
  ARGV 3, 7
  ARGV 4, 8
  VAL eax, 1
  add eax, [rbx + r14 * 4 + T_STACK + 3 * 4]
  add eax, [rbx + r14 * 4 + T_STACK + 7 * 4]
  neg eax
  ARG 5, eax
  call cff_curve
  jmp .cleared
.flex1:                           ; five points and one more value
  NEED 11
  VAL ecx, 0                      ; sum of dx
  add ecx, [rbx + r14 * 4 + T_STACK + 2 * 4]
  add ecx, [rbx + r14 * 4 + T_STACK + 4 * 4]
  add ecx, [rbx + r14 * 4 + T_STACK + 6 * 4]
  add ecx, [rbx + r14 * 4 + T_STACK + 8 * 4]
  VAL edx, 1                      ; sum of dy
  add edx, [rbx + r14 * 4 + T_STACK + 3 * 4]
  add edx, [rbx + r14 * 4 + T_STACK + 5 * 4]
  add edx, [rbx + r14 * 4 + T_STACK + 7 * 4]
  add edx, [rbx + r14 * 4 + T_STACK + 9 * 4]
  mov [LOC], ecx
  mov [LOC + 4], edx
  ARGV 0, 0
  ARGV 1, 1
  ARGV 2, 2
  ARGV 3, 3
  ARGV 4, 4
  ARGV 5, 5
  call cff_curve
  ARGV 0, 6
  ARGV 1, 7
  ARGV 2, 8
  ARGV 3, 9
  mov ecx, [LOC]
  mov edx, [LOC + 4]
  mov eax, ecx
  neg eax
  cmovs eax, ecx                  ; |sum dx|
  mov esi, edx
  neg esi
  cmovs esi, edx                  ; |sum dy|
  neg ecx
  neg edx
  VAL edi, 10
  cmp eax, esi
  jbe .mostly_vertical
  ARG 4, edi
  ARG 5, edx
  jmp .flex1_draw
.mostly_vertical:
  ARG 4, ecx
  ARG 5, edi
.flex1_draw:
  call cff_curve
  jmp .cleared

.callsubr:
  mov r15, [rbx + T_FONT]
  mov r15, [r15 + F_LSUBRS]
  jmp .call
.callgsubr:
  mov r15, [rbx + T_FONT]
  mov r15, [r15 + F_GSUBRS]
.call:
  test r15, r15
  jz .stop
  mov ecx, [rbx + T_N]
  dec ecx
  js .stop
  mov [rbx + T_N], ecx
  mov r14d, [rbx + rcx * 4 + T_STACK]
  sar r14d, 16
  cmp dword [rbx + T_DEPTH], MAX_CALLS
  jae .stop
  mov rdi, r15
  mov rax, [rbx + T_FONT]
  mov rsi, [rax + F_CFFEND]
  call cff_index
  cmp eax, -1
  je .stop
  mov ecx, 107                    ; the bias grows with the number of them
  cmp eax, 1240
  jb .biased
  mov ecx, 1131
  cmp eax, 33900
  jb .biased
  mov ecx, 32768
.biased:
  lea edx, [r14 + rcx]
  mov rdi, r15
  mov rax, [rbx + T_FONT]
  mov rsi, [rax + F_CFFEND]
  call cff_item
  test rax, rax
  jz .stop
  inc dword [rbx + T_DEPTH]
  mov rdi, rax
  mov rsi, rdx
  call cs_run
  dec dword [rbx + T_DEPTH]
  test eax, eax
  jz .stop
  jmp .next

.cleared:
  mov dword [rbx + T_N], 0
  jmp .next
.returned:
  mov eax, 1
  EPILOG
.stop:
  xor eax, eax
  EPILOG
ENDPROC cs_run

; cff_glyph(rbx=state with T_FONT and T_CTX set, esi=glyph) -> eax=1 it exists
PROC cff_glyph
  mov r12d, esi
  mov dword [rbx + T_N], 0
  mov dword [rbx + T_X], 0
  mov dword [rbx + T_Y], 0
  mov dword [rbx + T_OPEN], 0
  mov dword [rbx + T_STEMS], 0
  mov dword [rbx + T_BUDGET], BUDGET
  mov dword [rbx + T_DEPTH], 0
  mov dword [rbx + T_MINX], 0x7FFFFFFF
  mov dword [rbx + T_MINY], 0x7FFFFFFF
  mov dword [rbx + T_MAXX], 0x80000000
  mov dword [rbx + T_MAXY], 0x80000000
  mov rax, [rbx + T_FONT]
  mov rdi, [rax + F_CHARSTRINGS]
  mov rsi, [rax + F_CFFEND]
  mov edx, r12d
  call cff_item
  test rax, rax
  jz .none
  mov rdi, rax
  mov rsi, rdx
  call cs_run
  call cff_close
  mov eax, 1
  EPILOG
.none:
  xor eax, eax
  EPILOG
ENDPROC cff_glyph

; cff_bounds(rdi=font, esi=glyph, rdx=10 bytes) -> rax=rdx filled in like the
; head of a TrueType glyph (big-endian xMin yMin xMax yMax from byte 2), or 0
; for a blank glyph
PROC cff_bounds, T_SIZE + 16
  mov r12, rdx
  mov r13d, esi
  lea rbx, [LOC + 16]
  mov [rbx + T_FONT], rdi
  mov qword [rbx + T_CTX], 0
  mov esi, r13d
  call cff_glyph
  test eax, eax
  jz .blank
  mov eax, [rbx + T_MINX]
  cmp eax, [rbx + T_MAXX]
  jg .blank
%macro EDGE 3                     ; field, byte offset, rounding
  mov eax, [rbx + %1]
  add eax, %3
  sar eax, 16
  mov ecx, 32767
  cmp eax, ecx
  cmovg eax, ecx
  rol ax, 8
  mov [r12 + %2], ax
%endmacro
  EDGE T_MINX, 2, 0
  EDGE T_MINY, 4, 0
  EDGE T_MAXX, 6, 0xFFFF
  EDGE T_MAXY, 8, 0xFFFF
  mov rax, r12
  EPILOG
.blank:
  xor eax, eax
  EPILOG
ENDPROC cff_bounds

; cff_draw(rdi=raster context, esi=glyph)
PROC cff_draw, T_SIZE + 16
  mov r13d, esi
  lea rbx, [LOC + 16]
  mov [rbx + T_CTX], rdi
  mov rax, [rdi + R_FONT]
  mov [rbx + T_FONT], rax
  mov esi, r13d
  call cff_glyph
  EPILOG
ENDPROC cff_draw
