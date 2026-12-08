; Minimal formatting into a caller buffer (usable inside crash handlers).
%include "inc/abi.inc"
section .rodata
hexdigits: db "0123456789abcdef"
section .text

; fmt_str(rdi=dst, rsi=cstr) -> rax=new dst
LEAF fmt_str
.loop:
  mov al, [rsi]
  test al, al
  jz .done
  mov [rdi], al
  inc rdi
  inc rsi
  jmp .loop
.done:
  mov rax, rdi
  ret

; fmt_hex(rdi=dst, rsi=value) -> rax=new dst ; writes 0x + 16 digits
LEAF fmt_hex
  mov word [rdi], "0x"
  add rdi, 2
  lea rdx, [hexdigits]
  mov ecx, 16
.loop:
  rol rsi, 4
  mov eax, esi
  and eax, 15
  mov al, [rdx + rax]
  mov [rdi], al
  inc rdi
  dec ecx
  jnz .loop
  mov rax, rdi
  ret

; fmt_dec(rdi=dst, rsi=unsigned value) -> rax=new dst
PROC fmt_dec, 32
  mov rax, rsi
  mov ecx, 10
  lea r8, [LOC + 31]
  mov r9, r8
.digit:
  xor edx, edx
  div rcx
  add dl, '0'
  mov [r8], dl
  dec r8
  test rax, rax
  jnz .digit
.copy:
  cmp r8, r9
  je .done
  inc r8
  mov al, [r8]
  mov [rdi], al
  inc rdi
  jmp .copy
.done:
  mov rax, rdi
  EPILOG
ENDPROC fmt_dec
