; Line breaking opportunities (UAX #14, Unicode 16.0). The property table is
; assets/unicode/linebreak.bin; without it only spaces break.
%include "inc/abi.inc"
%include "inc/linebreak.inc"
extern utf8_next
extern heap_alloc
extern heap_free

%define STAGE1  8
%define BLOCKS  (8 + 0x1100 * 2)

; unit: a character with its combining marks (rule LB9), 8 bytes
%define U_CLASS 0
%define U_FLAGS 1
%define U_START 4

%define F_EA      1               ; East Asian full, wide or half width
%define F_PI      2
%define F_PF      4
%define F_PICT    8               ; unassigned Extended_Pictographic
%define F_ZWJ     16              ; ends with a zero width joiner (LB8a)
%define F_DOTTED  32              ; U+25CC
%define F_HYPHEN  64              ; U+2010

section .bss
table: resq 1

section .text

; linebreak_set_table(rdi=data or 0, rsi=length) -> eax=1 if usable
LEAF linebreak_set_table
  mov qword [table], 0
  test rdi, rdi
  jz .no
  cmp rsi, BLOCKS + 512
  jb .no
  cmp dword [rdi], "SFL1"
  jne .no
  mov eax, [rdi + 4]
  test eax, eax
  jz .no
  cmp eax, 0x1100
  ja .no
  mov ecx, eax
  shl rcx, 9
  add rcx, BLOCKS
  cmp rcx, rsi
  ja .no
  xor ecx, ecx
.check:
  movzx edx, word [rdi + STAGE1 + rcx * 2]
  cmp edx, eax
  jae .no
  inc ecx
  cmp ecx, 0x1100
  jb .check
  mov [table], rdi
  mov eax, 1
  ret
.no:
  xor eax, eax
  ret

; lb_property(eax=code point or -1) -> eax ; clobbers rcx, rdx
LEAF lb_property
  cmp eax, 0x10FFFF
  ja .other
  mov rdx, [table]
  mov ecx, eax
  shr ecx, 8
  movzx ecx, word [rdx + STAGE1 + rcx * 2]
  shl ecx, 8
  and eax, 0xFF
  add eax, ecx
  movzx eax, word [rdx + BLOCKS + rax * 2]
  ret
.other:
  xor eax, eax                    ; AL
  ret

; make_units(rdi=text, rsi=length, rdx=units) -> rax=count
PROC make_units, 16
  mov r12, rdi                    ; base
  mov r13, rdi                    ; cursor
  lea r14, [rdi + rsi]            ; end
  mov r15, rdx                    ; units
  xor ebx, ebx                    ; count
.next:
  cmp r13, r14
  jae .done
  mov rdi, r13
  mov rsi, r14
  call utf8_next
  mov [LOC], eax                  ; code point
  mov [LOC + 4], edx              ; bytes
  call lb_property
  mov ecx, eax
  and ecx, 63                     ; class
  shr eax, 6                      ; EA, PI, PF, PICT
  cmp ecx, LB_CM
  je .combining
  cmp ecx, LB_ZWJ
  jne .base
.combining:                       ; LB9: joins what comes before it
  test rbx, rbx
  jz .lone
  mov dl, [r15 + rbx * 8 - 8 + U_CLASS]
  cmp dl, LB_BK
  je .lone
  cmp dl, LB_CR
  je .lone
  cmp dl, LB_LF
  je .lone
  cmp dl, LB_NL
  je .lone
  cmp dl, LB_SP
  je .lone
  cmp dl, LB_ZW
  je .lone
  and byte [r15 + rbx * 8 - 8 + U_FLAGS], ~F_ZWJ
  cmp ecx, LB_ZWJ
  jne .advance
  or byte [r15 + rbx * 8 - 8 + U_FLAGS], F_ZWJ
  jmp .advance
.lone:                            ; LB10: becomes a plain letter
  xor eax, eax
  cmp ecx, LB_ZWJ
  jne .lone_class
  mov eax, F_ZWJ
.lone_class:
  mov ecx, LB_AL
.base:
  cmp dword [LOC], 0x25CC
  jne .not_dotted
  or eax, F_DOTTED
.not_dotted:
  cmp dword [LOC], 0x2010
  jne .store
  or eax, F_HYPHEN
.store:
  mov [r15 + rbx * 8 + U_CLASS], cl
  mov [r15 + rbx * 8 + U_FLAGS], al
  mov rax, r13
  sub rax, r12
  mov [r15 + rbx * 8 + U_START], eax
  inc rbx
.advance:
  mov eax, [LOC + 4]
  add r13, rax
  jmp .next
.done:
  mov rax, rbx
  EPILOG
ENDPROC make_units

; ---- rule evaluation. In `decide`:
;  r12 = units, r13 = count, r14 = i (the unit after the boundary)
;  eax = class of unit i-1 (A), ebx = class of unit i (B)
;  ecx = flags of A, edx = flags of B

%macro ANY 3-*                    ; register, target, classes...
  %xdefine %%reg %1
  %xdefine %%target %2
  %rotate 2
  %rep %0 - 2
    cmp %%reg, LB_%1
    je %%target
    %rotate 1
  %endrep
%endmacro

; class_at(rsi=index) -> r8d (-1 outside the text)
%macro CLASS_AT 1                 ; index register
  mov r8d, -1
  cmp %1, r13
  jae %%done                      ; also catches negative indexes
  movzx r8d, byte [r12 + %1 * 8 + U_CLASS]
%%done:
%endmacro

; decide() -> eax: 0 no break, 1 may break, 2 must break
PROC decide, 16
  movzx eax, byte [r12 + r14 * 8 - 8 + U_CLASS]
  movzx ecx, byte [r12 + r14 * 8 - 8 + U_FLAGS]
  movzx ebx, byte [r12 + r14 * 8 + U_CLASS]
  movzx edx, byte [r12 + r14 * 8 + U_FLAGS]

  ANY eax, .must, BK                              ; LB4
  cmp eax, LB_CR                                  ; LB5
  jne .lb5
  cmp ebx, LB_LF
  je .no
  jmp .must
.lb5:
  ANY eax, .must, LF, NL
  ANY ebx, .no, BK, CR, LF, NL                    ; LB6
  ANY ebx, .no, SP, ZW                            ; LB7

  ; r9 = last unit before i that is not a space, r10d its class
  mov r9, r14
.skip_spaces:
  dec r9
  js .no_base
  cmp byte [r12 + r9 * 8 + U_CLASS], LB_SP
  je .skip_spaces
  movzx r10d, byte [r12 + r9 * 8 + U_CLASS]
  jmp .have_base
.no_base:
  mov r10d, -1
.have_base:
  cmp r10d, LB_ZW                                 ; LB8
  je .yes
  test ecx, F_ZWJ                                 ; LB8a
  jnz .no
  cmp ebx, LB_WJ                                  ; LB11
  je .no
  cmp eax, LB_WJ
  je .no
  cmp eax, LB_GL                                  ; LB12
  je .no
  cmp ebx, LB_GL                                  ; LB12a
  jne .lb13
  ANY eax, .lb13, SP, BA, HY
  jmp .no
.lb13:
  ANY ebx, .no, CL, CP, EX, SY                    ; LB13
  cmp r10d, LB_OP                                 ; LB14
  je .no

  ; LB15a: an opening quote after a start, space or bracket holds on
  cmp r10d, LB_QU
  jne .lb15b
  test byte [r12 + r9 * 8 + U_FLAGS], F_PI
  jz .lb15b
  lea rsi, [r9 - 1]
  test r9, r9
  jz .no
  CLASS_AT rsi
  ANY r8d, .no, BK, CR, LF, NL, OP, QU, GL, SP, ZW
.lb15b:
  cmp ebx, LB_QU
  jne .lb15c
  test edx, F_PF
  jz .lb15c
  lea rsi, [r14 + 1]
  cmp rsi, r13
  jae .no                                         ; end of text
  CLASS_AT rsi
  ANY r8d, .no, SP, GL, WJ, CL, QU, CP, EX, IS, SY, BK, CR, LF, NL, ZW
.lb15c:
  cmp eax, LB_SP
  jne .lb15d
  cmp ebx, LB_IS
  jne .lb15d
  lea rsi, [r14 + 1]
  CLASS_AT rsi
  cmp r8d, LB_NU
  je .yes
.lb15d:
  cmp ebx, LB_IS
  je .no
  cmp ebx, LB_NS                                  ; LB16
  jne .lb17
  ANY r10d, .no, CL, CP
.lb17:
  cmp ebx, LB_B2
  jne .lb18
  cmp r10d, LB_B2
  je .no
.lb18:
  cmp eax, LB_SP
  je .yes

  ; LB19, LB19a: quotation marks
  cmp ebx, LB_QU
  jne .lb19_after
  test edx, F_PI
  jz .no
  test ecx, F_EA
  jz .no
  lea rsi, [r14 + 1]
  cmp rsi, r13
  jae .no
  test byte [r12 + rsi * 8 + U_FLAGS], F_EA
  jz .no
.lb19_after:
  cmp eax, LB_QU
  jne .lb20
  test ecx, F_PF
  jz .no
  test edx, F_EA
  jz .no
  cmp r14, 1
  je .no                                          ; start of text
  test byte [r12 + r14 * 8 - 16 + U_FLAGS], F_EA
  jz .no
.lb20:
  cmp ebx, LB_CB
  je .yes
  cmp eax, LB_CB
  je .yes

  ; LB20a: no break after a word-initial hyphen
  cmp ebx, LB_AL
  jne .lb21
  cmp eax, LB_HY
  je .initial
  test ecx, F_HYPHEN
  jz .lb21
.initial:
  cmp r14, 1
  je .no
  movzx r8d, byte [r12 + r14 * 8 - 16 + U_CLASS]
  ANY r8d, .no, BK, CR, LF, NL, SP, ZW, CB, GL
.lb21:
  ANY ebx, .no, BA, HY, NS
  cmp eax, LB_BB
  je .no
  ; LB21a: HL (HY | BA outside East Asia) × not HL
  cmp r14, 2
  jb .lb21b
  cmp byte [r12 + r14 * 8 - 16 + U_CLASS], LB_HL
  jne .lb21b
  cmp ebx, LB_HL
  je .lb21b
  cmp eax, LB_HY
  je .no
  cmp eax, LB_BA
  jne .lb21b
  test ecx, F_EA
  jz .no
.lb21b:
  cmp eax, LB_SY
  jne .lb22
  cmp ebx, LB_HL
  je .no
.lb22:
  cmp ebx, LB_IN
  je .no
  cmp ebx, LB_NU                                  ; LB23
  jne .lb23b
  ANY eax, .no, AL, HL
.lb23b:
  cmp eax, LB_NU
  jne .lb23a
  ANY ebx, .no, AL, HL
.lb23a:
  cmp eax, LB_PR
  jne .lb23a2
  ANY ebx, .no, ID, EB, EM
.lb23a2:
  cmp ebx, LB_PO
  jne .lb24
  ANY eax, .no, ID, EB, EM
.lb24:
  ANY eax, .prefix, PR, PO
  jmp .lb24b
.prefix:
  ANY ebx, .no, AL, HL
.lb24b:
  ANY ebx, .postfix, PR, PO
  jmp .lb25
.postfix:
  ANY eax, .no, AL, HL
.lb25:
  ; NU (SY | IS)* (CL | CP)? × (PO | PR), and NU (SY | IS)* × NU
  ANY ebx, .number_tail, PO, PR, NU
  jmp .lb25b
.number_tail:
  lea r9, [r14 - 1]
  cmp ebx, LB_NU
  je .back_over
  ANY eax, .closer, CL, CP
  jmp .back_over
.closer:
  dec r9
.back_over:
  test r9, r9
  js .lb25b
  movzx r8d, byte [r12 + r9 * 8 + U_CLASS]
  cmp r8d, LB_NU
  je .no
  ANY r8d, .more, SY, IS
  jmp .lb25b
.more:
  dec r9
  jmp .back_over
.lb25b:
  ; (PO | PR) × OP (IS)? NU
  cmp ebx, LB_OP
  jne .lb25c
  ANY eax, .open_number, PO, PR
  jmp .lb25c
.open_number:
  lea rsi, [r14 + 1]
  CLASS_AT rsi
  cmp r8d, LB_NU
  je .no
  cmp r8d, LB_IS
  jne .lb25c
  inc rsi
  CLASS_AT rsi
  cmp r8d, LB_NU
  je .no
.lb25c:
  cmp ebx, LB_NU
  jne .lb26
  ANY eax, .no, PO, PR, HY, IS
.lb26:
  cmp eax, LB_JL
  jne .lb26b
  ANY ebx, .no, JL, JV, H2, H3
.lb26b:
  ANY eax, .jv, JV, H2
  jmp .lb26c
.jv:
  ANY ebx, .no, JV, JT
.lb26c:
  ANY eax, .jt, JT, H3
  jmp .lb27
.jt:
  cmp ebx, LB_JT
  je .no
.lb27:
  cmp ebx, LB_PO
  jne .lb27b
  ANY eax, .no, JL, JV, JT, H2, H3
.lb27b:
  cmp eax, LB_PR
  jne .lb28
  ANY ebx, .no, JL, JV, JT, H2, H3
.lb28:
  ANY eax, .letter, AL, HL
  jmp .lb28a
.letter:
  ANY ebx, .no, AL, HL
.lb28a:
  ; Brahmic syllables. "base" = AK, AS or the dotted circle
  cmp eax, LB_AP
  jne .lb28a2
  ANY ebx, .no, AK, AS
  test edx, F_DOTTED
  jnz .no
.lb28a2:
  ANY ebx, .virama, VF, VI
  jmp .lb28a3
.virama:
  ANY eax, .no, AK, AS
  test ecx, F_DOTTED
  jnz .no
.lb28a3:
  cmp eax, LB_VI
  jne .lb28a4
  cmp r14, 2
  jb .lb28a4
  cmp ebx, LB_AK
  je .after_virama
  test edx, F_DOTTED
  jz .lb28a4
.after_virama:
  movzx r8d, byte [r12 + r14 * 8 - 16 + U_CLASS]
  ANY r8d, .no, AK, AS
  test byte [r12 + r14 * 8 - 16 + U_FLAGS], F_DOTTED
  jnz .no
.lb28a4:
  ANY eax, .pre, AK, AS
  test ecx, F_DOTTED
  jz .lb29
.pre:
  ANY ebx, .pre2, AK, AS
  test edx, F_DOTTED
  jz .lb29
.pre2:
  lea rsi, [r14 + 1]
  CLASS_AT rsi
  cmp r8d, LB_VF
  je .no
.lb29:
  cmp eax, LB_IS
  jne .lb30
  ANY ebx, .no, AL, HL
.lb30:
  cmp ebx, LB_OP
  jne .lb30b
  test edx, F_EA
  jnz .lb30b
  ANY eax, .no, AL, HL, NU
.lb30b:
  cmp eax, LB_CP
  jne .lb30a
  test ecx, F_EA
  jnz .lb30a
  ANY ebx, .no, AL, HL, NU
.lb30a:                           ; regional indicators pair up
  cmp eax, LB_RI
  jne .lb30c
  cmp ebx, LB_RI
  jne .lb30c
  xor r8d, r8d
  mov r9, r14
.count:
  dec r9
  js .counted
  cmp byte [r12 + r9 * 8 + U_CLASS], LB_RI
  jne .counted
  inc r8d
  jmp .count
.counted:
  test r8d, 1
  jnz .no
.lb30c:
  cmp ebx, LB_EM                                  ; LB30b
  jne .yes
  cmp eax, LB_EB
  je .no
  test ecx, F_PICT
  jnz .no
.yes:                                             ; LB31
  mov eax, 1
  EPILOG
.no:
  xor eax, eax
  EPILOG
.must:
  mov eax, 2
  EPILOG
ENDPROC decide

; linebreak(rdi=text, rsi=length, rdx=out[length + 1]) -> eax=1
; out[p] = 0 no break before byte p, 1 allowed, 2 required (out[0] is 0 and
; out[length] is 1).
PROC linebreak, 32
  mov [LOC], rdi
  mov [LOC + 8], rsi
  mov [LOC + 16], rdx
  mov rdi, rdx
  mov rcx, rsi
  inc rcx
  xor eax, eax
  rep stosb
  mov rax, [LOC + 8]
  test rax, rax
  jz .end
  cmp qword [table], 0
  je .spaces
  lea rdi, [rax * 8 + 8]
  call heap_alloc
  test rax, rax
  jz .spaces
  mov r12, rax                    ; units
  mov rdi, [LOC]
  mov rsi, [LOC + 8]
  mov rdx, rax
  call make_units
  mov r13, rax                    ; count
  mov r14d, 1
.boundary:
  cmp r14, r13
  jae .free
  call decide
  mov ecx, [r12 + r14 * 8 + U_START]
  mov rdx, [LOC + 16]
  mov [rdx + rcx], al
  inc r14
  jmp .boundary
.free:
  mov rdi, r12
  call heap_free
.end:
  mov rax, [LOC + 8]
  mov rdx, [LOC + 16]
  mov byte [rdx + rax], 1
  mov eax, 1
  EPILOG
.spaces:                          ; no table: after spaces and line ends
  mov rsi, [LOC]
  mov rdx, [LOC + 16]
  mov ecx, 1
.scan:
  cmp rcx, [LOC + 8]
  jae .end
  mov al, [rsi + rcx - 1]
  cmp al, ' '
  jne .not_space
  cmp byte [rsi + rcx], ' '
  je .not_space
  mov byte [rdx + rcx], 1
.not_space:
  cmp al, 10
  jne .step
  mov byte [rdx + rcx], 2
.step:
  inc rcx
  jmp .scan
ENDPROC linebreak

EXPORT of_linebreak_set_table, linebreak_set_table
EXPORT of_linebreak, linebreak
