; Rows that are hidden (by a filter): a bit for each of the first MAX_HIDDEN_ROW rows.
%include "inc/abi.inc"
%include "inc/sheet.inc"
extern heap_alloc

section .text

; sheet_row_hidden(rdi=sheet, esi=row) -> eax=1 if it is hidden
LEAF sheet_row_hidden
  mov rcx, [rdi + SH_HIDDEN]
  xor eax, eax
  test rcx, rcx
  jz .done
  cmp esi, MAX_HIDDEN_ROW
  jae .done
  bt dword [rcx], esi             ; (bit strings reach beyond the first dword)
  setc al
.done:
  ret

; sheet_set_hidden(rdi=sheet, esi=row, edx=1 to hide, 0 to show) -> eax=1 if it is so now
PROC sheet_set_hidden
  mov rbx, rdi
  mov r12d, esi
  mov r13d, edx
  cmp esi, MAX_HIDDEN_ROW
  jae .no
  cmp qword [rbx + SH_HIDDEN], 0
  jne .have
  test edx, edx
  jz .yes                         ; nothing is hidden: showing is done
  mov edi, MAX_HIDDEN_ROW / 8
  call heap_alloc
  test rax, rax
  jz .no
  mov [rbx + SH_HIDDEN], rax
  mov rdi, rax
  mov ecx, MAX_HIDDEN_ROW / 64
  xor eax, eax
  rep stosq
  mov dword [rbx + SH_NHIDDEN], 0
.have:
  mov rcx, [rbx + SH_HIDDEN]
  test r13d, r13d
  jz .show
  bts dword [rcx], r12d
  jc .yes
  inc dword [rbx + SH_NHIDDEN]
  jmp .yes
.show:
  btr dword [rcx], r12d
  jnc .yes
  dec dword [rbx + SH_NHIDDEN]
.yes:
  mov dword [rbx + SH_DIRTY], 1
  mov eax, 1
  EPILOG
.no:
  xor eax, eax
  EPILOG
ENDPROC sheet_set_hidden

; sheet_unhide_all(rdi=sheet)
LEAF sheet_unhide_all
  mov rax, [rdi + SH_HIDDEN]
  test rax, rax
  jz .done
  cmp dword [rdi + SH_NHIDDEN], 0
  je .done
  mov r8, rdi
  mov rdi, rax
  mov ecx, MAX_HIDDEN_ROW / 64
  xor eax, eax
  rep stosq
  mov dword [r8 + SH_NHIDDEN], 0
  mov dword [r8 + SH_DIRTY], 1
.done:
  ret

; sheet_hidden_count(rdi=sheet) -> eax
LEAF sheet_hidden_count
  mov eax, [rdi + SH_NHIDDEN]
  ret

; sheet_hidden_run(rdi=sheet, esi=from) -> eax=first hidden row at or after it, edx=the last
; row of that run; eax=-1 if there is none
PROC sheet_hidden_run
  mov rcx, [rdi + SH_HIDDEN]
  mov eax, -1
  test rcx, rcx
  jz .done
  cmp dword [rdi + SH_NHIDDEN], 0
  je .done
  mov r8d, esi
.look:
  cmp r8d, MAX_HIDDEN_ROW
  jae .done
  bt dword [rcx], r8d
  jc .found
  inc r8d
  jmp .look
.found:
  mov r9d, r8d
.extend:
  lea r10d, [r9 + 1]
  cmp r10d, MAX_HIDDEN_ROW
  jae .end
  bt dword [rcx], r10d
  jnc .end
  mov r9d, r10d
  jmp .extend
.end:
  mov eax, r8d
  mov edx, r9d
.done:
  EPILOG
ENDPROC sheet_hidden_run

; sheet_hide_range(rdi=sheet, esi=first row, edx=last row) -> eax=1 if it is a good range
PROC sheet_hide_range
  mov rbx, rdi
  mov r12d, esi
  mov r13d, edx
  cmp esi, edx
  ja .no
  cmp edx, MAX_HIDDEN_ROW
  jae .no
.row:
  mov rdi, rbx
  mov esi, r12d
  mov edx, 1
  call sheet_set_hidden
  test eax, eax
  jz .no
  inc r12d
  cmp r12d, r13d
  jbe .row
  mov eax, 1
  EPILOG
.no:
  xor eax, eax
  EPILOG
ENDPROC sheet_hide_range

EXPORT of_sheet_row_hidden, sheet_row_hidden
EXPORT of_sheet_hide_range, sheet_hide_range
EXPORT of_sheet_set_hidden, sheet_set_hidden
EXPORT of_sheet_unhide_all, sheet_unhide_all
EXPORT of_sheet_hidden_count, sheet_hidden_count
