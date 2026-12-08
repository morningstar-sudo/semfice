; PDF of pages recorded as render commands, through the plugin (loaded on
; first use).
%include "inc/abi.inc"
extern plugin_load
extern plugin_symbol
extern pal_write_file

section .rodata
plugin_pdf: db "plugins/pdf", 0
n_free:     db "sf_free", 0
n_draw:     db "sf_pdf_draw", 0
s_nopdf:    db "PDF export is not available (plugins/pdf is missing)", 0
s_pdffail:  db "Could not export the PDF", 0

section .bss
alignb 8
draw_call:  resq 1
free_call:  resq 1

section .text

PROC load_plugin                  ; -> eax=1 when ready
  cmp qword [draw_call], 0
  jne .ready
  lea rdi, [plugin_pdf]
  call plugin_load
  test rax, rax
  jz .no
  mov rbx, rax
  mov rdi, rax
  lea rsi, [n_free]
  call plugin_symbol
  test rax, rax
  jz .no
  mov [free_call], rax
  mov rdi, rbx
  lea rsi, [n_draw]
  call plugin_symbol
  test rax, rax
  jz .no
  mov [draw_call], rax
.ready:
  mov eax, 1
  EPILOG
.no:
  xor eax, eax
  EPILOG
ENDPROC load_plugin

; export_pages(rdi=command buffer, rsi=u32 end record of each page, edx=pages,
;              ecx=width << 16 | height, r8={file, length}[4] faces, r9=path)
;     -> rax=0 on success, else a message to show
PROC export_pages, 48
  mov rbx, rdi
  mov r12, rsi
  mov r13d, edx
  mov r14d, ecx
  mov r15, r8
  mov [LOC], r9
  call load_plugin
  test eax, eax
  jz .missing
  mov rdi, [rbx]                  ; the records
  mov rsi, r12
  mov edx, r13d
  mov rcx, r15
  mov r8d, r14d
  call [draw_call]
  test rax, rax
  jz .fail
  mov r12, rax
  mov rdi, [LOC]
  mov rsi, rax
  call pal_write_file             ; rdx is the length already
  mov r13d, eax
  mov rdi, r12
  call [free_call]
  test r13d, r13d
  jz .fail
  xor eax, eax
  EPILOG
.missing:
  lea rax, [s_nopdf]
  EPILOG
.fail:
  lea rax, [s_pdffail]
  EPILOG
ENDPROC export_pages

; pdf_beside(rdi=file path, rsi=out of 4200 bytes) -> rax=out: the same name
; with the extension ".pdf"
LEAF pdf_beside
  mov rax, rsi
  xor ecx, ecx                    ; length
  xor edx, edx                    ; position of the extension dot
.copy:
  mov r8b, [rdi + rcx]
  test r8b, r8b
  jz .copied
  mov [rsi + rcx], r8b
  cmp r8b, '/'
  je .separator
  cmp r8b, 0x5C
  je .separator
  cmp r8b, '.'
  jne .next
  test ecx, ecx
  jz .next
  mov r9b, [rdi + rcx - 1]        ; ".hidden" has no extension
  cmp r9b, '/'
  je .next
  cmp r9b, 0x5C
  je .next
  mov edx, ecx
  jmp .next
.separator:
  xor edx, edx
.next:
  inc ecx
  cmp ecx, 4090
  jb .copy
.copied:
  test edx, edx
  cmovnz ecx, edx
  mov dword [rsi + rcx], ".pdf"
  mov byte [rsi + rcx + 4], 0
  ret
