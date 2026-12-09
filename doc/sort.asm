; Stable merge sort of row numbers by one value each, in the order formulas
; compare them: numbers, then text (ignoring case), then TRUE and FALSE.
; Empty values stay at the end in both directions.
%include "inc/abi.inc"
%include "inc/sheet.inc"
extern compare
extern heap_alloc
extern heap_free

%define VAL_SIZE 40               ; a value (see formula.asm)

section .text

; sort_before(edi=row a, esi=row b, rdx=values, ecx=descending) -> eax=1 if b has
; to come before a (a was first)
PROC sort_before
  mov r12d, edi
  mov r13d, esi
  mov r14, rdx
  mov r15d, ecx
  imul rax, r12, VAL_SIZE
  lea r8, [r14 + rax]
  imul rax, r13, VAL_SIZE
  lea r9, [r14 + rax]
  cmp byte [r9], T_EMPTY
  je .no                          ; nothing goes in front of by being empty
  cmp byte [r8], T_EMPTY
  je .yes
  mov rdi, r8
  mov rsi, r9
  call compare
  test r15d, r15d
  jz .ascending
  neg eax
.ascending:
  cmp eax, 0
  jg .yes
.no:
  xor eax, eax
  EPILOG
.yes:
  mov eax, 1
  EPILOG
ENDPROC sort_before

%define M_VALUES LOC
%define M_DOWN   LOC + 8
%define M_COUNT  LOC + 12
%define M_FROM   LOC + 16
%define M_TO     LOC + 24
%define M_WIDTH  LOC + 32
%define M_LEFT   LOC + 36
%define M_MID    LOC + 40
%define M_END    LOC + 44
%define M_I      LOC + 48
%define M_J      LOC + 52
%define M_SPARE  LOC + 56
%define M_ORDER  LOC + 64

; sort_rows(rdi=values, esi=count, edx=descending, rcx=u32 order[count])
; -> eax=1: order[k] is the row that belongs at place k
PROC sort_rows, 80
  mov [M_VALUES], rdi
  mov [M_COUNT], esi
  mov [M_DOWN], edx
  mov [M_ORDER], rcx
  xor eax, eax
.identity:
  cmp eax, esi
  jae .identity_done
  mov [rcx + rax * 4], eax
  inc eax
  jmp .identity
.identity_done:
  mov edi, esi
  shl rdi, 2
  add rdi, 16
  call heap_alloc
  test rax, rax
  jz .fail
  mov [M_SPARE], rax
  mov [M_TO], rax
  mov rax, [M_ORDER]
  mov [M_FROM], rax
  mov dword [M_WIDTH], 1
.pass:
  mov eax, [M_WIDTH]
  cmp eax, [M_COUNT]
  jae .sorted
  mov dword [M_LEFT], 0
.run:
  mov eax, [M_LEFT]
  cmp eax, [M_COUNT]
  jae .pass_done
  mov ecx, [M_COUNT]
  mov edx, eax
  add edx, [M_WIDTH]
  cmp edx, ecx
  cmova edx, ecx
  mov [M_MID], edx
  add edx, [M_WIDTH]
  cmp edx, ecx
  cmova edx, ecx
  mov [M_END], edx
  mov [M_I], eax
  mov eax, [M_MID]
  mov [M_J], eax
  mov ebx, [M_LEFT]               ; where the next one goes
.merge:
  cmp ebx, [M_END]
  jae .run_done
  mov eax, [M_I]
  cmp eax, [M_MID]
  jae .take_right
  mov eax, [M_J]
  cmp eax, [M_END]
  jae .take_left
  mov rax, [M_FROM]
  mov ecx, [M_I]
  mov edi, [rax + rcx * 4]
  mov ecx, [M_J]
  mov esi, [rax + rcx * 4]
  mov rdx, [M_VALUES]
  mov ecx, [M_DOWN]
  call sort_before
  test eax, eax
  jnz .take_right
.take_left:
  mov ecx, [M_I]
  inc dword [M_I]
  jmp .take
.take_right:
  mov ecx, [M_J]
  inc dword [M_J]
.take:
  mov rax, [M_FROM]
  mov edx, [rax + rcx * 4]
  mov rax, [M_TO]
  mov [rax + rbx * 4], edx
  inc ebx
  jmp .merge
.run_done:
  mov eax, [M_END]
  mov [M_LEFT], eax
  jmp .run
.pass_done:
  mov rax, [M_FROM]
  mov rcx, [M_TO]
  mov [M_FROM], rcx
  mov [M_TO], rax
  shl dword [M_WIDTH], 1
  jmp .pass
.sorted:
  mov rsi, [M_FROM]
  mov rdi, [M_ORDER]
  cmp rsi, rdi
  je .done
  mov ecx, [M_COUNT]
  rep movsd
.done:
  mov rdi, [M_SPARE]
  call heap_free
  mov eax, 1
  EPILOG
.fail:
  xor eax, eax
  EPILOG
ENDPROC sort_rows
