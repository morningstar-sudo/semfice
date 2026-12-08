; Read-only mapping of a file located relative to the executable.
%include "inc/abi.inc"

%define SYS_open      2
%define SYS_close     3
%define SYS_fstat     5
%define SYS_mmap      9
%define SYS_readlink  89
%define DIR_MAX       4096

section .rodata
self_exe: db "/proc/self/exe", 0

section .bss
path:    resb DIR_MAX + 256
statbuf: resb 144

section .text

; asset_path(rdi=relative ASCII path) -> rax=path next to the executable or 0
PROC asset_path
  mov rbx, rdi
  lea rdi, [self_exe]
  lea rsi, [path]
  mov edx, DIR_MAX
  mov eax, SYS_readlink
  syscall
  test rax, rax
  jle .fail
  cmp rax, DIR_MAX
  jae .fail
  lea r12, [path]
.slash:                           ; keep the directory part
  test rax, rax
  jz .fail
  cmp byte [r12 + rax - 1], '/'
  je .append
  dec rax
  jmp .slash
.append:
  lea rdi, [r12 + rax]
  mov ecx, 255
.copy:
  mov al, [rbx]
  mov [rdi], al
  inc rbx
  inc rdi
  test al, al
  jz .built
  dec ecx
  jnz .copy
.fail:
  xor eax, eax
  EPILOG
.built:
  lea rax, [path]
  EPILOG
ENDPROC asset_path

; asset_map(rdi=relative path) -> rax=pointer or 0, rdx=size
PROC asset_map
  call asset_path
  test rax, rax
  jz .fail
  mov rdi, rax
  xor esi, esi
  xor edx, edx
  mov eax, SYS_open
  syscall
  test rax, rax
  js .fail
  mov rbx, rax
  mov rdi, rax
  lea rsi, [statbuf]
  mov eax, SYS_fstat
  syscall
  test rax, rax
  js .close
  mov r12, [statbuf + 48]         ; st_size
  test r12, r12
  jle .close
  xor edi, edi
  mov rsi, r12
  mov edx, 1                      ; PROT_READ
  mov r10d, 2                     ; MAP_PRIVATE
  mov r8, rbx
  xor r9d, r9d
  mov eax, SYS_mmap
  syscall
  mov r13, rax
  mov rdi, rbx
  mov eax, SYS_close
  syscall
  cmp r13, -4095
  jae .fail
  mov rax, r13
  mov rdx, r12
  EPILOG
.close:
  mov rdi, rbx
  mov eax, SYS_close
  syscall
.fail:
  xor eax, eax
  xor edx, edx
  EPILOG
ENDPROC asset_map
