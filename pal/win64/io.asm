; Standard output (Windows).
%include "inc/abi.inc"
section .bss
written: resd 1
section .text

; pal_print(rdi=buffer, rsi=length)
PROC pal_print
  mov r12, rdi
  mov r13, rsi
  mov ecx, -11                    ; STD_OUTPUT_HANDLE
  WCALL GetStdHandle
  mov rcx, rax
  mov rdx, r12
  mov r8, r13
  lea r9, [written]
  mov qword [rsp + 32], 0
  WCALL WriteFile
  EPILOG
ENDPROC pal_print
