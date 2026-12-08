; Checks of the calling-convention guarantees, callable from the tests.
%include "inc/abi.inc"

%define SENTINEL 0x5EA1F1CE00000000

section .text

; abi_clobber(rdi=a, rsi=b) -> a + b, after overwriting every register the
; internal ABI allows a function to change, plus those PROC preserves.
PROC abi_clobber, 32
  lea rax, [rdi + rsi]
  mov [LOC + 16], rax
  movaps [LOC], xmm6              ; faults if rsp is not 16-byte aligned
  mov rbx, -1
  mov r12, -1
  mov r13, -1
  mov r14, -1
  mov r15, -1
  mov rdi, -1
  mov rsi, -1
  pcmpeqd xmm6, xmm6
%assign i 7
%rep 9
  movdqa xmm %+ i, xmm6
%assign i i + 1
%endrep
  mov rax, [LOC + 16]
  EPILOG
ENDPROC abi_clobber

EXPORT of_abi_clobber, abi_clobber

; abi_selftest() -> eax=0 if calling the exported function with the operating
; system's own convention preserves everything that convention promises.
; A non-zero result names the first register that changed.
PROC abi_selftest, 32
  mov rbx, SENTINEL + 1
  mov r12, SENTINEL + 12
  mov r13, SENTINEL + 13
  mov r14, SENTINEL + 14
  mov r15, SENTINEL + 15
  mov [LOC], rbp
%ifdef WIN64
  mov rsi, SENTINEL + 6
  mov rdi, SENTINEL + 7
%assign i 6
%rep 10
  mov rax, SENTINEL + 100 + i
  movq xmm %+ i, rax
%assign i i + 1
%endrep
  mov ecx, 2
  mov edx, 3
%else
  mov edi, 2
  mov esi, 3
%endif
  call of_abi_clobber

%macro EXPECT 3                   ; register, value, code
  mov rcx, %2
  cmp %1, rcx
  mov eax, %3
  jne .done
%endmacro
  mov r8, rax
  EXPECT r8, 5, 1
  EXPECT rbx, SENTINEL + 1, 2
  EXPECT r12, SENTINEL + 12, 3
  EXPECT r13, SENTINEL + 13, 4
  EXPECT r14, SENTINEL + 14, 5
  EXPECT r15, SENTINEL + 15, 6
  EXPECT rbp, [LOC], 7
%ifdef WIN64
  EXPECT rsi, SENTINEL + 6, 8
  EXPECT rdi, SENTINEL + 7, 9
%assign i 6
%rep 10
  movq r8, xmm %+ i
  EXPECT r8, SENTINEL + 100 + i, 10 + i
%assign i i + 1
%endrep
%endif
  xor eax, eax
.done:
  EPILOG
ENDPROC abi_selftest

; bigframe_selftest() -> 6 after using a 64 KB frame from end to end
PROC bigframe_selftest, 65536
  mov qword [LOC], 1
  mov qword [LOC + 32768], 2
  mov qword [LOC + 65528], 3
  mov rax, [LOC]
  add rax, [LOC + 32768]
  add rax, [LOC + 65528]
  EPILOG
ENDPROC bigframe_selftest

EXPORT of_abi_selftest, abi_selftest
EXPORT of_bigframe_selftest, bigframe_selftest
