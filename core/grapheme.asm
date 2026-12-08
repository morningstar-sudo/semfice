; Extended grapheme clusters (UAX #29), the unit of cursor movement and
; deletion. The property table is assets/unicode/grapheme.bin; without it
; every code point counts as one cluster.
%include "inc/abi.inc"
extern utf8_next

%define STAGE1     8
%define BLOCKS     (8 + 0x1100 * 2)

%define G_OTHER   0
%define G_CR      1
%define G_LF      2
%define G_CONTROL 3
%define G_EXTEND  4
%define G_ZWJ     5
%define G_RI      6
%define G_PREPEND 7
%define G_SPACING 8
%define G_L       9
%define G_V       10
%define G_T       11
%define G_LV      12
%define G_LVT     13
%define P_PICT    0x10
%define INCB_CONSONANT 1
%define INCB_LINKER    2
%define INCB_EXTEND    3

section .bss
table: resq 1

section .text

; grapheme_set_table(rdi=data or 0, rsi=length) -> eax=1 if usable
LEAF grapheme_set_table
  mov qword [table], 0
  test rdi, rdi
  jz .no
  cmp rsi, BLOCKS + 256
  jb .no
  cmp dword [rdi], "SFU1"
  jne .no
  mov eax, [rdi + 4]              ; number of blocks
  test eax, eax
  jz .no
  cmp eax, 0x1100
  ja .no
  mov ecx, eax
  shl rcx, 8
  add rcx, BLOCKS
  cmp rcx, rsi
  ja .no
  xor ecx, ecx                    ; every index must name a block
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

; property(eax=codepoint or -1) -> eax=property byte; clobbers rcx, rdx
LEAF property
  cmp eax, 0x10FFFF
  ja .other
  mov rdx, [table]
  mov ecx, eax
  shr ecx, 8
  movzx ecx, word [rdx + STAGE1 + rcx * 2]
  shl ecx, 8
  and eax, 0xFF
  add eax, ecx
  movzx eax, byte [rdx + BLOCKS + rax]
  ret
.other:
  xor eax, eax
  ret

; grapheme_next(rdi=text, rsi=length, rdx=pos) -> rax=end of the cluster that
; starts at pos (pos must be a boundary)
PROC grapheme_next, 32
  %define PREV    LOC             ; class of the previous code point
  %define PICT    LOC + 4         ; 1: ExtPict Extend*, 2: ... ZWJ
  %define RI      LOC + 8         ; regional indicators seen in a row
  %define INDIC   LOC + 12        ; 1: consonant..., 2: ... with a linker
  lea r13, [rdi + rsi]            ; end
  mov r12, rdi                    ; base
  lea r14, [rdi + rdx]            ; cursor
  cmp r14, r13
  jae .at_end
  mov rdi, r14
  mov rsi, r13
  call utf8_next
  add r14, rdx
  cmp qword [table], 0
  je .done
  call property
  mov ebx, eax
  xor eax, eax
  mov [PICT], eax
  mov [RI], eax
  mov [INDIC], eax
  jmp .absorb

.next:
  cmp r14, r13
  jae .done
  mov rdi, r14
  mov rsi, r13
  call utf8_next
  mov r15, rdx                    ; bytes of the candidate
  call property
  mov ebx, eax
  and eax, 15                     ; class of the candidate
  mov ecx, [PREV]

  cmp ecx, G_CR                   ; GB3
  jne .gb4
  cmp eax, G_LF
  je .join
.gb4:
  cmp ecx, G_CR
  je .done
  cmp ecx, G_LF
  je .done
  cmp ecx, G_CONTROL
  je .done
  cmp eax, G_CR                   ; GB5
  je .done
  cmp eax, G_LF
  je .done
  cmp eax, G_CONTROL
  je .done
  cmp ecx, G_L                    ; GB6
  jne .gb7
  cmp eax, G_L
  je .join
  cmp eax, G_V
  je .join
  cmp eax, G_LV
  je .join
  cmp eax, G_LVT
  je .join
.gb7:
  cmp ecx, G_LV
  je .gb7b
  cmp ecx, G_V
  jne .gb8
.gb7b:
  cmp eax, G_V
  je .join
  cmp eax, G_T
  je .join
.gb8:
  cmp ecx, G_LVT
  je .gb8b
  cmp ecx, G_T
  jne .gb9
.gb8b:
  cmp eax, G_T
  je .join
.gb9:
  cmp eax, G_EXTEND
  je .join
  cmp eax, G_ZWJ
  je .join
  cmp eax, G_SPACING              ; GB9a
  je .join
  cmp ecx, G_PREPEND              ; GB9b
  je .join
  cmp dword [INDIC], 2            ; GB9c
  jne .gb11
  mov edx, ebx
  shr edx, 5
  cmp edx, INCB_CONSONANT
  je .join
.gb11:
  cmp dword [PICT], 2
  jne .gb12
  test ebx, P_PICT
  jnz .join
.gb12:
  cmp eax, G_RI
  jne .done
  cmp ecx, G_RI
  jne .done
  test dword [RI], 1              ; join only the second of a pair
  jz .done
.join:
  add r14, r15

.absorb:                          ; ebx = property of the code point joined
  mov eax, ebx
  and eax, 15
  mov [PREV], eax
  cmp eax, G_RI
  jne .not_ri
  inc dword [RI]
  jmp .pict
.not_ri:
  mov dword [RI], 0
.pict:
  test ebx, P_PICT
  jz .not_pict
  mov dword [PICT], 1
  jmp .indic
.not_pict:
  cmp dword [PICT], 1
  jne .pict_reset
  cmp eax, G_EXTEND
  je .indic
  cmp eax, G_ZWJ
  jne .pict_reset
  mov dword [PICT], 2
  jmp .indic
.pict_reset:
  mov dword [PICT], 0
.indic:
  mov eax, ebx
  shr eax, 5
  cmp eax, INCB_CONSONANT
  jne .not_consonant
  mov dword [INDIC], 1
  jmp .next
.not_consonant:
  cmp dword [INDIC], 0
  je .next
  cmp eax, INCB_LINKER
  jne .not_linker
  mov dword [INDIC], 2
  jmp .next
.not_linker:
  cmp eax, INCB_EXTEND
  je .next
  mov dword [INDIC], 0
  jmp .next

.at_end:
  mov rax, r13
  sub rax, r12
  EPILOG
.done:
  mov rax, r14
  sub rax, r12
  EPILOG
ENDPROC grapheme_next

; grapheme_prev(rdi=text, rsi=length, rdx=pos) -> rax=last boundary before pos
PROC grapheme_prev
  mov r12, rdi
  mov r13, rsi
  mov r14, rdx
  xor ebx, ebx
  test r14, r14
  jz .done
  lea rbx, [r14 - 1]              ; a line feed always ends a cluster, so
.line:                            ; scanning can start after the previous one
  test rbx, rbx
  jz .scan
  cmp byte [r12 + rbx - 1], 10
  je .scan
  dec rbx
  jmp .line
.scan:
  mov rdi, r12
  mov rsi, r13
  mov rdx, rbx
  call grapheme_next
  cmp rax, r14
  jae .done
  mov rbx, rax
  jmp .scan
.done:
  mov rax, rbx
  EPILOG
ENDPROC grapheme_prev

EXPORT of_grapheme_set_table, grapheme_set_table
EXPORT of_grapheme_next, grapheme_next
EXPORT of_grapheme_prev, grapheme_prev
