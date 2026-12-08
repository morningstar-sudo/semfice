; TrueType collections (.ttc): one face is copied out as an ordinary font in
; memory, so the rasteriser, the names and the PDF subsetter need not know.
; Every offset in the file is checked against its length.
%include "inc/abi.inc"
extern heap_alloc

%define MAX_TABLES 64
%define MAX_FACE   0x4000000      ; 64 MB

section .text

; ttc_count(rdi=data, rsi=length) -> eax=faces in a collection, 0 if it is not
; one
LEAF ttc_count
  xor eax, eax
  cmp rsi, 16
  jb .done
  cmp dword [rdi], "ttcf"
  jne .done
  mov eax, [rdi + 8]
  bswap eax
  cmp eax, 256
  ja .bad
  lea ecx, [rax * 4 + 12]
  cmp rcx, rsi
  ja .bad
.done:
  ret
.bad:
  xor eax, eax
  ret

; ttc_extract(rdi=data, rsi=length, edx=face) -> rax=a font on the heap or 0,
; rdx=its length
PROC ttc_extract, 48
  %define X_TOTAL  LOC
  %define X_TABLES LOC + 8
  %define X_DIR    LOC + 16
  mov rbx, rdi
  mov r12, rsi                    ; file length
  mov r13d, edx
  call ttc_count
  cmp r13d, eax
  jae .fail
  mov eax, [rbx + r13 * 4 + 12]
  bswap eax                       ; where this face's table directory is
  mov [X_DIR], rax
  lea rcx, [rax + 12]
  cmp rcx, r12
  ja .fail
  movzx ecx, word [rbx + rax + 4]
  rol cx, 8
  test ecx, ecx
  jz .fail
  cmp ecx, MAX_TABLES
  ja .fail
  mov [X_TABLES], ecx
  mov edx, ecx
  shl edx, 4
  lea rax, [rax + rdx + 12]
  cmp rax, r12
  ja .fail
  mov eax, ecx                    ; size: header, records, padded tables
  shl eax, 4
  add eax, 12
  mov r14d, eax
  xor r15d, r15d                  ; table
.measure:
  cmp r15d, [X_TABLES]
  jae .allocate
  mov eax, r15d
  shl eax, 4
  add rax, [X_DIR]
  mov ecx, [rbx + rax + 12 + 8]   ; offset
  bswap ecx
  mov edx, [rbx + rax + 12 + 12]  ; length
  bswap edx
  lea rax, [rcx + rdx]
  cmp rax, r12
  ja .fail
  cmp rdx, MAX_FACE
  ja .fail
  add edx, 3
  and edx, ~3
  add r14, rdx
  cmp r14, MAX_FACE
  ja .fail
  inc r15d
  jmp .measure
.allocate:
  mov [X_TOTAL], r14
  mov rdi, r14
  call heap_alloc
  test rax, rax
  jz .fail
  mov r14, rax                    ; the new font
  mov rdi, rax
  mov rcx, [X_TOTAL]
  xor eax, eax
  rep stosb
  mov rsi, [X_DIR]
  add rsi, rbx
  mov rdi, r14
  mov ecx, [X_TABLES]
  shl ecx, 4
  add ecx, 12
  rep movsb                       ; header and records, offsets fixed below
  mov r13d, [X_TABLES]
  shl r13d, 4
  add r13d, 12                    ; where the next table goes
  xor r15d, r15d
.copy:
  cmp r15d, [X_TABLES]
  jae .done
  mov eax, r15d
  shl eax, 4
  mov esi, [r14 + rax + 12 + 8]
  bswap esi
  mov ecx, [r14 + rax + 12 + 12]
  bswap ecx
  mov edx, r13d
  bswap edx
  mov [r14 + rax + 12 + 8], edx
  add rsi, rbx
  mov rdi, r14
  add rdi, r13
  mov eax, ecx
  rep movsb
  add eax, 3
  and eax, ~3
  add r13d, eax
  inc r15d
  jmp .copy
.done:
  mov rax, r14
  mov rdx, [X_TOTAL]
  EPILOG
.fail:
  xor eax, eax
  xor edx, edx
  EPILOG
ENDPROC ttc_extract
