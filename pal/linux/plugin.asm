; Minimal loader for our own plugins: no libc, so no dlopen. Accepts
; self-contained x86-64 shared objects (only R_X86_64_RELATIVE relocations,
; linked with --hash-style=sysv).
%include "inc/abi.inc"
extern asset_path
extern pal_read_file
extern heap_alloc
extern heap_free
extern os_alloc
extern os_free

%define SYS_mprotect 10

; handle: {base, span, symbol table, string table, symbol count}
%define PL_BASE   0
%define PL_SPAN   8
%define PL_SYMS   16
%define PL_STRS   24
%define PL_COUNT  32
%define PL_SIZE   40

%define PT_LOAD     1
%define PT_DYNAMIC  2

section .rodata
suffix: db ".so", 0

section .bss
name_buf: resb 256

section .text

; plugin_load(rdi="plugins/<name>") -> rax=handle or 0
PROC plugin_load, 80
  %define L_FILE  LOC
  %define L_FLEN  LOC + 8
  %define L_BASE  LOC + 16
  %define L_SPAN  LOC + 24
  %define L_DYN   LOC + 32
  %define L_RELA  LOC + 40
  %define L_RELASZ LOC + 48
  %define L_H     LOC + 56
  lea rsi, [name_buf]
  mov ecx, 240
.copy:
  mov al, [rdi]
  test al, al
  jz .suffix
  mov [rsi], al
  inc rdi
  inc rsi
  dec ecx
  jnz .copy
  jmp .fail
.suffix:
  mov eax, [suffix]
  mov [rsi], eax
  lea rdi, [name_buf]
  call asset_path
  test rax, rax
  jz .fail
  mov rdi, rax
  call pal_read_file
  test rax, rax
  jz .fail
  mov [L_FILE], rax
  mov [L_FLEN], rdx
  mov rbx, rax
  cmp rdx, 64
  jb .free_file
  cmp dword [rbx], 0x464C457F     ; ELF
  jne .free_file
  cmp word [rbx + 4], 0x0102      ; 64-bit, little endian
  jne .free_file
  cmp word [rbx + 16], 3          ; shared object
  jne .free_file
  cmp word [rbx + 18], 62         ; x86-64
  jne .free_file
  cmp word [rbx + 54], 56         ; program header size
  jne .free_file
  mov r12, [rbx + 32]             ; program headers
  movzx r13d, word [rbx + 56]
  imul eax, r13d, 56
  add rax, r12
  cmp rax, [L_FLEN]
  ja .free_file
  add r12, rbx

  ; size of the memory image
  xor r14d, r14d
  mov qword [L_DYN], 0
  mov r15, r12
  mov ecx, r13d
.measure:
  test ecx, ecx
  jz .measured
  cmp dword [r15], PT_DYNAMIC
  jne .not_dyn
  mov rax, [r15 + 16]
  mov [L_DYN], rax
.not_dyn:
  cmp dword [r15], PT_LOAD
  jne .skip
  mov rax, [r15 + 8]              ; offset
  add rax, [r15 + 32]             ; + file size
  cmp rax, [L_FLEN]
  ja .free_file
  mov rax, [r15 + 40]             ; memory size
  cmp rax, [r15 + 32]
  jb .free_file
  add rax, [r15 + 16]             ; + virtual address
  cmp rax, 0x4000000
  ja .free_file
  cmp rax, r14
  cmova r14, rax
.skip:
  add r15, 56
  dec ecx
  jmp .measure
.measured:
  test r14, r14
  jz .free_file
  cmp qword [L_DYN], 0
  je .free_file
  add r14, 4095
  and r14, -4096
  mov [L_SPAN], r14
  mov rdi, r14
  call os_alloc
  test rax, rax
  jz .free_file
  mov [L_BASE], rax

  mov r15, r12
  mov ebx, r13d
.load:
  test ebx, ebx
  jz .loaded
  cmp dword [r15], PT_LOAD
  jne .next_load
  mov rdi, [L_BASE]
  add rdi, [r15 + 16]
  mov rsi, [L_FILE]
  add rsi, [r15 + 8]
  mov rcx, [r15 + 32]
  rep movsb
.next_load:
  add r15, 56
  dec ebx
  jmp .load
.loaded:
  mov edi, PL_SIZE
  call heap_alloc
  test rax, rax
  jz .free_image
  mov [L_H], rax
  mov rbx, rax
  mov rax, [L_BASE]
  mov [rbx + PL_BASE], rax
  mov rax, [L_SPAN]
  mov [rbx + PL_SPAN], rax
  xor eax, eax
  mov [rbx + PL_SYMS], rax
  mov [rbx + PL_STRS], rax
  mov [rbx + PL_COUNT], rax
  mov [L_RELA], rax
  mov [L_RELASZ], rax

  mov r15, [L_BASE]
  add r15, [L_DYN]
.dynamic:
  mov rax, [r15]                  ; tag
  mov rcx, [r15 + 8]              ; value
  add r15, 16
  test rax, rax
  jz .dynamic_done
  cmp rax, 1                      ; DT_NEEDED: we cannot satisfy imports
  je .free_handle
  cmp rax, 4                      ; DT_HASH
  jne .d5
  add rcx, [L_BASE]
  mov eax, [rcx + 4]              ; nchain = number of symbols
  mov [rbx + PL_COUNT], rax
  jmp .dynamic
.d5:
  cmp rax, 5
  jne .d6
  add rcx, [L_BASE]
  mov [rbx + PL_STRS], rcx
  jmp .dynamic
.d6:
  cmp rax, 6
  jne .d7
  add rcx, [L_BASE]
  mov [rbx + PL_SYMS], rcx
  jmp .dynamic
.d7:
  cmp rax, 7
  jne .d8
  mov [L_RELA], rcx
  jmp .dynamic
.d8:
  cmp rax, 8
  jne .d23
  mov [L_RELASZ], rcx
  jmp .dynamic
.d23:
  cmp rax, 23                     ; DT_JMPREL: imports again
  je .free_handle
  jmp .dynamic
.dynamic_done:
  mov r15, [L_BASE]
  add r15, [L_RELA]
  mov rcx, [L_RELASZ]
.reloc:
  cmp rcx, 24
  jb .protect
  mov eax, [r15 + 8]              ; type
  test eax, eax
  jz .next_reloc
  cmp eax, 8                      ; R_X86_64_RELATIVE
  jne .free_handle
  mov rax, [r15]
  cmp rax, [L_SPAN]
  jae .free_handle
  add rax, [L_BASE]
  mov rdx, [r15 + 16]
  add rdx, [L_BASE]
  mov [rax], rdx
.next_reloc:
  add r15, 24
  sub rcx, 24
  jmp .reloc

.protect:                         ; give each segment its own permissions
  mov r15, r12
  mov ebx, r13d
.segment:
  test ebx, ebx
  jz .done
  cmp dword [r15], PT_LOAD
  jne .next_segment
  mov rdi, [r15 + 16]
  mov rsi, rdi
  add rsi, [r15 + 40]
  and rdi, -4096
  add rsi, 4095
  and rsi, -4096
  sub rsi, rdi
  add rdi, [L_BASE]
  mov eax, [r15 + 4]              ; ELF flags: X=1 W=2 R=4
  xor edx, edx                    ; PROT: R=1 W=2 X=4
  test eax, 4
  jz .no_r
  or edx, 1
.no_r:
  test eax, 2
  jz .no_w
  or edx, 2
.no_w:
  test eax, 1
  jz .no_x
  or edx, 4
.no_x:
  mov eax, SYS_mprotect
  syscall
  test rax, rax
  js .free_handle
.next_segment:
  add r15, 56
  dec ebx
  jmp .segment
.done:
  mov rdi, [L_FILE]
  call heap_free
  mov rax, [L_H]
  EPILOG
.free_handle:
  mov rdi, [L_H]
  call heap_free
.free_image:
  mov rdi, [L_BASE]
  mov rsi, [L_SPAN]
  call os_free
.free_file:
  mov rdi, [L_FILE]
  call heap_free
.fail:
  xor eax, eax
  EPILOG
ENDPROC plugin_load

; plugin_symbol(rdi=handle, rsi=name) -> rax=address or 0
LEAF plugin_symbol
  mov r8, [rdi + PL_SYMS]
  mov r9, [rdi + PL_COUNT]
  test r8, r8
  jz .none
.next:
  test r9, r9
  jz .none
  dec r9
  imul rax, r9, 24
  cmp word [r8 + rax + 6], 0      ; undefined
  je .next
  mov ecx, [r8 + rax]
  add rcx, [rdi + PL_STRS]
  mov rdx, rsi
.compare:
  mov r10b, [rdx]
  cmp r10b, [rcx]
  jne .next
  inc rcx
  inc rdx
  test r10b, r10b
  jnz .compare
  mov rax, [r8 + rax + 8]
  add rax, [rdi + PL_BASE]
  ret
.none:
  xor eax, eax
  ret
