; Case-insensitive search in UTF-8 text. Folding covers ASCII, Latin-1,
; Latin Extended-A, Ơ/Ư and Latin Extended Additional (all of Vietnamese).
%include "inc/abi.inc"
extern utf8_next
extern decomposition_of

section .bss
accents_ignored: resd 1           ; "tieng" also finds "Tiếng"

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

; search_ignore_accents(edi=0 or 1)
LEAF search_ignore_accents
  mov [accents_ignored], edi
  ret

; search_key(eax=code point) -> eax: what two characters are compared by
PROC search_key
  mov ebx, eax
  cmp dword [accents_ignored], 0
  je .fold
.base:                            ; the first part of a decomposition
  mov edi, ebx
  call decomposition_of
  test rax, rax
  jz .letter
  mov ebx, [rax + 4]
  jmp .base
.letter:
  cmp ebx, 0x111                  ; d with stroke does not decompose
  je .d
  cmp ebx, 0x110
  jne .fold
.d:
  mov ebx, 'd'
.fold:
  mov eax, ebx
  call fold
  EPILOG
ENDPROC search_key

; skip_marks(rdi=position, rsi=end) -> rax: past combining marks (U+0300..036F)
; left standing, when accents are ignored
PROC skip_marks
  mov rbx, rdi
  mov r12, rsi
  cmp dword [accents_ignored], 0
  je .done
.next:
  cmp rbx, r12
  jae .done
  mov rdi, rbx
  mov rsi, r12
  call utf8_next
  sub eax, 0x300
  cmp eax, 0x70
  jae .done
  add rbx, rdx
  jmp .next
.done:
  mov rax, rbx
  EPILOG
ENDPROC skip_marks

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
  call search_key
  mov ebx, eax
  mov rdi, r12
  mov rsi, r13
  call utf8_next
  add r12, rdx
  call search_key
  cmp eax, ebx
  jne .no
  mov rdi, r12
  mov rsi, r13
  call skip_marks
  mov r12, rax
  jmp .next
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
EXPORT of_search_ignore_accents, search_ignore_accents
EXPORT of_fold, fold_cp
