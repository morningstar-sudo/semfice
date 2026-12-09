; Merged cells: rectangles {first row, first column, last row, last column} kept
; per sheet. The first cell (the anchor) holds the content; the others are hidden.
%include "inc/abi.inc"
%include "inc/sheet.inc"
extern heap_alloc

section .text

; sheet_merge_at(rdi=sheet, esi=row, edx=column) -> rax=the 16-byte rectangle, or 0
PROC sheet_merge_at
  mov rcx, [rdi + SH_MERGES]
  test rcx, rcx
  jz .none
  mov r8d, [rdi + SH_NMERGES]
.next:
  test r8d, r8d
  jz .none
  cmp esi, [rcx]
  jb .skip
  cmp esi, [rcx + 8]
  ja .skip
  cmp edx, [rcx + 4]
  jb .skip
  cmp edx, [rcx + 12]
  ja .skip
  mov rax, rcx
  EPILOG
.skip:
  add rcx, 16
  dec r8d
  jmp .next
.none:
  xor eax, eax
  EPILOG
ENDPROC sheet_merge_at

; sheet_merge_add(rdi=sheet, esi=first row, edx=first column, ecx=last row,
;                 r8d=last column) -> eax=1, or 0 if it is one cell, backwards or full.
; Merges that overlap the new one are dropped.
PROC sheet_merge_add
  mov rbx, rdi
  cmp esi, ecx
  ja .fail
  cmp edx, r8d
  ja .fail
  mov eax, esi
  xor eax, ecx
  mov r9d, edx
  xor r9d, r8d
  or eax, r9d
  jz .fail                        ; a single cell
  mov r12d, esi
  mov r13d, edx
  mov r14d, ecx
  mov r15d, r8d
  cmp qword [rbx + SH_MERGES], 0
  jne .have
  mov edi, MAX_MERGES * 16
  call heap_alloc
  test rax, rax
  jz .fail
  mov [rbx + SH_MERGES], rax
  mov dword [rbx + SH_NMERGES], 0
.have:
  mov rcx, [rbx + SH_MERGES]
  xor edx, edx                    ; index
.scan:
  cmp edx, [rbx + SH_NMERGES]
  jae .append
  mov rax, rdx
  shl rax, 4
  add rax, rcx
  cmp [rax + 8], r12d
  jb .keep
  cmp [rax], r14d
  ja .keep
  cmp [rax + 12], r13d
  jb .keep
  cmp [rax + 4], r15d
  ja .keep
  mov esi, [rbx + SH_NMERGES]     ; overlapping: the last one takes its place
  dec esi
  mov [rbx + SH_NMERGES], esi
  shl rsi, 4
  add rsi, rcx
  movups xmm0, [rsi]
  movups [rax], xmm0
  jmp .scan
.keep:
  inc edx
  jmp .scan
.append:
  mov eax, [rbx + SH_NMERGES]
  cmp eax, MAX_MERGES
  jae .fail
  shl rax, 4
  add rax, rcx
  mov [rax], r12d
  mov [rax + 4], r13d
  mov [rax + 8], r14d
  mov [rax + 12], r15d
  inc dword [rbx + SH_NMERGES]
  mov dword [rbx + SH_DIRTY], 1
  mov eax, 1
  EPILOG
.fail:
  xor eax, eax
  EPILOG
ENDPROC sheet_merge_add

; sheet_merge_remove(rdi=sheet, esi=row, edx=column) -> eax=1 if one was undone
PROC sheet_merge_remove
  mov rbx, rdi
  call sheet_merge_at
  test rax, rax
  jz .none
  mov ecx, [rbx + SH_NMERGES]
  dec ecx
  mov [rbx + SH_NMERGES], ecx
  shl rcx, 4
  add rcx, [rbx + SH_MERGES]
  movups xmm0, [rcx]
  movups [rax], xmm0
  mov dword [rbx + SH_DIRTY], 1
  mov eax, 1
  EPILOG
.none:
  xor eax, eax
  EPILOG
ENDPROC sheet_merge_remove

EXPORT of_sheet_merge_at, sheet_merge_at
EXPORT of_sheet_merge_add, sheet_merge_add
EXPORT of_sheet_merge_remove, sheet_merge_remove
