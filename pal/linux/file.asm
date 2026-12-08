; Whole-file read and atomic write. Paths are UTF-8.
%include "inc/abi.inc"
extern heap_alloc
extern heap_free

%define SYS_read    0
%define SYS_write   1
%define SYS_open    2
%define SYS_close   3
%define SYS_fstat   5
%define SYS_fsync   74
%define SYS_rename  82
%define SYS_unlink  87
%define PMAX        4096

section .bss
tmpname: resb PMAX + 8
statbuf: resb 144

section .text

; pal_read_file(rdi=path) -> rax=heap buffer, rdx=length
;   rax=0, rdx=0 : the file does not exist
;   rax=0, rdx=1 : it exists but cannot be read
PROC pal_read_file
  xor esi, esi
  xor edx, edx
  mov eax, SYS_open
  syscall
  cmp rax, -2                     ; ENOENT
  je .missing
  test rax, rax
  js .error
  mov rbx, rax
  mov rdi, rax
  lea rsi, [statbuf]
  mov eax, SYS_fstat
  syscall
  test rax, rax
  js .close_error
  mov eax, [statbuf + 24]         ; st_mode
  and eax, 0o170000
  cmp eax, 0o100000               ; regular files only
  jne .close_error
  mov r12, [statbuf + 48]
  cmp r12, 0x40000000
  ja .close_error
  lea rdi, [r12 + 1]
  call heap_alloc
  test rax, rax
  jz .close_error
  mov r13, rax
  xor r14d, r14d
.read:
  mov rdx, r12
  sub rdx, r14
  jz .read_done
  mov rdi, rbx
  lea rsi, [r13 + r14]
  mov eax, SYS_read
  syscall
  test rax, rax
  jle .free_error
  add r14, rax
  jmp .read
.read_done:
  mov rdi, rbx
  mov eax, SYS_close
  syscall
  mov rax, r13
  mov rdx, r12
  EPILOG
.free_error:
  mov rdi, r13
  call heap_free
.close_error:
  mov rdi, rbx
  mov eax, SYS_close
  syscall
.error:
  xor eax, eax
  mov edx, 1
  EPILOG
.missing:
  xor eax, eax
  xor edx, edx
  EPILOG
ENDPROC pal_read_file

; pal_write_file(rdi=path, rsi=data, rdx=length) -> eax=1 on success
; Writes "<path>.tmp" and renames it, so a failure keeps the old file.
PROC pal_write_file
  mov r15, rdi
  mov r12, rsi
  mov r13, rdx
  lea r14, [tmpname]
  xor ecx, ecx
.copy:
  mov al, [r15 + rcx]
  test al, al
  jz .suffix
  mov [r14 + rcx], al
  inc ecx
  cmp ecx, PMAX
  jb .copy
  jmp .error
.suffix:
  mov dword [r14 + rcx], ".tmp"
  mov byte [r14 + rcx + 4], 0
  mov rdi, r14
  mov esi, 0x241                  ; O_WRONLY | O_CREAT | O_TRUNC
  mov edx, 0o644
  mov eax, SYS_open
  syscall
  test rax, rax
  js .error
  mov rbx, rax
.write:
  test r13, r13
  jz .written
  mov rdi, rbx
  mov rsi, r12
  mov rdx, r13
  mov eax, SYS_write
  syscall
  test rax, rax
  jle .abort
  add r12, rax
  sub r13, rax
  jmp .write
.written:
  mov rdi, rbx
  mov eax, SYS_fsync
  syscall
  test rax, rax
  js .abort
  mov rdi, rbx
  mov eax, SYS_close
  syscall
  mov rdi, r14
  mov rsi, r15
  mov eax, SYS_rename
  syscall
  test rax, rax
  js .remove
  mov eax, 1
  EPILOG
.abort:
  mov rdi, rbx
  mov eax, SYS_close
  syscall
.remove:
  mov rdi, r14
  mov eax, SYS_unlink
  syscall
.error:
  xor eax, eax
  EPILOG
ENDPROC pal_write_file
