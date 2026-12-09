; Opening a web address in the browser of the user (xdg-open).
%include "inc/abi.inc"
extern g_envp
extern pal_getenv
extern pal_write_file

%define SYS_fork   57
%define SYS_execve 59
%define SYS_exit   60
%define SYS_wait4  61

section .rodata
env_test:  db "SEMFICE_URL_TEST", 0
opener:    db "/usr/bin/xdg-open", 0
opener_name: db "xdg-open", 0

section .bss
alignb 8
hook_path: resb 1024
argv:      resq 3

section .text

; url_length(rdi=text) -> eax=its length if it begins with http:// or https:// and has
; more after that, else 0; at most 1000 bytes
LEAF url_length
  xor ecx, ecx
.scan:
  cmp byte [rdi + rcx], 0
  je .counted
  inc ecx
  cmp ecx, 1000
  jbe .scan
  xor eax, eax
  ret
.counted:
  mov eax, ecx
  cmp eax, 9
  jbe .no
  mov edx, [rdi]
  or edx, 0x20202020
  cmp edx, "http"
  jne .no
  cmp byte [rdi + 4], ':'
  jne .secure
  cmp word [rdi + 5], "//"
  je .yes
  jmp .no
.secure:
  mov dl, [rdi + 4]
  or dl, 0x20
  cmp dl, 's'
  jne .no
  cmp byte [rdi + 5], ':'
  jne .no
  cmp word [rdi + 6], "//"
  je .yes
.no:
  xor eax, eax
.yes:
  ret

; pal_open_url(rdi=UTF-8 address) -> eax=1 if it was handed over. Only http:// and
; https:// addresses; with SEMFICE_URL_TEST set to a file name, the address is written
; there instead (for tests).
PROC pal_open_url
  mov rbx, rdi
  call url_length
  test eax, eax
  jz .no
  mov r12d, eax
  lea rdi, [env_test]
  lea rsi, [hook_path]
  mov edx, 1000
  call pal_getenv
  test rax, rax
  jnz .test
  lea rax, [opener_name]
  mov [argv], rax
  mov [argv + 8], rbx
  mov qword [argv + 16], 0
  mov eax, SYS_fork
  syscall
  test eax, eax
  js .no
  jnz .parent
  mov eax, SYS_fork               ; the child forks again, so nothing is left to wait for
  syscall
  test eax, eax
  jnz .leave
  lea rdi, [opener]
  lea rsi, [argv]
  mov rdx, [g_envp]
  mov eax, SYS_execve
  syscall
.leave:
  xor edi, edi
  mov eax, SYS_exit
  syscall
.parent:
  movsxd rdi, eax
  xor esi, esi
  xor edx, edx
  xor r10d, r10d
  mov eax, SYS_wait4
  syscall
  mov eax, 1
  EPILOG
.test:
  lea rdi, [hook_path]
  mov rsi, rbx
  mov edx, r12d
  call pal_write_file
  EPILOG
.no:
  xor eax, eax
  EPILOG
ENDPROC pal_open_url
