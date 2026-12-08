; Strict UTF-8 (rejects overlong forms, surrogates, > U+10FFFF).
%include "inc/abi.inc"
section .text

; utf8_next(rdi=ptr, rsi=end) with ptr < end
;   -> eax=codepoint or -1 if invalid, edx=bytes consumed (1 if invalid)
; clobbers rcx, r8, r9, r10
LEAF utf8_next
  movzx eax, byte [rdi]
  cmp eax, 0x80
  jb .one
  cmp eax, 0xC2
  jb .bad                         ; continuation byte or overlong C0/C1
  cmp eax, 0xE0
  jb .two
  cmp eax, 0xF0
  jb .three
  cmp eax, 0xF5
  jb .four
.bad:
  mov eax, -1
.one:
  mov edx, 1
  ret
.two:
  and eax, 0x1F
  mov edx, 2
  mov r9d, 0x80                   ; minimum value
  jmp .tail
.three:
  and eax, 0x0F
  mov edx, 3
  mov r9d, 0x800
  jmp .tail
.four:
  and eax, 0x07
  mov edx, 4
  mov r9d, 0x10000
.tail:
  lea r8, [rdi + rdx]
  cmp r8, rsi
  ja .bad                         ; truncated
  mov r10d, 1
.cont:
  movzx ecx, byte [rdi + r10]
  mov r8d, ecx
  and r8d, 0xC0
  cmp r8d, 0x80
  jne .bad
  and ecx, 0x3F
  shl eax, 6
  or eax, ecx
  inc r10d
  cmp r10d, edx
  jb .cont
  cmp eax, r9d
  jb .bad
  cmp eax, 0x10FFFF
  ja .bad
  mov ecx, eax
  sub ecx, 0xD800
  cmp ecx, 0x800
  jb .bad
  ret

; utf8_encode(edi=codepoint, rsi=out[4]) -> eax=length, 0 if not encodable
LEAF utf8_encode
  mov eax, edi
  cmp eax, 0x80
  jb .one
  cmp eax, 0x800
  jb .two
  mov ecx, eax
  sub ecx, 0xD800
  cmp ecx, 0x800
  jb .none
  cmp eax, 0x10000
  jb .three
  cmp eax, 0x10FFFF
  ja .none
  mov ecx, eax
  shr ecx, 18
  or ecx, 0xF0
  mov [rsi], cl
  mov ecx, eax
  shr ecx, 12
  and ecx, 0x3F
  or ecx, 0x80
  mov [rsi + 1], cl
  mov ecx, eax
  shr ecx, 6
  and ecx, 0x3F
  or ecx, 0x80
  mov [rsi + 2], cl
  and eax, 0x3F
  or eax, 0x80
  mov [rsi + 3], al
  mov eax, 4
  ret
.three:
  mov ecx, eax
  shr ecx, 12
  or ecx, 0xE0
  mov [rsi], cl
  mov ecx, eax
  shr ecx, 6
  and ecx, 0x3F
  or ecx, 0x80
  mov [rsi + 1], cl
  and eax, 0x3F
  or eax, 0x80
  mov [rsi + 2], al
  mov eax, 3
  ret
.two:
  mov ecx, eax
  shr ecx, 6
  or ecx, 0xC0
  mov [rsi], cl
  and eax, 0x3F
  or eax, 0x80
  mov [rsi + 1], al
  mov eax, 2
  ret
.one:
  mov [rsi], al
  mov eax, 1
  ret
.none:
  xor eax, eax
  ret

; utf8_count(rdi=ptr, rsi=len) -> rax = number of codepoints, -1 if invalid
; SSE2 fast path for runs of 16 ASCII bytes.
PROC utf8_count
  mov r12, rdi                    ; cursor
  lea r13, [rdi + rsi]            ; end
  xor r14d, r14d                  ; count
.loop:
  mov rax, r13
  sub rax, r12
  jz .done
  cmp rax, 16
  jb .slow
  movdqu xmm0, [r12]
  pmovmskb eax, xmm0
  test eax, eax
  jnz .slow
  add r12, 16
  add r14, 16
  jmp .loop
.slow:
  mov rdi, r12
  mov rsi, r13
  call utf8_next
  cmp eax, -1
  je .invalid
  add r12, rdx
  inc r14
  jmp .loop
.done:
  mov rax, r14
  EPILOG
.invalid:
  mov rax, -1
  EPILOG
ENDPROC utf8_count

; utf8_decode(rdi=ptr, rsi=len>0, rdx=*u32 out) -> eax=bytes consumed
; out receives the codepoint, or 0xFFFFFFFF if invalid.
PROC utf8_decode
  mov rbx, rdx
  add rsi, rdi
  call utf8_next
  mov [rbx], eax
  mov eax, edx
  EPILOG
ENDPROC utf8_decode

EXPORT of_utf8_encode, utf8_encode
EXPORT of_utf8_decode, utf8_decode
EXPORT of_utf8_count, utf8_count
