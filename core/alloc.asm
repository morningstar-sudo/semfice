; General heap (size classes) and arenas.
%include "inc/abi.inc"
extern os_alloc
extern os_free

%define HDR          16           ; [0]=class or mapped size, [8]=tag
%define MIN_SHIFT    5            ; smallest block 32 bytes
%define NCLASS       11           ; 32 .. 32768
%define MAX_BLOCK    32768
%define SLAB         65536
%define TAG_SMALL    0x534D414C
%define TAG_LARGE    0x4C415247
%define MAX_REQUEST  0x100000000000

section .bss
alignb 16
free_lists: resq NCLASS
bump_ptr:   resq 1
bump_end:   resq 1
heap_lock:  resd 1

section .text

; heap_alloc(rdi=n) -> rax=16-aligned pointer or 0
PROC heap_alloc
  mov rax, MAX_REQUEST
  cmp rdi, rax
  ja .fail
  lea r12, [rdi + HDR]            ; total bytes
  cmp r12, MAX_BLOCK
  ja .large

  ; class = ceil(log2(total)) - MIN_SHIFT, at least 0
  lea rax, [r12 - 1]
  or rax, 31
  bsr rax, rax
  sub eax, MIN_SHIFT - 1
  mov r13d, eax                   ; class
  mov ecx, eax
  mov r14d, 32
  shl r14d, cl                    ; block size

  LOCK_ACQUIRE heap_lock
  lea r15, [free_lists]
  mov rbx, [r15 + r13 * 8]
  test rbx, rbx
  jz .carve
  mov rax, [rbx + HDR]            ; next free
  mov [r15 + r13 * 8], rax
  jmp .have
.carve:
  mov rbx, [bump_ptr]
  lea rax, [rbx + r14]
  cmp rax, [bump_end]
  jbe .bump_ok
  mov edi, SLAB
  call os_alloc                   ; tail of the old slab is abandoned
  test rax, rax
  jz .oom
  mov rbx, rax
  lea rax, [rax + SLAB]
  mov [bump_end], rax
  lea rax, [rbx + r14]
.bump_ok:
  mov [bump_ptr], rax
.have:
  LOCK_RELEASE heap_lock
  mov [rbx], r13
  mov qword [rbx + 8], TAG_SMALL
  lea rax, [rbx + HDR]
  EPILOG
.oom:
  LOCK_RELEASE heap_lock
.fail:
  xor eax, eax
  EPILOG

.large:
  add r12, 4095
  and r12, -4096
  mov rdi, r12
  call os_alloc
  test rax, rax
  jz .fail
  mov [rax], r12
  mov qword [rax + 8], TAG_LARGE
  add rax, HDR
  EPILOG
ENDPROC heap_alloc

; heap_free(rdi=ptr or 0)
PROC heap_free
  test rdi, rdi
  jz .done
  lea rbx, [rdi - HDR]
  cmp qword [rbx + 8], TAG_LARGE
  je .large
  cmp qword [rbx + 8], TAG_SMALL
  jne .bad
  mov r12, [rbx]
  mov qword [rbx + 8], 0          ; catches double free
  LOCK_ACQUIRE heap_lock
  lea r13, [free_lists]
  mov rax, [r13 + r12 * 8]
  mov [rbx + HDR], rax
  mov [r13 + r12 * 8], rbx
  LOCK_RELEASE heap_lock
.done:
  EPILOG
.large:
  mov rsi, [rbx]
  mov rdi, rbx
  call os_free
  EPILOG
.bad:
  ud2                             ; corrupted heap or double free
ENDPROC heap_free

; heap_realloc(rdi=ptr or 0, rsi=n) -> rax (0 on failure, old block kept)
PROC heap_realloc
  test rdi, rdi
  jnz .have
  mov rdi, rsi
  call heap_alloc
  EPILOG
.have:
  mov r12, rdi                    ; old
  mov r13, rsi                    ; new size
  mov rax, [rdi - HDR]
  cmp qword [rdi - 8], TAG_LARGE
  je .cap_large
  mov ecx, eax
  mov eax, 32
  shl eax, cl
.cap_large:
  sub rax, HDR
  mov r14, rax                    ; usable capacity
  cmp r13, rax
  ja .grow
  mov rax, r12
  EPILOG
.grow:
  mov rdi, r13
  call heap_alloc
  test rax, rax
  jz .out
  mov r15, rax
  mov rdi, rax
  mov rsi, r12
  mov rcx, r14
  rep movsb
  mov rdi, r12
  call heap_free
  mov rax, r15
.out:
  EPILOG
ENDPROC heap_realloc

; Arena: {first chunk, current chunk, next byte, end, default chunk size}
; Chunk: {next, total size, payload...}
%define A_FIRST 0
%define A_CUR   8
%define A_PTR   16
%define A_END   24
%define A_CHUNK 32
%define CHDR    16

; arena_new(rdi=chunk size) -> rax=arena or 0
PROC arena_new
  mov r12, rdi
  mov eax, 4096
  cmp r12, rax
  cmovb r12, rax
  mov edi, 40
  call heap_alloc
  test rax, rax
  jz .out
  xor ecx, ecx
  mov [rax + A_FIRST], rcx
  mov [rax + A_CUR], rcx
  mov [rax + A_PTR], rcx
  mov [rax + A_END], rcx
  mov [rax + A_CHUNK], r12
.out:
  EPILOG
ENDPROC arena_new

; arena_alloc(rdi=arena, rsi=n) -> rax=16-aligned pointer or 0
PROC arena_alloc
  mov rbx, rdi
  mov rax, MAX_REQUEST
  cmp rsi, rax
  ja .fail
  lea r12, [rsi + 15]
  and r12, -16
.retry:
  mov rax, [rbx + A_PTR]
  lea rcx, [rax + r12]
  cmp rcx, [rbx + A_END]
  ja .next
  test rax, rax
  jz .next
  mov [rbx + A_PTR], rcx
  EPILOG
.next:
  ; reuse a chunk left over from before a reset, if it is large enough
  mov r13, [rbx + A_CUR]
  test r13, r13
  jz .new
  mov r14, [r13]
  test r14, r14
  jz .new
  lea rax, [r12 + CHDR]
  cmp [r14 + 8], rax
  jb .new
  jmp .use
.new:
  lea r15, [r12 + CHDR]
  cmp r15, [rbx + A_CHUNK]
  cmovb r15, [rbx + A_CHUNK]
  mov rdi, r15
  call os_alloc
  test rax, rax
  jz .fail
  mov r14, rax
  mov [r14 + 8], r15
  mov r13, [rbx + A_CUR]
  test r13, r13
  jz .head
  mov rax, [r13]                  ; insert after current
  mov [r14], rax
  mov [r13], r14
  jmp .use
.head:
  mov rax, [rbx + A_FIRST]
  mov [r14], rax
  mov [rbx + A_FIRST], r14
.use:
  mov [rbx + A_CUR], r14
  lea rax, [r14 + CHDR]
  mov [rbx + A_PTR], rax
  mov rax, [r14 + 8]
  add rax, r14
  mov [rbx + A_END], rax
  jmp .retry
.fail:
  xor eax, eax
  EPILOG
ENDPROC arena_alloc

; arena_alloc_aligned(rdi=arena, rsi=n, rdx=alignment, a power of two up to
; 4096) -> rax or 0
PROC arena_alloc_aligned
  mov r12, rdx
  lea rax, [rdx - 1]
  test rdx, rax
  jnz .fail
  cmp rdx, 4096
  ja .fail
  test rdx, rdx
  jz .fail
  mov rax, MAX_REQUEST
  cmp rsi, rax
  ja .fail
  add rsi, r12
  call arena_alloc
  test rax, rax
  jz .done
  lea rax, [rax + r12 - 1]
  neg r12
  and rax, r12
.done:
  EPILOG
.fail:
  xor eax, eax
  EPILOG
ENDPROC arena_alloc_aligned

; arena_reset(rdi=arena): keep chunks, start again from the first
LEAF arena_reset
  mov rax, [rdi + A_FIRST]
  mov [rdi + A_CUR], rax
  test rax, rax
  jz .empty
  mov rcx, [rax + 8]
  add rcx, rax
  mov [rdi + A_END], rcx
  add rax, CHDR
  mov [rdi + A_PTR], rax
.empty:
  ret

; arena_destroy(rdi=arena)
PROC arena_destroy
  mov rbx, rdi
  mov r12, [rdi + A_FIRST]
.loop:
  test r12, r12
  jz .done
  mov r13, [r12]
  mov rdi, r12
  mov rsi, [r12 + 8]
  call os_free
  mov r12, r13
  jmp .loop
.done:
  mov rdi, rbx
  call heap_free
  EPILOG
ENDPROC arena_destroy

EXPORT of_heap_alloc, heap_alloc
EXPORT of_heap_free, heap_free
EXPORT of_heap_realloc, heap_realloc
EXPORT of_arena_new, arena_new
EXPORT of_arena_alloc, arena_alloc
EXPORT of_arena_alloc_aligned, arena_alloc_aligned
EXPORT of_arena_reset, arena_reset
EXPORT of_arena_destroy, arena_destroy
