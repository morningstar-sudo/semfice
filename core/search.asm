; Case-insensitive search in UTF-8 text. Folding covers ASCII, Latin-1,
; Latin Extended-A, Ơ/Ư and Latin Extended Additional (all of Vietnamese).
%include "inc/abi.inc"
extern utf8_next

section .text

; fold(eax=code point) -> eax=lower case ; clobbers ecx
LEAF fold
  mov ecx, eax
  sub ecx, 'A'
  cmp ecx, 25
  jbe .add32
  cmp eax, 0xC0
  jb .done
  cmp eax, 0xDE
  ja .extended
  cmp eax, 0xD7                   ; multiplication sign
  je .done
.add32:
  add eax, 32
  ret
.extended:
  cmp eax, 0x100
  jb .done
  cmp eax, 0x137
  jbe .even
  cmp eax, 0x139
  jb .done
  cmp eax, 0x148
  jbe .odd
  cmp eax, 0x14A
  jb .done
  cmp eax, 0x177
  jbe .even
  cmp eax, 0x178
  jne .not_y
  mov eax, 0xFF
  ret
.not_y:
  cmp eax, 0x179
  jb .done
  cmp eax, 0x17E
  jbe .odd
  cmp eax, 0x1A0
  je .even
  cmp eax, 0x1AF
  je .odd
  cmp eax, 0x1E00
  jb .done
  cmp eax, 0x1E95
  jbe .even
  cmp eax, 0x1EA0
  jb .done
  cmp eax, 0x1EFF
  ja .done
.even:                            ; upper case on even code points
  or eax, 1
  ret
.odd:                             ; upper case on odd code points
  test eax, 1
  jz .done
  inc eax
.done:
  ret

; match_at(rdi=position, rsi=end of text, rdx=needle, rcx=needle end)
;   -> rax=end of the match in the text, or 0
PROC match_at, 16
  mov r12, rdi
  mov r13, rsi
  mov r14, rdx
  mov r15, rcx
.next:
  cmp r14, r15
  jae .matched
  cmp r12, r13
  jae .no
  mov rdi, r14
  mov rsi, r15
  call utf8_next
  add r14, rdx
  call fold
  mov ebx, eax
  mov rdi, r12
  mov rsi, r13
  call utf8_next
  add r12, rdx
  call fold
  cmp eax, ebx
  je .next
.no:
  xor eax, eax
  EPILOG
.matched:
  mov rax, r12
  EPILOG
ENDPROC match_at

; text_find(rdi=text, rsi=length, rdx=needle, rcx=needle length, r8=start)
;   -> rax=offset of the first match at or after start (-1 none),
;      rdx=offset just after it
PROC text_find, 48
  mov [LOC], rdi                  ; base
  lea rax, [rdi + rsi]
  mov [LOC + 8], rax              ; end
  mov [LOC + 16], rdx             ; needle
  lea rax, [rdx + rcx]
  mov [LOC + 24], rax
  test rcx, rcx
  jz .none
  lea rbx, [rdi + r8]
.try:
  cmp rbx, [LOC + 8]
  jae .none
  mov al, [rbx]
  and al, 0xC0
  cmp al, 0x80                    ; only start at character boundaries
  je .skip
  mov rdi, rbx
  mov rsi, [LOC + 8]
  mov rdx, [LOC + 16]
  mov rcx, [LOC + 24]
  call match_at
  test rax, rax
  jnz .found
.skip:
  inc rbx
  jmp .try
.found:
  mov rdx, rax
  sub rdx, [LOC]
  mov rax, rbx
  sub rax, [LOC]
  EPILOG
.none:
  mov rax, -1
  mov rdx, -1
  EPILOG
ENDPROC text_find

; text_find_pos(...) same arguments -> rax=match offset only (for tests)
PROC text_find_pos
  call text_find
  EPILOG
ENDPROC text_find_pos

; fold_cp(edi=code point) -> eax
LEAF fold_cp
  mov eax, edi
  jmp fold

EXPORT of_text_find, text_find_pos
EXPORT of_fold, fold_cp
