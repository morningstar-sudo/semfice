; Buffered JSON output on standard output, for the headless commands.
%include "inc/abi.inc"
extern pal_print
extern fmt_dec

%define JSON_BUF 4096

section .rodata
hex:     db "0123456789abcdef"
t_true:  db "true", 0
t_false: db "false", 0
t_null:  db "null", 0

section .bss
used:    resd 1
buffer:  resb JSON_BUF + 16
digits:  resb 32

section .text

; json_flush(): write out what is waiting
PROC json_flush
  mov esi, [used]
  test esi, esi
  jz .done
  lea rdi, [buffer]
  call pal_print
  mov dword [used], 0
.done:
  EPILOG
ENDPROC json_flush

; json_byte(edi)
PROC json_byte
  mov eax, [used]
  lea rcx, [buffer]
  mov [rcx + rax], dil
  inc eax
  mov [used], eax
  cmp eax, JSON_BUF
  jb .done
  call json_flush
.done:
  EPILOG
ENDPROC json_byte

; json_bytes(rdi=bytes, rsi=count): as they are
PROC json_bytes
  mov r12, rdi
  lea r13, [rdi + rsi]
.next:
  cmp r12, r13
  jae .done
  movzx edi, byte [r12]
  inc r12
  call json_byte
  jmp .next
.done:
  EPILOG
ENDPROC json_bytes

; json_text(rdi=zero terminated punctuation or keys)
PROC json_text
  mov r12, rdi
.next:
  movzx edi, byte [r12]
  test edi, edi
  jz .done
  inc r12
  call json_byte
  jmp .next
.done:
  EPILOG
ENDPROC json_text

; json_string(rdi=UTF-8, rsi=count): quoted and escaped
PROC json_string
  mov r12, rdi
  lea r13, [rdi + rsi]
  mov edi, '"'
  call json_byte
.next:
  cmp r12, r13
  jae .close
  movzx ebx, byte [r12]
  inc r12
  cmp ebx, '"'
  je .backslash
  cmp ebx, 0x5C
  je .backslash
  cmp ebx, 32
  jae .plain
  mov edi, 0x5C                   ; control characters
  call json_byte
  mov eax, 'n'
  cmp ebx, 10
  je .short
  mov eax, 't'
  cmp ebx, 9
  je .short
  mov eax, 'r'
  cmp ebx, 13
  je .short
  mov edi, 'u'
  call json_byte
  mov edi, '0'
  call json_byte
  mov edi, '0'
  call json_byte
  mov eax, ebx
  shr eax, 4
  lea rcx, [hex]
  movzx edi, byte [rcx + rax]
  call json_byte
  and ebx, 15
  lea rcx, [hex]
  movzx edi, byte [rcx + rbx]
  call json_byte
  jmp .next
.short:
  mov edi, eax
  call json_byte
  jmp .next
.backslash:
  mov edi, 0x5C
  call json_byte
.plain:
  mov edi, ebx
  call json_byte
  jmp .next
.close:
  mov edi, '"'
  call json_byte
  EPILOG
ENDPROC json_string

; json_cstring(rdi=zero terminated)
PROC json_cstring
  xor esi, esi
.length:
  cmp byte [rdi + rsi], 0
  je .have
  inc rsi
  jmp .length
.have:
  call json_string
  EPILOG
ENDPROC json_cstring

; json_int(rsi=signed value)
PROC json_int
  mov rbx, rsi
  test rbx, rbx
  jns .magnitude
  mov edi, '-'
  call json_byte
  neg rbx
.magnitude:
  lea rdi, [digits]
  mov rsi, rbx
  call fmt_dec
  lea rdi, [digits]
  mov rsi, rax
  sub rsi, rdi
  call json_bytes
  EPILOG
ENDPROC json_int

; json_bool(edi)
PROC json_bool
  lea rax, [t_true]
  test edi, edi
  jnz .write
  lea rax, [t_false]
.write:
  mov rdi, rax
  call json_text
  EPILOG
ENDPROC json_bool

PROC json_null
  lea rdi, [t_null]
  call json_text
  EPILOG
ENDPROC json_null
