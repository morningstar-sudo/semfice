; Uncompressed BMP pictures: 24 or 32 bits, bottom-up or top-down. Decoded to
; one 0x00RRGGBB dword per pixel, top row first.
%include "inc/abi.inc"
%include "inc/gfx.inc"
extern heap_alloc

%define BMP_SIDE   8192
%define BMP_PIXELS (16 * 1024 * 1024)

section .text

; bmp_check(rdi=data, rsi=length) -> eax=1 if it can be decoded,
;     then edx=width, ecx=height
LEAF bmp_check
  cmp rsi, 54
  jb .no
  cmp word [rdi], "BM"
  jne .no
  mov eax, [rdi + 14]             ; header size
  cmp eax, 40
  jb .no
  cmp eax, 124
  ja .no
  cmp word [rdi + 26], 1          ; planes
  jne .no
  movzx r8d, word [rdi + 28]      ; bits per pixel
  mov eax, [rdi + 30]             ; compression
  cmp r8d, 24
  jne .not24
  test eax, eax
  jnz .no
  jmp .sizes
.not24:
  cmp r8d, 32
  jne .no
  test eax, eax
  jz .sizes
  cmp eax, 3                      ; bit fields: only the usual layout
  jne .no
  cmp rsi, 66
  jb .no
  cmp dword [rdi + 54], 0x00FF0000
  jne .no
  cmp dword [rdi + 58], 0x0000FF00
  jne .no
  cmp dword [rdi + 62], 0x000000FF
  jne .no
.sizes:
  mov edx, [rdi + 18]             ; width
  mov ecx, [rdi + 22]             ; height, negative when top-down
  test ecx, ecx
  jns .height
  neg ecx
.height:
  cmp edx, 1
  jl .no
  cmp edx, BMP_SIDE
  jg .no
  cmp ecx, 1
  jl .no
  cmp ecx, BMP_SIDE
  jg .no
  mov eax, edx
  imul eax, ecx
  cmp eax, BMP_PIXELS
  ja .no
  ; rows are padded to four bytes
  mov eax, edx
  imul eax, r8d
  add eax, 31
  shr eax, 5
  shl eax, 2
  imul rax, rcx
  mov r9d, [rdi + 10]             ; where the pixels start
  cmp r9d, 54
  jb .no
  add rax, r9
  cmp rax, rsi
  ja .no
  mov eax, 1
  ret
.no:
  xor eax, eax
  ret

; bmp_decode(rdi=data, rsi=length) -> rax=pixels (heap) or 0, edx=width,
;     ecx=height
PROC bmp_decode, 32
  mov rbx, rdi
  call bmp_check
  test eax, eax
  jz .no
  mov r12d, edx                   ; width
  mov r13d, ecx                   ; height
  mov eax, edx
  imul eax, ecx
  lea rdi, [rax * 4]
  call heap_alloc
  test rax, rax
  jz .no
  mov r14, rax
  movzx r15d, word [rbx + 28]
  mov eax, r12d
  imul eax, r15d
  add eax, 31
  shr eax, 5
  shl eax, 2
  mov [LOC], rax                  ; stride
  shr r15d, 3                     ; bytes per pixel
  xor r8d, r8d                    ; output row
.row:
  mov eax, r8d
  cmp dword [rbx + 22], 0
  jl .stored
  mov eax, r13d                   ; bottom-up: last stored row is the top
  dec eax
  sub eax, r8d
.stored:
  imul rax, [LOC]
  mov esi, [rbx + 10]
  add rsi, rax
  add rsi, rbx                    ; source row
  mov eax, r8d
  imul eax, r12d
  lea rdi, [r14 + rax * 4]
  xor ecx, ecx
.pixel:
  movzx eax, word [rsi]
  movzx edx, byte [rsi + 2]
  shl edx, 16
  or eax, edx
  mov [rdi + rcx * 4], eax
  add rsi, r15
  inc ecx
  cmp ecx, r12d
  jb .pixel
  inc r8d
  cmp r8d, r13d
  jb .row
  mov rax, r14
  mov edx, r12d
  mov ecx, r13d
  EPILOG
.no:
  xor eax, eax
  EPILOG
ENDPROC bmp_decode

; gfx_image(rdi=surface, rsi={x, y, w, h}, rdx=image {pixels, u32 w, u32 h},
;           rcx=clip {x0, y0, x1, y1}): stretched, nearest pixel
PROC gfx_image, 64
  %define I_X0   LOC
  %define I_Y0   LOC + 4
  %define I_X1   LOC + 8
  %define I_Y1   LOC + 12
  %define I_BOX  LOC + 16         ; x y w h
  mov rbx, rdi
  mov r12, rdx
  movups xmm0, [rsi]
  movups [I_BOX], xmm0
  cmp dword [I_BOX + 8], 0
  jle .done
  cmp dword [I_BOX + 12], 0
  jle .done
  mov eax, [I_BOX]
  cmp eax, [rcx]
  cmovl eax, [rcx]
  mov [I_X0], eax
  mov eax, [I_BOX + 4]
  cmp eax, [rcx + 4]
  cmovl eax, [rcx + 4]
  mov [I_Y0], eax
  mov eax, [I_BOX]
  add eax, [I_BOX + 8]
  cmp eax, [rcx + 8]
  cmovg eax, [rcx + 8]
  mov [I_X1], eax
  mov eax, [I_BOX + 4]
  add eax, [I_BOX + 12]
  cmp eax, [rcx + 12]
  cmovg eax, [rcx + 12]
  mov [I_Y1], eax
  mov r13d, [I_Y0]                ; y
.row:
  cmp r13d, [I_Y1]
  jge .done
  mov eax, r13d
  sub eax, [I_BOX + 4]
  mov ecx, [r12 + 12]
  imul rax, rcx
  mov ecx, [I_BOX + 12]
  xor edx, edx
  div rcx                         ; source row
  mov ecx, [r12 + 8]
  imul rax, rcx
  mov r14, [r12]
  lea r14, [r14 + rax * 4]
  movsxd rax, r13d
  movsxd rcx, dword [rbx + SF_STRIDE]
  imul rax, rcx
  mov r15, [rbx + SF_PIXELS]
  lea r15, [r15 + rax * 4]
  mov r8d, [I_X0]
.column:
  cmp r8d, [I_X1]
  jge .next
  mov eax, r8d
  sub eax, [I_BOX]
  mov ecx, [r12 + 8]
  imul rax, rcx
  mov ecx, [I_BOX + 8]
  xor edx, edx
  div rcx
  mov eax, [r14 + rax * 4]
  movsxd rcx, r8d
  mov [r15 + rcx * 4], eax
  inc r8d
  jmp .column
.next:
  inc r13d
  jmp .row
.done:
  EPILOG
ENDPROC gfx_image
