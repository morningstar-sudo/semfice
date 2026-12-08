; Environment variables and folders.
%include "inc/abi.inc"
extern g_envp

%define SYS_mkdir 83

section .text

; pal_getenv(rdi=name, rsi=out, rdx=capacity) -> rax=length, 0 if unset or
; too long; out is zero terminated
LEAF pal_getenv
  mov byte [rsi], 0
  mov r8, [g_envp]
  test r8, r8
  jz .none
.variable:
  mov r9, [r8]
  test r9, r9
  jz .none
  add r8, 8
  mov rax, rdi
.match:
  mov cl, [rax]
  test cl, cl
  jz .name_done
  cmp cl, [r9]
  jne .variable
  inc rax
  inc r9
  jmp .match
.name_done:
  cmp byte [r9], '='
  jne .variable
  inc r9
  xor eax, eax
.copy:
  mov cl, [r9 + rax]
  mov [rsi + rax], cl
  test cl, cl
  jz .done
  inc rax
  cmp rax, rdx
  jb .copy
  mov byte [rsi], 0
.none:
  xor eax, eax
.done:
  ret

; pal_mkdir(rdi=path): fine if it exists already
LEAF pal_mkdir
  mov eax, SYS_mkdir
  mov esi, 0o700
  syscall
  ret
