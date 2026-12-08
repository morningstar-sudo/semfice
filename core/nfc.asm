; Unicode normalisation form C: decompose, put combining marks in canonical
; order, compose. Tables: assets/unicode/nfc.bin (build/gen_nfc.py). Without a
; table text is left as it is.
%include "inc/abi.inc"
extern heap_alloc
extern heap_free
extern utf8_next
extern utf8_encode

%define S_BASE 0xAC00             ; Hangul syllables
%define L_BASE 0x1100
%define V_BASE 0x1161
%define T_BASE 0x11A7
%define L_N 19
%define V_N 21
%define T_N 28
%define S_N (L_N * V_N * T_N)

section .bss
alignb 8
ccc_at:     resq 1
ccc_n:      resq 1
decomp_at:  resq 1
decomp_n:   resq 1
comp_at:    resq 1
comp_n:     resq 1

section .text

; nfc_set_table(rdi=file or 0, rsi=length) -> eax=1 if usable
LEAF nfc_set_table
  mov qword [ccc_at], 0
  xor eax, eax
  test rdi, rdi
  jz .done
  cmp rsi, 16
  jb .done
  cmp dword [rdi], "SFN1"
  jne .done
  mov ecx, [rdi + 4]              ; classes
  mov edx, [rdi + 8]              ; decompositions
  mov r8d, [rdi + 12]             ; compositions
  lea r9, [rcx * 8 + 16]
  lea r10, [rdx + rdx * 2]
  lea r9, [r9 + r10 * 4]
  lea r10, [r8 + r8 * 2]
  lea r9, [r9 + r10 * 4]
  cmp r9, rsi
  jne .done
  mov [ccc_n], rcx
  mov [decomp_n], rdx
  mov [comp_n], r8
  lea rax, [rdi + 16]
  mov [ccc_at], rax
  lea rax, [rax + rcx * 8]
  mov [decomp_at], rax
  lea r10, [rdx + rdx * 2]
  lea rax, [rax + r10 * 4]
  mov [comp_at], rax
  mov eax, 1
.done:
  ret

; class_of(edi=code point) -> eax=canonical combining class
LEAF class_of
  xor eax, eax
  cmp edi, 0x300
  jb .done
  mov rsi, [ccc_at]
  xor ecx, ecx                    ; low
  mov rdx, [ccc_n]                ; high
.search:
  cmp rcx, rdx
  jae .done
  lea r8, [rcx + rdx]
  shr r8, 1
  cmp [rsi + r8 * 8], edi
  je .found
  ja .lower
  lea rcx, [r8 + 1]
  jmp .search
.lower:
  mov rdx, r8
  jmp .search
.found:
  mov eax, [rsi + r8 * 8 + 4]
.done:
  ret

; decomposition_of(edi=code point) -> rax=record {cp, first, second} or 0
LEAF decomposition_of
  xor eax, eax
  cmp edi, 0xC0
  jb .done
  cmp qword [ccc_at], 0
  je .done                        ; no table
  mov rsi, [decomp_at]
  xor ecx, ecx
  mov rdx, [decomp_n]
.search:
  cmp rcx, rdx
  jae .done
  lea r8, [rcx + rdx]
  shr r8, 1
  lea r9, [r8 + r8 * 2]
  cmp [rsi + r9 * 4], edi
  je .found
  ja .lower
  lea rcx, [r8 + 1]
  jmp .search
.lower:
  mov rdx, r8
  jmp .search
.found:
  lea rax, [rsi + r9 * 4]
.done:
  ret

; compose(edi=first, esi=second) -> eax=composite or 0
LEAF compose
  mov eax, edi                    ; Hangul: L + V, then LV + T
  sub eax, L_BASE
  cmp eax, L_N
  jae .syllable
  mov ecx, esi
  sub ecx, V_BASE
  cmp ecx, V_N
  jae .table
  imul eax, eax, V_N
  add eax, ecx
  imul eax, eax, T_N
  add eax, S_BASE
  ret
.syllable:
  mov eax, edi
  sub eax, S_BASE
  cmp eax, S_N
  jae .table
  xor edx, edx
  mov ecx, T_N
  div ecx
  test edx, edx
  jnz .table
  mov eax, esi
  sub eax, T_BASE
  cmp eax, T_N
  jae .table
  test eax, eax
  jz .table
  add eax, edi
  ret
.table:
  mov r9d, edi                    ; key: first << 32 | second
  shl r9, 32
  mov eax, esi
  or r9, rax
  mov r8, [comp_at]
  xor ecx, ecx
  mov rdx, [comp_n]
.search:
  cmp rcx, rdx
  jae .none
  lea r10, [rcx + rdx]
  shr r10, 1
  lea r11, [r10 + r10 * 2]
  mov eax, [r8 + r11 * 4]
  shl rax, 32
  mov edi, [r8 + r11 * 4 + 4]
  or rax, rdi
  cmp rax, r9
  je .found
  ja .lower
  lea rcx, [r10 + 1]
  jmp .search
.lower:
  mov rdx, r10
  jmp .search
.found:
  mov eax, [r8 + r11 * 4 + 8]
  ret
.none:
  xor eax, eax
  ret

; push_decomposed(edi=code point, rsi=array, rdx=count) -> rax=new count
; The full canonical decomposition, depth first.
PROC push_decomposed
  mov r12d, edi
  mov r13, rsi
  mov r14, rdx
  mov eax, r12d
  sub eax, S_BASE
  cmp eax, S_N
  jae .listed
  xor edx, edx                    ; a Hangul syllable
  mov ecx, V_N * T_N
  div ecx
  add eax, L_BASE
  mov [r13 + r14 * 4], eax
  inc r14
  mov eax, edx
  xor edx, edx
  mov ecx, T_N
  div ecx
  add eax, V_BASE
  mov [r13 + r14 * 4], eax
  inc r14
  test edx, edx
  jz .done
  add edx, T_BASE
  mov [r13 + r14 * 4], edx
  inc r14
  jmp .done
.listed:
  mov edi, r12d
  call decomposition_of
  test rax, rax
  jz .itself
  mov r15, rax
  mov edi, [r15 + 4]
  mov rsi, r13
  mov rdx, r14
  call push_decomposed
  mov r14, rax
  mov edi, [r15 + 8]
  test edi, edi
  jz .done
  mov rsi, r13
  mov rdx, r14
  call push_decomposed
  mov r14, rax
  jmp .done
.itself:
  mov [r13 + r14 * 4], r12d
  inc r14
.done:
  mov rax, r14
  EPILOG
ENDPROC push_decomposed

; nfc_needed(rdi=text, rsi=length) -> eax=0 when nothing can change: every
; character is below U+0300 (lead byte under 0xCC)
LEAF nfc_needed
  xor eax, eax
  cmp qword [ccc_at], 0
  je .done
  xor ecx, ecx
.next:
  cmp rcx, rsi
  jae .done
  cmp byte [rdi + rcx], 0xCC
  jae .yes
  inc rcx
  jmp .next
.yes:
  mov eax, 1
.done:
  ret

; nfc_normalize(rdi=valid UTF-8, rsi=length) -> rax=a new buffer on the heap,
; or 0 when the text is already normal (or there is no memory); rdx=its length
PROC nfc_normalize, 64
  %define N_TEXT  LOC
  %define N_LEN   LOC + 8
  %define N_CPS   LOC + 16
  %define N_COUNT LOC + 24
  %define N_OUT   LOC + 32
  mov [N_TEXT], rdi
  mov [N_LEN], rsi
  call nfc_needed
  test eax, eax
  jz .same
  cmp qword [N_LEN], 0x8000000    ; 128 MB
  ja .same
  mov rdi, [N_LEN]                ; at most 4 code points per input byte
  shl rdi, 4
  add rdi, 64
  call heap_alloc
  test rax, rax
  jz .same
  mov [N_CPS], rax
  mov r12, [N_TEXT]
  mov r13, r12
  add r13, [N_LEN]
  mov qword [N_COUNT], 0
.decode:
  cmp r12, r13
  jae .order
  mov rdi, r12
  mov rsi, r13
  call utf8_next
  test rdx, rdx
  jz .drop
  add r12, rdx
  mov edi, eax
  mov rsi, [N_CPS]
  mov rdx, [N_COUNT]
  call push_decomposed
  mov [N_COUNT], rax
  jmp .decode
.order:                           ; stable: move marks left past higher classes
  mov r12d, 1
.sort:
  cmp r12, [N_COUNT]
  jae .sorted
  mov rax, [N_CPS]
  mov r15d, [rax + r12 * 4]
  mov edi, r15d
  call class_of
  test eax, eax
  jz .next_sort
  mov r14d, eax                   ; its class
  mov r13, r12
.shift:
  test r13, r13
  jz .insert
  mov rax, [N_CPS]
  mov edi, [rax + r13 * 4 - 4]
  call class_of
  cmp eax, r14d
  jbe .insert
  mov rax, [N_CPS]
  mov ecx, [rax + r13 * 4 - 4]
  mov [rax + r13 * 4], ecx
  dec r13
  jmp .shift
.insert:
  mov rax, [N_CPS]
  mov [rax + r13 * 4], r15d
.next_sort:
  inc r12
  jmp .sort
.sorted:
  ; compose in place: r12 = read, r13 = written, r14 = last starter (or -1),
  ; r15d = class of the character written last
  xor r12d, r12d
  xor r13d, r13d
  mov r14, -1
  xor r15d, r15d
.compose:
  cmp r12, [N_COUNT]
  jae .encode
  mov rax, [N_CPS]
  mov ebx, [rax + r12 * 4]
  inc r12
  mov edi, ebx
  call class_of
  mov [LOC + 40], eax             ; class of this one
  cmp r14, -1
  je .keep
  ; blocked unless next to the starter or every mark between has a lower class
  lea rcx, [r14 + 1]
  cmp rcx, r13
  je .try
  cmp r15d, [LOC + 40]
  jae .keep
.try:
  mov rax, [N_CPS]
  mov edi, [rax + r14 * 4]
  mov esi, ebx
  call compose
  test eax, eax
  jz .keep
  mov rcx, [N_CPS]
  mov [rcx + r14 * 4], eax
  jmp .compose
.keep:
  mov rax, [N_CPS]
  mov [rax + r13 * 4], ebx
  cmp dword [LOC + 40], 0
  jne .mark
  mov r14, r13                    ; a new starter
.mark:
  mov r15d, [LOC + 40]
  inc r13
  jmp .compose
.encode:
  mov [N_COUNT], r13
  lea rdi, [r13 * 4 + 16]
  call heap_alloc
  test rax, rax
  jz .drop
  mov [N_OUT], rax
  xor r12d, r12d                  ; code point
  xor r13d, r13d                  ; bytes
.write:
  cmp r12, [N_COUNT]
  jae .written
  mov rax, [N_CPS]
  mov edi, [rax + r12 * 4]
  inc r12
  mov rsi, [N_OUT]
  add rsi, r13
  call utf8_encode
  add r13, rax
  jmp .write
.written:
  mov rdi, [N_CPS]
  call heap_free
  cmp r13, [N_LEN]
  jne .changed
  mov rsi, [N_TEXT]
  mov rdi, [N_OUT]
  mov rcx, r13
  repe cmpsb
  jne .changed
  mov rdi, [N_OUT]                ; it was normal already
  call heap_free
  jmp .same
.changed:
  mov rax, [N_OUT]
  mov rdx, r13
  EPILOG
.drop:
  mov rdi, [N_CPS]
  call heap_free
.same:
  xor eax, eax
  mov rdx, [N_LEN]
  EPILOG
ENDPROC nfc_normalize

; nfc_into(rdi=text, rsi=length, rdx=out, rcx=capacity) -> rax=length of the
; normal form, copied to out when it fits
PROC nfc_into
  mov r12, rdi
  mov r13, rsi
  mov r14, rdx
  mov r15, rcx
  call nfc_normalize
  mov rbx, rax                    ; new buffer, or 0 if unchanged
  mov rsi, rax
  test rax, rax
  jnz .copy
  mov rsi, r12
  mov rdx, r13
.copy:
  mov r12, rdx
  cmp rdx, r15
  ja .release
  mov rdi, r14
  mov rcx, rdx
  rep movsb
.release:
  mov rdi, rbx
  call heap_free
  mov rax, r12
  EPILOG
ENDPROC nfc_into

EXPORT of_nfc_set_table, nfc_set_table
EXPORT of_nfc_into, nfc_into
