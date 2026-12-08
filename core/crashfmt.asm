; Crash report text, shared by both OSes. No allocation, no locks.
%include "inc/abi.inc"
%include "inc/crash.inc"
extern fmt_str
extern fmt_hex

section .rodata
t_title:  db "semfice crash report", 10, 0
t_code:   db "code=", 0
t_addr:   db 10, "fault_addr=", 0
t_rip:    db 10, "rip=", 0
t_base:   db 10, "module_base=", 0
t_nl:     db 10, 0
t_bt:     db "bt=", 0
t_eq:     db "=", 0
regnames: db "rax",0,"rcx",0,"rdx",0,"rbx",0,"rsp",0,"rbp",0,"rsi",0,"rdi",0
          db "r8 ",0,"r9 ",0,"r10",0,"r11",0,"r12",0,"r13",0,"r14",0,"r15",0

section .bss
alignb 16
global g_crash_info
%ifndef WIN64
global g_crash_info:data hidden
%endif
g_crash_info: resb CI_SIZE
report:       resb 8192

section .text

%macro PUT_STR 1
  mov rdi, rbx
  lea rsi, [%1]
  call fmt_str
  mov rbx, rax
%endmacro

%macro PUT_HEX 1
  mov rsi, %1
  mov rdi, rbx
  call fmt_hex
  mov rbx, rax
%endmacro

; crash_format() -> rax=report buffer, rdx=length ; reads g_crash_info
PROC crash_format
  lea rbx, [report]
  lea r12, [g_crash_info]
  PUT_STR t_title
  PUT_STR t_code
  PUT_HEX [r12 + CI_CODE]
  PUT_STR t_addr
  PUT_HEX [r12 + CI_FAULT]
  PUT_STR t_rip
  PUT_HEX [r12 + CI_RIP]
  PUT_STR t_base
  PUT_HEX [r12 + CI_BASE]
  PUT_STR t_nl
  xor r13d, r13d
.regs:
  lea rax, [regnames]
  PUT_STR rax + r13 * 4
  PUT_STR t_eq
  PUT_HEX [r12 + CI_REGS + r13 * 8]
  PUT_STR t_nl
  inc r13d
  cmp r13d, 16
  jb .regs

  ; backtrace: rip, then the saved-rbp chain inside the faulting stack
  PUT_STR t_bt
  PUT_HEX [r12 + CI_RIP]
  PUT_STR t_nl
  mov r14, [r12 + CI_REGS + R_RBP * 8]
  mov r15, [r12 + CI_REGS + R_RSP * 8]
  xor r13d, r13d
.frame:
  cmp r14, r15
  jb .done
  test r14, 7
  jnz .done
  lea rax, [r14 + 16]
  cmp rax, [r12 + CI_STACK_HI]
  ja .done
  cmp qword [r14 + 8], 0
  je .done
  PUT_STR t_bt
  PUT_HEX [r14 + 8]
  PUT_STR t_nl
  mov rax, [r14]
  cmp rax, r14                    ; frames must move towards the stack base
  jbe .done
  mov r14, rax
  inc r13d
  cmp r13d, 64
  jb .frame
.done:
  lea rax, [report]
  mov rdx, rbx
  sub rdx, rax
  EPILOG
ENDPROC crash_format
