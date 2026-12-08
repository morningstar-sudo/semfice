; Process entry (Windows). app_main(rdi, rsi, rdx, rcx = up to four UTF-8
; arguments, "" when absent).
%include "inc/abi.inc"
extern app_main
extern crash_install
extern ensure_tctx

%define MAX_ARGS 24

section .bss
alignb 8
wide:  resw 33000
args:  resb MAX_ARGS * 4096
global g_argc
global g_argv
g_argc: resq 1                  ; arguments after the program name
g_argv: resq MAX_ARGS
g_none: resb 8

section .text

; next_token(rsi=command line) -> wide[] holds the token, eax=its length,
; rsi advanced. Double quotes group words.
PROC next_token
.spaces:
  cmp word [rsi], ' '
  jne .start
  add rsi, 2
  jmp .spaces
.start:
  lea rdi, [wide]
  xor eax, eax
  xor ecx, ecx                    ; inside quotes
.char:
  movzx edx, word [rsi]
  test edx, edx
  jz .done
  cmp edx, '"'
  jne .not_quote
  xor ecx, 1
  add rsi, 2
  jmp .char
.not_quote:
  cmp edx, ' '
  jne .keep
  test ecx, ecx
  jz .done
.keep:
  cmp eax, 32767
  jae .skip
  mov [rdi + rax * 2], dx
  inc eax
.skip:
  add rsi, 2
  jmp .char
.done:
  EPILOG
ENDPROC next_token

; pal_arg(rdi=n from 0) -> rax=argument n, or "" past the end
LEAF pal_arg
  cmp rdi, [g_argc]
  jae .none
  lea rax, [g_argv]
  mov rax, [rax + rdi * 8]
  ret
.none:
  lea rax, [g_none]
  ret

PROC start
  mov qword [rbp], 0
  call ensure_tctx
  call crash_install
  WCALL GetCommandLineW
  mov rsi, rax
  call next_token                 ; program name
  xor ebx, ebx
.arg:
  call next_token
  mov r12, rsi
  mov r13d, eax
  imul r14, rbx, 4096
  lea rax, [args]
  add r14, rax
  lea rax, [g_argv]
  mov [rax + rbx * 8], r14
  test r13d, r13d
  jz .converted
  lea rax, [rbx + 1]
  mov [g_argc], rax
  mov ecx, 65001
  xor edx, edx
  lea r8, [wide]
  mov r9d, r13d
  mov [rsp + 32], r14
  mov qword [rsp + 40], 4095
  mov qword [rsp + 48], 0
  mov qword [rsp + 56], 0
  WCALL WideCharToMultiByte
.converted:
  mov rsi, r12
  inc ebx
  cmp ebx, MAX_ARGS
  jb .arg
  lea rdi, [args]
  lea rsi, [args + 4096]
  lea rdx, [args + 8192]
  lea rcx, [args + 12288]
  call app_main
  mov ecx, eax
  WCALL ExitProcess
  ud2
ENDPROC start
