; Pictures of every kind the programs take: BMP (gfx/bmp.asm, ours) and PNG or
; JPEG (third_party/stb, through image.c). The result is one 0x00RRGGBB dword
; per pixel, top row first, in memory from heap_alloc.
%include "inc/abi.inc"
extern bmp_check
extern bmp_decode
extern picture_info
extern picture_decode_stb

section .text

; is_stb(rdi=data, rsi=length) -> eax=1 for something that starts like a PNG or
; a JPEG
LEAF is_stb
  xor eax, eax
  cmp rsi, 8
  jb .done
  cmp word [rdi], 0xD8FF          ; JPEG: FF D8
  je .yes
  cmp dword [rdi], 0x474E5089     ; PNG: 89 'P' 'N' 'G'
  jne .done
  cmp dword [rdi + 4], 0x0A1A0A0D
  jne .done
.yes:
  mov eax, 1
.done:
  ret

; picture_check(rdi=data, rsi=length) -> eax=1 if it can be decoded,
; edx=width, ecx=height
PROC picture_check, 32
  mov r12, rdi
  mov r13, rsi
  call is_stb
  test eax, eax
  jz .bmp
  mov rdi, r12
  mov rsi, r13
  lea rdx, [LOC]
  lea rcx, [LOC + 4]
  call picture_info
  mov edx, [LOC]
  mov ecx, [LOC + 4]
  EPILOG
.bmp:
  mov rdi, r12
  mov rsi, r13
  call bmp_check
  EPILOG
ENDPROC picture_check

; picture_decode(rdi=data, rsi=length) -> rax=pixels or 0, edx=width,
; ecx=height
PROC picture_decode, 32
  mov r12, rdi
  mov r13, rsi
  call is_stb
  test eax, eax
  jz .bmp
  mov rdi, r12
  mov rsi, r13
  lea rdx, [LOC]
  lea rcx, [LOC + 4]
  call picture_decode_stb
  mov edx, [LOC]
  mov ecx, [LOC + 4]
  EPILOG
.bmp:
  mov rdi, r12
  mov rsi, r13
  call bmp_decode
  EPILOG
ENDPROC picture_decode

; of_picture_decode(data, length, int *width, int *height) -> pixels or 0
PROC picture_decode_out, 32
  mov r14, rdx
  mov r15, rcx
  call picture_decode
  mov [r14], edx
  mov [r15], ecx
  EPILOG
ENDPROC picture_decode_out

EXPORT of_picture_decode, picture_decode_out
