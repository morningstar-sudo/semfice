; The list of installed font families that opens under the ribbon: one row for
; the built-in Noto Sans, then one for each family (see fontlist.asm).
;   fontmenu_open()                      show it
;   fontmenu_is_open() -> eax
;   fontmenu_close()
;   fontmenu_wheel(edi=rows down, negative up, esi=window height)
;   fontmenu_click(edi=x, esi=y, rcx=64 bytes for the name) -> eax=1: a family was
;       chosen (its name is in the buffer, "" for the built-in one), 0: it only closed
;   fontmenu_draw(rdi=command buffer, esi=window height)
%include "inc/abi.inc"
%include "inc/ui.inc"
extern cmd_rect
extern cmd_text
extern cmd_font_size
extern g_tokens
extern fonts_scan
extern fonts_name

%define MENU_X     200
%define MENU_W     320
%define MENU_ROW   22
%define BAR_H      24                         ; the status bar below

section .rodata
s_builtin:   db "Noto Sans (built in)", 0

section .bss
alignb 8
fm_open:     resd 1
fm_top:      resd 1
fm_rows:     resd 1

section .text

PROC fontmenu_open
  call fonts_scan
  inc eax                         ; the built-in one comes first
  mov [fm_rows], eax
  mov dword [fm_top], 0
  mov dword [fm_open], 1
  EPILOG
ENDPROC fontmenu_open

LEAF fontmenu_is_open
  mov eax, [fm_open]
  ret

LEAF fontmenu_close
  mov dword [fm_open], 0
  ret

; fm_visible(edi=window height) -> eax: rows that fit
LEAF fm_visible
  mov eax, edi
  sub eax, RIBBON_H + BAR_H + 8
  jns .some
  xor eax, eax
.some:
  xor edx, edx
  mov ecx, MENU_ROW
  div ecx
  ret

PROC fontmenu_wheel
  mov ebx, edi
  mov edi, esi
  call fm_visible
  mov ecx, [fm_rows]
  sub ecx, eax                    ; the last first row
  jns .range
  xor ecx, ecx
.range:
  mov edx, [fm_top]
  add edx, ebx
  cmp edx, ecx
  cmovg edx, ecx
  xor eax, eax
  test edx, edx
  cmovs edx, eax
  mov [fm_top], edx
  EPILOG
ENDPROC fontmenu_wheel

PROC fontmenu_click
  mov r12d, edi
  mov r13d, esi
  mov r14, rcx
  mov dword [fm_open], 0
  sub r12d, MENU_X
  cmp r12d, MENU_W
  jae .none
  mov eax, r13d
  sub eax, RIBBON_H + 4
  js .none
  xor edx, edx
  mov ecx, MENU_ROW
  div ecx
  add eax, [fm_top]
  cmp eax, [fm_rows]
  jae .none
  mov ebx, eax
  mov byte [r14], 0
  test ebx, ebx
  jz .chosen
  lea edi, [rbx - 1]
  call fonts_name
  mov rsi, rax
  mov rdi, r14
  mov ecx, 63
.copy:
  mov al, [rsi]
  mov [rdi], al
  test al, al
  jz .chosen
  inc rsi
  inc rdi
  dec ecx
  jnz .copy
  mov byte [rdi], 0
.chosen:
  mov eax, 1
  EPILOG
.none:
  xor eax, eax
  EPILOG
ENDPROC fontmenu_click

PROC fontmenu_draw
  cmp dword [fm_open], 0
  je .done
  mov r15, rdi
  mov edi, esi
  call fm_visible
  mov r14d, eax                   ; rows shown
  mov ecx, [fm_rows]
  cmp r14d, ecx
  cmova r14d, ecx
  mov rdi, r15
  mov esi, MENU_X - 1
  mov edx, RIBBON_H - 1
  mov ecx, MENU_W + 2
  imul r8d, r14d, MENU_ROW
  add r8d, 10
  mov r9d, [g_tokens + TK_BORDER * 4]
  call cmd_rect
  mov rdi, r15
  mov esi, MENU_X
  mov edx, RIBBON_H
  mov ecx, MENU_W
  imul r8d, r14d, MENU_ROW
  add r8d, 8
  mov r9d, [g_tokens + TK_PAPER * 4]
  call cmd_rect
  mov rdi, r15
  mov esi, 14
  call cmd_font_size
  xor r12d, r12d                  ; row on screen
.row:
  cmp r12d, r14d
  jae .done
  mov r13d, [fm_top]
  add r13d, r12d
  lea rbx, [s_builtin]
  test r13d, r13d
  jz .label
  lea edi, [r13 - 1]
  call fonts_name
  mov rbx, rax
.label:
  xor r8d, r8d                    ; its length
.length:
  cmp byte [rbx + r8], 0
  je .measured
  inc r8d
  jmp .length
.measured:
  mov rdi, r15
  mov esi, MENU_X + 10
  imul edx, r12d, MENU_ROW
  add edx, RIBBON_H + 20
  mov rcx, rbx
  mov r9d, [g_tokens + TK_INK * 4]
  call cmd_text
  inc r12d
  jmp .row
.done:
  EPILOG
ENDPROC fontmenu_draw
