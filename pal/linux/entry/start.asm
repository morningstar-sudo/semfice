; Process entry (Linux). app_main(rdi, rsi, rdx, rcx = up to four UTF-8
; arguments, "" when absent).
%include "inc/abi.inc"
%include "inc/tctx.inc"
extern app_main
global g_argc:data hidden
global g_argv:data hidden
extern crash_install
extern tctx_bind
extern altstack_set
extern g_envp

%define SYS_gettid      186
%define SYS_exit_group  231
%define ALT_SZ          65536

section .rodata
empty: db 0

section .bss
alignb 64
main_tctx: resb TC_SIZE
g_argc:    resq 1               ; arguments after the program name
g_argv:    resq 1               ; pointer to the first of them
alignb 16
main_alt:  resb ALT_SZ

section .text
; pal_arg(rdi=n from 0) -> rax=argument n, or "" past the end
global pal_arg:function hidden
pal_arg:
  lea rax, [empty]
  cmp rdi, [g_argc]
  jae .done
  mov rax, [g_argv]
  mov rax, [rax + rdi * 8]
.done:
  ret

global _start
_start:
  xor ebp, ebp
  mov rbx, rsp                    ; [rbx]=argc, [rbx+8..]=argv
  and rsp, -16
  mov rax, [rbx]                  ; argc
  lea rax, [rbx + rax * 8 + 16]
  mov [g_envp], rax
  lea rax, [rbx + 4096]           ; argv/envp live above; good enough as top
  mov [main_tctx + TC_STACK_HI], rax
  mov eax, SYS_gettid
  syscall
  mov [main_tctx + TC_ID], rax
  lea rdi, [main_tctx]
  call tctx_bind
  lea rdi, [main_alt]
  mov esi, ALT_SZ
  call altstack_set
  call crash_install
  mov rax, [rbx]
  dec rax
  jns .counted
  xor eax, eax
.counted:
  mov [g_argc], rax
  lea rax, [rbx + 16]
  mov [g_argv], rax
  lea rdi, [empty]
  mov rsi, rdi
  mov rdx, rdi
  mov rcx, rdi
  cmp qword [rbx], 2
  jb .run
  mov rdi, [rbx + 16]
  cmp qword [rbx], 3
  jb .run
  mov rsi, [rbx + 24]
  cmp qword [rbx], 4
  jb .run
  mov rdx, [rbx + 32]
  cmp qword [rbx], 5
  jb .run
  mov rcx, [rbx + 40]
.run:
  call app_main
  mov edi, eax
  mov eax, SYS_exit_group
  syscall
  ud2
