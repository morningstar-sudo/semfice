; Undo / redo stacks of piece table snapshots.
%include "inc/abi.inc"
extern heap_alloc
extern heap_free
extern pt_snapshot
extern pt_restore
extern pt_snapshot_free

%define DEPTH     1000
%define H_UNDO    0               ; number of snapshots
%define H_REDO    8
%define H_ULIST   16
%define H_RLIST   (16 + DEPTH * 8)
%define H_SIZE    (16 + DEPTH * 16)

section .text

; hist_new() -> rax=history or 0
PROC hist_new
  mov edi, H_SIZE
  call heap_alloc
  test rax, rax
  jz .done
  mov qword [rax + H_UNDO], 0
  mov qword [rax + H_REDO], 0
.done:
  EPILOG
ENDPROC hist_new

; hist_free(rdi=history or 0)
PROC hist_free
  test rdi, rdi
  jz .done
  mov rbx, rdi
  call clear_redo
.next:
  mov rax, [rbx + H_UNDO]
  test rax, rax
  jz .empty
  dec rax
  mov [rbx + H_UNDO], rax
  mov rdi, [rbx + H_ULIST + rax * 8]
  call pt_snapshot_free
  jmp .next
.empty:
  mov rdi, rbx
  call heap_free
.done:
  EPILOG
ENDPROC hist_free

; clear_redo(rdi=history)
PROC clear_redo
  mov rbx, rdi
.next:
  mov rax, [rbx + H_REDO]
  test rax, rax
  jz .done
  dec rax
  mov [rbx + H_REDO], rax
  mov rdi, [rbx + H_RLIST + rax * 8]
  call pt_snapshot_free
  jmp .next
.done:
  EPILOG
ENDPROC clear_redo

; push_undo(rdi=history, rsi=snapshot): the oldest entry is dropped when full
PROC push_undo
  mov rbx, rdi
  mov r12, rsi
  cmp qword [rbx + H_UNDO], DEPTH
  jb .room
  mov rdi, [rbx + H_ULIST]
  call pt_snapshot_free
  lea rdi, [rbx + H_ULIST]
  lea rsi, [rbx + H_ULIST + 8]
  mov ecx, DEPTH - 1
  rep movsq
  dec qword [rbx + H_UNDO]
.room:
  mov rax, [rbx + H_UNDO]
  mov [rbx + H_ULIST + rax * 8], r12
  inc qword [rbx + H_UNDO]
  EPILOG
ENDPROC push_undo

; hist_checkpoint(rdi=history, rsi=table, rdx=cursor): call before editing
PROC hist_checkpoint
  mov rbx, rdi
  mov rdi, rsi
  mov rsi, rdx
  call pt_snapshot
  test rax, rax
  jz .done
  mov r12, rax
  mov rdi, rbx
  call clear_redo
  mov rdi, rbx
  mov rsi, r12
  call push_undo
.done:
  EPILOG
ENDPROC hist_checkpoint

; hist_undo(rdi=history, rsi=table, rdx=cursor) -> rax=cursor to use, -1 none
PROC hist_undo
  mov rbx, rdi
  mov r12, rsi
  cmp qword [rbx + H_UNDO], 0
  je .none
  mov rdi, rsi
  mov rsi, rdx
  call pt_snapshot                ; current state, for redo
  test rax, rax
  jz .none
  mov r13, rax
  mov rax, [rbx + H_UNDO]
  mov r14, [rbx + H_ULIST + rax * 8 - 8]
  mov rdi, r12
  mov rsi, r14
  call pt_restore
  test eax, eax
  jz .drop
  dec qword [rbx + H_UNDO]
  mov rax, [rbx + H_REDO]
  mov [rbx + H_RLIST + rax * 8], r13
  inc qword [rbx + H_REDO]
  mov r15, [r14 + 24]             ; saved cursor
  mov rdi, r14
  call pt_snapshot_free
  mov rax, r15
  EPILOG
.drop:
  mov rdi, r13
  call pt_snapshot_free
.none:
  mov rax, -1
  EPILOG
ENDPROC hist_undo

; hist_redo(rdi=history, rsi=table, rdx=cursor) -> rax=cursor to use, -1 none
PROC hist_redo
  mov rbx, rdi
  mov r12, rsi
  cmp qword [rbx + H_REDO], 0
  je .none
  mov rdi, rsi
  mov rsi, rdx
  call pt_snapshot
  test rax, rax
  jz .none
  mov r13, rax
  mov rax, [rbx + H_REDO]
  mov r14, [rbx + H_RLIST + rax * 8 - 8]
  mov rdi, r12
  mov rsi, r14
  call pt_restore
  test eax, eax
  jz .drop
  dec qword [rbx + H_REDO]
  mov rdi, rbx
  mov rsi, r13
  call push_undo
  mov r15, [r14 + 24]
  mov rdi, r14
  call pt_snapshot_free
  mov rax, r15
  EPILOG
.drop:
  mov rdi, r13
  call pt_snapshot_free
.none:
  mov rax, -1
  EPILOG
ENDPROC hist_redo

EXPORT of_hist_new, hist_new
EXPORT of_hist_checkpoint, hist_checkpoint
EXPORT of_hist_undo, hist_undo
EXPORT of_hist_redo, hist_redo
