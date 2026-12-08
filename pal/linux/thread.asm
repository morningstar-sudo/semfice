; Threads and thread context (Linux, raw syscalls).
%include "inc/abi.inc"
%include "inc/tctx.inc"
extern heap_alloc
extern os_alloc
extern os_free

%define SYS_mprotect     10
%define SYS_clone        56
%define SYS_exit         60
%define SYS_sigaltstack  131
%define SYS_arch_prctl   158
%define SYS_gettid       186
%define SYS_futex        202
%define ARCH_SET_GS      0x1001
%define ARCH_GET_GS      0x1004
; VM FS FILES SIGHAND THREAD SYSVSEM PARENT_SETTID CHILD_CLEARTID
%define CLONE_FLAGS      0x350F00

; mapping layout: [guard 4K][stack][alt stack][control block 4K]
%define GUARD      4096
%define STACK_SZ   (1024 * 1024)
%define ALT_SZ     (64 * 1024)
%define CTRL_SZ    4096
%define MAP_SZ     (GUARD + STACK_SZ + ALT_SZ + CTRL_SZ)

%define TH_FN      0
%define TH_ARG     8
%define TH_RESULT  16
%define TH_TID     24
%define TH_BASE    32
%define TH_TCTX    64

section .text

; tls_init(): nothing to allocate on Linux
LEAF tls_init
  ret

; tctx_bind(rdi=context): point GS at it
LEAF tctx_bind
  mov [rdi + TC_SELF], rdi
  mov rsi, rdi
  mov edi, ARCH_SET_GS
  mov eax, SYS_arch_prctl
  syscall
  ret

; tctx_peek() -> rax=context or 0 (safe even if GS was never set)
PROC tctx_peek, 16
  mov edi, ARCH_GET_GS
  lea rsi, [LOC]
  mov eax, SYS_arch_prctl
  syscall
  mov rax, [LOC]
  EPILOG
ENDPROC tctx_peek

; ensure_tctx() -> rax=context of this thread, creating it if needed.
; Used for threads we did not create (e.g. Python's, via ctypes).
PROC ensure_tctx
  mov eax, SYS_gettid
  syscall
  mov r12, rax
  call tctx_peek
  test rax, rax
  jz .create
  cmp [rax + TC_ID], r12          ; a new thread inherits its parent's GS
  je .done
.create:
  mov edi, TC_SIZE
  call heap_alloc
  test rax, rax
  jz .fail
  mov rbx, rax
  mov rdi, rax
  mov ecx, TC_SIZE / 8
  xor eax, eax
  rep stosq
  mov [rbx + TC_ID], r12
  mov rdi, rbx
  call tctx_bind
  mov rax, rbx
.done:
  EPILOG
.fail:
  ud2
ENDPROC ensure_tctx

; altstack_set(rdi=base, rsi=size): signal stack of the calling thread
PROC altstack_set, 32
  mov [LOC], rdi
  mov qword [LOC + 8], 0
  mov [LOC + 16], rsi
  lea rdi, [LOC]
  xor esi, esi
  mov eax, SYS_sigaltstack
  syscall
  EPILOG
ENDPROC altstack_set

; thread_create(rdi=fn, rsi=arg) -> rax=handle or 0
PROC thread_create
  mov r12, rdi
  mov r13, rsi
  mov edi, MAP_SZ
  call os_alloc
  test rax, rax
  jz .done
  mov r14, rax                    ; mapping base
  mov rdi, rax
  mov esi, GUARD
  xor edx, edx                    ; PROT_NONE
  mov eax, SYS_mprotect
  syscall
  lea rbx, [r14 + GUARD + STACK_SZ + ALT_SZ]    ; control block
  mov [rbx + TH_FN], r12
  mov [rbx + TH_ARG], r13
  mov [rbx + TH_BASE], r14
  lea rax, [r14 + GUARD]
  mov [rbx + TH_TCTX + TC_STACK_LO], rax
  lea rax, [r14 + GUARD + STACK_SZ]
  mov [rbx + TH_TCTX + TC_STACK_HI], rax
  mov [rbx + TH_TCTX + TC_ALTSTACK], rax

  mov edi, CLONE_FLAGS
  lea rsi, [r14 + GUARD + STACK_SZ]             ; child stack top
  lea rdx, [rbx + TH_TID]
  lea r10, [rbx + TH_TID]
  xor r8d, r8d
  mov eax, SYS_clone
  syscall
  test rax, rax
  jz .child
  js .fail
  mov rax, rbx
.done:
  EPILOG
.fail:
  mov rdi, r14
  mov esi, MAP_SZ
  call os_free
  xor eax, eax
  EPILOG

.child:
  ; new stack; rbx = control block (registers are copied by clone)
  xor ebp, ebp                    ; end of the backtrace chain
  lea rdi, [rbx + TH_TCTX]
  call tctx_bind
  mov eax, SYS_gettid
  syscall
  mov [rbx + TH_TCTX + TC_ID], rax
  mov rdi, [rbx + TH_TCTX + TC_ALTSTACK]
  mov esi, ALT_SZ
  call altstack_set
  mov rdi, [rbx + TH_ARG]
  call [rbx + TH_FN]
  mov [rbx + TH_RESULT], rax
  xor edi, edi
  mov eax, SYS_exit               ; kernel clears TH_TID and wakes the joiner
  syscall
  ud2
ENDPROC thread_create

; thread_join(rdi=handle) -> rax=value returned by the thread function
PROC thread_join
  mov rbx, rdi
.wait:
  mov edx, [rbx + TH_TID]
  test edx, edx
  jz .exited
  lea rdi, [rbx + TH_TID]
  xor esi, esi                    ; FUTEX_WAIT
  xor r10d, r10d
  mov eax, SYS_futex
  syscall
  jmp .wait
.exited:
  mov r12, [rbx + TH_RESULT]
  mov rdi, [rbx + TH_BASE]
  mov esi, MAP_SZ
  call os_free
  mov rax, r12
  EPILOG
ENDPROC thread_join
