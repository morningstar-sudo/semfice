; Software backend primitives.
%include "inc/abi.inc"
%include "inc/gfx.inc"
extern cpu_simd

section .rodata
align 32
rgb_mask: times 8 dd 0x00FFFFFF
section .text

; gfx_fill(rdi=surface, esi=x0, edx=y0, ecx=x1, r8d=y1, r9d=colour)
; Rectangle must already lie inside the surface; empty is allowed.
PROC gfx_fill
  sub ecx, esi                    ; width
  jle .done
  sub r8d, edx                    ; rows
  jle .done
  movsxd rax, dword [rdi + SF_STRIDE]
  mov r10, rax                    ; stride in pixels
  movsxd rdx, edx
  imul rax, rdx
  movsxd rsi, esi
  add rax, rsi
  mov r11, [rdi + SF_PIXELS]
  lea r11, [r11 + rax * 4]        ; first pixel
  mov ebx, r9d
  shr ebx, 24                     ; alpha
  jz .done
  cmp ebx, 255
  jne .blend
  mov r12d, ecx
  mov eax, r9d
  and eax, 0x00FFFFFF
.row:
  mov rdi, r11
  mov ecx, r12d
  rep stosd
  lea r11, [r11 + r10 * 4]
  dec r8d
  jnz .row
.done:
  EPILOG

.blend:
  ; out = round((src*a + dst*(255-a)) / 255), SSE2 on 16-bit lanes
  pxor xmm7, xmm7
  movd xmm1, r9d
  punpcklbw xmm1, xmm7
  movd xmm2, ebx
  pshuflw xmm2, xmm2, 0           ; a a a a
  pmullw xmm1, xmm2               ; src * a
  mov eax, 255
  sub eax, ebx
  movd xmm3, eax
  pshuflw xmm3, xmm3, 0           ; 255 - a
  mov eax, 128
  movd xmm4, eax
  pshuflw xmm4, xmm4, 0
  paddw xmm1, xmm4                ; src * a + 128
  mov r12d, ecx                   ; width
  call cpu_simd
  mov ecx, r12d
  cmp eax, 2
  jne .brow
  ; the same arithmetic on eight pixels at a time
  jmp .avx2
.brow:
  xor edx, edx
.bpix:
  movd xmm0, [r11 + rdx * 4]
  punpcklbw xmm0, xmm7
  pmullw xmm0, xmm3
  paddw xmm0, xmm1
  movdqa xmm5, xmm0
  psrlw xmm5, 8
  paddw xmm0, xmm5
  psrlw xmm0, 8
  packuswb xmm0, xmm7
  movd eax, xmm0
  and eax, 0x00FFFFFF
  mov [r11 + rdx * 4], eax
  inc edx
  cmp edx, ecx
  jb .bpix
  lea r11, [r11 + r10 * 4]
  dec r8d
  jnz .brow
  EPILOG

.avx2:
  ; xmm1 holds the source term for one pixel, xmm3 the weight of the
  ; destination: repeat them across the ymm registers
  vpshufd xmm1, xmm1, 0x44        ; both qwords of the low lane
  vpbroadcastq ymm1, xmm1
  vpshufd xmm3, xmm3, 0x00
  vpbroadcastq ymm3, xmm3
.vrow:
  xor edx, edx
.eight:
  mov eax, ecx
  sub eax, edx
  cmp eax, 8
  jl .rest
  vpmovzxbw ymm0, [r11 + rdx * 4]
  vpmovzxbw ymm2, [r11 + rdx * 4 + 16]
  vpmullw ymm0, ymm0, ymm3
  vpmullw ymm2, ymm2, ymm3
  vpaddw ymm0, ymm0, ymm1
  vpaddw ymm2, ymm2, ymm1
  vpsrlw ymm4, ymm0, 8
  vpsrlw ymm5, ymm2, 8
  vpaddw ymm0, ymm0, ymm4
  vpaddw ymm2, ymm2, ymm5
  vpsrlw ymm0, ymm0, 8
  vpsrlw ymm2, ymm2, 8
  vpackuswb ymm0, ymm0, ymm2      ; packs within each 128-bit half ...
  vpermq ymm0, ymm0, 0xD8         ; ... so put the pixels back in order
  vpand ymm0, ymm0, [rgb_mask]
  vmovdqu [r11 + rdx * 4], ymm0
  add edx, 8
  jmp .eight
.rest:
  cmp edx, ecx
  jge .vnext
  vmovd xmm0, [r11 + rdx * 4]
  vpmovzxbw xmm0, xmm0
  vpmullw xmm0, xmm0, xmm3
  vpaddw xmm0, xmm0, xmm1
  vpsrlw xmm4, xmm0, 8
  vpaddw xmm0, xmm0, xmm4
  vpsrlw xmm0, xmm0, 8
  vpackuswb xmm0, xmm0, xmm0
  vmovd eax, xmm0
  and eax, 0x00FFFFFF
  mov [r11 + rdx * 4], eax
  inc edx
  jmp .rest
.vnext:
  lea r11, [r11 + r10 * 4]
  dec r8d
  jnz .vrow
  vzeroupper
  EPILOG
ENDPROC gfx_fill

; gfx_bmp_encode(rdi=surface, rsi=out) -> rax=bytes (54 + w*h*4)
; out may be 0 to query the size.
PROC gfx_bmp_encode
  mov rbx, rdi
  mov eax, [rbx + SF_W]
  imul eax, [rbx + SF_H]
  shl rax, 2
  lea r12, [rax + 54]
  test rsi, rsi
  jz .done
  mov rdi, rsi
  mov word [rdi], "BM"
  mov [rdi + 2], r12d
  mov dword [rdi + 6], 0
  mov dword [rdi + 10], 54
  mov dword [rdi + 14], 40
  mov eax, [rbx + SF_W]
  mov [rdi + 18], eax
  mov eax, [rbx + SF_H]
  neg eax                         ; top-down
  mov [rdi + 22], eax
  mov dword [rdi + 26], 0x00200001 ; 1 plane, 32 bpp
  xor eax, eax
  mov [rdi + 30], eax
  mov [rdi + 34], eax
  mov [rdi + 38], eax
  mov [rdi + 42], eax
  mov [rdi + 46], eax
  mov [rdi + 50], eax
  add rdi, 54
  mov rsi, [rbx + SF_PIXELS]
  mov r13d, [rbx + SF_H]
  movsxd r14, dword [rbx + SF_STRIDE]
.row:
  test r13d, r13d
  jle .done
  mov r15, rsi
  mov ecx, [rbx + SF_W]
  rep movsd
  lea rsi, [r15 + r14 * 4]
  dec r13d
  jmp .row
.done:
  mov rax, r12
  EPILOG
ENDPROC gfx_bmp_encode

EXPORT of_gfx_bmp_encode, gfx_bmp_encode
