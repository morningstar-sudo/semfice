; OS memory (Windows)
%include "inc/abi.inc"
section .text

; os_alloc(rdi=size) -> rax=zeroed pages or 0
PROC os_alloc
  xor ecx, ecx
  mov rdx, rdi
  mov r8d, 0x3000                 ; MEM_COMMIT | MEM_RESERVE
  mov r9d, 0x04                   ; PAGE_READWRITE
  WCALL VirtualAlloc
  EPILOG
ENDPROC os_alloc

; os_free(rdi=ptr, rsi=size)
PROC os_free
  mov rcx, rdi
  xor edx, edx
  mov r8d, 0x8000                 ; MEM_RELEASE
  WCALL VirtualFree
  EPILOG
ENDPROC os_free
