; Whole-file read and atomic write. Paths are UTF-8.
%include "inc/abi.inc"
extern heap_alloc
extern heap_free

%define WMAX 1024

section .rodata
tmp_suffix: dw '.','t','m','p', 0

section .bss
global wname
wname: resw WMAX + 8
wtmp:  resw WMAX + 8
done:  resd 1
fsize: resq 1

section .text

; widen(rdi=utf8) -> eax=UTF-16 length including NUL, 0 on failure
PROC widen
  mov rbx, rdi
  mov ecx, 65001                  ; CP_UTF8
  mov edx, 8                      ; MB_ERR_INVALID_CHARS
  mov r8, rbx
  mov r9, -1
  lea rax, [wname]
  mov [rsp + 32], rax
  mov qword [rsp + 40], WMAX
  WCALL MultiByteToWideChar
  EPILOG
ENDPROC widen

; pal_read_file(rdi=path) -> rax=heap buffer, rdx=length
;   rax=0, rdx=0 : the file does not exist
;   rax=0, rdx=1 : it exists but cannot be read
PROC pal_read_file
  call widen
  test eax, eax
  jz .error
  lea rcx, [wname]
  mov edx, 0x80000000             ; GENERIC_READ
  mov r8d, 1
  xor r9d, r9d
  mov qword [rsp + 32], 3         ; OPEN_EXISTING
  mov qword [rsp + 40], 0x80
  mov qword [rsp + 48], 0
  WCALL CreateFileW
  cmp rax, -1
  jne .opened
  WCALL GetLastError
  cmp eax, 2                      ; file not found
  je .missing
  jmp .error
.opened:
  mov rbx, rax
  mov rcx, rax
  lea rdx, [fsize]
  WCALL GetFileSizeEx
  test eax, eax
  jz .close_error
  mov r12, [fsize]
  cmp r12, 0x40000000             ; 1 GB is plenty for now
  ja .close_error
  lea rdi, [r12 + 1]
  call heap_alloc
  test rax, rax
  jz .close_error
  mov r13, rax
  xor r14d, r14d                  ; bytes read
.read:
  mov r8, r12
  sub r8, r14
  jz .read_done
  mov rcx, rbx
  lea rdx, [r13 + r14]
  lea r9, [done]
  mov qword [rsp + 32], 0
  WCALL ReadFile
  test eax, eax
  jz .free_error
  mov eax, [done]
  test eax, eax
  jz .free_error
  add r14, rax
  jmp .read
.read_done:
  mov rcx, rbx
  WCALL CloseHandle
  mov rax, r13
  mov rdx, r12
  EPILOG
.free_error:
  mov rdi, r13
  call heap_free
.close_error:
  mov rcx, rbx
  WCALL CloseHandle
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
  mov r12, rsi
  mov r13, rdx
  call widen
  test eax, eax
  jz .error
  lea ecx, [rax - 1]              ; characters before NUL
  lea rsi, [wname]
  lea rdi, [wtmp]
  rep movsw
  lea rsi, [tmp_suffix]
  mov ecx, 5
  rep movsw
  lea rcx, [wtmp]
  mov edx, 0x40000000             ; GENERIC_WRITE
  xor r8d, r8d
  xor r9d, r9d
  mov qword [rsp + 32], 2         ; CREATE_ALWAYS
  mov qword [rsp + 40], 0x80
  mov qword [rsp + 48], 0
  WCALL CreateFileW
  cmp rax, -1
  je .error
  mov rbx, rax
  xor r14d, r14d
.write:
  mov r8, r13
  sub r8, r14
  jz .written
  mov rcx, rbx
  lea rdx, [r12 + r14]
  lea r9, [done]
  mov qword [rsp + 32], 0
  WCALL WriteFile
  test eax, eax
  jz .abort
  mov eax, [done]
  test eax, eax
  jz .abort
  add r14, rax
  jmp .write
.written:
  mov rcx, rbx
  WCALL CloseHandle
  lea rcx, [wtmp]
  lea rdx, [wname]
  mov r8d, 9                      ; REPLACE_EXISTING | WRITE_THROUGH
  WCALL MoveFileExW
  test eax, eax
  jz .remove
  mov eax, 1
  EPILOG
.abort:
  mov rcx, rbx
  WCALL CloseHandle
.remove:
  lea rcx, [wtmp]
  WCALL DeleteFileW
.error:
  xor eax, eax
  EPILOG
ENDPROC pal_write_file
