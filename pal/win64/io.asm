; Standard output and error (Windows). A GUI program has no console of its
; own: redirected handles are used as they are, otherwise the parent's console
; is attached.
%include "inc/abi.inc"
section .bss
written: resd 1
mode:    resd 1

section .text

; write_std(edi=STD_*_HANDLE, rsi=buffer, rdx=length)
PROC write_std
  mov r14d, edi
  mov r12, rsi
  mov r13, rdx
  mov ecx, r14d
  WCALL GetStdHandle
  test rax, rax
  jz .attach
  cmp rax, -1
  jne .have
.attach:
  mov ecx, -1                     ; ATTACH_PARENT_PROCESS
  WCALL AttachConsole
  mov ecx, r14d
  WCALL GetStdHandle
  test rax, rax
  jz .done
  cmp rax, -1
  je .done
.have:
  mov rbx, rax
  mov rcx, rax
  lea rdx, [mode]
  WCALL GetConsoleMode
  test eax, eax
  jz .write                       ; a pipe or file takes the bytes as they are
  mov ecx, 65001
  WCALL SetConsoleOutputCP
.write:
  test r13, r13
  jz .done
  mov rcx, rbx
  mov rdx, r12
  mov r8, r13
  lea r9, [written]
  mov qword [rsp + 32], 0
  WCALL WriteFile
  test eax, eax
  jz .done
  mov eax, [written]
  test eax, eax
  jz .done
  add r12, rax
  sub r13, rax
  jmp .write
.done:
  EPILOG
ENDPROC write_std

; pal_print(rdi=buffer, rsi=length)
PROC pal_print
  mov rdx, rsi
  mov rsi, rdi
  mov edi, -11
  call write_std
  EPILOG
ENDPROC pal_print

; pal_eprint(rdi=buffer, rsi=length)
PROC pal_eprint
  mov rdx, rsi
  mov rsi, rdi
  mov edi, -12
  call write_std
  EPILOG
ENDPROC pal_eprint
