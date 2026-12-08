; Plugins are DLLs loaded by full path from next to the executable.
%include "inc/abi.inc"
extern asset_path

section .rodata
suffix: db ".dll", 0

section .bss
name_buf: resb 256

section .text

; plugin_load(rdi="plugins/<name>") -> rax=handle or 0
PROC plugin_load
  lea rsi, [name_buf]
  mov ecx, 240
.copy:
  mov al, [rdi]
  test al, al
  jz .suffix
  mov [rsi], al
  inc rdi
  inc rsi
  dec ecx
  jnz .copy
  jmp .fail
.suffix:
  lea rax, [suffix]
  mov rax, [rax]
  mov [rsi], eax
  mov byte [rsi + 4], 0
  lea rdi, [name_buf]
  call asset_path                 ; UTF-16 full path
  test rax, rax
  jz .fail
  mov rcx, rax
  xor edx, edx
  mov r8d, 0x900                  ; dependencies: its folder and System32 only
  WCALL LoadLibraryExW
  EPILOG
.fail:
  xor eax, eax
  EPILOG
ENDPROC plugin_load

; plugin_symbol(rdi=handle, rsi=name) -> rax=address or 0
PROC plugin_symbol
  mov rcx, rdi
  mov rdx, rsi
  WCALL GetProcAddress
  EPILOG
ENDPROC plugin_symbol
