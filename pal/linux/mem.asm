; OS memory (Linux, raw syscalls)
%include "inc/abi.inc"
section .text

; os_alloc(rdi=size) -> rax=zeroed pages or 0
LEAF os_alloc
  mov rsi, rdi
  xor edi, edi
  mov edx, 3                      ; PROT_READ | PROT_WRITE
  mov r10d, 0x22                  ; MAP_PRIVATE | MAP_ANONYMOUS
  mov r8, -1
  xor r9d, r9d
  mov eax, 9                      ; mmap
  syscall
  cmp rax, -4095
  jb .ok
  xor eax, eax
.ok:
  ret

; os_free(rdi=ptr, rsi=size)
LEAF os_free
  mov eax, 11                     ; munmap
  syscall
  ret
