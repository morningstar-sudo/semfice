; The fill handle (included by main.asm): a small square at the bottom right of
; the selection. Dragging it down or to the right extends the selection, and
; on release the source cells are copied into the new ones (relative references
; move as they do when pasting), repeating the source if it is shorter.

%define HANDLE    7               ; its size in pixels

section .bss
alignb 4
fill_drag:    resd 1              ; 1 while the handle is held
fill_src:     resd 4              ; the selection when it was picked up

section .text

; handle_corner(rdi=4 dwords of a selection) -> eax=x, edx=y of its bottom
; right corner, or eax=-1 when that is not on the screen
PROC handle_corner
  mov rbx, rdi
  mov eax, [rbx + 12]             ; last column
  cmp eax, [frozen_cols]
  jb .col_slot
  sub eax, [left_col]
  jb .hidden
  add eax, [frozen_cols]
.col_slot:
  mov r12d, eax
  call grid_cols
  cmp r12d, eax
  jae .hidden
  mov eax, [rbx + 8]              ; last row
  cmp eax, [frozen_rows]
  jb .row_slot
  sub eax, [top_row]
  jb .hidden
  add eax, [frozen_rows]
.row_slot:
  mov r12d, eax
  call grid_rows
  cmp r12d, eax
  jae .hidden
  mov edi, [rbx + 12]
  call column_x
  mov r13d, eax
  mov edi, [rbx + 12]
  call width_of
  add r13d, eax                   ; x
  mov edi, [rbx + 8]
  call row_y
  mov r14d, eax
  mov edi, [rbx + 8]
  call height_of
  add r14d, eax                   ; y
  mov eax, r13d
  mov edx, r14d
  EPILOG
.hidden:
  mov eax, -1
  EPILOG
ENDPROC handle_corner

PROC draw_fill_handle, 32
  cmp dword [editing], 0
  jne .done
  lea rdi, [LOC]
  call selection
  lea rdi, [LOC]
  call handle_corner
  cmp eax, -1
  je .done
  mov r12d, eax
  mov r13d, edx
  lea ebx, [r13 - HANDLE + 1]
  lea esi, [r12 - HANDLE + 1]
  RECT esi, ebx, HANDLE, HANDLE, 0xFFFFFFFF          ; a white edge
  lea esi, [r12 - HANDLE + 2]
  lea ebx, [r13 - HANDLE + 2]
  RECT esi, ebx, HANDLE - 2, HANDLE - 2, [g_tokens + TK_ACCENT * 4]
.done:
  EPILOG
ENDPROC draw_fill_handle

; fill_hit(edi=x, esi=y) -> eax=1 if the pointer is on the handle
PROC fill_hit, 32
  mov r14d, edi
  mov r15d, esi
  cmp dword [editing], 0
  jne .no
  lea rdi, [LOC]
  call selection
  lea rdi, [LOC]
  call handle_corner
  cmp eax, -1
  je .no
  sub eax, r14d
  add eax, HANDLE
  cmp eax, HANDLE + 4
  ja .no
  sub edx, r15d
  add edx, HANDLE
  cmp edx, HANDLE + 4
  ja .no
  mov eax, 1
  EPILOG
.no:
  xor eax, eax
  EPILOG
ENDPROC fill_hit

; fill_start(): the handle was pressed
PROC fill_start
  lea rdi, [fill_src]
  call selection
  mov dword [fill_drag], 1
  EPILOG
ENDPROC fill_start

; fill_to(edi=x, esi=y): the selection grows over the cell under the pointer,
; down or to the right (whichever the pointer is further in)
PROC fill_to
  call cell_at                    ; eax=row, edx=column
  mov r12d, eax
  mov r13d, edx
  mov eax, [fill_src + 4]         ; the source: top left kept as the anchor
  mov [anc_col], eax
  mov eax, [fill_src]
  mov [anc_row], eax
  mov r8d, [fill_src + 8]         ; the source's bottom right
  mov r9d, [fill_src + 12]
  mov eax, r12d
  sub eax, r8d                    ; rows beyond it
  mov edx, r13d
  sub edx, r9d                    ; columns beyond it
  cmp eax, 0
  jg .vertical_or_not
  cmp edx, 0
  jg .horizontal
  mov [cur_row], r8d              ; nothing beyond: just the source
  mov [cur_col], r9d
  EPILOG
.vertical_or_not:
  cmp edx, eax
  jg .horizontal
  mov [cur_row], r12d
  mov [cur_col], r9d
  EPILOG
.horizontal:
  mov [cur_row], r8d
  mov [cur_col], r13d
  EPILOG
ENDPROC fill_to

; fill_finish(): the mouse button is up: copy into the cells the selection
; grew over
PROC fill_finish, 48
  %define F_SEL LOC
  cmp dword [fill_drag], 0
  je .done
  mov dword [fill_drag], 0
  lea rdi, [F_SEL]
  call selection
  lea rdi, [F_SEL]
  call cells_in
  cmp rax, CLIP_CELLS
  ja .done
  mov eax, [F_SEL + 8]
  cmp eax, [fill_src + 8]
  ja .down
  mov eax, [F_SEL + 12]
  cmp eax, [fill_src + 12]
  jbe .done
  ; to the right: every row of the source, into the columns after it
  call begin_action
  mov r14d, [fill_src]            ; row
.right_row:
  cmp r14d, [fill_src + 8]
  ja .done
  mov r15d, [fill_src + 12]
  inc r15d                        ; column
.right_cell:
  cmp r15d, [F_SEL + 12]
  ja .right_next
  mov eax, r15d
  sub eax, [fill_src + 4]
  xor edx, edx
  mov ecx, [fill_src + 12]
  sub ecx, [fill_src + 4]
  inc ecx
  div ecx                         ; which source column repeats here
  add edx, [fill_src + 4]
  mov esi, edx                    ; source column
  mov edi, r14d                   ; source row
  mov edx, r14d                   ; row to
  mov ecx, r15d                   ; column to
  call copy_one_cell
  inc r15d
  jmp .right_cell
.right_next:
  inc r14d
  jmp .right_row
.down:
  call begin_action
  mov r15d, [fill_src + 4]        ; column
.down_column:
  cmp r15d, [fill_src + 12]
  ja .done
  mov r14d, [fill_src + 8]
  inc r14d                        ; row
.down_cell:
  cmp r14d, [F_SEL + 8]
  ja .down_next
  mov eax, r14d
  sub eax, [fill_src]
  xor edx, edx
  mov ecx, [fill_src + 8]
  sub ecx, [fill_src]
  inc ecx
  div ecx
  add edx, [fill_src]
  mov edi, edx                    ; source row
  mov esi, r15d
  mov edx, r14d
  mov ecx, r15d
  call copy_one_cell
  inc r14d
  jmp .down_cell
.down_next:
  inc r15d
  jmp .down_column
.done:
  EPILOG
ENDPROC fill_finish

; copy_one_cell(edi=source row, esi=source column, edx=row to, ecx=column to):
; one cell and its style, as a step of the action
PROC copy_one_cell, 16
  mov r12d, edi                   ; source row
  mov r13d, esi                   ; source column
  mov r14d, edx                   ; row to
  mov r15d, ecx                   ; column to
  mov edi, r14d
  mov esi, r15d
  call record
  mov rbx, rax
  mov rdi, [sheet]
  mov esi, r12d
  mov edx, r13d
  mov ecx, r14d
  mov r8d, r15d
  call sheet_copy
  mov rdi, rbx
  call recorded
  mov rdi, [sheet]
  mov esi, r12d
  mov edx, r13d
  call sheet_style
  mov edx, eax
  mov edi, r14d
  mov esi, r15d
  call restyle_cell
  EPILOG
ENDPROC copy_one_cell
