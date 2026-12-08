; Crash handler (Linux): rt_sigaction with our own restorer, alt stack.
%include "inc/abi.inc"
%include "inc/crash.inc"
%include "inc/tctx.inc"
extern g_crash_info
extern crash_format
extern fmt_str
extern fmt_dec
extern tctx_peek
extern __ehdr_start

%define SYS_write          1
%define SYS_open           2
%define SYS_close          3
%define SYS_rt_sigaction   13
%define SYS_rt_sigreturn   15
%define SYS_clock_gettime  228
%define SYS_exit_group     231
%define SA_FLAGS           0x0C000004   ; SIGINFO | RESTORER | ONSTACK
%define MC                 40           ; offset of gregs inside ucontext

section .rodata
p_prefix: db "crash-", 0
p_suffix: db ".log", 0
signals:  db 4, 6, 7, 8, 11       ; ILL ABRT BUS FPE SEGV
; gregs index for rax rcx rdx rbx rsp rbp rsi rdi r8..r15
reg_map:  db 13, 14, 12, 11, 15, 10, 9, 8, 0, 1, 2, 3, 4, 5, 6, 7

section .bss
crash_busy: resd 1
log_path:   resb 64

section .text

LEAF sig_restorer
  mov eax, SYS_rt_sigreturn
  syscall

; on_signal(edi=signo, rsi=siginfo, rdx=ucontext) : never returns
PROC on_signal, 32
  mov r12d, edi
  mov r13, rsi
  mov r14, rdx
  mov eax, 1
  xchg eax, [crash_busy]
  test eax, eax
  jz .first
.park:
  pause
  jmp .park
.first:
  lea rbx, [g_crash_info]
  mov [rbx + CI_CODE], r12
  mov rax, [r13 + 16]             ; si_addr
  mov [rbx + CI_FAULT], rax
  mov rax, [r14 + MC + 16 * 8]
  mov [rbx + CI_RIP], rax
  lea rax, [__ehdr_start]
  mov [rbx + CI_BASE], rax
  lea r8, [reg_map]
  xor ecx, ecx
.regs:
  movzx eax, byte [r8 + rcx]
  mov rax, [r14 + MC + rax * 8]
  mov [rbx + CI_REGS + rcx * 8], rax
  inc ecx
  cmp ecx, 16
  jb .regs
  call tctx_peek
  test rax, rax
  jz .nostack
  mov rax, [rax + TC_STACK_HI]
.nostack:
  mov [rbx + CI_STACK_HI], rax

  xor edi, edi                    ; CLOCK_REALTIME
  lea rsi, [LOC]
  mov eax, SYS_clock_gettime
  syscall
  lea rdi, [log_path]
  lea rsi, [p_prefix]
  call fmt_str
  mov rdi, rax
  mov rsi, [LOC]
  call fmt_dec
  mov rdi, rax
  lea rsi, [p_suffix]
  call fmt_str
  mov byte [rax], 0

  call crash_format
  mov r14, rax
  mov r15, rdx
  lea rdi, [log_path]
  mov esi, 0x241                  ; O_WRONLY | O_CREAT | O_TRUNC
  mov edx, 0o644
  mov eax, SYS_open
  syscall
  test rax, rax
  js .quit
  mov rbx, rax
  mov rdi, rax
  mov rsi, r14
  mov rdx, r15
  mov eax, SYS_write
  syscall
  mov rdi, rbx
  mov eax, SYS_close
  syscall
.quit:
  mov edi, CRASH_EXIT
  mov eax, SYS_exit_group
  syscall
  ud2
ENDPROC on_signal

; crash_install(): process-wide handlers (alt stacks are per thread)
PROC crash_install, 32
  lea rax, [on_signal]
  mov [LOC], rax
  mov qword [LOC + 8], SA_FLAGS
  lea rax, [sig_restorer]
  mov [LOC + 16], rax
  mov qword [LOC + 24], 0
  xor ebx, ebx
.loop:
  lea rax, [signals]
  movzx edi, byte [rax + rbx]
  lea rsi, [LOC]
  xor edx, edx
  mov r10d, 8
  mov eax, SYS_rt_sigaction
  syscall
  inc ebx
  cmp ebx, 5
  jb .loop
  EPILOG
ENDPROC crash_install
