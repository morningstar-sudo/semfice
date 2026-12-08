; Threads and thread context (Windows).
%include "inc/abi.inc"
%include "inc/tctx.inc"
extern heap_alloc
extern heap_free

%define TH_FN      0
%define TH_ARG     8
%define TH_RESULT  16
%define TH_HANDLE  24
%define TH_SIZE    32

section .data
global g_tls_index
align 4
g_tls_index: dd -1
tls_lock:    dd 0

section .text

; tls_init(): allocate the TLS slot once
PROC tls_init
  cmp dword [g_tls_index], -1
  jne .done
  LOCK_ACQUIRE tls_lock
  cmp dword [g_tls_index], -1
  jne .unlock
  WCALL TlsAlloc
  cmp eax, 64                     ; only TlsSlots[0..63] live inside the TEB
  jae .fail
  mov [g_tls_index], eax
.unlock:
  LOCK_RELEASE tls_lock
.done:
  EPILOG
.fail:
  ud2
ENDPROC tls_init

; ensure_tctx() -> rax=context of this thread, creating it if needed
PROC ensure_tctx
  call tls_init
  GET_TCTX rax, eax
  test rax, rax
  jnz .done
  mov edi, TC_SIZE
  call heap_alloc
  test rax, rax
  jz .fail
  mov rbx, rax
  mov rdi, rax
  mov ecx, TC_SIZE / 8
  xor eax, eax
  rep stosq
  mov [rbx + TC_SELF], rbx
  WCALL GetCurrentThreadId
  mov [rbx + TC_ID], rax
  mov rax, [gs: 8]                ; TEB.StackBase
  mov [rbx + TC_STACK_HI], rax
  mov rax, [gs: 16]               ; TEB.StackLimit
  mov [rbx + TC_STACK_LO], rax
  mov ecx, [g_tls_index]
  mov rdx, rbx
  WCALL TlsSetValue
  mov rax, rbx
.done:
  EPILOG
.fail:
  ud2
ENDPROC ensure_tctx

; body of every thread created by thread_create (rdi=control block)
PROC thread_body, 16
  mov qword [rbp], 0              ; end of the backtrace chain
  mov rbx, rdi
  call ensure_tctx
  mov dword [LOC], 65536          ; keep room to report a stack overflow
  lea rcx, [LOC]
  WCALL SetThreadStackGuarantee
  mov rdi, [rbx + TH_ARG]
  call [rbx + TH_FN]
  mov [rbx + TH_RESULT], rax
  GET_TCTX rax, eax
  mov rdi, rax
  call heap_free
  xor eax, eax
  EPILOG
ENDPROC thread_body

EXPORT cb_thread, thread_body

; thread_create(rdi=fn, rsi=arg) -> rax=handle or 0
PROC thread_create
  mov r12, rdi
  mov r13, rsi
  call tls_init
  mov edi, TH_SIZE
  call heap_alloc
  test rax, rax
  jz .done
  mov rbx, rax
  mov [rbx + TH_FN], r12
  mov [rbx + TH_ARG], r13
  mov qword [rbx + TH_RESULT], 0
  xor ecx, ecx
  xor edx, edx
  lea r8, [cb_thread]
  mov r9, rbx
  mov qword [rsp + 32], 0
  mov qword [rsp + 40], 0
  WCALL CreateThread
  test rax, rax
  jz .fail
  mov [rbx + TH_HANDLE], rax
  mov rax, rbx
.done:
  EPILOG
.fail:
  mov rdi, rbx
  call heap_free
  xor eax, eax
  EPILOG
ENDPROC thread_create

; thread_join(rdi=handle) -> rax=value returned by the thread function
PROC thread_join
  mov rbx, rdi
  mov rcx, [rbx + TH_HANDLE]
  mov edx, -1
  WCALL WaitForSingleObject
  mov rcx, [rbx + TH_HANDLE]
  WCALL CloseHandle
  mov r12, [rbx + TH_RESULT]
  mov rdi, rbx
  call heap_free
  mov rax, r12
  EPILOG
ENDPROC thread_join
