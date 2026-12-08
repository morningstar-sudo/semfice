%ifndef CRASH_INC
%define CRASH_INC
%define CI_CODE      0
%define CI_FAULT     8
%define CI_RIP       16
%define CI_BASE      24
%define CI_STACK_HI  32
%define CI_REGS      40           ; rax rcx rdx rbx rsp rbp rsi rdi r8..r15
%define CI_SIZE      (40 + 16 * 8)
%define R_RSP        4
%define R_RBP        5
%define CRASH_EXIT   70
%endif
