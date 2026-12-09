; Sparse cell storage: a hash table of 64 x 64 chunks. A chunk starts as a
; small sorted list and becomes a column-major array once it fills up, so a
; column of numbers lies contiguous for SIMD.
%include "inc/abi.inc"
%include "inc/sheet.inc"
extern heap_alloc
extern heap_free
extern fmt_dec
extern heap_realloc
extern cpu_simd

section .text

; ---------------------------------------------------------------- chunk table
; chunk_key(esi=row, edx=column) -> rax
LEAF chunk_key
  mov eax, esi
  shr eax, 6
  shl rax, 32
  mov ecx, edx
  shr ecx, 6
  or rax, rcx
  ret

; slot_for(rdi=sheet, rax=key) -> rax=slot {key+1, chunk}, empty if absent
LEAF slot_for
  lea r8, [rax + 1]
  mov r9, 0x9E3779B97F4A7C15
  imul rax, r9
  shr rax, 20
  mov r10, [rdi + SH_CAP]
  dec r10
.probe:
  and rax, r10
  mov r11, rax
  shl r11, 4
  add r11, [rdi + SH_SLOTS]
  cmp qword [r11], 0
  je .done
  cmp [r11], r8
  je .done
  inc rax
  jmp .probe
.done:
  mov rax, r11
  ret

; sheet_put_chunk(rdi=sheet, esi=chunk row, edx=chunk column, rcx=a full chunk
; from heap_alloc) -> eax=1 and the sheet owns it; 0 if that place has one
PROC sheet_put_chunk
  mov rbx, rdi
  mov r12, rcx
  mov eax, esi
  shl rax, 32
  mov ecx, edx
  or rax, rcx
  mov r13, rax                    ; key
  call slot_for
  cmp qword [rax], 0
  jne .fail
  mov rax, [rbx + SH_CHUNKS]
  lea rax, [rax * 2 + 2]
  cmp rax, [rbx + SH_CAP]
  jbe .room
  mov rdi, rbx
  call table_grow
  test eax, eax
  jz .fail
.room:
  mov rax, r13
  mov rdi, rbx
  call slot_for
  lea rcx, [r13 + 1]
  mov [rax], rcx
  mov [rax + 8], r12
  inc qword [rbx + SH_CHUNKS]
  add qword [rbx + SH_BYTES], FULL_SIZE
  mov eax, 1
  EPILOG
.fail:
  xor eax, eax
  EPILOG
ENDPROC sheet_put_chunk

; sheet_mark_dense(rdi=sheet) -> rax=chunks that a file keeps as they are,
; rdx=the cells in them; marks each full chunk (CH_DENSE 1 if it is one)
PROC sheet_mark_dense
  mov r12, [rdi + SH_SLOTS]
  mov r13, [rdi + SH_CAP]
  xor r14d, r14d                  ; chunks
  xor r15d, r15d                  ; cells
  test r12, r12
  jz .done
.slot:
  test r13, r13
  jz .done
  mov rcx, [r12]
  mov rax, [r12 + 8]
  add r12, 16
  dec r13
  test rcx, rcx
  jz .slot
  cmp dword [rax + CH_KIND], K_FULL
  jne .slot
  mov dword [rax + CH_DENSE], 0
  cmp dword [rax + CH_COUNT], DENSE_MIN
  jb .slot
  cmp dword [rax + CH_SPECIAL], 0
  jne .slot
  mov r8d, 4096 / 8               ; only numbers and nothing: types 0 or 1
  lea r9, [rax + FULL_TYPES]
  mov r10, 0xFEFEFEFEFEFEFEFE
.types:
  test [r9], r10
  jnz .slot
  add r9, 8
  dec r8d
  jnz .types
  mov dword [rax + CH_DENSE], 1
  inc r14d
  mov ecx, [rax + CH_COUNT]
  add r15, rcx
  jmp .slot
.done:
  mov eax, r14d
  mov rdx, r15
  EPILOG
ENDPROC sheet_mark_dense

; sheet_is_dense(rdi=sheet, esi=row, edx=column) -> eax=1 if the cell is in a
; chunk that sheet_mark_dense chose
PROC sheet_is_dense
  call chunk_of
  test rax, rax
  jz .no
  cmp dword [rax + CH_KIND], K_FULL
  jne .no
  cmp dword [rax + CH_DENSE], 1
  sete al
  movzx eax, al
  EPILOG
.no:
  xor eax, eax
  EPILOG
ENDPROC sheet_is_dense

; table_grow(rdi=sheet) -> eax=1 ok
PROC table_grow
  mov rbx, rdi
  mov r12, [rbx + SH_CAP]
  mov r13, [rbx + SH_SLOTS]
  mov r14, r12
  add r14, r14
  mov eax, 64
  cmp r14, rax
  cmovb r14, rax
  mov rdi, r14
  shl rdi, 4
  call heap_alloc
  test rax, rax
  jz .fail
  mov rdi, rax
  mov [rbx + SH_SLOTS], rax
  mov [rbx + SH_CAP], r14
  mov rcx, r14
  add rcx, rcx
  xor eax, eax
  rep stosq
  xor r15d, r15d
.move:
  cmp r15, r12
  jae .moved
  mov rax, r15
  shl rax, 4
  mov rcx, [r13 + rax]
  test rcx, rcx
  jz .next
  lea rax, [rcx - 1]
  mov rdi, rbx
  call slot_for
  mov rcx, r15
  shl rcx, 4
  movups xmm0, [r13 + rcx]
  movups [rax], xmm0
.next:
  inc r15
  jmp .move
.moved:
  mov rdi, r13
  call heap_free
  mov eax, 1
  EPILOG
.fail:
  xor eax, eax
  EPILOG
ENDPROC table_grow

; sheet_new() -> rax=empty sheet or 0
PROC sheet_new
  mov edi, SH_SIZE
  call heap_alloc
  test rax, rax
  jz .done
  mov rbx, rax
  mov rdi, rax
  mov ecx, SH_SIZE / 8
  xor eax, eax
  rep stosq
  mov dword [rbx + SH_ID], 1
  mov rdi, rbx
  call table_grow
  test eax, eax
  jz .fail
  mov rax, rbx
.done:
  EPILOG
.fail:
  mov rdi, rbx
  call heap_free
  xor eax, eax
  EPILOG
ENDPROC sheet_new

; Column widths and row heights are the same kind of list, {index, pixels};
; the functions for rows pass the sheet shifted by ROWS_AT.

; size_get(rdi=base, esi=index, edx=usual size) -> eax
LEAF size_get
  mov r8d, edx
  mov rdx, [rdi + SH_WIDTHS]
  mov ecx, [rdi + SH_NWIDTHS]
.next:
  sub ecx, 1
  jc .usual
  cmp [rdx + rcx * 8], esi
  jne .next
  mov eax, [rdx + rcx * 8 + 4]
  ret
.usual:
  mov eax, r8d
  ret

; size_put(rdi=base, esi=index, edx=pixels, ecx=usual, r8d=least, r9d=most)
;     -> eax=1 if remembered
PROC size_put
  mov rbx, rdi
  mov r12d, esi
  cmp edx, r8d
  cmovl edx, r8d
  cmp edx, r9d
  cmovg edx, r9d
  mov r13d, edx
  mov r14d, ecx
  cmp qword [rbx + SH_WIDTHS], 0
  jne .have
  mov edi, MAX_WIDTHS * 8
  call heap_alloc
  test rax, rax
  jz .no
  mov [rbx + SH_WIDTHS], rax
.have:
  mov rdx, [rbx + SH_WIDTHS]
  mov ecx, [rbx + SH_NWIDTHS]
.find:
  sub ecx, 1
  jc .new
  cmp [rdx + rcx * 8], r12d
  jne .find
  mov [rdx + rcx * 8 + 4], r13d
  jmp .ok
.new:
  cmp r13d, r14d
  je .ok
  mov ecx, [rbx + SH_NWIDTHS]
  cmp ecx, MAX_WIDTHS
  jae .no
  mov [rdx + rcx * 8], r12d
  mov [rdx + rcx * 8 + 4], r13d
  inc dword [rbx + SH_NWIDTHS]
.ok:
  mov eax, 1
  EPILOG
.no:
  xor eax, eax
  EPILOG
ENDPROC size_put

; sheet_width(rdi=sheet, esi=column) -> eax
LEAF sheet_width
  mov edx, DEFAULT_WIDTH
  jmp size_get

; sheet_height(rdi=sheet, esi=row) -> eax
LEAF sheet_height
  add rdi, ROWS_AT
  mov edx, DEFAULT_HEIGHT
  jmp size_get

; sheet_set_width(rdi=sheet, esi=column, edx=pixels) -> eax=1 if remembered
PROC sheet_set_width
  mov ecx, DEFAULT_WIDTH
  mov r8d, MIN_WIDTH
  mov r9d, MAX_WIDTH_PX
  call size_put
  EPILOG
ENDPROC sheet_set_width

PROC sheet_set_height
  add rdi, ROWS_AT
  mov ecx, DEFAULT_HEIGHT
  mov r8d, MIN_HEIGHT
  mov r9d, MAX_HEIGHT
  call size_put
  EPILOG
ENDPROC sheet_set_height

; sheet_shift_heights(rdi=sheet, esi=where, edx=rows inserted or deleted)
LEAF sheet_shift_heights
  mov rax, [rdi + SH_HIDDEN]      ; rows move: what a filter hid is shown again
  test rax, rax
  jz .no_filter
  cmp dword [rdi + SH_NHIDDEN], 0
  je .no_filter
  mov r10, rdi
  mov r11d, esi
  mov r9d, edx
  mov rdi, rax
  mov ecx, MAX_HIDDEN_ROW / 64
  xor eax, eax
  rep stosq
  mov dword [r10 + SH_NHIDDEN], 0
  mov rdi, r10
  mov esi, r11d
  mov edx, r9d
.no_filter:
  add rdi, ROWS_AT
  jmp sheet_shift_widths

; sheet_shift_widths(rdi=sheet, esi=where, edx=columns inserted or deleted)
LEAF sheet_shift_widths
  mov r8, [rdi + SH_WIDTHS]
  mov ecx, [rdi + SH_NWIDTHS]
  xor r9d, r9d                    ; read
  xor r10d, r10d                  ; written
.next:
  cmp r9d, ecx
  jae .done
  mov rax, [r8 + r9 * 8]          ; column, width
  inc r9d
  cmp eax, esi
  jb .keep
  test edx, edx
  jns .move
  mov r11d, esi
  sub r11d, edx                   ; first column that survives above
  cmp eax, r11d
  jb .next                        ; its column is deleted
.move:
  lea r11d, [rax + rdx]
  shr rax, 32
  shl rax, 32
  or rax, r11
.keep:
  mov [r8 + r10 * 8], rax
  inc r10d
  jmp .next
.done:
  mov [rdi + SH_NWIDTHS], r10d
  ret

; sheet_style(rdi=sheet, esi=row, edx=column) -> eax=style bits
PROC sheet_style, 32
  xor eax, eax
  mov rdi, [rdi + SH_STYLES]
  test rdi, rdi
  jz .done
  lea rcx, [LOC]
  call cell_get
  xor eax, eax
  cmp byte [LOC + C_TYPE], T_NUMBER
  jne .done
  cvttsd2si eax, [LOC + C_VALUE]
  and eax, CS_ALL
.done:
  EPILOG
ENDPROC sheet_style

; sheet_set_style(rdi=sheet, esi=row, edx=column, ecx=style) -> eax=1 ok
PROC sheet_set_style, 32
  mov rbx, rdi
  mov r12d, esi
  mov r13d, edx
  mov r14d, ecx
  and r14d, CS_ALL
  cmp qword [rbx + SH_STYLES], 0
  jne .have
  test r14d, r14d
  jz .ok
  call sheet_new
  test rax, rax
  jz .no
  mov [rbx + SH_STYLES], rax
.have:
  xor eax, eax
  mov [LOC], rax
  mov [LOC + 8], rax
  test r14d, r14d
  jz .put                         ; an empty cell forgets the style
  mov byte [LOC + C_TYPE], T_NUMBER
  mov byte [LOC + C_NUMERIC], 1
  cvtsi2sd xmm0, r14d
  movsd [LOC + C_VALUE], xmm0
.put:
  mov rdi, [rbx + SH_STYLES]
  mov esi, r12d
  mov edx, r13d
  lea rcx, [LOC]
  call cell_put
  EPILOG
.ok:
  mov eax, 1
  EPILOG
.no:
  xor eax, eax
  EPILOG
ENDPROC sheet_set_style

; sheet_link(rdi=array of sheet pointers, esi=count): they are one workbook
LEAF sheet_link
  xor ecx, ecx
.next:
  cmp ecx, esi
  jae .done
  mov rax, [rdi + rcx * 8]
  mov [rax + SH_PEERS], rdi
  mov [rax + SH_NPEERS], esi
  mov dword [rax + SH_DIRTY], 1
  inc ecx
  jmp .next
.done:
  ret

; sheet_name(rdi=sheet, rsi=out of 32 bytes) -> eax=length, zero terminated
PROC sheet_name
  mov rbx, rdi
  mov r12, rsi
  mov r13d, [rbx + SH_NAMELEN]
  test r13d, r13d
  jz .usual
  lea rsi, [rbx + SH_NAME]
  mov rdi, r12
  mov ecx, r13d
  rep movsb
  mov byte [rdi], 0
  mov eax, r13d
  EPILOG
.usual:
  mov dword [r12], "Shee"
  mov byte [r12 + 4], 't'
  lea rdi, [r12 + 5]
  mov esi, [rbx + SH_ID]
  call fmt_dec
  mov byte [rax], 0
  sub rax, r12
  EPILOG
ENDPROC sheet_name

; same_name(rdi=a, rsi=b, rdx=bytes) -> eax=1 equal, ignoring ASCII case
LEAF same_name
  xor ecx, ecx
.next:
  cmp rcx, rdx
  jae .yes
  movzx eax, byte [rdi + rcx]
  movzx r8d, byte [rsi + rcx]
  inc rcx
  lea r9d, [rax - 'A']
  cmp r9d, 25
  ja .a
  or eax, 32
.a:
  lea r9d, [r8 - 'A']
  cmp r9d, 25
  ja .b
  or r8d, 32
.b:
  cmp eax, r8d
  je .next
  xor eax, eax
  ret
.yes:
  mov eax, 1
  ret

; has_name(rdi=sheet, rsi=name, rdx=length) -> eax=1 if it is called that
PROC has_name, 48
  mov r12, rsi
  mov r13, rdx
  lea rsi, [LOC]
  call sheet_name
  cmp rax, r13
  jne .no
  lea rdi, [LOC]
  mov rsi, r12
  mov rdx, r13
  call same_name
  EPILOG
.no:
  xor eax, eax
  EPILOG
ENDPROC has_name

; sheet_named(rdi=a sheet, rsi=name, rdx=length) -> rax=the sheet of its
; workbook (or itself) called that, or 0
PROC sheet_named
  mov rbx, rdi
  mov r12, rsi
  mov r13, rdx
  call has_name
  test eax, eax
  jnz .own
  xor r14d, r14d
.peer:
  cmp r14d, [rbx + SH_NPEERS]
  jae .none
  mov rax, [rbx + SH_PEERS]
  mov r15, [rax + r14 * 8]
  inc r14d
  mov rdi, r15
  mov rsi, r12
  mov rdx, r13
  call has_name
  test eax, eax
  jz .peer
  mov rax, r15
  EPILOG
.own:
  mov rax, rbx
  EPILOG
.none:
  xor eax, eax
  EPILOG
ENDPROC sheet_named

; sheet_set_name(rdi=sheet, rsi=name, rdx=length) -> eax=1 if taken
; 1..31 bytes without ! : ' [ ] * ? / or backslash, unlike every other sheet,
; and not "Sheet<n>" except the sheet's own number.
PROC sheet_set_name
  mov rbx, rdi
  mov r12, rsi
  mov r13, rdx
  test r13, r13
  jz .no
  cmp r13, SHEET_NAME_MAX
  ja .no
  xor ecx, ecx
.char:
  cmp rcx, r13
  jae .allowed
  movzx eax, byte [r12 + rcx]
  inc rcx
  cmp eax, 32
  jb .no
  %macro REFUSE 1
    cmp eax, %1
    je .no
  %endmacro
  REFUSE '!'
  REFUSE ':'
  REFUSE 0x27
  REFUSE '['
  REFUSE ']'
  REFUSE '*'
  REFUSE '?'
  REFUSE '/'
  REFUSE 0x5C
  jmp .char
.allowed:
  ; "Sheet<n>"?
  cmp r13, 6
  jb .unique
  mov eax, [r12]
  or eax, 0x20202020
  cmp eax, "shee"
  jne .unique
  mov al, [r12 + 4]
  or al, 32
  cmp al, 't'
  jne .unique
  mov ecx, 5
  xor edx, edx
.digit:
  cmp rcx, r13
  jae .numbered
  movzx eax, byte [r12 + rcx]
  inc rcx
  sub eax, '0'
  cmp eax, 9
  ja .unique
  cmp edx, 1000000
  ja .no
  imul edx, edx, 10
  add edx, eax
  jmp .digit
.numbered:
  cmp edx, [rbx + SH_ID]
  jne .no                         ; another sheet may get that number
  mov dword [rbx + SH_NAMELEN], 0
  jmp .yes
.unique:
  xor r14d, r14d
.peer:
  cmp r14d, [rbx + SH_NPEERS]
  jae .take
  mov rax, [rbx + SH_PEERS]
  mov rdi, [rax + r14 * 8]
  inc r14d
  cmp rdi, rbx
  je .peer
  mov rsi, r12
  mov rdx, r13
  call has_name
  test eax, eax
  jnz .no
  jmp .peer
.take:
  mov [rbx + SH_NAMELEN], r13d
  lea rdi, [rbx + SH_NAME]
  mov rsi, r12
  mov rcx, r13
  rep movsb
.yes:
  mov dword [rbx + SH_DIRTY], 1
  mov eax, 1
  EPILOG
.no:
  xor eax, eax
  EPILOG
ENDPROC sheet_set_name

; sheet_set_id(rdi=sheet, esi=id) / sheet_id(rdi=sheet) -> eax
LEAF sheet_set_id
  mov [rdi + SH_ID], esi
  ret

LEAF sheet_id
  mov eax, [rdi + SH_ID]
  ret

; sheet_free(rdi=sheet)
PROC sheet_free
  mov rbx, rdi
  mov rdi, [rbx + SH_STYLES]
  test rdi, rdi
  jz .no_styles
  call sheet_free
.no_styles:
  xor r12d, r12d
.chunk:
  cmp r12, [rbx + SH_CAP]
  jae .chunks_done
  mov rax, r12
  shl rax, 4
  add rax, [rbx + SH_SLOTS]
  mov rdi, [rax + 8]
  call heap_free
  inc r12
  jmp .chunk
.chunks_done:
  xor r12d, r12d
.formula:
  cmp r12, [rbx + SH_FCOUNT]
  jae .formulas_done
  mov rax, r12
  shl rax, 5
  add rax, [rbx + SH_FORMULAS]
  mov rdi, [rax + F_CODE]
  call heap_free
  inc r12
  jmp .formula
.formulas_done:
  mov rdi, [rbx + SH_FORMULAS]
  call heap_free
  mov rdi, [rbx + SH_SLOTS]
  call heap_free
  mov rdi, [rbx + SH_WIDTHS]
  call heap_free
  mov rdi, [rbx + SH_HEIGHTS]
  call heap_free
  mov rdi, [rbx + SH_MERGES]
  call heap_free
  mov rdi, [rbx + SH_CHARTS]
  call heap_free
  mov rdi, [rbx + SH_HIDDEN]
  call heap_free
  mov rdi, rbx
  call heap_free
  EPILOG
ENDPROC sheet_free

; chunk_of(rdi=sheet, esi=row, edx=column) -> rax=chunk or 0
PROC chunk_of
  call chunk_key
  call slot_for
  mov rax, [rax + 8]
  EPILOG
ENDPROC chunk_of

LEAF cell_index                   ; esi=row, edx=column -> eax
  mov eax, edx
  and eax, 63
  shl eax, 6
  mov ecx, esi
  and ecx, 63
  or eax, ecx
  ret

; small_find(rdi=small chunk, eax=index) -> rax=entry or insert place,
; edx=1 if found
LEAF small_find
  lea r8, [rdi + SMALL_ENTRIES]
  mov ecx, [rdi + CH_COUNT]
.next:
  test ecx, ecx
  jz .missing
  cmp [r8 + C_INDEX], ax
  je .found
  ja .missing
  add r8, C_SIZE
  dec ecx
  jmp .next
.found:
  mov rax, r8
  mov edx, 1
  ret
.missing:
  mov rax, r8
  xor edx, edx
  ret

; cell_get(rdi=sheet, esi=row, edx=column, rcx=out cell)
PROC cell_get
  mov r12, rcx
  mov r13d, esi
  mov r14d, edx
  xor eax, eax
  mov [r12], rax
  mov [r12 + 8], rax
  call chunk_of
  test rax, rax
  jz .done
  mov rbx, rax
  mov esi, r13d
  mov edx, r14d
  call cell_index
  mov [r12 + C_INDEX], ax
  cmp dword [rbx + CH_KIND], K_FULL
  je .full
  mov rdi, rbx
  call small_find
  test edx, edx
  jz .done
  movups xmm0, [rax]
  movups [r12], xmm0
  EPILOG
.full:
  mov ecx, [rbx + FULL_AUX + rax * 4]
  mov [r12 + C_AUX], ecx
  mov cl, [rbx + FULL_TYPES + rax]
  mov [r12 + C_TYPE], cl
  mov rcx, [rbx + FULL_VALUES + rax * 8]
  mov [r12 + C_VALUE], rcx
  mov ecx, eax
  shr ecx, 6                      ; column within the chunk
  mov rdx, [rbx + FULL_NUMERIC + rcx * 8]
  and eax, 63
  bt rdx, rax
  setc byte [r12 + C_NUMERIC]
.done:
  EPILOG
ENDPROC cell_get

; is_special(al=type) -> eax=1 for formula and error cells
LEAF is_special
  cmp al, T_ERROR
  jae .yes
  xor eax, eax
  ret
.yes:
  mov eax, 1
  ret

; full_put(rdi=full chunk, rsi=cell, C_INDEX set): store, keeping the masks
PROC full_put
  movzx eax, word [rsi + C_INDEX]
  mov r12d, eax
  mov al, [rdi + FULL_TYPES + r12]
  mov r13b, al                    ; old type
  call is_special
  sub [rdi + CH_SPECIAL], eax
  test r13b, r13b
  jz .was_empty
  dec dword [rdi + CH_COUNT]
.was_empty:
  mov al, [rsi + C_TYPE]
  mov [rdi + FULL_TYPES + r12], al
  test al, al
  jz .count_done
  inc dword [rdi + CH_COUNT]
.count_done:
  call is_special
  add [rdi + CH_SPECIAL], eax
  mov eax, [rsi + C_AUX]
  mov [rdi + FULL_AUX + r12 * 4], eax
  mov ecx, r12d
  shr ecx, 6                      ; column
  mov eax, r12d
  and eax, 63                     ; row
  mov rdx, [rdi + FULL_NUMERIC + rcx * 8]
  xor r8d, r8d                    ; value stored in the numeric array
  cmp byte [rsi + C_NUMERIC], 0
  je .not_numeric
  bts rdx, rax
  mov r8, [rsi + C_VALUE]
  jmp .mask
.not_numeric:
  btr rdx, rax
.mask:
  mov [rdi + FULL_NUMERIC + rcx * 8], rdx
  mov [rdi + FULL_VALUES + r12 * 8], r8
  EPILOG
ENDPROC full_put

; upgrade(rdi=sheet, rsi=slot) -> eax=1: small list to column arrays
PROC upgrade
  mov rbx, rdi
  mov r12, rsi
  mov r13, [r12 + 8]              ; small
  mov edi, FULL_SIZE
  call heap_alloc
  test rax, rax
  jz .fail
  mov r14, rax
  mov rdi, rax
  mov ecx, FULL_SIZE / 8
  xor eax, eax
  rep stosq
  mov dword [r14 + CH_KIND], K_FULL
  xor r15d, r15d
.entry:
  cmp r15d, [r13 + CH_COUNT]
  jae .moved
  mov rsi, r15
  shl rsi, 4
  lea rsi, [r13 + rsi + SMALL_ENTRIES]
  mov rdi, r14
  call full_put
  inc r15d
  jmp .entry
.moved:
  mov eax, [r13 + CH_SCAP]
  shl eax, 4
  add eax, SMALL_ENTRIES
  mov ecx, FULL_SIZE
  sub rcx, rax
  add [rbx + SH_BYTES], rcx
  mov rdi, r13
  call heap_free
  mov [r12 + 8], r14
  mov eax, 1
  EPILOG
.fail:
  xor eax, eax
  EPILOG
ENDPROC upgrade

; cell_put(rdi=sheet, esi=row, edx=column, rcx=cell) -> eax=1 ok
; A cell of type empty removes what was there.
PROC cell_put, 32
  mov rbx, rdi
  mov r12d, esi
  mov r13d, edx
  mov r14, rcx
  movups xmm0, [r14]
  movups [LOC], xmm0              ; our own copy, to set the index
  call chunk_key
  mov r15, rax                    ; key
  mov rdi, rbx
  call slot_for
  cmp qword [rax], 0
  jne .have_chunk
  cmp byte [LOC + C_TYPE], T_EMPTY
  je .ok
  mov rax, [rbx + SH_CHUNKS]      ; keep the table at most half full
  lea rax, [rax * 2 + 2]
  cmp rax, [rbx + SH_CAP]
  jbe .room
  mov rdi, rbx
  call table_grow
  test eax, eax
  jz .fail
.room:
  mov edi, SMALL_ENTRIES + 4 * C_SIZE
  call heap_alloc
  test rax, rax
  jz .fail
  mov dword [rax + CH_KIND], K_SMALL
  mov dword [rax + CH_COUNT], 0
  mov dword [rax + CH_SPECIAL], 0
  mov dword [rax + CH_SCAP], 4
  mov [LOC + 16], rax
  add qword [rbx + SH_BYTES], SMALL_ENTRIES + 4 * C_SIZE
  mov rax, r15
  mov rdi, rbx
  call slot_for
  lea rcx, [r15 + 1]
  mov [rax], rcx
  mov rcx, [LOC + 16]
  mov [rax + 8], rcx
  inc qword [rbx + SH_CHUNKS]
.have_chunk:
  mov [LOC + 16], rax             ; slot
  mov esi, r12d
  mov edx, r13d
  call cell_index
  mov [LOC + C_INDEX], ax
  mov rax, [LOC + 16]
  mov r15, [rax + 8]              ; chunk
  cmp dword [r15 + CH_KIND], K_FULL
  je .full

  mov rdi, r15
  movzx eax, word [LOC + C_INDEX]
  call small_find
  mov r14, rax                    ; entry or insertion point
  test edx, edx
  jz .insert
  mov al, [r14 + C_TYPE]
  call is_special
  sub [r15 + CH_SPECIAL], eax
  cmp byte [LOC + C_TYPE], T_EMPTY
  jne .overwrite
  ; remove: close the gap
  mov eax, [r15 + CH_COUNT]
  dec eax
  mov [r15 + CH_COUNT], eax
  mov rdi, r14
  lea rsi, [r14 + C_SIZE]
  mov rcx, rax
  shl rcx, 4
  add rcx, r15
  add rcx, SMALL_ENTRIES
  sub rcx, r14                    ; bytes after the removed entry
  rep movsb
  jmp .ok
.overwrite:
  movups xmm0, [LOC]
  movups [r14], xmm0
  mov al, [LOC + C_TYPE]
  call is_special
  add [r15 + CH_SPECIAL], eax
  jmp .ok
.insert:
  cmp byte [LOC + C_TYPE], T_EMPTY
  je .ok
  mov eax, [r15 + CH_COUNT]
  cmp eax, SMALL_MAX
  jb .small_room
  mov rdi, rbx
  mov rsi, [LOC + 16]
  call upgrade
  test eax, eax
  jz .fail
  mov rax, [LOC + 16]
  mov r15, [rax + 8]
  jmp .full
.small_room:
  cmp eax, [r15 + CH_SCAP]
  jb .place
  mov rcx, r14                    ; remember the position
  sub rcx, r15
  mov [LOC + 24], rcx
  mov eax, [r15 + CH_SCAP]
  add eax, eax
  mov r14d, eax                   ; new capacity
  shl eax, 4
  lea esi, [rax + SMALL_ENTRIES]
  mov rdi, r15
  call heap_realloc
  test rax, rax
  jz .fail
  mov r15, rax
  mov eax, r14d
  sub eax, [r15 + CH_SCAP]
  shl eax, 4
  add [rbx + SH_BYTES], rax
  mov [r15 + CH_SCAP], r14d
  mov rax, [LOC + 16]
  mov [rax + 8], r15
  mov r14, r15
  add r14, [LOC + 24]
.place:
  mov eax, [r15 + CH_COUNT]
  shl rax, 4
  lea rcx, [r15 + rax + SMALL_ENTRIES]    ; end of the list
  sub rcx, r14                    ; bytes to move up
  jz .write
  lea rsi, [r14 + rcx - 1]
  lea rdi, [rsi + C_SIZE]
  std
  rep movsb
  cld
.write:
  movups xmm0, [LOC]
  movups [r14], xmm0
  inc dword [r15 + CH_COUNT]
  mov al, [LOC + C_TYPE]
  call is_special
  add [r15 + CH_SPECIAL], eax
  jmp .ok
.full:
  mov rdi, r15
  lea rsi, [LOC]
  call full_put
.ok:
  mov eax, 1
  EPILOG
.fail:
  xor eax, eax
  EPILOG
ENDPROC cell_put

; sheet_chunk_kind(rdi=sheet, esi=row, edx=column) -> 0 none, 1 small, 2 full
PROC sheet_chunk_kind
  call chunk_of
  test rax, rax
  jz .done
  mov eax, [rax + CH_KIND]
  inc eax
.done:
  EPILOG
ENDPROC sheet_chunk_kind

LEAF sheet_chunk_bytes
  mov rax, [rdi + SH_BYTES]
  ret

; ------------------------------------------------------------- aggregation
; acc_add(rdi=accumulator, xmm0=value): Kahan on lane 0, min and max
LEAF acc_add
  inc qword [rdi + A_COUNT]
  movsd xmm1, [rdi + A_MIN]
  minsd xmm1, xmm0
  movsd [rdi + A_MIN], xmm1
  movsd xmm1, [rdi + A_MAX]
  maxsd xmm1, xmm0
  movsd [rdi + A_MAX], xmm1
  movapd xmm1, xmm0
  subsd xmm1, [rdi + A_COMP]      ; y = x - c
  movsd xmm2, [rdi + A_SUM]
  movapd xmm3, xmm2
  addsd xmm3, xmm1                ; t = s + y
  movapd xmm4, xmm3
  subsd xmm4, xmm2
  subsd xmm4, xmm1                ; c = (t - s) - y
  movsd [rdi + A_COMP], xmm4
  movsd [rdi + A_SUM], xmm3
  ret

; range_scan(rdi=sheet, rsi=range {row0, col0, row1, col1}, rdx=accumulator,
;            ecx=need min/max)
; Adds every numeric cell; records an error if the range holds one.
PROC range_scan, 80
  %define R_SLOT  LOC
  %define R_CHUNK LOC + 8
  %define R_ROW   LOC + 16        ; first row / column of the chunk
  %define R_COL   LOC + 20
  %define R_MINMAX LOC + 24
  %define R_SIMD  LOC + 28
  %define R_C     LOC + 32        ; column inside the chunk
  %define R_C1    LOC + 36
  %define R_LO    LOC + 40        ; rows inside the chunk
  %define R_HI    LOC + 44
  %define R_ERRFN LOC + 48
  mov rbx, rdi
  mov r12, rsi
  mov r13, rdx
  mov [R_MINMAX], ecx
  mov [R_SLOT], rbx               ; the sheet: rbx is reused below
  mov [g_scan_sheet], rbx
  call cpu_simd
  mov [R_SIMD], eax
  xor r14d, r14d                  ; slot index
.slot:
  mov rbx, [R_SLOT]
  cmp r14, [rbx + SH_CAP]
  jae .done
  mov rax, r14
  shl rax, 4
  add rax, [rbx + SH_SLOTS]
  inc r14
  mov rcx, [rax]
  test rcx, rcx
  jz .slot
  mov rdx, [rax + 8]
  mov [R_CHUNK], rdx
  dec rcx                         ; key
  mov eax, ecx
  shl eax, 6
  mov [R_COL], eax
  shr rcx, 32
  shl ecx, 6
  mov [R_ROW], ecx
  ; rows of the chunk inside the range
  mov eax, [r12]
  sub rax, rcx                    ; row0 - first
  jns .lo
  xor eax, eax
.lo:
  cmp rax, 63
  jg .slot
  mov [R_LO], eax
  mov eax, [r12 + 8]
  sub rax, rcx                    ; row1 - first
  js .slot
  mov edx, 63
  cmp rax, rdx
  cmovg eax, edx
  mov [R_HI], eax
  ; columns
  mov ecx, [R_COL]
  mov eax, [r12 + 4]
  sub rax, rcx
  jns .c0
  xor eax, eax
.c0:
  cmp rax, 63
  jg .slot
  mov [R_C], eax
  mov eax, [r12 + 12]
  sub rax, rcx
  js .slot
  mov edx, 63
  cmp rax, rdx
  cmovg eax, edx
  mov [R_C1], eax

  mov r15, [R_CHUNK]
  cmp dword [r15 + CH_KIND], K_FULL
  je .full

  xor ebx, ebx                    ; entry
  ; the fast path: every row, no formulas or errors, all entries inside the
  ; columns (they are sorted by column). Text and booleans hold 0.0.
  cmp dword [R_SIMD], 2
  jne .entry
  cmp dword [R_MINMAX], 0
  jne .entry
  cmp dword [r15 + CH_SPECIAL], 0
  jne .entry
  cmp dword [R_LO], 0
  jne .entry
  cmp dword [R_HI], 63
  jne .entry
  mov edx, [r15 + CH_COUNT]
  cmp edx, 4
  jb .entry
  movzx eax, word [r15 + SMALL_ENTRIES + C_INDEX]
  shr eax, 6
  cmp eax, [R_C]
  jl .entry
  mov eax, edx
  shl rax, 4
  movzx eax, word [r15 + rax + SMALL_ENTRIES - C_SIZE + C_INDEX]
  shr eax, 6
  cmp eax, [R_C1]
  jg .entry
  and edx, ~3                     ; whole groups of four
  vmovupd ymm0, [r13 + A_SUM]
  vmovupd ymm1, [r13 + A_COMP]
  vpcmpeqq ymm7, ymm7, ymm7
  vpsrlq ymm7, ymm7, 63           ; ones
  vpxor xmm8, xmm8, xmm8          ; numbers seen
  lea rsi, [r15 + SMALL_ENTRIES]
.quad:
  vmovupd ymm4, [rsi]             ; two entries: header, value, header, value
  vmovupd ymm5, [rsi + 32]
  vunpcklpd ymm6, ymm4, ymm5      ; the four headers
  vunpckhpd ymm2, ymm4, ymm5      ; the four values
  vpsrlq ymm6, ymm6, C_NUMERIC * 8
  vpand ymm6, ymm6, ymm7
  vpaddq ymm8, ymm8, ymm6
  vsubpd ymm2, ymm2, ymm1         ; Kahan, as in the full column below
  vaddpd ymm3, ymm0, ymm2
  vsubpd ymm1, ymm3, ymm0
  vsubpd ymm1, ymm1, ymm2
  vmovapd ymm0, ymm3
  add rsi, 64
  add ebx, 4
  cmp ebx, edx
  jb .quad
  vmovupd [r13 + A_SUM], ymm0
  vmovupd [r13 + A_COMP], ymm1
  vextracti128 xmm2, ymm8, 1
  vpaddq xmm8, xmm8, xmm2
  vpshufd xmm2, xmm8, 0xEE
  vpaddq xmm8, xmm8, xmm2
  vmovq rax, xmm8
  add [r13 + A_COUNT], rax
  vzeroupper
.entry:
  cmp ebx, [r15 + CH_COUNT]
  jae .entries_done
  mov rax, rbx
  shl rax, 4
  lea rsi, [r15 + rax + SMALL_ENTRIES]
  inc ebx
  movzx eax, word [rsi + C_INDEX]
  mov ecx, eax
  and ecx, 63                     ; row
  shr eax, 6                      ; column
  cmp ecx, [R_LO]
  jl .entry
  cmp ecx, [R_HI]
  jg .entry
  cmp eax, [R_C]
  jl .entry
  cmp eax, [R_C1]
  jg .entry
  cmp byte [rsi + C_NUMERIC], 0
  je .maybe_error
  movsd xmm0, [rsi + C_VALUE]
  mov rdi, r13
  call acc_add
  jmp .entry
.maybe_error:
  mov al, [rsi + C_TYPE]
  cmp al, T_ERROR
  jb .entry
  mov eax, [rsi + C_AUX]
  cmp byte [rsi + C_TYPE], T_ERROR
  je .record_small
  mov ecx, eax                    ; a formula: is its result an error?
  call formula_error
  test eax, eax
  jz .entry
.record_small:
  cmp dword [r13 + A_ERROR], 0
  jne .entry
  mov [r13 + A_ERROR], eax
  jmp .entry
.entries_done:
  jmp .slot

.full:
  mov eax, [R_C]
  cmp eax, [R_C1]
  jg .slot
  inc dword [R_C]
  mov ecx, eax
  shl ecx, 6                      ; index of the column's first row
  ; the fast path: a whole column of the chunk, no formulas or errors
  cmp dword [R_SIMD], 2
  jne .scalar
  cmp dword [R_MINMAX], 0
  jne .scalar
  cmp dword [r15 + CH_SPECIAL], 0
  jne .scalar
  cmp dword [R_LO], 0
  jne .scalar
  cmp dword [R_HI], 63
  jne .scalar
  popcnt rdx, qword [r15 + FULL_NUMERIC + rax * 8]
  add [r13 + A_COUNT], rdx
  lea rsi, [r15 + rcx * 8 + FULL_VALUES]
  vmovupd ymm0, [r13 + A_SUM]
  vmovupd ymm1, [r13 + A_COMP]
  xor edx, edx
.four:
  vmovupd ymm2, [rsi + rdx * 8]
  vsubpd ymm2, ymm2, ymm1         ; y = x - c
  vaddpd ymm3, ymm0, ymm2         ; t = s + y
  vsubpd ymm1, ymm3, ymm0
  vsubpd ymm1, ymm1, ymm2         ; c = (t - s) - y
  vmovapd ymm0, ymm3
  add edx, 4
  cmp edx, 64
  jb .four
  vmovupd [r13 + A_SUM], ymm0
  vmovupd [r13 + A_COMP], ymm1
  vzeroupper
  jmp .full
.scalar:
  mov ebx, [R_LO]
.row:
  cmp ebx, [R_HI]
  jg .full
  mov eax, ecx
  add eax, ebx                    ; index
  inc ebx
  mov rdx, [R_CHUNK]
  mov esi, ecx
  shr esi, 6
  mov r8, [rdx + FULL_NUMERIC + rsi * 8]
  lea esi, [rbx - 1]
  bt r8, rsi
  jnc .full_error
  movsd xmm0, [rdx + rax * 8 + FULL_VALUES]
  mov rdi, r13
  mov [R_ERRFN], ecx
  call acc_add
  mov ecx, [R_ERRFN]
  jmp .row
.full_error:
  cmp byte [rdx + rax + FULL_TYPES], T_ERROR
  jb .row
  mov [R_ERRFN], ecx
  mov ecx, [rdx + rax * 4 + FULL_AUX]
  cmp byte [rdx + rax + FULL_TYPES], T_ERROR
  mov eax, ecx
  je .record_full
  call formula_error
.record_full:
  mov ecx, [R_ERRFN]
  test eax, eax
  jz .row
  cmp dword [r13 + A_ERROR], 0
  jne .row
  mov [r13 + A_ERROR], eax
  jmp .row
.done:
  EPILOG
ENDPROC range_scan

; formula_error(ecx=formula number) -> eax=its error code, 0 if the result is
; not an error. The sheet is in [g_scan_sheet].
LEAF formula_error
  mov rax, [g_scan_sheet]
  mov rdx, [rax + SH_FORMULAS]
  mov eax, ecx
  shl rax, 5
  add rax, rdx
  cmp byte [rax + F_RTYPE], T_ERROR
  jne .none
  mov eax, [rax + F_RSTRING]
  ret
.none:
  xor eax, eax
  ret

section .bss
global g_scan_sheet
%ifndef WIN64
global g_scan_sheet:data hidden
%endif
g_scan_sheet: resq 1
section .text

EXPORT of_sheet_new, sheet_new
EXPORT of_sheet_free, sheet_free
EXPORT of_sheet_width, sheet_width
EXPORT of_sheet_link, sheet_link
EXPORT of_sheet_name, sheet_name
EXPORT of_sheet_set_name, sheet_set_name
EXPORT of_sheet_set_id, sheet_set_id
EXPORT of_sheet_id, sheet_id
EXPORT of_sheet_height, sheet_height
EXPORT of_sheet_set_height, sheet_set_height
EXPORT of_sheet_style, sheet_style
EXPORT of_sheet_set_style, sheet_set_style
EXPORT of_sheet_set_width, sheet_set_width
EXPORT of_sheet_chunk_kind, sheet_chunk_kind
EXPORT of_sheet_chunk_bytes, sheet_chunk_bytes
