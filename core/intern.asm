; String interning: equal strings get the same 32-bit id (never 0), so cells,
; styles and font names can be compared by id. Safe to call from any thread.
%include "inc/abi.inc"
extern heap_alloc
extern heap_free
extern heap_realloc
extern arena_new
extern arena_alloc

%define E_PTR   0
%define E_LEN   8
%define E_HASH  16
%define E_SIZE  24
%define MAX_LEN 0x1000000

section .bss
lock_word: resd 1
count:     resd 1
slots:     resq 1                 ; u32[capacity]: id, or 0 when empty
capacity:  resq 1                 ; power of two
entries:   resq 1                 ; E_SIZE records, id - 1
entry_cap: resq 1
pool:      resq 1                 ; arena holding the bytes

section .text

; hash(rdi=ptr, rsi=len) -> rax (FNV-1a)
LEAF hash
  mov rax, 0xCBF29CE484222325
  mov r8, 0x100000001B3
  xor ecx, ecx
.byte:
  cmp rcx, rsi
  jae .done
  movzx edx, byte [rdi + rcx]
  xor rax, rdx
  imul rax, r8
  inc rcx
  jmp .byte
.done:
  ret

; grow(): double the hash table and put every id back
PROC grow
  mov r12, [capacity]
  add r12, r12
  mov eax, 1024
  cmp r12, rax
  cmovb r12, rax
  lea rdi, [r12 * 4]
  call heap_alloc
  test rax, rax
  jz .fail
  mov r13, rax                    ; new table
  mov rdi, rax
  mov rcx, r12
  xor eax, eax
  rep stosd
  lea r14, [r12 - 1]              ; mask
  xor ebx, ebx                    ; id - 1
.next:
  cmp ebx, [count]
  jae .done
  imul rax, rbx, E_SIZE
  add rax, [entries]
  mov rax, [rax + E_HASH]
  and rax, r14
.probe:
  cmp dword [r13 + rax * 4], 0
  je .place
  inc rax
  and rax, r14
  jmp .probe
.place:
  lea ecx, [rbx + 1]
  mov [r13 + rax * 4], ecx
  inc ebx
  jmp .next
.done:
  mov rdi, [slots]
  call heap_free
  mov [slots], r13
  mov [capacity], r12
  mov eax, 1
  EPILOG
.fail:
  xor eax, eax
  EPILOG
ENDPROC grow

; intern(rdi=bytes, rsi=length) -> eax=id, 0 on failure
PROC intern, 32
  mov r12, rdi
  mov r13, rsi
  cmp r13, MAX_LEN
  ja .refuse
  call hash
  mov r14, rax                    ; hash
  LOCK_ACQUIRE lock_word
  mov eax, [count]                ; keep the table at most half full
  lea rax, [rax * 2 + 2]
  cmp rax, [capacity]
  jbe .roomy
  call grow
  test eax, eax
  jz .fail
.roomy:
  mov r15, [capacity]
  dec r15                         ; mask
  mov rbx, r14
  and rbx, r15                    ; slot
.probe:
  mov rax, [slots]
  mov eax, [rax + rbx * 4]
  test eax, eax
  jz .insert
  mov [LOC], eax
  dec eax
  imul rax, rax, E_SIZE
  add rax, [entries]
  cmp [rax + E_HASH], r14
  jne .collide
  cmp [rax + E_LEN], r13
  jne .collide
  mov rsi, [rax + E_PTR]
  mov rdi, r12
  mov rcx, r13
  test rcx, rcx
  jz .found
  repe cmpsb
  jne .collide
.found:
  mov ebx, [LOC]
  LOCK_RELEASE lock_word
  mov eax, ebx
  EPILOG
.collide:
  inc rbx
  and rbx, r15
  jmp .probe

.insert:
  mov eax, [count]
  cmp rax, [entry_cap]
  jb .have_entry
  lea r15, [rax * 2 + 256]
  mov rdi, [entries]
  imul rsi, r15, E_SIZE
  call heap_realloc
  test rax, rax
  jz .fail
  mov [entries], rax
  mov [entry_cap], r15
.have_entry:
  cmp qword [pool], 0
  jne .have_pool
  mov edi, 65536
  call arena_new
  test rax, rax
  jz .fail
  mov [pool], rax
.have_pool:
  mov rdi, [pool]
  lea rsi, [r13 + 1]
  call arena_alloc
  test rax, rax
  jz .fail
  mov r15, rax
  mov rdi, rax
  mov rsi, r12
  mov rcx, r13
  rep movsb
  mov byte [rdi], 0               ; handy for callers that want a C string
  mov eax, [count]
  imul rax, rax, E_SIZE
  add rax, [entries]
  mov [rax + E_PTR], r15
  mov [rax + E_LEN], r13
  mov [rax + E_HASH], r14
  inc dword [count]
  mov eax, [count]
  mov rcx, [slots]
  mov [rcx + rbx * 4], eax
  mov ebx, eax
  LOCK_RELEASE lock_word
  mov eax, ebx
  EPILOG
.fail:
  LOCK_RELEASE lock_word
.refuse:
  xor eax, eax
  EPILOG
ENDPROC intern

; intern_get(edi=id, rsi=*length or 0) -> rax=bytes (NUL terminated) or 0
PROC intern_get
  mov r12d, edi
  mov r13, rsi
  xor ebx, ebx
  LOCK_ACQUIRE lock_word
  lea eax, [r12 - 1]
  cmp eax, [count]
  jae .done
  imul rax, rax, E_SIZE
  add rax, [entries]
  mov rbx, [rax + E_PTR]
  test r13, r13
  jz .done
  mov rcx, [rax + E_LEN]
  mov [r13], rcx
.done:
  LOCK_RELEASE lock_word
  mov rax, rbx
  EPILOG
ENDPROC intern_get

EXPORT of_intern, intern
EXPORT of_intern_get, intern_get
