; Self-check: every thread sees its own context.
%include "inc/abi.inc"
%include "inc/tctx.inc"
extern ensure_tctx
extern thread_create
extern thread_join

%define MAXT 32

section .text

; tctx_worker(rdi=tag) -> 1 if this thread's context stayed private
PROC tctx_worker
  mov rbx, rdi
  GET_TCTX rax, eax
  mov r12, rax
  cmp [rax + TC_SELF], rax
  jne .bad
  mov [rax + TC_EPOCH], rbx
  mov ecx, 200000
.spin:
  pause
  dec ecx
  jnz .spin
  GET_TCTX rax, eax
  cmp rax, r12
  jne .bad
  cmp [rax + TC_EPOCH], rbx
  jne .bad
  mov eax, 1
  EPILOG
.bad:
  xor eax, eax
  EPILOG
ENDPROC tctx_worker

; thread_selftest(rdi=n <= 32) -> number of threads that passed
PROC thread_selftest, MAXT * 8
  mov r12, rdi
  mov eax, MAXT
  cmp r12, rax
  cmova r12, rax
  call ensure_tctx                ; also initialises TLS before spawning
  xor r13d, r13d
.spawn:
  cmp r13, r12
  jae .spawned
  lea rdi, [tctx_worker]
  lea rsi, [r13 + 100]
  call thread_create
  mov [LOC + r13 * 8], rax
  inc r13
  jmp .spawn
.spawned:
  xor r13d, r13d
  xor r14d, r14d
.join:
  cmp r13, r12
  jae .done
  mov rdi, [LOC + r13 * 8]
  inc r13
  test rdi, rdi
  jz .join
  call thread_join
  add r14, rax
  jmp .join
.done:
  mov rax, r14
  EPILOG
ENDPROC thread_selftest

EXPORT of_thread_selftest, thread_selftest
EXPORT of_tctx_current, ensure_tctx
