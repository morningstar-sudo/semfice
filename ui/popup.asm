; The menu that opens at the pointer on a right click: a short list of commands.
;   popup_open(edi=x, esi=y, rdx=items, ecx=how many, r8d=window width, r9d=height)
;       an item is 16 bytes: u32 command (0 for a rule between groups), u32 0, u64 label (a
;       NUL ended string)
;   popup_is_open() -> eax
;   popup_close()
;   popup_click(edi=x, esi=y) -> eax=the command picked (0 if none); the menu closes
;   popup_draw(rdi=command buffer)
%include "inc/abi.inc"
%include "inc/ui.inc"
extern cmd_rect
extern cmd_text
extern cmd_font_size
extern g_tokens
extern ui_pointer_at

%define POP_W    200
%define POP_ROW  26
%define POP_RULE 9

section .bss
alignb 8
p_items:   resq 1
p_count:   resd 1
p_open:    resd 1
p_x:       resd 1
p_y:       resd 1
p_h:       resd 1

section .text

PROC popup_open
  mov [p_items], rdx
  mov [p_count], ecx
  mov r12d, edi
  mov r13d, esi
  mov r14d, r8d
  mov r15d, r9d
  mov edi, ecx                          ; its height: the rows after the last
  mov ebx, ecx
  xor eax, eax
  xor r8d, r8d
.height:
  cmp r8d, ebx
  jae .measured
  mov edx, POP_ROW
  mov rcx, [p_items]
  mov r9d, r8d
  shl r9d, 4
  cmp dword [rcx + r9], 0
  jne .add
  mov edx, POP_RULE
.add:
  add eax, edx
  inc r8d
  jmp .height
.measured:
  add eax, 8
  mov [p_h], eax
  lea ecx, [r12 + POP_W]
  cmp ecx, r14d
  jle .x_ok
  mov r12d, r14d
  sub r12d, POP_W
.x_ok:
  test r12d, r12d
  jns .x_pos
  xor r12d, r12d
.x_pos:
  lea ecx, [r13 + rax]
  cmp ecx, r15d
  jle .y_ok
  mov r13d, r15d
  sub r13d, eax
.y_ok:
  test r13d, r13d
  jns .y_pos
  xor r13d, r13d
.y_pos:
  mov [p_x], r12d
  mov [p_y], r13d
  mov dword [p_open], 1
  EPILOG
ENDPROC popup_open

LEAF popup_is_open
  mov eax, [p_open]
  ret

LEAF popup_close
  mov dword [p_open], 0
  ret

; item_at(edi=x, esi=y) -> eax=the item under it, or -1
LEAF p_item_at
  sub edi, [p_x]
  cmp edi, POP_W
  jae .none
  sub esi, [p_y]
  sub esi, 4
  js .none
  mov rcx, [p_items]
  xor r8d, r8d
  xor eax, eax                          ; top of the item
.next:
  cmp r8d, [p_count]
  jae .none
  mov edx, POP_ROW
  mov r9d, r8d
  shl r9d, 4
  cmp dword [rcx + r9], 0
  jne .size
  mov edx, POP_RULE
.size:
  lea r10d, [rax + rdx]
  cmp esi, r10d
  jb .inside
  mov eax, r10d
  inc r8d
  jmp .next
.inside:
  mov eax, r8d
  ret
.none:
  mov eax, -1
  ret

PROC popup_click
  cmp dword [p_open], 0
  je .none
  mov dword [p_open], 0
  call p_item_at
  cmp eax, -1
  je .none
  shl eax, 4
  mov rcx, [p_items]
  mov eax, [rcx + rax]                  ; its command (0 for a rule)
  EPILOG
.none:
  xor eax, eax
  EPILOG
ENDPROC popup_click

PROC popup_draw
  cmp dword [p_open], 0
  je .done
  mov r15, rdi
  mov rdi, r15
  mov esi, [p_x]
  dec esi
  mov edx, [p_y]
  dec edx
  mov ecx, POP_W + 2
  mov r8d, [p_h]
  add r8d, 2
  mov r9d, [g_tokens + TK_BORDER * 4]
  call cmd_rect
  mov rdi, r15
  mov esi, [p_x]
  mov edx, [p_y]
  mov ecx, POP_W
  mov r8d, [p_h]
  mov r9d, [g_tokens + TK_PAPER * 4]
  call cmd_rect
  mov rdi, r15
  mov esi, 14
  call cmd_font_size
  call ui_pointer_at                    ; eax=x, edx=y of the pointer
  mov edi, eax
  mov esi, edx
  call p_item_at
  mov r14d, eax                         ; the hovered item
  xor r12d, r12d
  mov r13d, 4                           ; top of this item, from the menu's top
.item:
  cmp r12d, [p_count]
  jae .done
  mov rcx, [p_items]
  mov eax, r12d
  shl eax, 4
  mov edx, [rcx + rax]                  ; command
  mov rbx, [rcx + rax + 8]              ; label
  test edx, edx
  jz .rule
  cmp r12d, r14d
  jne .text
  mov rdi, r15
  mov esi, [p_x]
  mov edx, [p_y]
  add edx, r13d
  mov ecx, POP_W
  mov r8d, POP_ROW
  mov r9d, [g_tokens + TK_HOVER * 4]
  call cmd_rect
.text:
  xor r8d, r8d
.length:
  cmp byte [rbx + r8], 0
  je .measured
  inc r8d
  jmp .length
.measured:
  mov rdi, r15
  mov esi, [p_x]
  add esi, 14
  mov edx, [p_y]
  add edx, r13d
  add edx, 18
  mov rcx, rbx
  mov r9d, [g_tokens + TK_INK * 4]
  call cmd_text
  add r13d, POP_ROW
  inc r12d
  jmp .item
.rule:
  mov rdi, r15
  mov esi, [p_x]
  add esi, 8
  mov edx, [p_y]
  add edx, r13d
  add edx, 4
  mov ecx, POP_W - 16
  mov r8d, 1
  mov r9d, [g_tokens + TK_BORDER * 4]
  call cmd_rect
  add r13d, POP_RULE
  inc r12d
  jmp .item
.done:
  EPILOG
ENDPROC popup_draw

EXPORT of_popup_open, popup_open
EXPORT of_popup_is_open, popup_is_open
EXPORT of_popup_close, popup_close
EXPORT of_popup_click, popup_click
