; Crash handler (Windows): vectored handler first, unhandled filter as backup.
%include "inc/abi.inc"
%include "inc/crash.inc"
extern g_crash_info
extern crash_format
extern fmt_str
extern fmt_dec

section .rodata
p_prefix: db "crash-", 0
p_suffix: db ".log", 0

section .bss
crash_busy: resd 1
log_path:   resb 64
written:    resd 1
filetime:   resq 1

section .text

; write_report(rdi=EXCEPTION_POINTERS*) : never returns
PROC write_report
  mov r12, [rdi]                  ; EXCEPTION_RECORD*
  mov r13, [rdi + 8]              ; CONTEXT*
  mov eax, 1
  xchg eax, [crash_busy]
  test eax, eax
  jz .first
.park:
  mov ecx, 1000
  WCALL Sleep
  jmp .park
.first:
  lea rbx, [g_crash_info]
  mov eax, [r12]
  mov [rbx + CI_CODE], rax
  mov rax, [r12 + 0x28]           ; ExceptionInformation[1] = data address
  mov [rbx + CI_FAULT], rax
  mov rax, [r13 + 0xF8]
  mov [rbx + CI_RIP], rax
  mov rax, [gs: 8]                ; stack base of the faulting thread
  mov [rbx + CI_STACK_HI], rax
  lea rsi, [r13 + 0x78]           ; Rax..R15, same order as CI_REGS
  lea rdi, [rbx + CI_REGS]
  mov ecx, 16
  rep movsq
  xor ecx, ecx
  WCALL GetModuleHandleW
  mov [rbx + CI_BASE], rax

  lea rcx, [filetime]
  WCALL GetSystemTimeAsFileTime
  mov rax, [filetime]
  mov rcx, 116444736000000000
  sub rax, rcx
  xor edx, edx
  mov ecx, 10000000
  div rcx
  mov r14, rax                    ; unix seconds
  lea rdi, [log_path]
  lea rsi, [p_prefix]
  call fmt_str
  mov rdi, rax
  mov rsi, r14
  call fmt_dec
  mov rdi, rax
  lea rsi, [p_suffix]
  call fmt_str
  mov byte [rax], 0

  call crash_format
  mov r14, rax                    ; text
  mov r15, rdx                    ; length
  lea rcx, [log_path]
  mov edx, 0x40000000             ; GENERIC_WRITE
  mov r8d, 1                      ; FILE_SHARE_READ
  xor r9d, r9d
  mov qword [rsp + 32], 2         ; CREATE_ALWAYS
  mov qword [rsp + 40], 0x80
  mov qword [rsp + 48], 0
  WCALL CreateFileA
  cmp rax, -1
  je .quit
  mov rbx, rax
  mov rcx, rax
  mov rdx, r14
  mov r8d, r15d
  lea r9, [written]
  mov qword [rsp + 32], 0
  WCALL WriteFile
  mov rcx, rbx
  WCALL CloseHandle
.quit:
  WCALL GetCurrentProcess
  mov rcx, rax
  mov edx, CRASH_EXIT
  WCALL TerminateProcess
  ud2
ENDPROC write_report

; vectored(rdi=EXCEPTION_POINTERS*) -> 0 = continue search
PROC vectored
  mov rax, [rdi]
  mov eax, [rax]
  cmp eax, 0xC0000005             ; access violation
  je .fatal
  cmp eax, 0xC000001D             ; illegal instruction
  je .fatal
  cmp eax, 0xC00000FD             ; stack overflow
  je .fatal
  cmp eax, 0xC0000094             ; integer divide by zero
  je .fatal
  cmp eax, 0xC0000096             ; privileged instruction
  je .fatal
  xor eax, eax
  EPILOG
.fatal:
  call write_report
  EPILOG
ENDPROC vectored

EXPORT cb_vectored, vectored
EXPORT cb_unhandled, write_report

; crash_install(): handlers plus stack reserve for the calling thread
PROC crash_install, 16
  mov ecx, 1
  lea rdx, [cb_vectored]
  WCALL AddVectoredExceptionHandler
  lea rcx, [cb_unhandled]
  WCALL SetUnhandledExceptionFilter
  mov dword [LOC], 65536
  lea rcx, [LOC]
  WCALL SetThreadStackGuarantee
  EPILOG
ENDPROC crash_install
