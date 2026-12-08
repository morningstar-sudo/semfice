; Directory listing and path queries.
%include "inc/abi.inc"

%define SYS_open        2
%define SYS_close       3
%define SYS_stat        4
%define SYS_getcwd      79
%define SYS_getdents64  217

section .bss
alignb 8
dents:   resb 32768
statbuf: resb 144
joined:  resb 8192

section .text

; pal_stat(rdi=path) -> eax: 0 missing, 1 file, 2 directory
LEAF pal_stat
  lea rsi, [statbuf]
  mov eax, SYS_stat
  syscall
  test rax, rax
  js .missing
  mov eax, [statbuf + 24]
  and eax, 0o170000
  cmp eax, 0o040000
  mov eax, 1
  jne .done
  mov eax, 2
.done:
  ret
.missing:
  xor eax, eax
  ret

; pal_list_dir(rdi=path, rsi=callback(rdi=name, esi=is directory)) -> eax=1 ok
; Names starting with a dot are skipped.
PROC pal_list_dir, 32
  mov [LOC], rdi                  ; directory
  mov r12, rsi
  mov esi, 0x10000                ; O_RDONLY | O_DIRECTORY
  xor edx, edx
  mov eax, SYS_open
  syscall
  test rax, rax
  js .fail
  mov rbx, rax                    ; fd
.read:
  mov rdi, rbx
  lea rsi, [dents]
  mov edx, 32768
  mov eax, SYS_getdents64
  syscall
  test rax, rax
  jle .done
  mov r13, rax                    ; bytes
  xor r14d, r14d                  ; offset
.entry:
  cmp r14, r13
  jae .read
  lea r15, [dents]
  add r15, r14
  movzx eax, word [r15 + 16]      ; record length
  add r14, rax
  cmp byte [r15 + 19], '.'
  je .entry
  movzx eax, byte [r15 + 18]      ; type
  xor esi, esi
  cmp eax, 8                      ; regular
  je .report
  mov esi, 1
  cmp eax, 4                      ; directory
  je .report
  ; a symlink or an unknown type: ask about the target
  mov rsi, [LOC]
  lea rdi, [joined]
  mov ecx, 4000
.copy_dir:
  lodsb
  test al, al
  jz .slash
  stosb
  dec ecx
  jnz .copy_dir
  jmp .entry
.slash:
  mov al, '/'
  stosb
  lea rsi, [r15 + 19]
.copy_name:
  lodsb
  stosb
  test al, al
  jnz .copy_name
  lea rdi, [joined]
  call pal_stat
  test eax, eax
  jz .entry
  lea esi, [rax - 1]
.report:
  lea rdi, [r15 + 19]
  call r12
  jmp .entry
.done:
  mov rdi, rbx
  mov eax, SYS_close
  syscall
  mov eax, 1
  EPILOG
.fail:
  xor eax, eax
  EPILOG
ENDPROC pal_list_dir

; pal_cwd(rdi=out, rsi=capacity) -> rax=length, 0 on failure
LEAF pal_cwd
  mov eax, SYS_getcwd
  syscall
  test rax, rax
  jle .fail
  dec rax                         ; without the NUL
  ret
.fail:
  xor eax, eax
  ret

; pal_sep() -> al=path separator
LEAF pal_sep
  mov eax, '/'
  ret
