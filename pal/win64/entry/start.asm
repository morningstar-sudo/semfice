; Process entry (Windows). Calls app_main(rdi=first argument or "").
%include "inc/abi.inc"
extern app_main
extern crash_install
extern ensure_tctx

section .bss
arg1: resb 256

section .text
PROC start
  mov qword [rbp], 0
  call ensure_tctx
  call crash_install
  WCALL GetCommandLineA
  mov rsi, rax
  xor ecx, ecx                    ; inside quotes?
.skip_prog:
  mov al, [rsi]
  test al, al
  jz .copy
  cmp al, '"'
  jne .not_quote
  xor ecx, 1
.not_quote:
  inc rsi
  cmp al, ' '
  jne .skip_prog
  test ecx, ecx
  jnz .skip_prog
.spaces:
  cmp byte [rsi], ' '
  jne .copy
  inc rsi
  jmp .spaces
.copy:
  lea rdi, [arg1]
  mov ecx, 255
.next:
  mov al, [rsi]
  test al, al
  jz .run
  cmp al, ' '
  je .run
  mov [rdi], al
  inc rsi
  inc rdi
  dec ecx
  jnz .next
.run:
  lea rdi, [arg1]
  call app_main
  mov ecx, eax
  WCALL ExitProcess
  ud2
ENDPROC start
