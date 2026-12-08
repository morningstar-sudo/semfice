; Process entry (Windows). app_main(rdi, rsi, rdx, rcx = up to four UTF-8
; arguments, "" when absent).
%include "inc/abi.inc"
extern app_main
extern crash_install
extern ensure_tctx

section .bss
wide:  resw 33000
args:  resb 4 * 4096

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
  test r13d, r13d
  jz .converted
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
  cmp ebx, 4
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
