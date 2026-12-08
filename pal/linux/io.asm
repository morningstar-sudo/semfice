; Standard output (Linux).
%include "inc/abi.inc"
section .text

; pal_print(rdi=buffer, rsi=length)
LEAF pal_print
  mov rdx, rsi
  mov rsi, rdi
  mov edi, 1
  mov eax, 1                      ; write
  syscall
  ret
