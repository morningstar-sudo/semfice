; Read-only mapping of a file located relative to the executable.
%include "inc/abi.inc"
%define PATH_MAX_W 1024

section .bss
wpath: resw PATH_MAX_W + 256
wlink: resw PATH_MAX_W

section .text

; module_path() -> eax=length of wpath, 0 on failure.
; GetModuleFileNameW reports a symbolic link as it was started, so the real
; file is asked for through a handle.
PROC module_path
  xor ecx, ecx
  lea rdx, [wlink]
  mov r8d, PATH_MAX_W
  WCALL GetModuleFileNameW
  test eax, eax
  jz .fail
  cmp eax, PATH_MAX_W
  jae .fail
  lea rcx, [wlink]
  xor edx, edx                    ; no access needed
  mov r8d, 7                      ; share read | write | delete
  xor r9d, r9d
  mov qword [rsp + 32], 3         ; OPEN_EXISTING
  mov qword [rsp + 40], 0
  mov qword [rsp + 48], 0
  WCALL CreateFileW
  cmp rax, -1
  je .fail
  mov rbx, rax
  mov rcx, rax
  lea rdx, [wpath]
  mov r8d, PATH_MAX_W
  xor r9d, r9d
  WCALL GetFinalPathNameByHandleW
  mov r12d, eax
  mov rcx, rbx
  WCALL CloseHandle
  mov eax, r12d
  cmp eax, PATH_MAX_W
  jae .fail
  EPILOG
.fail:
  xor eax, eax
  EPILOG
ENDPROC module_path

; asset_path(rdi=relative ASCII path, '/' separated)
;   -> rax=UTF-16 path next to the executable, or 0
PROC asset_path
  mov rbx, rdi
  call module_path
  test eax, eax
  jz .fail
  lea r12, [wpath]
  mov ecx, eax
.slash:                           ; keep the directory part
  test ecx, ecx
  jz .fail
  cmp word [r12 + rcx * 2 - 2], '\'
  je .append
  dec ecx
  jmp .slash
.append:
  lea rdi, [r12 + rcx * 2]
  mov ecx, 255
.copy:
  movzx eax, byte [rbx]
  cmp al, '/'
  jne .store
  mov al, '\'
.store:
  mov [rdi], ax
  add rdi, 2
  inc rbx
  test al, al
  jz .built
  dec ecx
  jnz .copy
.fail:
  xor eax, eax
  EPILOG
.built:
  lea rax, [wpath]
  EPILOG
ENDPROC asset_path

; asset_map(rdi=relative path) -> rax=pointer or 0, rdx=size
PROC asset_map, 16
  call asset_path
  test rax, rax
  jz .fail
  mov rcx, rax
  mov edx, 0x80000000             ; GENERIC_READ
  mov r8d, 1                      ; FILE_SHARE_READ
  xor r9d, r9d
  mov qword [rsp + 32], 3         ; OPEN_EXISTING
  mov qword [rsp + 40], 0x80
  mov qword [rsp + 48], 0
  WCALL CreateFileW
  cmp rax, -1
  je .fail
  mov rbx, rax                    ; file
  mov rcx, rax
  lea rdx, [LOC]
  WCALL GetFileSizeEx
  test eax, eax
  jz .close_file
  mov rcx, rbx
  xor edx, edx
  mov r8d, 2                      ; PAGE_READONLY
  xor r9d, r9d
  mov qword [rsp + 32], 0
  mov qword [rsp + 40], 0
  WCALL CreateFileMappingW
  test rax, rax
  jz .close_file
  mov r12, rax                    ; mapping
  mov rcx, rax
  mov edx, 4                      ; FILE_MAP_READ
  xor r8d, r8d
  xor r9d, r9d
  mov qword [rsp + 32], 0
  WCALL MapViewOfFile
  mov r13, rax
  mov rcx, r12                    ; the view keeps the file alive
  WCALL CloseHandle
  mov rcx, rbx
  WCALL CloseHandle
  mov rax, r13
  mov rdx, [LOC]
  EPILOG
.close_file:
  mov rcx, rbx
  WCALL CloseHandle
.fail:
  xor eax, eax
  xor edx, edx
  EPILOG
ENDPROC asset_map
