; Sheet files: the native .excf (called .asht before 0.62) and CSV.
; .excf: "SFSHT1\0\0", u64 records, then per record
;        u32 row, u32 column, u32 kind, u32 length, payload
;        kind 8: a whole chunk of numbers as the program holds it (row and
;                column are those of its corner, a multiple of 64): 4096
;                doubles, then 4096 type bytes (0 empty, 1 number), column by
;                column; the cells in it have no record of their own
;        kind 1: a double; kind 2: the text as typed;
;        kind 3: u32 width of a column (row 0); kind 4: u32 style of a cell;
;        kind 5: u32 height of a row (column 0);
;        kind 6: u32 number of the sheet ("Sheet<n>"), when not 1;
;        kind 7: the sheet's own name, when it has one
;        kind 14: hidden rows: row = the first, column = the last; no payload
;        kind 13: the pages are portrait (row = 1); none: landscape
;        kind 12: a chart: row, column = where it hangs; payload u32 type, width, height,
;                first row, first column, last row, last column of its data
;        kind 11: the document's font family (a name), for the whole workbook
;        kind 10: merged cells: row, column = first cell, payload u32 last row, last column
;        kind 9: frozen panes: row = rows kept, column = columns kept, no payload
%include "inc/abi.inc"
%include "inc/sheet.inc"
extern sheet_merge_add
extern sheet_hidden_run
extern sheet_hide_range
extern sheet_chart_add
extern heap_alloc
extern heap_free
extern heap_realloc
extern utf8_count
extern sheet_new
extern sheet_free
extern sheet_set
extern sheet_input
extern sheet_display
extern sheet_recalc
extern cell_get
extern cell_put
extern sheet_set_width
extern sheet_set_name
extern sheet_set_height
extern sheet_style
extern sheet_set_style
extern sheet_put_chunk
extern sheet_mark_dense
extern sheet_is_dense

%define TEXT_MAX 8192

section .rodata
magic: db "SFSHT1", 0, 0

section .bss
doc_font:    resb 64
alignb 4
doc_flags:   resd 1               ; bit 0: portrait pages
alignb 16
keys:      resq 1                 ; row << 32 | column of every cell, sorted
key_count: resq 1
out_ptr:   resq 1                 ; growable output
out_len:   resq 1
out_cap:   resq 1
failed:    resd 1
cellbuf:   resb TEXT_MAX + 16

section .text

; put(rdi=bytes, rsi=count): append to the output
PROC put
  mov r12, rdi
  mov r13, rsi
  mov rax, [out_len]
  add rax, r13
  cmp rax, [out_cap]
  jbe .fits
  lea rbx, [rax * 2 + 4096]
  mov rdi, [out_ptr]
  mov rsi, rbx
  call heap_realloc
  test rax, rax
  jz .fail
  mov [out_ptr], rax
  mov [out_cap], rbx
.fits:
  mov rdi, [out_ptr]
  add rdi, [out_len]
  mov rsi, r12
  mov rcx, r13
  rep movsb
  add [out_len], r13
  EPILOG
.fail:
  mov dword [failed], 1
  EPILOG
ENDPROC put

PROC put_byte, 16                 ; edi=byte
  mov [LOC], dil
  lea rdi, [LOC]
  mov esi, 1
  call put
  EPILOG
ENDPROC put_byte

; sift(rdi=array, rsi=start, rdx=end): restore the heap below start
LEAF sift
.down:
  lea rax, [rsi * 2 + 1]          ; child
  cmp rax, rdx
  jae .done
  lea rcx, [rax + 1]
  cmp rcx, rdx
  jae .chosen
  mov r8, [rdi + rax * 8]
  cmp r8, [rdi + rcx * 8]
  cmovb rax, rcx
.chosen:
  mov r8, [rdi + rsi * 8]
  mov r9, [rdi + rax * 8]
  cmp r8, r9
  jae .done
  mov [rdi + rsi * 8], r9
  mov [rdi + rax * 8], r8
  mov rsi, rax
  jmp .down
.done:
  ret

; collect(rdi=sheet) -> eax=1: all non-empty cells into `keys`, in row order
PROC collect, 32
  mov rbx, rdi
  ; count
  xor r12d, r12d                  ; slot
  xor r13d, r13d                  ; cells
.count:
  cmp r12, [rbx + SH_CAP]
  jae .allocate
  mov rax, r12
  shl rax, 4
  add rax, [rbx + SH_SLOTS]
  inc r12
  cmp qword [rax], 0
  je .count
  mov rax, [rax + 8]
  mov eax, [rax + CH_COUNT]
  add r13, rax
  jmp .count
.allocate:
  mov rdi, [keys]
  call heap_free
  lea rdi, [r13 * 8 + 8]
  call heap_alloc
  test rax, rax
  jz .fail
  mov [keys], rax
  mov r14, rax                    ; next key
  xor r12d, r12d
.slot:
  cmp r12, [rbx + SH_CAP]
  jae .sort
  mov rax, r12
  shl rax, 4
  add rax, [rbx + SH_SLOTS]
  inc r12
  mov rcx, [rax]
  test rcx, rcx
  jz .slot
  mov r15, [rax + 8]              ; chunk
  dec rcx
  mov rax, rcx
  shr rax, 32
  shl eax, 6
  mov [LOC], eax                  ; first row
  shl ecx, 6
  mov [LOC + 4], ecx              ; first column
  xor r8d, r8d                    ; entry or index
  cmp dword [r15 + CH_KIND], K_FULL
  je .full
.small:
  cmp r8d, [r15 + CH_COUNT]
  jae .slot
  mov rax, r8
  shl rax, 4
  movzx eax, word [r15 + rax + SMALL_ENTRIES + C_INDEX]
  inc r8d
  call .add
  jmp .small
.full:
  cmp r8d, 4096
  jae .slot
  cmp byte [r15 + FULL_TYPES + r8], T_EMPTY
  je .next
  mov eax, r8d
  call .add
.next:
  inc r8d
  jmp .full
; .add: eax = index inside the chunk
.add:
  mov ecx, eax
  and ecx, 63
  add ecx, [rsp + 8 + OUTGOING]   ; +8: return address
  shl rcx, 32
  shr eax, 6
  add eax, [rsp + 8 + OUTGOING + 4]
  or rcx, rax
  mov [r14], rcx
  add r14, 8
  ret
.sort:
  mov r15, r14
  sub r15, [keys]
  shr r15, 3                      ; count
  mov [key_count], r15
  cmp r15, 2
  jb .done
  mov r12, r15
  shr r12, 1
.heapify:
  dec r12
  mov rdi, [keys]
  mov rsi, r12
  mov rdx, r15
  call sift
  test r12, r12
  jnz .heapify
  mov r12, r15
.extract:
  dec r12
  mov rdi, [keys]
  mov rax, [rdi]
  mov rcx, [rdi + r12 * 8]
  mov [rdi], rcx
  mov [rdi + r12 * 8], rax
  xor esi, esi
  mov rdx, r12
  call sift
  cmp r12, 1
  ja .extract
.done:
  mov eax, 1
  EPILOG
.fail:
  xor eax, eax
  EPILOG
ENDPROC collect

LEAF begin_output
  mov qword [out_len], 0
  mov dword [failed], 0
  ret

; end_output() -> rax=the buffer (now the caller's), rdx=length; 0 on failure
PROC end_output
  cmp dword [failed], 0
  jne .fail
  cmp qword [out_ptr], 0
  jne .have
  mov edi, 1
  call heap_alloc
  mov [out_ptr], rax
.have:
  mov rax, [out_ptr]
  mov rdx, [out_len]
  mov qword [out_ptr], 0
  mov qword [out_cap], 0
  EPILOG
.fail:
  xor eax, eax
  xor edx, edx
  EPILOG
ENDPROC end_output

; sheet_serialize(rdi=sheet) -> rax=file image or 0, rdx=length
PROC sheet_serialize, 64
  mov rbx, rdi
  mov qword [LOC + 40], 0         ; styled cells
  mov rdi, [rbx + SH_STYLES]
  test rdi, rdi
  jz .counted_styles
  mov rax, [rdi + SH_SLOTS]       ; count them from the chunks
  xor ecx, ecx
.style_chunk:
  cmp rcx, [rdi + SH_CAP]
  jae .counted_styles
  mov rdx, rcx
  shl rdx, 4
  inc rcx
  cmp qword [rax + rdx], 0
  je .style_chunk
  mov rdx, [rax + rdx + 8]
  mov edx, [rdx + CH_COUNT]
  add [LOC + 40], rdx
  jmp .style_chunk
.counted_styles:
  mov rdi, rbx
  call sheet_mark_dense
  mov [LOC + 48], rax             ; chunks written as they are
  mov [LOC + 56], rdx             ; and the cells they hold
  mov rdi, rbx
  call collect
  test eax, eax
  jz .fail
  call begin_output
  lea rdi, [magic]
  mov esi, 8
  call put
  xor edx, edx
  cmp dword [rbx + SH_ID], 1
  setne dl                        ; one more record for the number
  cmp dword [rbx + SH_NAMELEN], 0
  je .unnamed
  inc edx                         ; and one for a name
.unnamed:
  cmp dword [rbx + SH_FROZEN], 0
  je .unfrozen
  inc edx                         ; and one for the frozen panes
.unfrozen:
  lea rax, [doc_font]
  cmp byte [rax], 0
  je .no_font
  inc edx                         ; and one for the font
.no_font:
  cmp dword [doc_flags], 0
  je .no_flags
  inc edx                         ; and one for the page setup
.no_flags:
  mov [LOC + 36], edx             ; and one for each run of hidden rows
  xor esi, esi
  mov dword [LOC + 32], 0
.runs:
  mov rdi, rbx
  call sheet_hidden_run
  cmp eax, -1
  je .runs_counted
  inc dword [LOC + 32]
  lea esi, [rdx + 1]
  jmp .runs
.runs_counted:
  mov edx, [LOC + 36]
  add edx, [LOC + 32]
  add edx, [rbx + SH_NCHARTS]     ; and one for each chart
  add edx, [rbx + SH_NMERGES]     ; and one for each merged range
  mov eax, [rbx + SH_NWIDTHS]
  add eax, edx
  mov ecx, [rbx + SH_NHEIGHTS]
  add rax, rcx
  add rax, [key_count]
  sub rax, [LOC + 56]
  add rax, [LOC + 48]
  add rax, [LOC + 40]
  mov [LOC + 32], rax
  lea rdi, [LOC + 32]
  mov esi, 8
  call put
  cmp qword [LOC + 48], 0
  je .no_blocks
  mov r14, [rbx + SH_SLOTS]       ; the dense chunks
  xor r15d, r15d
.block_slot:
  cmp r15, [rbx + SH_CAP]
  jae .no_blocks
  mov rax, r15
  shl rax, 4
  mov rcx, [r14 + rax]
  mov r13, [r14 + rax + 8]
  inc r15
  test rcx, rcx
  jz .block_slot
  cmp dword [r13 + CH_KIND], K_FULL
  jne .block_slot
  cmp dword [r13 + CH_DENSE], 1
  jne .block_slot
  dec rcx                         ; the key: chunk row << 32 | chunk column
  mov eax, ecx
  shl eax, 6
  mov [LOC + 4], eax              ; column
  shr rcx, 32
  shl ecx, 6
  mov [LOC], ecx                  ; row
  mov dword [LOC + 8], 8
  mov dword [LOC + 12], DENSE_BYTES
  lea rdi, [LOC]
  mov esi, 16
  call put
  lea rdi, [r13 + FULL_VALUES]
  mov esi, 4096 * 8
  call put
  lea rdi, [r13 + FULL_TYPES]
  mov esi, 4096
  call put
  jmp .block_slot
.no_blocks:
  xor r12d, r12d
.cell:
  cmp r12, [key_count]
  jae .done
  mov rax, [keys]
  mov r13, [rax + r12 * 8]
  inc r12
  mov eax, r13d
  mov [LOC + 4], eax              ; column
  mov rax, r13
  shr rax, 32
  mov [LOC], eax                  ; row
  cmp qword [LOC + 48], 0
  je .written_alone
  mov rdi, rbx
  mov esi, [LOC]
  mov edx, [LOC + 4]
  call sheet_is_dense
  test eax, eax
  jnz .cell                       ; it went out with its chunk
.written_alone:
  mov rdi, rbx
  mov esi, [LOC]
  mov edx, [LOC + 4]
  lea rcx, [LOC + 16]
  call cell_get
  cmp byte [LOC + 16 + C_TYPE], T_NUMBER
  jne .text
  mov dword [LOC + 8], 1
  mov dword [LOC + 12], 8
  lea rdi, [LOC]
  mov esi, 16
  call put
  lea rdi, [LOC + 16 + C_VALUE]
  mov esi, 8
  call put
  jmp .cell
.text:
  mov r14d, 0                     ; bytes in front of the input
  cmp byte [LOC + 16 + C_TYPE], T_STRING
  jne .read
  mov byte [cellbuf], 0x27        ; keep text as text when read back
  mov r14d, 1
.read:
  mov rdi, rbx
  mov esi, [LOC]
  mov edx, [LOC + 4]
  lea rcx, [cellbuf]
  add rcx, r14
  mov r8d, TEXT_MAX
  call sheet_input
  add rax, r14
  mov r15, rax
  mov dword [LOC + 8], 2
  mov [LOC + 12], eax
  lea rdi, [LOC]
  mov esi, 16
  call put
  lea rdi, [cellbuf]
  mov rsi, r15
  call put
  jmp .cell
.done:
  xor r12d, r12d
.width:
  cmp r12d, [rbx + SH_NWIDTHS]
  jae .widths_done
  mov rax, [rbx + SH_WIDTHS]
  mov rax, [rax + r12 * 8]        ; column, width
  inc r12d
  mov dword [LOC], 0
  mov [LOC + 4], eax
  mov dword [LOC + 8], 3
  mov dword [LOC + 12], 4
  shr rax, 32
  mov [LOC + 16], eax
  lea rdi, [LOC]
  mov esi, 20
  call put
  jmp .width
.widths_done:
  xor r12d, r12d
.height:
  cmp r12d, [rbx + SH_NHEIGHTS]
  jae .heights_done
  mov rax, [rbx + SH_HEIGHTS]
  mov rax, [rax + r12 * 8]        ; row, height
  inc r12d
  mov [LOC], eax
  mov dword [LOC + 4], 0
  mov dword [LOC + 8], 5
  mov dword [LOC + 12], 4
  shr rax, 32
  mov [LOC + 16], eax
  lea rdi, [LOC]
  mov esi, 20
  call put
  jmp .height
.heights_done:
  cmp dword [rbx + SH_ID], 1
  je .id_done
  mov qword [LOC], 0
  mov dword [LOC + 8], 6
  mov dword [LOC + 12], 4
  mov eax, [rbx + SH_ID]
  mov [LOC + 16], eax
  lea rdi, [LOC]
  mov esi, 20
  call put
.id_done:
  cmp dword [rbx + SH_NAMELEN], 0
  je .name_done
  mov qword [LOC], 0
  mov dword [LOC + 8], 7
  mov eax, [rbx + SH_NAMELEN]
  mov [LOC + 12], eax
  lea rdi, [LOC]
  mov esi, 16
  call put
  lea rdi, [rbx + SH_NAME]
  mov esi, [rbx + SH_NAMELEN]
  call put
.name_done:
  mov eax, [rbx + SH_FROZEN]
  test eax, eax
  jz .frozen_done
  movzx ecx, ax
  mov [LOC], ecx
  shr eax, 16
  mov [LOC + 4], eax
  mov dword [LOC + 8], 9
  mov dword [LOC + 12], 0
  lea rdi, [LOC]
  mov esi, 16
  call put
.frozen_done:
  lea rdi, [doc_font]
  cmp byte [rdi], 0
  je .font_done
  xor ecx, ecx
.font_length:
  cmp byte [rdi + rcx], 0
  je .font_measured
  inc ecx
  jmp .font_length
.font_measured:
  mov qword [LOC], 0
  mov dword [LOC + 8], 11
  mov [LOC + 12], ecx
  lea rdi, [LOC]
  mov esi, 16
  call put
  lea rdi, [doc_font]
  lea rsi, [doc_font]
  xor ecx, ecx
.font_again:
  cmp byte [rsi + rcx], 0
  je .font_put
  inc ecx
  jmp .font_again
.font_put:
  mov esi, ecx
  call put
.font_done:
  xor r12d, r12d
.merge_out:
  cmp r12d, [rbx + SH_NMERGES]
  jae .merges_done
  mov rax, r12
  shl rax, 4
  add rax, [rbx + SH_MERGES]
  inc r12d
  mov ecx, [rax]
  mov [LOC], ecx
  mov ecx, [rax + 4]
  mov [LOC + 4], ecx
  mov ecx, [rax + 8]
  mov [LOC + 16], ecx
  mov ecx, [rax + 12]
  mov [LOC + 20], ecx
  mov dword [LOC + 8], 10
  mov dword [LOC + 12], 8
  lea rdi, [LOC]
  mov esi, 24
  call put
  jmp .merge_out
.merges_done:
  mov eax, [doc_flags]
  test eax, eax
  jz .flags_done
  mov [LOC], eax
  mov dword [LOC + 4], 0
  mov dword [LOC + 8], 13
  mov dword [LOC + 12], 0
  lea rdi, [LOC]
  mov esi, 16
  call put
.flags_done:
  mov dword [LOC + 32], 0
.run_out:
  mov rdi, rbx
  mov esi, [LOC + 32]
  call sheet_hidden_run
  cmp eax, -1
  je .runs_done
  mov [LOC], eax
  mov [LOC + 4], edx
  lea ecx, [rdx + 1]
  mov [LOC + 32], ecx
  mov dword [LOC + 8], 14
  mov dword [LOC + 12], 0
  lea rdi, [LOC]
  mov esi, 16
  call put
  jmp .run_out
.runs_done:
  xor r12d, r12d
.chart_out:
  cmp r12d, [rbx + SH_NCHARTS]
  jae .charts_done
  imul rax, r12, CHART_SIZE
  add rax, [rbx + SH_CHARTS]
  mov ecx, [rax + CH_ROW]
  mov [LOC], ecx
  mov ecx, [rax + CH_COL]
  mov [LOC + 4], ecx
  mov dword [LOC + 8], 12
  mov dword [LOC + 12], 28
  lea rdi, [LOC]
  mov esi, 16
  call put
  imul rax, r12, CHART_SIZE       ; and what it holds
  add rax, [rbx + SH_CHARTS]
  inc r12d
  mov ecx, [rax + CH_TYPE]
  mov [LOC], ecx
  mov ecx, [rax + CH_W]
  mov [LOC + 4], ecx
  mov ecx, [rax + CH_H]
  mov [LOC + 8], ecx
  mov ecx, [rax + CH_R1]
  mov [LOC + 12], ecx
  mov ecx, [rax + CH_C1]
  mov [LOC + 16], ecx
  mov ecx, [rax + CH_R2]
  mov [LOC + 20], ecx
  mov ecx, [rax + CH_C2]
  mov [LOC + 24], ecx
  lea rdi, [LOC]
  mov esi, 28
  call put
  jmp .chart_out
.charts_done:
  cmp qword [LOC + 40], 0
  je .styles_done
  mov rdi, [rbx + SH_STYLES]
  call collect
  test eax, eax
  jz .fail
  xor r12d, r12d
.style:
  cmp r12, [key_count]
  jae .styles_done
  mov rax, [keys]
  mov rax, [rax + r12 * 8]
  inc r12
  mov [LOC + 4], eax              ; column
  shr rax, 32
  mov [LOC], eax                  ; row
  mov rdi, rbx
  mov esi, eax
  mov edx, [LOC + 4]
  call sheet_style
  mov [LOC + 16], eax
  mov dword [LOC + 8], 4
  mov dword [LOC + 12], 4
  lea rdi, [LOC]
  mov esi, 20
  call put
  jmp .style
.styles_done:
  call end_output
  EPILOG
.fail:
  xor eax, eax
  xor edx, edx
  EPILOG
ENDPROC sheet_serialize

; sheet_deserialize(rdi=data, rsi=length) -> rax=new sheet, or 0 if damaged
PROC sheet_deserialize, 48
  cmp rsi, 16
  jb .bad
  mov r12, rdi
  lea r13, [rdi + rsi]            ; end
  lea rax, [magic]
  mov rax, [rax]
  cmp [r12], rax
  jne .bad
  mov r15, [r12 + 8]              ; cells
  add r12, 16
  call sheet_new
  test rax, rax
  jz .bad
  mov rbx, rax
.cell:
  test r15, r15
  jz .finished
  dec r15
  lea rax, [r12 + 16]
  cmp rax, r13
  ja .damaged
  mov r14d, [r12 + 12]            ; length
  cmp r14, TEXT_MAX + 1
  jbe .length_ok
  cmp dword [r12 + 8], 8          ; only a whole chunk is longer than a text
  jne .damaged
.length_ok:
  lea rax, [r12 + r14 + 16]
  cmp rax, r13
  ja .damaged
  cmp dword [r12 + 8], 1
  jne .text
  cmp r14d, 8
  jne .damaged
  mov dword [LOC + C_AUX], 0
  mov byte [LOC + C_TYPE], T_NUMBER
  mov byte [LOC + C_NUMERIC], 1
  mov rax, [r12 + 16]
  mov [LOC + C_VALUE], rax
  mov rdi, rbx
  mov esi, [r12]
  mov edx, [r12 + 4]
  lea rcx, [LOC]
  call cell_put
  mov dword [rbx + SH_DIRTY], 1
  jmp .next
.text:
  cmp dword [r12 + 8], 8
  jne .not_chunk
  cmp r14d, DENSE_BYTES
  jne .damaged
  mov eax, [r12]
  or eax, [r12 + 4]
  test eax, 63
  jnz .damaged                    ; not the corner of a chunk
  mov edi, FULL_SIZE
  call heap_alloc
  test rax, rax
  jz .damaged
  mov [LOC], rax                  ; the new chunk
  mov rdi, rax
  mov ecx, FULL_SIZE / 8
  xor eax, eax
  rep stosq
  mov rax, [LOC]
  mov dword [rax + CH_KIND], K_FULL
  lea rsi, [r12 + 16]
  lea rdi, [rax + FULL_VALUES]
  mov ecx, 4096
  rep movsq                       ; the values as they are
  mov rax, [LOC]
  lea rsi, [r12 + 16 + 4096 * 8]  ; the types: 0 or 1, and the rest follows
  xor ecx, ecx                    ; slot
  xor r8d, r8d                    ; numbers
.chunk_cell:
  movzx edx, byte [rsi + rcx]
  cmp edx, 1
  ja .chunk_damaged
  mov [rax + FULL_TYPES + rcx], dl
  test edx, edx
  jnz .chunk_number
  cmp qword [rax + FULL_VALUES + rcx * 8], 0    ; nothing in an empty one
  jne .chunk_damaged
  jmp .chunk_next
.chunk_number:
  inc r8d
  mov r9d, ecx
  shr r9d, 6                      ; column
  mov r10d, ecx
  and r10d, 63                    ; row
  bts qword [rax + FULL_NUMERIC + r9 * 8], r10
.chunk_next:
  inc ecx
  cmp ecx, 4096
  jb .chunk_cell
  mov [rax + CH_COUNT], r8d
  mov rdi, rbx
  mov esi, [r12]
  shr esi, 6
  mov edx, [r12 + 4]
  shr edx, 6
  mov rcx, rax
  call sheet_put_chunk
  test eax, eax
  jz .chunk_damaged
  mov dword [rbx + SH_DIRTY], 1
  jmp .next
.chunk_damaged:
  mov rdi, [LOC]
  call heap_free
  jmp .damaged
.not_chunk:
  cmp dword [r12 + 8], 9
  jne .not_frozen
  test r14d, r14d
  jnz .damaged
  mov eax, [r12]
  cmp eax, 1000
  ja .damaged
  mov ecx, [r12 + 4]
  cmp ecx, 1000
  ja .damaged
  shl ecx, 16
  or eax, ecx
  mov [rbx + SH_FROZEN], eax
  jmp .next
.not_frozen:
  cmp dword [r12 + 8], 14
  jne .not_hidden
  test r14d, r14d
  jnz .damaged
  mov rdi, rbx
  mov esi, [r12]
  mov edx, [r12 + 4]
  call sheet_hide_range
  test eax, eax
  jz .damaged
  jmp .next
.not_hidden:
  cmp dword [r12 + 8], 13
  jne .not_flags
  test r14d, r14d
  jnz .damaged
  mov eax, [r12]
  cmp eax, 1
  ja .damaged
  mov [doc_flags], eax
  jmp .next
.not_flags:
  cmp dword [r12 + 8], 12
  jne .not_chart
  cmp r14d, 28
  jne .damaged
  mov eax, [r12 + 16]
  cmp eax, CHART_COLUMN
  jb .damaged
  cmp eax, CHART_PIE
  ja .damaged
  cmp dword [r12], 4000000        ; where it hangs from
  ja .damaged
  cmp dword [r12 + 4], 100000
  ja .damaged
  mov eax, [r12 + 20]
  sub eax, 80
  cmp eax, 1920
  ja .damaged
  mov eax, [r12 + 24]
  sub eax, 80
  cmp eax, 1920
  ja .damaged
  mov eax, [r12 + 28]
  cmp eax, [r12 + 36]
  ja .damaged
  mov ecx, [r12 + 36]
  sub ecx, eax
  cmp ecx, 100000
  ja .damaged
  mov eax, [r12 + 32]
  cmp eax, [r12 + 40]
  ja .damaged
  mov ecx, [r12 + 40]
  sub ecx, eax
  cmp ecx, 1000
  ja .damaged
  mov eax, [r12]                  ; the record: type, row, column, width, height, range
  mov [LOC + 4], eax
  mov eax, [r12 + 4]
  mov [LOC + 8], eax
  mov eax, [r12 + 16]
  mov [LOC], eax
  mov eax, [r12 + 20]
  mov [LOC + 12], eax
  mov eax, [r12 + 24]
  mov [LOC + 16], eax
  mov eax, [r12 + 28]
  mov [LOC + 20], eax
  mov eax, [r12 + 32]
  mov [LOC + 24], eax
  mov eax, [r12 + 36]
  mov [LOC + 28], eax
  mov eax, [r12 + 40]
  mov [LOC + 32], eax
  mov rdi, rbx
  lea rsi, [LOC]
  call sheet_chart_add
  cmp eax, -1
  je .damaged
  jmp .next
.not_chart:
  cmp dword [r12 + 8], 11
  jne .not_font
  test r14d, r14d
  jz .damaged
  cmp r14d, 63
  ja .damaged
  lea rdi, [r12 + 16]
  mov rsi, r14
  call utf8_count
  cmp rax, -1
  je .damaged
  lea rdi, [doc_font]
  lea rsi, [r12 + 16]
  mov ecx, r14d
  rep movsb
  mov byte [rdi], 0
  jmp .next
.not_font:
  cmp dword [r12 + 8], 10
  jne .not_merge
  cmp r14d, 8
  jne .damaged
  mov rdi, rbx
  mov esi, [r12]
  mov edx, [r12 + 4]
  mov ecx, [r12 + 16]
  mov r8d, [r12 + 20]
  call sheet_merge_add
  test eax, eax
  jz .damaged
  jmp .next
.not_merge:
  cmp dword [r12 + 8], 3
  jne .words
  cmp r14d, 4
  jne .damaged
  mov rdi, rbx
  mov esi, [r12 + 4]
  mov edx, [r12 + 16]
  call sheet_set_width
  test eax, eax
  jz .damaged
  jmp .next
.words:
  cmp dword [r12 + 8], 6
  jne .not_id
  cmp r14d, 4
  jne .damaged
  mov eax, [r12 + 16]
  test eax, eax
  jz .damaged
  cmp eax, 100000
  ja .damaged
  mov [rbx + SH_ID], eax
  jmp .next
.not_id:
  cmp dword [r12 + 8], 7
  jne .not_name
  lea rdi, [r12 + 16]
  mov rsi, r14
  call utf8_count
  cmp rax, -1
  je .damaged
  mov rdi, rbx
  lea rsi, [r12 + 16]
  mov rdx, r14
  call sheet_set_name
  test eax, eax
  jz .damaged
  jmp .next
.not_name:
  cmp dword [r12 + 8], 5
  jne .not_height
  cmp r14d, 4
  jne .damaged
  mov rdi, rbx
  mov esi, [r12]
  mov edx, [r12 + 16]
  call sheet_set_height
  test eax, eax
  jz .damaged
  jmp .next
.not_height:
  cmp dword [r12 + 8], 4
  jne .typed_text
  cmp r14d, 4
  jne .damaged
  mov rdi, rbx
  mov esi, [r12]
  mov edx, [r12 + 4]
  mov ecx, [r12 + 16]
  call sheet_set_style
  test eax, eax
  jz .damaged
  jmp .next
.typed_text:
  cmp dword [r12 + 8], 2
  jne .damaged
  lea rdi, [r12 + 16]
  mov rsi, r14
  call utf8_count
  cmp rax, -1
  je .damaged
  mov rdi, rbx
  mov esi, [r12]
  mov edx, [r12 + 4]
  lea rcx, [r12 + 16]
  mov r8, r14
  cmp r14, TEXT_MAX
  ja .damaged
  call sheet_set
  test eax, eax
  jz .damaged
.next:
  lea r12, [r12 + r14 + 16]
  jmp .cell
.finished:
  cmp r12, r13
  jne .damaged
  mov rax, rbx
  EPILOG
.damaged:
  mov rdi, rbx
  call sheet_free
.bad:
  xor eax, eax
  EPILOG
ENDPROC sheet_deserialize

; csv_import(rdi=sheet, rsi=text, rdx=length, ecx=field separator, r8d=row,
;            r9d=column) -> eax=1 ; places the table with its corner there
PROC csv_import, 64
  %define CI_SEP   LOC
  %define CI_ROW   LOC + 4
  %define CI_COL   LOC + 8
  %define CI_BASE  LOC + 12
  mov rbx, rdi
  mov r12, rsi                    ; cursor
  lea r13, [rsi + rdx]            ; end
  mov [CI_SEP], ecx
  mov [CI_ROW], r8d
  mov [CI_COL], r9d
  mov [CI_BASE], r9d
  mov rdi, rsi
  mov rsi, rdx
  call utf8_count
  cmp rax, -1
  je .fail
  lea rax, [r12 + 3]
  cmp rax, r13
  ja .field
  cmp word [r12], 0xBBEF          ; byte order mark
  jne .field
  cmp byte [r12 + 2], 0xBF
  jne .field
  add r12, 3
.field:
  cmp r12, r13
  jae .ok
  xor r14d, r14d                  ; bytes in the field
  lea r15, [cellbuf]
  cmp byte [r12], '"'
  jne .plain
  inc r12
.quoted:
  cmp r12, r13
  jae .ended
  mov al, [r12]
  inc r12
  cmp al, '"'
  jne .keep_quoted
  cmp r12, r13
  jae .ended
  cmp byte [r12], '"'
  jne .plain                      ; closing quote
  inc r12
.keep_quoted:
  cmp r14d, TEXT_MAX
  jae .fail
  mov [r15 + r14], al
  inc r14d
  jmp .quoted
.plain:
  cmp r12, r13
  jae .ended
  movzx eax, byte [r12]
  cmp eax, [CI_SEP]
  je .ended
  cmp eax, 10
  je .ended
  cmp eax, 13
  je .ended
  cmp r14d, TEXT_MAX
  jae .fail
  mov [r15 + r14], al
  inc r14d
  inc r12
  jmp .plain
.ended:
  test r14d, r14d
  jz .separator
  mov rdi, rbx
  mov esi, [CI_ROW]
  mov edx, [CI_COL]
  mov rcx, r15
  mov r8, r14
  call sheet_set
  test eax, eax
  jz .fail
.separator:
  cmp r12, r13
  jae .ok
  movzx eax, byte [r12]
  inc r12
  cmp eax, [CI_SEP]
  jne .newline
  inc dword [CI_COL]
  cmp r12, r13
  jb .field
  jmp .ok
.newline:
  cmp eax, 13
  jne .row
  cmp r12, r13
  jae .row
  cmp byte [r12], 10
  jne .row
  inc r12
.row:
  inc dword [CI_ROW]
  mov eax, [CI_BASE]
  mov [CI_COL], eax
  jmp .field
.ok:
  mov eax, 1
  EPILOG
.fail:
  xor eax, eax
  EPILOG
ENDPROC csv_import

; put_field(rdi=bytes, rsi=length, edx=separator): quoted when needed
PROC put_field
  mov r12, rdi
  mov r13, rsi
  mov r14d, edx
  xor ecx, ecx
.look:
  cmp rcx, r13
  jae .plain
  movzx eax, byte [r12 + rcx]
  inc rcx
  cmp eax, r14d
  je .quoted
  cmp eax, '"'
  je .quoted
  cmp eax, 10
  je .quoted
  cmp eax, 13
  je .quoted
  jmp .look
.plain:
  mov rdi, r12
  mov rsi, r13
  call put
  EPILOG
.quoted:
  mov edi, '"'
  call put_byte
  xor r15d, r15d
.char:
  cmp r15, r13
  jae .close
  movzx edi, byte [r12 + r15]
  mov ebx, edi
  call put_byte
  cmp ebx, '"'
  jne .step
  mov edi, '"'
  call put_byte
.step:
  inc r15
  jmp .char
.close:
  mov edi, '"'
  call put_byte
  EPILOG
ENDPROC put_field

; csv_export(rdi=sheet, rsi=range {row0, col0, row1, col1} or 0 for all,
;            edx=separator) -> rax=text or 0, rdx=length
; Shown values, from the top-left of the range (or A1).
PROC csv_export, 64
  %define CE_SEP  LOC
  %define CE_ROW  LOC + 4
  %define CE_COL  LOC + 8
  %define CE_R0   LOC + 12
  %define CE_C0   LOC + 16
  %define CE_R1   LOC + 20
  %define CE_C1   LOC + 24
  mov rbx, rdi
  mov [CE_SEP], edx
  mov qword [CE_R0], 0
  mov dword [CE_R1], -1
  mov dword [CE_C1], -1
  test rsi, rsi
  jz .all
  movups xmm0, [rsi]
  movups [CE_R0], xmm0
.all:
  call sheet_recalc
  mov rdi, rbx
  call collect
  test eax, eax
  jz .fail
  call begin_output
  mov eax, [CE_R0]
  mov [CE_ROW], eax
  mov eax, [CE_C0]
  mov [CE_COL], eax
  xor r12d, r12d                  ; key
  xor r13d, r13d                  ; anything written?
.cell:
  cmp r12, [key_count]
  jae .finish
  mov rax, [keys]
  mov r14, [rax + r12 * 8]
  inc r12
  mov r15d, r14d                  ; column
  shr r14, 32                     ; row
  cmp r14d, [CE_R0]
  jb .cell
  cmp r14d, [CE_R1]
  ja .finish
  cmp r15d, [CE_C0]
  jb .cell
  cmp r15d, [CE_C1]
  ja .cell
  mov eax, r14d
  sub eax, [CE_ROW]
  cmp eax, 1000000                ; refuse to write a mostly empty giant
  ja .fail
.lines:
  cmp [CE_ROW], r14d
  jae .columns
  mov edi, 10
  call put_byte
  inc dword [CE_ROW]
  mov eax, [CE_C0]
  mov [CE_COL], eax
  jmp .lines
.columns:
  mov eax, r15d
  sub eax, [CE_COL]
  cmp eax, 100000
  ja .fail
.commas:
  cmp [CE_COL], r15d
  jae .value
  mov edi, [CE_SEP]
  call put_byte
  inc dword [CE_COL]
  jmp .commas
.value:
  mov rdi, rbx
  mov esi, r14d
  mov edx, r15d
  lea rcx, [cellbuf]
  mov r8d, TEXT_MAX
  call sheet_display
  lea rdi, [cellbuf]
  mov rsi, rax
  mov edx, [CE_SEP]
  call put_field
  mov r13d, 1
  jmp .cell
.finish:
  test r13d, r13d
  jz .done
  mov edi, 10
  call put_byte
.done:
  call end_output
  EPILOG
.fail:
  xor eax, eax
  xor edx, edx
  EPILOG
ENDPROC csv_export

; sheet_keys(rdi=sheet) -> rax=row << 32 | column of every cell, in row order
; (valid until the next call into this file), rdx=how many; rax=0 on failure
PROC sheet_keys
  call collect
  test eax, eax
  jz .fail
  mov rax, [keys]
  mov rdx, [key_count]
  EPILOG
.fail:
  xor eax, eax
  xor edx, edx
  EPILOG
ENDPROC sheet_keys

; used_bounds(rdi=sheet, rsi=out {last row, last column}) -> eax=cells
PROC used_bounds
  mov rbx, rsi
  mov qword [rbx], 0
  call collect
  xor eax, eax
  xor ecx, ecx                    ; widest column
.next:
  cmp rax, [key_count]
  jae .done
  mov rdx, [keys]
  mov rdx, [rdx + rax * 8]
  cmp edx, ecx
  cmova ecx, edx
  shr rdx, 32
  mov [rbx], edx                  ; sorted: the last row wins
  inc rax
  jmp .next
.done:
  mov [rbx + 4], ecx
  EPILOG
ENDPROC used_bounds

; sheet_font() -> rax=the 64 bytes holding the document's font family name ("" for
; the built-in one): set by reading a file, written into every sheet saved
LEAF sheet_font
  lea rax, [doc_font]
  ret

; sheet_flags() -> rax=the document's page setup (see doc_flags), set by reading a file
LEAF sheet_flags
  lea rax, [doc_flags]
  ret

EXPORT of_sheet_font, sheet_font
EXPORT of_sheet_flags, sheet_flags
