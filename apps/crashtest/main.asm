; Test helper run as a child process. Argument:
;   null      secondary thread faults three calls deep
;   overflow  secondary thread recurses until the stack is exhausted
;   bigframe  secondary thread uses a 64 KB frame (must NOT crash)
%include "inc/abi.inc"
extern thread_create
extern thread_join
extern pal_print
extern fmt_str
extern fmt_hex

section .rodata
n_a: db "crash_a ", 0
n_b: db "crash_b ", 0
n_c: db "crash_c ", 0
n_r: db "recurse ", 0
sp_: db " ", 0
nl_: db 10, 0

section .text

PROC crash_c
  xor eax, eax
  mov [rax], rax                  ; write to address 0
  EPILOG
ENDPROC crash_c
crash_c_end:

PROC crash_b
  call crash_c
  nop
  EPILOG
ENDPROC crash_b
crash_b_end:

PROC crash_a
  call crash_b
  nop
  EPILOG
ENDPROC crash_a
crash_a_end:

PROC recurse, 512
  mov [LOC], rdi
  inc rdi
  call recurse
  add rax, [LOC]
  EPILOG
ENDPROC recurse
recurse_end:

PROC bigframe, 65536
  mov qword [LOC], 1
  mov qword [LOC + 32000], 2
  mov qword [LOC + 65528], 3
  mov rax, [LOC]
  add rax, [LOC + 32000]
  add rax, [LOC + 65528]
  EPILOG
ENDPROC bigframe

; print_range(rdi=name, rsi=begin, rdx=end)
PROC print_range, 128
  mov r12, rsi
  mov r13, rdx
  mov rsi, rdi
  lea rdi, [LOC]
  call fmt_str
  mov rdi, rax
  mov rsi, r12
  call fmt_hex
  mov rdi, rax
  lea rsi, [sp_]
  call fmt_str
  mov rdi, rax
  mov rsi, r13
  call fmt_hex
  mov rdi, rax
  lea rsi, [nl_]
  call fmt_str
  lea rdi, [LOC]
  mov rsi, rax
  sub rsi, rdi
  call pal_print
  EPILOG
ENDPROC print_range

%macro RANGE 3
  lea rdi, [%1]
  lea rsi, [%2]
  lea rdx, [%3]
  call print_range
%endmacro

; app_main(rdi=argument) -> exit code
PROC app_main
  mov bl, [rdi]
  RANGE n_a, crash_a, crash_a_end
  RANGE n_b, crash_b, crash_b_end
  RANGE n_c, crash_c, crash_c_end
  RANGE n_r, recurse, recurse_end
  lea rdi, [crash_a]
  cmp bl, 'n'
  je .spawn
  lea rdi, [recurse]
  cmp bl, 'o'
  je .spawn
  lea rdi, [bigframe]
  cmp bl, 'b'
  je .spawn
  mov eax, 2
  EPILOG
.spawn:
  xor esi, esi
  call thread_create
  test rax, rax
  jz .fail
  mov rdi, rax
  call thread_join
  cmp rax, 6                      ; only bigframe returns normally
  jne .fail
  xor eax, eax
  EPILOG
.fail:
  mov eax, 1
  EPILOG
ENDPROC app_main
