; Which SIMD level the processor and the operating system support.
%include "inc/abi.inc"

section .data
global g_simd
%ifndef WIN64
global g_simd:data hidden
%endif
g_simd:   dd 0                    ; 0 not detected, 1 SSE2, 2 AVX2

section .text

; cpu_simd() -> eax: 1 SSE2 (always there on x86-64), 2 AVX2
PROC cpu_simd
  mov eax, [g_simd]
  test eax, eax
  jnz .done
  call cpu_detect
  mov [g_simd], eax
.done:
  EPILOG
ENDPROC cpu_simd

PROC cpu_detect
  xor eax, eax
  cpuid
  cmp eax, 7
  jb .basic
  mov eax, 1
  cpuid
  and ecx, (1 << 27) | (1 << 28)  ; OSXSAVE and AVX
  cmp ecx, (1 << 27) | (1 << 28)
  jne .basic
  xor ecx, ecx
  xgetbv                          ; the OS must save the ymm registers
  and eax, 6
  cmp eax, 6
  jne .basic
  mov eax, 7
  xor ecx, ecx
  cpuid
  test ebx, 1 << 5
  jz .basic
  mov eax, 2
  EPILOG
.basic:
  mov eax, 1
  EPILOG
ENDPROC cpu_detect

; cpu_force_simd(edi=0 detect again, 1 or 2) -> eax=level now in use.
; Asking for more than the machine has gives what it has. For tests.
PROC cpu_force_simd
  mov ebx, edi
  call cpu_detect
  mov r12d, eax
  test ebx, ebx
  jz .set
  cmp ebx, r12d
  cmovb r12d, ebx
.set:
  mov [g_simd], r12d
  mov eax, r12d
  EPILOG
ENDPROC cpu_force_simd

EXPORT of_cpu_force_simd, cpu_force_simd
