; COUNTA, AND, OR, CONCAT, VLOOKUP and XLOOKUP. Each gets its arguments as
; values on the evaluation stack and leaves the result in the first of them.
; Ranges are walked only as far as the sheet has anything.
%include "inc/abi.inc"
%include "inc/sheet.inc"
extern load_cell
extern as_number
extern as_text
extern compare
extern set_error
extern set_number
extern intern
extern chunk_of

; a value on the stack (see formula.asm)
%define VAL_SIZE   40
%define V_TYPE     0
%define V_FROMREF  1
%define V_AUX      4
%define V_NUM      8
%define V_RANGE    16
%define V_SHEET    32
%define TEXT_MAX   8192

; a walk over a range, row by row
%define I_SHEET  0
%define I_ROW    8
%define I_COL    12
%define I_ROW1   16
%define I_COL0   20
%define I_COL1   24
%define I_AT_ROW 28               ; where the cell just given is
%define I_AT_COL 32
%define I_SIZE   40

section .bss
joined: resb TEXT_MAX * 2 + 64

section .text

; extent(rdi=sheet) -> eax=last row, edx=last column that any chunk reaches;
; both -1 for an empty sheet
LEAF extent
  mov eax, -1
  mov edx, -1
  mov r8, [rdi + SH_SLOTS]
  mov r9, [rdi + SH_CAP]
  test r8, r8
  jz .done
.slot:
  test r9, r9
  jz .done
  mov rcx, [r8]
  add r8, 16
  dec r9
  test rcx, rcx
  jz .slot
  dec rcx
  mov r10d, ecx                   ; column chunk
  shr rcx, 32                     ; row chunk
  shl ecx, 6
  or ecx, 63
  shl r10d, 6
  or r10d, 63
  cmp eax, -1
  je .row
  cmp ecx, eax
  jbe .column
.row:
  mov eax, ecx
.column:
  cmp edx, -1
  je .set
  cmp r10d, edx
  jbe .slot
.set:
  mov edx, r10d
  jmp .slot
.done:
  ret

; walk_start(rdi=range value, rsi=walk)
PROC walk_start
  mov rbx, rdi
  mov r12, rsi
  mov rdi, [rbx + V_SHEET]
  mov [r12 + I_SHEET], rdi
  call extent                     ; eax=last row, edx=last column
  mov ecx, [rbx + V_RANGE]
  mov [r12 + I_ROW], ecx
  mov ecx, [rbx + V_RANGE + 4]
  mov [r12 + I_COL], ecx
  mov [r12 + I_COL0], ecx
  cmp eax, -1
  je .empty
  mov ecx, [rbx + V_RANGE + 8]
  cmp ecx, eax
  cmova ecx, eax
  mov [r12 + I_ROW1], ecx
  mov ecx, [rbx + V_RANGE + 12]
  cmp ecx, edx
  cmova ecx, edx
  mov [r12 + I_COL1], ecx
  cmp ecx, [r12 + I_COL0]
  jae .done
.empty:                           ; nothing to visit
  mov dword [r12 + I_ROW], 1
  mov dword [r12 + I_ROW1], 0
.done:
  EPILOG
ENDPROC walk_start

; band_used(rdi=walk) -> eax=1 if some chunk holds rows like I_ROW within
; the columns of the walk
LEAF band_used
  mov eax, 1
  mov r8, [rdi + I_SHEET]
  mov r9, [r8 + SH_CAP]
  mov r8, [r8 + SH_SLOTS]
  mov r10d, [rdi + I_ROW]
  shr r10d, 6                     ; row chunk
  mov r11d, [rdi + I_COL0]
  shr r11d, 6
  mov esi, [rdi + I_COL1]
  shr esi, 6
.slot:
  test r9, r9
  jz .none
  mov rcx, [r8]
  add r8, 16
  dec r9
  test rcx, rcx
  jz .slot
  dec rcx
  mov edx, ecx                    ; column chunk
  shr rcx, 32
  cmp ecx, r10d
  jne .slot
  cmp edx, r11d
  jb .slot
  cmp edx, esi
  ja .slot
  ret
.none:
  xor eax, eax
  ret

; walk_next(rdi=walk, rsi=value out) -> eax=1 while there are cells. Blocks
; the sheet has nothing in are stepped over.
PROC walk_next
  mov rbx, rdi
  mov r12, rsi
.look:
  mov eax, [rbx + I_ROW]
  cmp eax, [rbx + I_ROW1]
  ja .none
  mov eax, [rbx + I_COL]
  cmp eax, [rbx + I_COL0]
  jne .in_row
  mov rdi, rbx
  call band_used
  test eax, eax
  jnz .in_row
  mov eax, [rbx + I_ROW]
  or eax, 63
  inc eax
  jz .none
  mov [rbx + I_ROW], eax
  jmp .look
.in_row:
  mov rdi, [rbx + I_SHEET]
  mov esi, [rbx + I_ROW]
  mov edx, [rbx + I_COL]
  call chunk_of
  test rax, rax
  jnz .cell
  mov eax, [rbx + I_COL]
  or eax, 63
  inc eax
  jz .next_row
  cmp eax, [rbx + I_COL1]
  ja .next_row
  mov [rbx + I_COL], eax
  jmp .look
.cell:
  mov rdi, [rbx + I_SHEET]
  mov esi, [rbx + I_ROW]
  mov edx, [rbx + I_COL]
  mov [rbx + I_AT_ROW], esi
  mov [rbx + I_AT_COL], edx
  mov rcx, r12
  call load_cell
  mov byte [r12 + V_FROMREF], 1
  mov r13d, 1
  mov eax, [rbx + I_COL]
  cmp eax, [rbx + I_COL1]
  jae .wrap
  inc dword [rbx + I_COL]
  jmp .got
.wrap:
  mov eax, [rbx + I_COL0]
  mov [rbx + I_COL], eax
  inc dword [rbx + I_ROW]
.got:
  mov eax, 1
  EPILOG
.next_row:
  mov eax, [rbx + I_COL0]
  mov [rbx + I_COL], eax
  inc dword [rbx + I_ROW]
  jmp .look
.none:
  xor eax, eax
  EPILOG
ENDPROC walk_next

; what COUNTA, AND, OR and CONCAT have gathered so far
%define G_ACC 0                   ; the count, or the truth value
%define G_ANY 8                   ; AND / OR saw a value
%define G_LEN 16                  ; bytes joined

; take_value(rdi=value, esi=function, rdx=gathered) -> eax=an error, or 0
PROC take_value
  mov rbx, rdi
  mov r12d, esi
  mov r13, rdx
  cmp r12d, FN_COUNTA
  jne .not_counta
  cmp byte [rbx + V_TYPE], T_EMPTY
  je .done
  inc dword [r13 + G_ACC]
  jmp .done
.not_counta:
  cmp byte [rbx + V_TYPE], T_ERROR
  je .error
  cmp r12d, FN_CONCAT
  jne .logic
  mov rdi, rbx
  lea rsi, [joined]
  add rsi, [r13 + G_LEN]
  call as_text
  lea rcx, [joined]
  sub rax, rcx
  cmp rax, TEXT_MAX
  ja .too_long
  mov [r13 + G_LEN], rax
  jmp .done
.logic:                           ; text and blanks from cells do not count
  cmp byte [rbx + V_FROMREF], 0
  je .typed
  cmp byte [rbx + V_TYPE], T_STRING
  je .done
  cmp byte [rbx + V_TYPE], T_EMPTY
  je .done
.typed:
  mov rdi, rbx
  call as_number
  test eax, eax
  jnz .out
  mov dword [r13 + G_ANY], 1
  xorps xmm1, xmm1
  ucomisd xmm0, xmm1
  setne al
  movzx eax, al
  cmp r12d, FN_AND
  jne .or
  and [r13 + G_ACC], eax
  jmp .done
.or:
  or [r13 + G_ACC], eax
.done:
  xor eax, eax
.out:
  EPILOG
.too_long:
  mov eax, E_VALUE
  EPILOG
.error:
  mov eax, [rbx + V_AUX]
  EPILOG
ENDPROC take_value

%define X_FN     LOC
%define X_COUNT  LOC + 4
%define X_ARGS   LOC + 8
%define X_SHEET  LOC + 16
%define X_ARG    LOC + 24         ; argument being looked at
%define X_ACC    LOC + 32
%define X_ANY    LOC + 40
%define X_LEN    LOC + 48
%define X_WALK   LOC + 56
%define X_CELL   LOC + 96
%define X_BEST   LOC + 144
%define X_APPROX LOC + 148
%define X_INDEX  LOC + 152
%define X_SIZE   168

%macro ARGUMENT 2                 ; register, number
  mov %1, [X_ARGS]
  add %1, (%2) * VAL_SIZE
%endmacro

; extra_function(edi=function, esi=argument count, rdx=first argument,
;                rcx=sheet)
PROC extra_function, X_SIZE
  mov [X_FN], edi
  mov [X_COUNT], esi
  mov [X_ARGS], rdx
  mov [X_SHEET], rcx
  mov dword [X_ARG], 0
  mov qword [X_ACC], 0
  mov dword [X_ANY], 0
  mov qword [X_LEN], 0
  cmp edi, FN_VLOOKUP
  je .vlookup
  cmp edi, FN_XLOOKUP
  je .xlookup
  cmp edi, FN_AND
  jne .each
  mov qword [X_ACC], 1

; the functions that take any number of values and ranges
.each:
  mov eax, [X_ARG]
  cmp eax, [X_COUNT]
  jae .folded
  imul rbx, rax, VAL_SIZE
  add rbx, [X_ARGS]
  inc dword [X_ARG]
  cmp byte [rbx + V_TYPE], T_RANGE
  jne .one
  mov rdi, rbx
  lea rsi, [X_WALK]
  call walk_start
.cell:
  lea rdi, [X_WALK]
  lea rsi, [X_CELL]
  call walk_next
  test eax, eax
  jz .each
  lea rdi, [X_CELL]
  mov esi, [X_FN]
  lea rdx, [X_ACC]
  call take_value
  test eax, eax
  jnz .fail
  jmp .cell
.one:
  mov rdi, rbx
  mov esi, [X_FN]
  lea rdx, [X_ACC]
  call take_value
  test eax, eax
  jnz .fail
  jmp .each

.folded:
  cmp dword [X_FN], FN_COUNTA
  jne .not_counta
  cvtsi2sd xmm0, dword [X_ACC]
  jmp .number
.not_counta:
  cmp dword [X_FN], FN_CONCAT
  jne .logic
  lea rdi, [joined]
  mov rsi, [X_LEN]
  call intern
  mov rcx, [X_ARGS]
  mov byte [rcx + V_TYPE], T_STRING
  mov [rcx + V_AUX], eax
  EPILOG
.logic:
  cmp dword [X_ANY], 0
  je .bad_value
  mov eax, [X_ACC]
  mov rcx, [X_ARGS]
  mov byte [rcx + V_TYPE], T_BOOL
  mov [rcx + V_AUX], eax
  cvtsi2sd xmm0, eax
  movsd [rcx + V_NUM], xmm0
  EPILOG

; ---------------------------------------------------------------- lookups
.vlookup:
  ARGUMENT rbx, 0
  cmp byte [rbx + V_TYPE], T_ERROR
  je .give_error
  ARGUMENT rbx, 1
  cmp byte [rbx + V_TYPE], T_ERROR
  je .give_error
  cmp byte [rbx + V_TYPE], T_RANGE
  jne .bad_value
  ARGUMENT rdi, 2
  call as_number
  test eax, eax
  jnz .fail
  cvttsd2si eax, xmm0
  cmp eax, 1
  jl .bad_value
  dec eax
  mov [X_INDEX], eax              ; columns to the right of the first
  mov ecx, [rbx + V_RANGE + 12]
  sub ecx, [rbx + V_RANGE + 4]
  cmp eax, ecx
  jbe .index_ok
  mov eax, E_REF
  jmp .fail
.index_ok:
  mov dword [X_APPROX], 1
  cmp dword [X_COUNT], 4
  jb .search_column
  ARGUMENT rdi, 3
  call as_number
  test eax, eax
  jnz .fail
  xorps xmm1, xmm1
  ucomisd xmm0, xmm1
  setne al
  movzx eax, al
  mov [X_APPROX], eax
.search_column:
  mov rdi, rbx
  lea rsi, [X_WALK]
  call walk_start
  mov eax, [X_WALK + I_COL0]      ; only the first column
  cmp eax, [X_WALK + I_COL1]
  ja .scan_rows                   ; (already empty)
  mov [X_WALK + I_COL1], eax
.scan_rows:
  mov dword [X_BEST], -1
.row:
  lea rdi, [X_WALK]
  lea rsi, [X_CELL]
  call walk_next
  test eax, eax
  jz .searched
  mov rax, [X_ARGS]               ; only cells of the same kind can match
  mov al, [rax + V_TYPE]
  cmp al, [X_CELL + V_TYPE]
  jne .row
  lea rdi, [X_CELL]
  mov rsi, [X_ARGS]
  call compare
  cmp dword [X_APPROX], 0
  jne .sorted
  test eax, eax
  jnz .row
  mov eax, [X_WALK + I_AT_ROW]
  mov [X_BEST], eax
  jmp .searched
.sorted:                          ; ascending: the last one not above
  test eax, eax
  jg .searched
  mov eax, [X_WALK + I_AT_ROW]
  mov [X_BEST], eax
  jmp .row
.searched:
  cmp dword [X_BEST], -1
  je .not_found
  mov rdi, [rbx + V_SHEET]
  mov esi, [X_BEST]
  mov edx, [rbx + V_RANGE + 4]
  add edx, [X_INDEX]
  jmp .give_cell

.xlookup:
  ARGUMENT rbx, 0
  cmp byte [rbx + V_TYPE], T_ERROR
  je .give_error
  ARGUMENT rbx, 1
  call .line_of                   ; eax=cells, ecx=1 if it runs across
  test eax, eax
  jz .bad_range
  mov [X_ACC], eax
  mov [X_ANY], ecx
  ARGUMENT rbx, 2
  call .line_of
  test eax, eax
  jz .bad_range
  cmp eax, [X_ACC]
  jne .bad_value
  mov [X_APPROX], ecx             ; which way the answers run
  ARGUMENT rbx, 1
  mov rdi, rbx
  lea rsi, [X_WALK]
  call walk_start
.seek:
  lea rdi, [X_WALK]
  lea rsi, [X_CELL]
  call walk_next
  test eax, eax
  jz .not_found
  mov rax, [X_ARGS]
  mov al, [rax + V_TYPE]
  cmp al, [X_CELL + V_TYPE]
  jne .seek
  lea rdi, [X_CELL]
  mov rsi, [X_ARGS]
  call compare
  test eax, eax
  jnz .seek
  ARGUMENT rbx, 1                 ; how far along the match is
  mov eax, [X_WALK + I_AT_ROW]
  sub eax, [rbx + V_RANGE]
  mov ecx, [X_WALK + I_AT_COL]
  sub ecx, [rbx + V_RANGE + 4]
  add eax, ecx                    ; one of the two is 0
  mov [X_INDEX], eax
  ARGUMENT rbx, 2
  mov rdi, [rbx + V_SHEET]
  mov esi, [rbx + V_RANGE]
  mov edx, [rbx + V_RANGE + 4]
  cmp dword [X_APPROX], 0
  je .down
  add edx, [X_INDEX]
  jmp .give_cell
.down:
  add esi, [X_INDEX]
  jmp .give_cell

; .line_of: rbx=a range of one row or one column -> eax=its cells (0 if it is
; neither), ecx=1 for a row
.line_of:
  xor eax, eax
  xor ecx, ecx
  cmp byte [rbx + V_TYPE], T_RANGE
  jne .line_done
  mov edx, [rbx + V_RANGE + 8]
  sub edx, [rbx + V_RANGE]        ; rows - 1
  mov eax, [rbx + V_RANGE + 12]
  sub eax, [rbx + V_RANGE + 4]    ; columns - 1
  jz .column_line
  test edx, edx
  jnz .not_line
  inc eax
  mov ecx, 1
  ret
.column_line:
  lea eax, [rdx + 1]
  ret
.not_line:
  xor eax, eax
.line_done:
  ret

.bad_range:                       ; an error in a range slot goes through
  cmp byte [rbx + V_TYPE], T_ERROR
  je .give_error
  jmp .bad_value

.not_found:
  cmp dword [X_FN], FN_XLOOKUP
  jne .na
  cmp dword [X_COUNT], 4
  jb .na
  ARGUMENT rbx, 3
  jmp .copy_value
.na:
  mov eax, E_NA
  jmp .fail

.give_cell:                       ; rdi=sheet, esi=row, edx=column
  lea rcx, [X_CELL]
  call load_cell
  lea rbx, [X_CELL]
  cmp byte [rbx + V_TYPE], T_EMPTY
  jne .copy_value
  xorps xmm0, xmm0                ; an empty answer is 0
  jmp .number
.copy_value:
  mov rcx, [X_ARGS]
  mov al, [rbx + V_TYPE]
  mov [rcx + V_TYPE], al
  mov byte [rcx + V_FROMREF], 0
  mov eax, [rbx + V_AUX]
  mov [rcx + V_AUX], eax
  mov rax, [rbx + V_NUM]
  mov [rcx + V_NUM], rax
  EPILOG
.number:
  mov rdi, [X_ARGS]
  call set_number
  EPILOG
.give_error:
  mov eax, [rbx + V_AUX]
  jmp .fail
.bad_value:
  mov eax, E_VALUE
.fail:
  mov rdi, [X_ARGS]
  mov esi, eax
  call set_error
  EPILOG
ENDPROC extra_function
