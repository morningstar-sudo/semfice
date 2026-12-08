; abi.inc - internal calling convention and function macros.
;
; Internal ABI (both OSes): args rdi rsi rdx rcx r8 r9, return rax (rdx).
; Callee-saved: rbx rbp r12 r13 r14 r15. rsp is 16-aligned before every call.
;
; PROC name [, local_bytes]   non-leaf function. Saves rbp rbx r12-r15, so the
;                             body may use them freely. Locals: [LOC + n].
; EPILOG                      return from a PROC (may appear several times).
; ENDPROC name                closes a PROC, emits Win64 unwind data.
; LEAF name                   no frame: no calls, must not touch rsp/rbx/r12-15.
; WCALL Name                  (win64) call imported API; args already in
;                             rcx rdx r8 r9 and [rsp+32..].
; EXPORT of_name, name        public entry point using the OS native ABI.

%ifndef ABI_INC
%define ABI_INC

bits 64
default rel

%ifdef WIN64
  %define OUTGOING 96             ; shadow space + 8 stack arguments
%else
  %define OUTGOING 0
%endif
%define LOC rsp+OUTGOING

%macro GLOBAL_HIDDEN 1
  %ifdef WIN64
    global %1
  %else
    global %1:function hidden
  %endif
%endmacro

%macro LEAF 1
  GLOBAL_HIDDEN %1
  align 16
%1:
%endmacro

%macro PROC 1-2 0
  %push proc
  %xdefine %$name %1
  ; 5 pushes after rbp leave rsp = 8 (mod 16), so the frame is 8 (mod 16)
  %assign %$frame ((((%2) + OUTGOING + 15) / 16) * 16 + 8)
  GLOBAL_HIDDEN %1
  align 16
%1:
%$begin:
  push rbp
  mov rbp, rsp
  push rbx
  push r12
  push r13
  push r14
  push r15
  %if %$frame >= 4096
    ; stack probe: touch each page without moving rsp (like __chkstk)
    mov r11, rsp
    mov eax, %$frame / 4096
%$probe:
    sub r11, 4096
    test [r11], r11
    dec eax
    jnz %$probe
  %endif
  sub rsp, %$frame
%$prolog_end:
%endmacro

%macro EPILOG 0
  add rsp, %$frame
  pop r15
  pop r14
  pop r13
  pop r12
  pop rbx
  pop rbp
  ret
%endmacro

%macro ENDPROC 1
  %ifnidn %1, %$name
    %error ENDPROC name does not match PROC
  %endif
%$end:
  %ifdef WIN64
    %if %$frame <= 128
      %assign %$slots 7
    %else
      %assign %$slots 8
    %endif
    section .xdata rdata align=4
    align 4, db 0
%$unwind:
    db 1                                  ; version 1, no handler
    db %$prolog_end - %$begin
    db %$slots
    db 0                                  ; no frame register
    db %$prolog_end - %$begin
    %if %$frame <= 128
      db 0x02 | ((%$frame / 8 - 1) << 4)  ; UWOP_ALLOC_SMALL
    %else
      db 0x01                             ; UWOP_ALLOC_LARGE, info 0
      dw %$frame / 8
    %endif
    db 13, 0xF0                           ; push r15
    db 11, 0xE0                           ; push r14
    db 9, 0xD0                            ; push r13
    db 7, 0xC0                            ; push r12
    db 5, 0x30                            ; push rbx
    db 1, 0x50                            ; push rbp
    align 4, db 0
    section .pdata rdata align=4
    dd %$begin wrt ..imagebase
    dd %$end wrt ..imagebase
    dd %$unwind wrt ..imagebase
    section .text
  %endif
  %pop
%endmacro

%ifdef WIN64
  %macro WCALL 1
    extern __imp_%1
    call [__imp_%1]
  %endmacro
%endif

; EXPORT public, internal  -- up to 6 integer/pointer arguments
%macro EXPORT 2
  %ifdef WIN64
    %push export
    global %1
    align 16
%1:
%$begin:
    push rbp                      ; rsp = 0 (mod 16)
    mov rbp, rsp
%$p_mov:
    push rdi                      ; Win64 non-volatile, volatile internally
%$p_rdi:
    push rsi
%$p_rsi:
    sub rsp, 192                  ; 10 xmm + shadow space, still 16-aligned
%$p_alloc:
    %assign %%i 0
    %rep 10
      %assign %%r 6 + %%i
      movaps [rsp + 32 + %%i * 16], xmm %+ %%r
%$p_x %+ %%i:
      %assign %%i %%i + 1
    %endrep
%$prolog_end:
    mov rdi, rcx
    mov rsi, rdx
    mov rdx, r8
    mov rcx, r9
    mov r8, [rbp + 48]            ; 5th and 6th arguments
    mov r9, [rbp + 56]
    call %2
    %assign %%i 0
    %rep 10
      %assign %%r 6 + %%i
      movaps xmm %+ %%r, [rsp + 32 + %%i * 16]
      %assign %%i %%i + 1
    %endrep
    add rsp, 192
    pop rsi
    pop rdi
    pop rbp
    ret
%$end:
    section .xdata rdata align=4
    align 4, db 0
%$unwind:
    db 1
    db %$prolog_end - %$begin
    db 25
    db 0
    %assign %%i 9
    %rep 10
      db %$p_x %+ %%i - %$begin
      db 0x08 | ((6 + %%i) << 4)  ; UWOP_SAVE_XMM128
      dw (32 + %%i * 16) / 16
      %assign %%i %%i - 1
    %endrep
    db %$p_alloc - %$begin, 0x01  ; UWOP_ALLOC_LARGE
    dw 192 / 8
    db %$p_rsi - %$begin, 0x60
    db %$p_rdi - %$begin, 0x70
    db 1, 0x50
    align 4, db 0
    section .pdata rdata align=4
    dd %$begin wrt ..imagebase
    dd %$end wrt ..imagebase
    dd %$unwind wrt ..imagebase
    section .text
    %pop
  %else
    global %1:function
    align 16
%1:
    jmp %2
  %endif
%endmacro

; PLUGIN_EXPORT sf_name, name  -- visible to the plugin loader. Host and
; plugin are both ours, so the internal ABI crosses this boundary.
%macro PLUGIN_EXPORT 2
  %ifdef WIN64
    global %1
  %else
    global %1:function
  %endif
  align 16
%1:
  jmp %2
%endmacro

; spinlock on a dword; clobbers eax
%macro LOCK_ACQUIRE 1
%%try:
  mov eax, 1
  xchg eax, [%1]
  test eax, eax
  jz %%done
%%wait:
  pause
  cmp dword [%1], 0
  jne %%wait
  jmp %%try
%%done:
%endmacro

%macro LOCK_RELEASE 1
  mov dword [%1], 0
%endmacro

%ifndef WIN64
  section .note.GNU-stack noalloc noexec nowrite progbits
  section .text
%endif

%endif
