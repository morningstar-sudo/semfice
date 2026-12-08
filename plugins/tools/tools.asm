; A small add-in using only the host interface (inc/addin.inc): two commands
; for the word processor.
%include "inc/abi.inc"
%include "inc/addin.inc"

%define SELECTION_MAX 4096

section .rodata
a_name:    db "tools", 0
a_version: db "1", 0
l_quote:   db "Put in quotation marks", 0
l_rule:    db "Insert a separator line", 0
rule:      db 10
           times 12 db 0xE2, 0x80, 0x94           ; em dashes
           db 10
rule_len   equ $ - rule

section .bss
alignb 8
host:      resq 1
a_info:    resb PI_BYTES
buffer:    resb SELECTION_MAX + 16

section .text

PLUGIN_EXPORT office_plugin_init, tools_entry

EXPORT addin_tools_init, tools_init
EXPORT addin_tools_quote, tools_quote
EXPORT addin_tools_rule, tools_rule

tools_entry:
  jmp addin_tools_init

; tools_init(rdi=HostAPI) -> rax=PluginInfo or 0
PROC tools_init
  test rdi, rdi
  jz .no
  cmp dword [rdi + HOST_SIZE], HOST_BYTES
  jb .no
  cmp dword [rdi + HOST_ABI], ADDIN_ABI
  jne .no
  mov [host], rdi
  lea rdi, [l_quote]
  lea rsi, [addin_tools_quote]
  mov rax, [host]
  mov rax, [rax + HOST_ADD]
  CCALL
  lea rdi, [l_rule]
  lea rsi, [addin_tools_rule]
  mov rax, [host]
  mov rax, [rax + HOST_ADD]
  CCALL
  mov dword [a_info + PI_SIZE], PI_BYTES
  mov dword [a_info + PI_ABI], ADDIN_ABI
  lea rax, [a_name]
  mov [a_info + PI_NAME], rax
  lea rax, [a_version]
  mov [a_info + PI_VERSION], rax
  mov qword [a_info + PI_API], 0
  lea rax, [a_info]
  EPILOG
.no:
  xor eax, eax
  EPILOG
ENDPROC tools_init

; the selection between curly quotes, in its place
PROC tools_quote
  lea rdi, [buffer + 3]
  mov esi, SELECTION_MAX
  mov rax, [host]
  mov rax, [rax + HOST_SELECTION]
  CCALL
  cmp rax, SELECTION_MAX
  ja .done                        ; too long to take apart
  mov byte [buffer], 0xE2         ; left quotation mark
  mov byte [buffer + 1], 0x80
  mov byte [buffer + 2], 0x9C
  lea rcx, [buffer + 3]
  mov byte [rcx + rax], 0xE2      ; right one
  mov byte [rcx + rax + 1], 0x80
  mov byte [rcx + rax + 2], 0x9D
  lea rsi, [rax + 6]
  lea rdi, [buffer]
  mov rax, [host]
  mov rax, [rax + HOST_INSERT]
  CCALL
.done:
  EPILOG
ENDPROC tools_quote

PROC tools_rule
  lea rdi, [rule]
  mov esi, rule_len
  mov rax, [host]
  mov rax, [rax + HOST_INSERT]
  CCALL
  EPILOG
ENDPROC tools_rule
