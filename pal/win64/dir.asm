; Directory listing and path queries. Paths are UTF-8.
%include "inc/abi.inc"
extern widen
extern wname

section .rodata
star: dw '\', '*', 0

section .bss
alignb 8
finddata: resb 592                ; WIN32_FIND_DATAW
uname:    resb 1024
wcwd:     resw 1024

section .text

; pal_list_dir(rdi=path, rsi=callback(rdi=name, esi=is directory)) -> eax=1 ok
; Hidden entries, "." and ".." are skipped.
PROC pal_list_dir
  mov r12, rsi
  call widen
  test eax, eax
  jz .fail
  cmp eax, 1020
  ja .fail
  lea rdx, [wname]
  lea ecx, [rax - 1]              ; characters
  cmp word [rdx + rcx * 2 - 2], '\'
  jne .add
  dec ecx
.add:
  lea rdi, [rdx + rcx * 2]
  lea rsi, [star]
  movsw
  movsw
  movsw
  lea rcx, [wname]
  lea rdx, [finddata]
  WCALL FindFirstFileW
  cmp rax, -1
  je .fail
  mov rbx, rax
.entry:
  mov eax, [finddata]             ; attributes
  test eax, 2                     ; hidden
  jnz .next
  lea rax, [finddata + 44]        ; name
  cmp word [rax], '.'
  jne .name
  cmp word [rax + 2], 0
  je .next
  cmp word [rax + 2], '.'
  jne .name
  cmp word [rax + 4], 0
  je .next
.name:
  mov ecx, 65001
  xor edx, edx
  lea r8, [finddata + 44]
  mov r9, -1
  lea rax, [uname]
  mov [rsp + 32], rax
  mov qword [rsp + 40], 1023
  mov qword [rsp + 48], 0
  mov qword [rsp + 56], 0
  WCALL WideCharToMultiByte
  test eax, eax
  jz .next
  lea rdi, [uname]
  mov esi, [finddata]
  shr esi, 4
  and esi, 1
  call r12
.next:
  mov rcx, rbx
  lea rdx, [finddata]
  WCALL FindNextFileW
  test eax, eax
  jnz .entry
  mov rcx, rbx
  WCALL FindClose
  mov eax, 1
  EPILOG
.fail:
  xor eax, eax
  EPILOG
ENDPROC pal_list_dir

; pal_stat(rdi=path) -> eax: 0 missing, 1 file, 2 directory
PROC pal_stat
  call widen
  test eax, eax
  jz .missing
  lea rcx, [wname]
  WCALL GetFileAttributesW
  cmp eax, -1
  je .missing
  shr eax, 4
  and eax, 1
  inc eax
  EPILOG
.missing:
  xor eax, eax
  EPILOG
ENDPROC pal_stat

; pal_cwd(rdi=out, rsi=capacity) -> rax=length, 0 on failure
PROC pal_cwd
  mov r12, rdi
  mov r13, rsi
  mov ecx, 1023
  lea rdx, [wcwd]
  WCALL GetCurrentDirectoryW
  test eax, eax
  jz .fail
  cmp eax, 1023
  jae .fail
  mov ecx, 65001
  xor edx, edx
  lea r8, [wcwd]
  mov r9, -1
  mov [rsp + 32], r12
  mov [rsp + 40], r13
  mov qword [rsp + 48], 0
  mov qword [rsp + 56], 0
  WCALL WideCharToMultiByte
  test eax, eax
  jz .fail
  dec eax                         ; without the NUL
  EPILOG
.fail:
  xor eax, eax
  EPILOG
ENDPROC pal_cwd

; pal_sep() -> al=path separator
LEAF pal_sep
  mov eax, '\'
  ret
