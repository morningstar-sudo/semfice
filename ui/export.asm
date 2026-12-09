; PDF export through the "pdf" add-in, loaded on first use.
%include "inc/abi.inc"
%include "inc/addin.inc"
extern plugin_load
extern plugin_symbol
extern pal_write_file
extern addin_disabled

section .rodata
plugin_pdf:  db "plugins/pdf", 0
n_init:      db "office_plugin_init", 0
n_pdf:       db "pdf", 0
n_app:       db "semfice", 0
s_nopdf:     db "PDF export is not available (plugins/pdf is missing)", 0
s_off:       db "PDF export is turned off (plugins/pdf: run with 'plugin enable pdf')", 0
s_pdffail:   db "Could not export the PDF", 0

section .bss
alignb 8
host:        resb HOST_BYTES
pdf_api:     resq 1               ; the add-in's table
out_length:  resq 1
text_head:   resq 1               ; the texts for the head and the foot of the next export_text
text_foot:   resq 1
text_images: resq 1               ; pictures for the next export_text
text_image_n: resd 1

section .text

; load_addin() -> rax=0 when ready, else why not
PROC load_addin
  lea rdi, [n_pdf]
  call addin_disabled
  test eax, eax
  jnz .off
  cmp qword [pdf_api], 0
  jne .ready
  lea rdi, [plugin_pdf]
  call plugin_load
  test rax, rax
  jz .missing
  mov rdi, rax
  lea rsi, [n_init]
  call plugin_symbol
  test rax, rax
  jz .missing
  mov dword [host + HOST_SIZE], HOST_BASIC
  mov dword [host + HOST_ABI], ADDIN_ABI
  lea rcx, [n_app]
  mov [host + HOST_APP], rcx
  lea rdi, [host]
  CCALL
  test rax, rax
  jz .missing
  cmp dword [rax + PI_SIZE], PI_BYTES
  jb .missing
  cmp dword [rax + PI_ABI], ADDIN_ABI
  jne .missing
  mov rax, [rax + PI_API]
  test rax, rax
  jz .missing
  cmp dword [rax + PDF_SIZE], PDF_BYTES
  jb .missing
  mov [pdf_api], rax
.ready:
  xor eax, eax
  EPILOG
.off:
  lea rax, [s_off]
  EPILOG
.missing:
  lea rax, [s_nopdf]
  EPILOG
ENDPROC load_addin

; save_document(rdi=document or 0, rsi=path): writes it (the length is in
; out_length) and gives it back to the add-in -> rax=0 or the message
PROC save_document
  mov r12, rdi
  mov r13, rsi
  test r12, r12
  jz .fail
  mov rdi, r13
  mov rsi, r12
  mov rdx, [out_length]
  call pal_write_file
  mov r13d, eax
  mov rdi, r12
  mov rax, [pdf_api]
  mov rax, [rax + PDF_FREE]
  CCALL
  test r13d, r13d
  jz .fail
  xor eax, eax
  EPILOG
.fail:
  lea rax, [s_pdffail]
  EPILOG
ENDPROC save_document

; export_pages(rdi=command buffer, rsi=u32 end record of each page, edx=pages,
;              ecx=width << 16 | height, r8={file, length}[8] faces, r9=path)
;     -> rax=0 on success, else a message to show
PROC export_pages, 48
  mov rbx, rdi
  mov r12, rsi
  mov r13d, edx
  mov r14d, ecx
  mov r15, r8
  mov [LOC], r9
  call load_addin
  test rax, rax
  jnz .done
  mov rdi, [rbx]                  ; the records
  mov rsi, r12
  mov edx, r13d
  mov rcx, r15
  mov r8d, r14d
  lea r9, [out_length]
  mov rax, [pdf_api]
  mov rax, [rax + PDF_DRAW]
  CCALL
  mov rdi, rax
  mov rsi, [LOC]
  call save_document
.done:
  EPILOG
ENDPROC export_pages

; export_text(rdi=text, rsi=length, rdx=faces, rcx=styles, r8=path,
;             r9d=page setup) -> rax=0 on success, else a message to show
; export_set_marks(rdi=header, rsi=footer): UTF-8 texts (NUL ended, or 0) for the head and
; the foot of every page of the next export_text
LEAF export_set_marks
  mov [text_head], rdi
  mov [text_foot], rsi
  ret

; export_set_images(rdi=table, esi=count): the pictures of the next export_text
LEAF export_set_images
  mov [text_images], rdi
  mov [text_image_n], esi
  ret

PROC export_text, 48
  mov rbx, rdi
  mov r12, rsi
  mov r13, rdx
  mov r14, rcx
  mov r15, r8
  mov [LOC], r9d
  call load_addin
  test rax, rax
  jnz .done
  mov edi, [LOC]
  mov rax, [pdf_api]
  mov rax, [rax + PDF_PAGE]
  CCALL
  mov rdi, [text_images]
  mov esi, [text_image_n]
  mov qword [text_images], 0      ; for one export only
  mov dword [text_image_n], 0
  mov rax, [pdf_api]
  mov rax, [rax + PDF_IMAGES]
  CCALL
  mov rdi, [text_head]
  mov rsi, [text_foot]
  mov qword [text_head], 0
  mov qword [text_foot], 0
  mov rax, [pdf_api]
  mov rax, [rax + PDF_MARKS]
  CCALL
  mov rdi, rbx
  mov rsi, r12
  mov rdx, r13
  mov rcx, r14
  lea r8, [out_length]
  mov rax, [pdf_api]
  mov rax, [rax + PDF_TEXT]
  CCALL
  mov rdi, rax
  mov rsi, r15
  call save_document
.done:
  EPILOG
ENDPROC export_text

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
