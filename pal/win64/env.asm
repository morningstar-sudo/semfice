; Environment variables and folders. Names and values are UTF-8.
%include "inc/abi.inc"
extern widen
extern wname

section .bss
alignb 8
env_name:  resw 128
env_value: resw 2048

section .text

; pal_getenv(rdi=name, rsi=out, rdx=capacity) -> rax=length, 0 if unset or
; too long; out is zero terminated
PROC pal_getenv
  mov r12, rsi
  mov r13, rdx
  call widen
  test eax, eax
  jz .none
  cmp eax, 127
  ja .none
  mov ecx, eax
  lea rsi, [wname]
  lea rdi, [env_name]
  rep movsw
  lea rcx, [env_name]
  lea rdx, [env_value]
  mov r8d, 2048
  WCALL GetEnvironmentVariableW
  test eax, eax
  jz .none
  cmp eax, 2048
  jae .none
  mov ecx, 65001
  xor edx, edx
  lea r8, [env_value]
  mov r9d, eax
  mov [rsp + 32], r12
  lea rax, [r13 - 1]
  mov [rsp + 40], rax
  mov qword [rsp + 48], 0
  mov qword [rsp + 56], 0
  WCALL WideCharToMultiByte
  test eax, eax
  jz .none
  mov byte [r12 + rax], 0
  EPILOG
.none:
  mov byte [r12], 0
  xor eax, eax
  EPILOG
ENDPROC pal_getenv

; pal_mkdir(rdi=path): fine if it exists already
PROC pal_mkdir
  call widen
  test eax, eax
  jz .done
  lea rcx, [wname]
  xor edx, edx
  WCALL CreateDirectoryW
.done:
  EPILOG
ENDPROC pal_mkdir
