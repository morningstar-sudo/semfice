; Names and embedding rights of a TrueType font.
%include "inc/abi.inc"
%include "inc/font.inc"
extern find_table
extern utf8_encode

%define TAG(a,b,c,d) ((a) | ((b) << 8) | ((c) << 16) | ((d) << 24))

section .text

; font_name(rdi=font, esi=name id, rdx=out, rcx=capacity) -> rax=length of the
; Windows Unicode name as zero terminated UTF-8, 0 if there is none
PROC font_name, 80
  %define N_ID    LOC
  %define N_OUT   LOC + 8
  %define N_CAP   LOC + 16
  %define N_TABLE LOC + 24
  %define N_SIZE  LOC + 32
  %define N_STR   LOC + 40
  %define N_LEFT  LOC + 48
  %define N_AT    LOC + 56
  mov [N_ID], esi
  mov [N_OUT], rdx
  mov [N_CAP], rcx
  mov byte [rdx], 0
  mov esi, TAG('n','a','m','e')
  call find_table
  test rax, rax
  jz .none
  cmp edx, 6
  jb .none
  mov [N_TABLE], rax
  mov [N_SIZE], edx
  movzx ecx, word [rax + 2]       ; records
  rol cx, 8
  mov r12d, ecx
  movzx ecx, word [rax + 4]       ; where the strings start
  rol cx, 8
  mov [N_STR], rcx
  xor r13d, r13d                  ; record
  xor r14d, r14d                  ; best one so far
.record:
  cmp r13d, r12d
  jae .chosen
  imul eax, r13d, 12
  add eax, 6
  inc r13d
  lea ecx, [rax + 12]
  cmp ecx, [N_SIZE]
  ja .chosen
  mov rbx, [N_TABLE]
  add rbx, rax
  cmp word [rbx], 0x0300          ; platform 3, encoding 1 (big endian)
  jne .record
  cmp word [rbx + 2], 0x0100
  jne .record
  movzx eax, word [rbx + 6]
  rol ax, 8
  cmp eax, [N_ID]
  jne .record
  cmp word [rbx + 4], 0x0904      ; American English is preferred
  je .take
  test r14, r14
  jnz .record
  mov r14, rbx
  jmp .record
.take:
  mov r14, rbx
.chosen:
  test r14, r14
  jz .none
  movzx r12d, word [r14 + 8]      ; length in bytes
  rol r12w, 8
  movzx eax, word [r14 + 10]
  rol ax, 8
  add rax, [N_STR]
  lea rcx, [rax + r12]
  mov edx, [N_SIZE]
  cmp rcx, rdx
  ja .none
  add rax, [N_TABLE]
  mov r13, rax                    ; UTF-16BE
  xor r15d, r15d                  ; written
.char:
  cmp r12d, 2
  jb .end
  movzx edi, word [r13]
  rol di, 8
  add r13, 2
  sub r12d, 2
  lea eax, [rdi - 0xD800]
  cmp eax, 0x800
  jb .char                        ; names beyond the basic plane: skip
  test edi, edi
  jz .char
  lea rax, [r15 + 5]
  cmp rax, [N_CAP]
  ja .end
  mov rsi, [N_OUT]
  add rsi, r15
  call utf8_encode
  add r15, rax
  jmp .char
.end:
  mov rax, [N_OUT]
  mov byte [rax + r15], 0
  mov rax, r15
  EPILOG
.none:
  xor eax, eax
  EPILOG
ENDPROC font_name

; font_rights(rdi=font) -> eax=1 if the font may be embedded (and subset) in a
; document, edx=style: bit 0 bold, bit 1 italic
PROC font_rights
  mov esi, TAG('O','S','/','2')
  call find_table
  test rax, rax
  jz .unknown
  cmp edx, 64
  jb .unknown
  movzx ecx, word [rax + 62]      ; fsSelection
  rol cx, 8
  xor edx, edx
  test ecx, 32
  jz .not_bold
  or edx, 1
.not_bold:
  test ecx, 1
  jz .not_italic
  or edx, 2
.not_italic:
  movzx ecx, word [rax + 8]       ; fsType
  rol cx, 8
  xor eax, eax
  test ecx, 0x0300                ; no subsetting, or bitmaps only
  jnz .done
  mov ebx, ecx
  and ebx, 0x000E                 ; restricted alone forbids it
  cmp ebx, 0x0002
  je .done
  mov eax, 1
.done:
  EPILOG
.unknown:
  xor eax, eax
  xor edx, edx
  EPILOG
ENDPROC font_rights
