; Sort A-Z and Z-A (included by main.asm): the selected rows, or the block
; around the cursor with a header row left in place, by the cursor's column.
; Whole rows of the block move, with their styles; relative references in
; formulas move with them; it is one undo step.

%define SORT_MAX   65536          ; cells in one sort
%define VAL_BYTES  40             ; a value (see formula.asm)
%define K_TEXT     0              ; what is kept of each cell
%define K_LEN      8
%define K_STYLE    16
%define K_ENTRY    24

section .rodata
s_sortbig:  db "Too many cells to sort at once", 0

section .bss
alignb 8
sort_values:  resq 1
sort_order:   resq 1
sort_cells:   resq 1
sort_row0:    resd 1
sort_row1:    resd 1
sort_col0:    resd 1
sort_col1:    resd 1
sort_rows_n:  resd 1
sort_cols_n:  resd 1
sort_formula: resb TEXT_MAX * 3

section .text

; filled(edi=row, esi=column) -> eax=1 if the cell holds something
PROC filled
  lea rdx, [cell_buf]
  call typed
  test rax, rax
  setnz al
  movzx eax, al
  EPILOG
ENDPROC filled

; column_used(edi=column) -> eax=1 if it has a cell in the block's rows
PROC column_used
  mov r12d, edi
  mov r13d, [sort_row0]
.row:
  cmp r13d, [sort_row1]
  ja .no
  mov edi, r13d
  mov esi, r12d
  call filled
  test eax, eax
  jnz .done
  inc r13d
  jmp .row
.no:
  xor eax, eax
.done:
  EPILOG
ENDPROC column_used

; find_block(): the rows around the cursor that its column holds without a
; gap, and the columns next to it that those rows use
PROC find_block
  mov r12d, [cur_row]
  mov r13d, [cur_col]
  mov r14d, r12d                  ; top
.up:
  test r14d, r14d
  jz .down_from
  lea edi, [r14 - 1]
  mov esi, r13d
  call filled
  test eax, eax
  jz .down_from
  dec r14d
  mov eax, r12d
  sub eax, r14d
  cmp eax, SORT_MAX
  jb .up
.down_from:
  mov r15d, r12d                  ; bottom
.down:
  lea edi, [r15 + 1]
  mov esi, r13d
  call filled
  test eax, eax
  jz .rows_known
  inc r15d
  mov eax, r15d
  sub eax, r14d
  cmp eax, SORT_MAX
  jb .down
.rows_known:
  mov [sort_row0], r14d
  mov [sort_row1], r15d
  mov r12d, r13d                  ; left
.left:
  test r12d, r12d
  jz .right_from
  lea edi, [r12 - 1]
  call column_used
  test eax, eax
  jz .right_from
  dec r12d
  jmp .left
.right_from:
  mov [sort_col0], r12d
  mov r12d, r13d
.right:
  lea edi, [r12 + 1]
  call column_used
  test eax, eax
  jz .columns_known
  inc r12d
  mov eax, r12d
  sub eax, r13d
  cmp eax, 256
  jb .right
.columns_known:
  mov [sort_col1], r12d
  EPILOG
ENDPROC find_block

; has_header() -> eax=1 when the block's first row is all text and the row
; under it has a number
PROC has_header, 48
  mov r13d, [sort_col0]
  xor r15d, r15d                  ; saw a number below
.column:
  cmp r13d, [sort_col1]
  ja .done
  mov rdi, [sheet]
  mov esi, [sort_row0]
  mov edx, r13d
  lea rcx, [LOC]
  call load_cell
  cmp byte [LOC], T_EMPTY
  je .below
  cmp byte [LOC], T_STRING
  jne .no
.below:
  mov rdi, [sheet]
  mov esi, [sort_row0]
  inc esi
  mov edx, r13d
  lea rcx, [LOC]
  call load_cell
  cmp byte [LOC], T_NUMBER
  jne .next
  mov r15d, 1
.next:
  inc r13d
  jmp .column
.done:
  mov eax, r15d
  EPILOG
.no:
  xor eax, eax
  EPILOG
ENDPROC has_header

; kept(edi=row of the block, esi=column of the block) -> rax=its entry
LEAF kept
  mov eax, edi
  imul eax, [sort_cols_n]
  add eax, esi
  imul rax, rax, K_ENTRY
  add rax, [sort_cells]
  ret

; sort_block(edi=0 ascending, 1 descending)
PROC sort_block, 48
  %define O_DOWN LOC
  %define O_R    LOC + 4
  %define O_C    LOC + 8
  %define O_SEL  LOC + 16         ; 4 dwords
  mov [O_DOWN], edi
  call commit
  mov qword [sort_values], 0
  mov qword [sort_order], 0
  mov qword [sort_cells], 0
  mov rdi, [sheet]
  call sheet_recalc
  lea rdi, [O_SEL]
  call selection
  mov eax, [O_SEL]
  cmp eax, [O_SEL + 8]
  je .block
  mov [sort_row0], eax
  mov eax, [O_SEL + 4]
  mov [sort_col0], eax
  mov eax, [O_SEL + 8]
  mov [sort_row1], eax
  mov eax, [O_SEL + 12]
  mov [sort_col1], eax
  jmp .sized
.block:
  call find_block
  mov eax, [sort_row0]
  cmp eax, [sort_row1]
  jae .done
  call has_header
  add [sort_row0], eax
.sized:
  mov eax, [sort_row1]
  sub eax, [sort_row0]
  jbe .done                       ; fewer than two rows
  cmp eax, SORT_MAX
  jae .too_big
  inc eax
  mov [sort_rows_n], eax
  mov ecx, [sort_col1]
  sub ecx, [sort_col0]
  cmp ecx, SORT_MAX
  jae .too_big
  inc ecx
  mov [sort_cols_n], ecx
  imul rax, rcx
  cmp rax, SORT_MAX
  ja .too_big
  imul rdi, rax, K_ENTRY
  call heap_alloc
  test rax, rax
  jz .done
  mov [sort_cells], rax
  mov edi, [sort_rows_n]
  imul rdi, rdi, VAL_BYTES
  call heap_alloc
  test rax, rax
  jz .free
  mov [sort_values], rax
  mov edi, [sort_rows_n]
  shl rdi, 2
  call heap_alloc
  test rax, rax
  jz .free
  mov [sort_order], rax

  ; what to sort by, and what every cell holds
  mov dword [O_R], 0
.read_row:
  mov eax, [O_R]
  cmp eax, [sort_rows_n]
  jae .read_done
  imul rcx, rax, VAL_BYTES
  add rcx, [sort_values]
  mov rdi, [sheet]
  mov esi, [sort_row0]
  add esi, eax
  mov edx, [cur_col]
  call load_cell
  mov dword [O_C], 0
.read_cell:
  mov eax, [O_C]
  cmp eax, [sort_cols_n]
  jae .read_next
  mov edi, [sort_row0]
  add edi, [O_R]
  mov esi, [sort_col0]
  add esi, [O_C]
  lea rdx, [cell_buf]
  call typed
  mov r12, rax
  lea rdi, [cell_buf]
  mov rsi, rax
  call keep
  mov r13, rax
  mov rdi, [sheet]
  mov esi, [sort_row0]
  add esi, [O_R]
  mov edx, [sort_col0]
  add edx, [O_C]
  call sheet_style
  mov r14d, eax
  mov edi, [O_R]
  mov esi, [O_C]
  call kept
  mov [rax + K_TEXT], r13
  mov [rax + K_LEN], r12
  mov [rax + K_STYLE], r14
  inc dword [O_C]
  jmp .read_cell
.read_next:
  inc dword [O_R]
  jmp .read_row
.read_done:
  mov rdi, [sort_values]
  mov esi, [sort_rows_n]
  mov edx, [O_DOWN]
  mov rcx, [sort_order]
  call sort_rows
  test eax, eax
  jz .free_texts
  call begin_action
  mov dword [O_R], 0
.write_row:
  mov eax, [O_R]
  cmp eax, [sort_rows_n]
  jae .free_texts
  mov rcx, [sort_order]
  cmp [rcx + rax * 4], eax
  je .write_next                  ; this row stays
  mov dword [O_C], 0
.write_cell:
  mov eax, [O_C]
  cmp eax, [sort_cols_n]
  jae .write_next
  mov rcx, [sort_order]
  mov eax, [O_R]
  mov r15d, [rcx + rax * 4]       ; the row that comes here
  mov edi, r15d
  mov esi, [O_C]
  call kept
  mov rbx, rax
  mov r12, [rbx + K_TEXT]
  mov r13, [rbx + K_LEN]
  test r13, r13
  jz .put
  cmp byte [r12], '='
  jne .put
  mov rdi, r12
  mov rsi, r13
  mov edx, [O_R]
  sub edx, r15d
  xor ecx, ecx
  lea r8, [sort_formula]
  call shift_formula
  lea r12, [sort_formula]
  mov r13, rax
.put:
  mov edi, [sort_row0]
  add edi, [O_R]
  mov esi, [sort_col0]
  add esi, [O_C]
  mov rdx, r12
  mov rcx, r13
  call set_cell
  mov edi, [sort_row0]
  add edi, [O_R]
  mov esi, [sort_col0]
  add esi, [O_C]
  mov edx, [rbx + K_STYLE]
  call restyle_cell
  inc dword [O_C]
  jmp .write_cell
.write_next:
  inc dword [O_R]
  jmp .write_row
.free_texts:
  mov eax, [sort_rows_n]
  imul eax, [sort_cols_n]
  mov r12d, eax
  xor r13d, r13d
.free_text:
  cmp r13d, r12d
  jae .free
  imul rax, r13, K_ENTRY
  add rax, [sort_cells]
  mov rdi, [rax + K_TEXT]
  call heap_free
  inc r13d
  jmp .free_text
.free:
  mov rdi, [sort_cells]
  call heap_free
  mov rdi, [sort_values]
  call heap_free
  mov rdi, [sort_order]
  call heap_free
.done:
  EPILOG
.too_big:
  lea rax, [s_sortbig]
  mov [message], rax
  EPILOG
ENDPROC sort_block
