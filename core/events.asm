; Input event queue shared by both window back ends (single threaded).
%include "inc/abi.inc"
%include "inc/gfx.inc"
%define QLEN 128

section .bss
queue: resb QLEN * EV_SIZE
head:  resd 1
tail:  resd 1

section .text

; ev_push(edi=type, esi=x, edx=y, ecx=data)
; Consecutive mouse moves are merged; a full queue drops the event.
LEAF ev_push
  lea r8, [queue]
  mov eax, [tail]
  cmp edi, EV_TIMER
  jne .not_timer
  cmp eax, [head]
  je .append
  lea r9d, [rax - 1]
  and r9d, QLEN - 1
  shl r9d, 4
  cmp dword [r8 + r9], EV_TIMER
  je .full                        ; already waiting
  jmp .append
.not_timer:
  cmp edi, EV_MOUSEMOVE
  jne .append
  cmp eax, [head]
  je .append
  lea r9d, [rax - 1]
  and r9d, QLEN - 1
  shl r9d, 4
  cmp dword [r8 + r9], EV_MOUSEMOVE
  jne .append
  mov [r8 + r9 + 4], esi
  mov [r8 + r9 + 8], edx
  ret
.append:
  mov r9d, eax
  sub r9d, [head]
  cmp r9d, QLEN
  jae .full
  mov r9d, eax
  and r9d, QLEN - 1
  shl r9d, 4
  mov [r8 + r9], edi
  mov [r8 + r9 + 4], esi
  mov [r8 + r9 + 8], edx
  mov [r8 + r9 + 12], ecx
  inc dword [tail]
.full:
  ret

; ev_pop(rdi=out) -> eax=1 if an event was copied
LEAF ev_pop
  mov eax, [head]
  cmp eax, [tail]
  je .empty
  and eax, QLEN - 1
  shl eax, 4
  lea r8, [queue]
  movups xmm0, [r8 + rax]
  movups [rdi], xmm0
  inc dword [head]
  mov eax, 1
  ret
.empty:
  xor eax, eax
  ret
