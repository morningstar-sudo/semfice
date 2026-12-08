; Stage 0 demo: a square follows the mouse, only the damaged area is redrawn.
;   demo                  interactive
;   demo selftest         verify pixels on screen, exit 0 when correct
;   demo selftest-noshm   same, forcing the X11 PutImage path
%include "inc/abi.inc"
%include "inc/gfx.inc"
extern cmd_new
extern cmd_reset
extern cmd_rect
extern gfx_execute
extern win_open
extern win_surface
extern win_present
extern win_wait_event
extern win_test_pointer
extern win_readback
extern win_disable_shm
extern win_close
extern win_set_topmost
extern cmd_text
extern cmd_font_size
extern asset_map
extern text_set_font

%define BG     0xFF202830
%define BOX    0xFFE0A030
%define HALF   20

section .rodata
title: db "semfice demo", 0
font_path: db "assets/fonts/NotoSans-Regular.ttf", 0
hello: db "Tiếng Việt: ắằẳẵặ đ"
hello_len equ $ - hello

section .bss
cmds:   resq 1
mx:     resd 1
my:     resd 1
damage: resd 4                    ; x, y, w, h
has_font: resd 1

section .text

; redraw(): record the scene, replay it inside `damage`, present it
PROC redraw
  call win_surface
  mov rbx, rax
  ; clamp damage to the surface
  xor eax, eax
  mov ecx, [damage]
  mov edx, ecx
  add edx, [damage + 8]
  test ecx, ecx
  cmovs ecx, eax
  cmp edx, [rbx + SF_W]
  cmovg edx, [rbx + SF_W]
  sub edx, ecx
  cmovs edx, eax
  mov [damage], ecx
  mov [damage + 8], edx
  mov ecx, [damage + 4]
  mov edx, ecx
  add edx, [damage + 12]
  test ecx, ecx
  cmovs ecx, eax
  cmp edx, [rbx + SF_H]
  cmovg edx, [rbx + SF_H]
  sub edx, ecx
  cmovs edx, eax
  mov [damage + 4], ecx
  mov [damage + 12], edx

  mov rdi, [cmds]
  call cmd_reset
  mov rdi, [cmds]
  xor esi, esi
  xor edx, edx
  mov ecx, [rbx + SF_W]
  mov r8d, [rbx + SF_H]
  mov r9d, BG
  call cmd_rect
  mov rdi, [cmds]
  mov esi, [mx]
  sub esi, HALF
  mov edx, [my]
  sub edx, HALF
  mov ecx, HALF * 2
  mov r8d, HALF * 2
  mov r9d, BOX
  call cmd_rect
  mov rdi, [cmds]
  mov esi, 16
  call cmd_font_size
  mov rdi, [cmds]
  mov esi, 12
  mov edx, 224
  lea rcx, [hello]
  mov r8d, hello_len
  mov r9d, 0xFFFFFFFF
  call cmd_text                   ; draws nothing without a font
  mov rdi, [cmds]
  mov rsi, rbx
  lea rdx, [damage]
  call gfx_execute
  mov edi, [damage]
  mov esi, [damage + 4]
  mov edx, [damage + 8]
  mov ecx, [damage + 12]
  call win_present
  EPILOG
ENDPROC redraw

PROC redraw_all
  call win_surface
  mov dword [damage], 0
  mov dword [damage + 4], 0
  mov ecx, [rax + SF_W]
  mov [damage + 8], ecx
  mov ecx, [rax + SF_H]
  mov [damage + 12], ecx
  call redraw
  EPILOG
ENDPROC redraw_all

; move_to(edi=x, esi=y): damage = union of old and new square
PROC move_to
  mov r12d, edi
  mov r13d, esi
  mov eax, [mx]
  mov ecx, eax
  cmp r12d, eax
  cmovl eax, r12d
  cmp r12d, ecx
  cmovg ecx, r12d
  sub ecx, eax
  sub eax, HALF
  add ecx, HALF * 2
  mov [damage], eax
  mov [damage + 8], ecx
  mov eax, [my]
  mov ecx, eax
  cmp r13d, eax
  cmovl eax, r13d
  cmp r13d, ecx
  cmovg ecx, r13d
  sub ecx, eax
  sub eax, HALF
  add ecx, HALF * 2
  mov [damage + 4], eax
  mov [damage + 12], ecx
  mov [mx], r12d
  mov [my], r13d
  call redraw
  EPILOG
ENDPROC move_to

%macro EXPECT 4                   ; x, y, colour, exit code
  mov edi, %1
  mov esi, %2
  call win_readback
  mov r15d, %4
  cmp eax, (%3 & 0x00FFFFFF)
  jne .fail
%endmacro

; app_main(rdi=argument) -> exit code
PROC app_main, 32
  xor r14d, r14d                  ; self test?
  cmp byte [rdi], 's'
  jne .open
  mov r14d, 1
  cmp byte [rdi + 8], '-'         ; "selftest-noshm"
  jne .open
  call win_disable_shm
.open:
  mov dword [mx], -100
  mov dword [my], -100
  call cmd_new
  mov [cmds], rax
  lea rdi, [font_path]            ; a missing asset must not stop the app
  call asset_map
  mov rdi, rax
  mov rsi, rdx
  call text_set_font
  mov [has_font], eax
  mov edi, 320
  mov esi, 240
  lea rdx, [title]
  call win_open
  test eax, eax
  jnz .no_window
  test r14d, r14d
  jz .loop
  call win_set_topmost            ; self test only: it reads the screen

.loop:
  lea rdi, [LOC]
  call win_wait_event
  mov eax, [LOC]
  cmp eax, EV_CLOSE
  je .closed
  cmp eax, EV_EXPOSE
  je .expose
  cmp eax, EV_RESIZE
  je .expose
  cmp eax, EV_MOUSEMOVE
  je .move
  jmp .loop
.expose:
  call redraw_all
  test r14d, r14d
  jz .loop
  cmp r14d, 1
  jne .loop
  mov r14d, 2                     ; inject the pointer once
  mov edi, 100
  mov esi, 80
  call win_test_pointer
  jmp .loop
.move:
  mov edi, [LOC + 4]
  mov esi, [LOC + 8]
  call move_to
  cmp r14d, 2
  jne .loop
  cmp dword [LOC + 4], 100
  jne .loop
  cmp dword [LOC + 8], 80
  jne .loop
  EXPECT 100, 80, BOX, 11
  EXPECT 81, 61, BOX, 12
  EXPECT 10, 10, BG, 13
  EXPECT 200, 200, BG, 14
  ; move again: the old square must be erased
  mov edi, 220
  mov esi, 150
  call move_to
  EXPECT 220, 150, BOX, 15
  EXPECT 100, 80, BG, 16
  mov r15d, 5                     ; everything but the font worked
  cmp dword [has_font], 0
  je .fail
  ; some text pixel must differ from the background
  mov r13d, 208
.scan_y:
  mov r12d, 12
.scan_x:
  mov edi, r12d
  mov esi, r13d
  call win_readback
  cmp eax, (BG & 0x00FFFFFF)
  jne .quit
  inc r12d
  cmp r12d, 60
  jb .scan_x
  inc r13d
  cmp r13d, 224
  jb .scan_y
  mov r15d, 17
  jmp .fail
.quit:
  call win_close
  xor eax, eax
  EPILOG
.closed:
  mov r15d, 4                     ; closed before the self test finished
  test r14d, r14d
  jnz .fail
  jmp .quit
.fail:
  call win_close
  mov eax, r15d
  EPILOG
.no_window:
  mov eax, 3
  EPILOG
ENDPROC app_main
