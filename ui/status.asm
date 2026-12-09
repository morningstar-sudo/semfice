; Controls every status bar has: the input method at the left, and zoom (minus,
; slider, plus, percentage) at the right, with an optional page view switch.
; Drawing and hit testing are one pass.
%include "inc/abi.inc"
%include "inc/ui.inc"
extern cmd_rect
extern cmd_text
extern cmd_font_size
extern draw_icon
extern ui_icon
extern ui_pointer_at
extern fmt_dec
extern g_tokens

%define STATUS_H   24
%define IME_W      84
%define PCT_W      46
%define SIGN_W     20
%define TRACK_W    96
%define KNOB_W     6

section .rodata
steps:    dd 75, 100, 125, 150, 200
%define STEPS 5
s_en:     db "EN", 0
s_telex:  db "VI - Telex", 0
s_vni:    db "VI - VNI", 0

section .bss
s_number: resb 24

section .text

%define S_CMDS  LOC
%define S_W     LOC + 8
%define S_TOP   LOC + 12
%define S_MX    LOC + 16
%define S_MY    LOC + 20
%define S_HIT   LOC + 24
%define S_FLAGS LOC + 28
%define S_ZOOM  LOC + 32
%define S_X     LOC + 36
%define S_IME   LOC + 40

; over(esi=x, edx=width) with the pointer in the bar -> eax=1
; (uses r8d=pointer x, r9d=pointer y, ecx=top of the bar)
LEAF over
  xor eax, eax
  cmp r9d, ecx
  jl .done
  add ecx, STATUS_H
  cmp r9d, ecx
  jge .done
  mov ecx, r8d
  sub ecx, esi
  cmp ecx, edx
  jae .done
  mov eax, 1
.done:
  ret

%macro OVER 2                     ; x, width
  mov esi, %1
  mov edx, %2
  mov ecx, [S_TOP]
  mov r8d, [S_MX]
  mov r9d, [S_MY]
  call over
%endmacro
%macro SRECT 5                    ; x, y, w, h, token
  mov rdi, [S_CMDS]
  mov esi, %1
  mov edx, %2
  mov ecx, %3
  mov r8d, %4
  mov r9d, [g_tokens + %5 * 4]
  call cmd_rect
%endmacro

; status_text(rdi=buffer, esi=x, edx=baseline, rcx=cstr)
PROC status_text
  mov rbx, rdi
  xor r8d, r8d
.length:
  cmp byte [rcx + r8], 0
  je .draw
  inc r8
  jmp .length
.draw:
  mov rdi, rbx
  mov r9d, [g_tokens + TK_STATUS_INK * 4]
  call cmd_text
  EPILOG
ENDPROC status_text

; ui_zoom_step(edi=0..4) -> eax=percent
LEAF ui_zoom_step
  mov eax, 4
  cmp edi, eax
  cmova edi, eax
  lea rax, [steps]
  mov eax, [rax + rdi * 4]
  ret

; ui_status(rdi=command buffer or 0, esi=width, edx=height of the window,
;           ecx=input method 0..2, r8d=zoom step 0..4,
;           r9d=1 to show the page view switch)
; -> eax=what the pointer is on: CMD_IME, CMD_PAGES, CMD_ZOOMIN, CMD_ZOOMOUT,
;    UI_ZOOM_BASE + step on the slider, or 0
PROC ui_status, 64
  mov [S_CMDS], rdi
  mov [S_W], esi
  sub edx, STATUS_H
  mov [S_TOP], edx
  mov [S_IME], ecx
  mov [S_ZOOM], r8d
  mov [S_FLAGS], r9d
  mov dword [S_HIT], 0
  call ui_pointer_at
  mov [S_MX], eax
  mov [S_MY], edx
  cmp qword [S_CMDS], 0
  je .ime
  mov rdi, [S_CMDS]
  mov esi, 12
  call cmd_font_size

.ime:
  mov dword [S_X], 4
  test dword [S_FLAGS], 2 | 4     ; compact: the button at the right
  jz .ime_here
  mov eax, [S_W]
  sub eax, IME_W + 4
  mov [S_X], eax
.ime_here:
  OVER [S_X], IME_W
  test eax, eax
  jz .ime_draw
  mov dword [S_HIT], CMD_IME
.ime_draw:
  cmp qword [S_CMDS], 0
  je .zoom
  test eax, eax
  jz .ime_label
  mov r15d, [S_TOP]
  add r15d, 3
  SRECT [S_X], r15d, IME_W, STATUS_H - 6, TK_ACCENT
.ime_label:
  lea rcx, [s_en]
  cmp dword [S_IME], 1
  jne .not_telex
  lea rcx, [s_telex]
.not_telex:
  cmp dword [S_IME], 2
  jne .not_vni
  lea rcx, [s_vni]
.not_vni:
  mov rdi, [S_CMDS]
  mov esi, [S_X]
  add esi, 8
  mov edx, [S_TOP]
  add edx, 17
  call status_text
  test dword [S_FLAGS], 4         ; compact with zoom: the slider left of the button
  jnz .zoom
  test dword [S_FLAGS], 2
  jnz .done

.zoom:
  ; the percentage
  mov eax, [S_W]
  sub eax, PCT_W
  test dword [S_FLAGS], 4
  jz .placed
  sub eax, IME_W + 8
.placed:
  mov [S_X], eax
  cmp qword [S_CMDS], 0
  je .plus
  mov edi, [S_ZOOM]
  call ui_zoom_step
  mov esi, eax
  lea rdi, [s_number]
  call fmt_dec                    ; rax=end
  mov word [rax], '%'
  mov rdi, [S_CMDS]
  mov esi, [S_X]
  add esi, 6
  mov edx, [S_TOP]
  add edx, 17
  lea rcx, [s_number]
  call status_text
.plus:
  sub dword [S_X], SIGN_W
  OVER [S_X], SIGN_W
  test eax, eax
  jz .plus_draw
  mov dword [S_HIT], CMD_ZOOMIN
.plus_draw:
  cmp qword [S_CMDS], 0
  je .track
  mov r15d, [S_TOP]
  add r15d, 11
  mov r14d, [S_X]
  add r14d, 5
  SRECT r14d, r15d, 9, 1, TK_STATUS_INK
  mov r15d, [S_TOP]
  add r15d, 7
  add r14d, 4
  SRECT r14d, r15d, 1, 9, TK_STATUS_INK
.track:
  sub dword [S_X], TRACK_W
  OVER [S_X], TRACK_W
  test eax, eax
  jz .track_draw
  mov eax, [S_MX]                 ; the notch nearest the pointer
  sub eax, [S_X]
  imul eax, eax, STEPS
  xor edx, edx
  mov ecx, TRACK_W
  div ecx
  add eax, UI_ZOOM_BASE
  mov [S_HIT], eax
.track_draw:
  cmp qword [S_CMDS], 0
  je .minus
  mov r15d, [S_TOP]
  add r15d, 11
  mov r14d, [S_X]
  add r14d, TRACK_W / STEPS / 2
  SRECT r14d, r15d, TRACK_W - TRACK_W / STEPS, 1, TK_STATUS_INK
  mov eax, [S_ZOOM]
  imul eax, eax, TRACK_W / STEPS
  add eax, [S_X]
  add eax, (TRACK_W / STEPS - KNOB_W) / 2
  mov r14d, eax
  mov r15d, [S_TOP]
  add r15d, 5
  SRECT r14d, r15d, KNOB_W, 13, TK_STATUS_INK
.minus:
  sub dword [S_X], SIGN_W
  OVER [S_X], SIGN_W
  test eax, eax
  jz .minus_draw
  mov dword [S_HIT], CMD_ZOOMOUT
.minus_draw:
  cmp qword [S_CMDS], 0
  je .pages
  mov r15d, [S_TOP]
  add r15d, 11
  mov r14d, [S_X]
  add r14d, 6
  SRECT r14d, r15d, 9, 1, TK_STATUS_INK
.pages:
  test dword [S_FLAGS], 1
  jz .done
  sub dword [S_X], 28
  OVER [S_X], 24
  mov r14d, eax
  test eax, eax
  jz .pages_draw
  mov dword [S_HIT], CMD_PAGES
.pages_draw:
  cmp qword [S_CMDS], 0
  je .done
  test r14d, r14d
  jz .pages_icon
  mov r15d, [S_TOP]
  add r15d, 3
  SRECT [S_X], r15d, 24, STATUS_H - 6, TK_ACCENT
.pages_icon:
  mov edi, CMD_PAGES
  call ui_icon
  lea rcx, [rax + 1]
  mov rdi, [S_CMDS]
  mov esi, [S_X]
  add esi, 4
  mov edx, [S_TOP]
  add edx, 4
  mov r8d, [g_tokens + TK_STATUS_INK * 4]
  call draw_icon
.done:
  mov eax, [S_HIT]
  EPILOG
ENDPROC ui_status

EXPORT of_ui_status, ui_status
