; Standard output and error (Linux).
%include "inc/abi.inc"
section .text

; write_fd(edi=fd, rsi=buffer, rdx=length): all of it
LEAF write_fd
.next:
  test rdx, rdx
  jz .done
  mov eax, 1                      ; write
  syscall
  cmp rax, -4
  je .next
  test rax, rax
  jle .done
  add rsi, rax
  sub rdx, rax
  jmp .next
.done:
  ret

; pal_print(rdi=buffer, rsi=length)
LEAF pal_print
  mov rdx, rsi
  mov rsi, rdi
  mov edi, 1
  jmp write_fd

; pal_eprint(rdi=buffer, rsi=length)
LEAF pal_eprint
  mov rdx, rsi
  mov rsi, rdi
  mov edi, 2
  jmp write_fd
