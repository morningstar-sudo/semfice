; Work that was not saved when a program stopped suddenly: every minute the program writes its
; document to <settings folder>/recovery-<tag><ext> and the name it has to
; recovery-<tag>.name ("1" and the path, "0" when there is nothing to recover).
;   recovery_data_path(rdi=tag, rsi=ext) -> rax=path of the document's copy, or 0
;   recovery_note(rdi=tag, rsi=the document's own path, "" for none)
;   recovery_clear(rdi=tag)
;   recovery_pending(rdi=tag, rsi=ext, rdx=out[4200]) -> eax=1 if there is something to
;       recover; out gets the document's own path ("" for a document without a name)
%include "inc/abi.inc"
extern config_file
extern pal_read_file
extern pal_write_file
extern heap_free

section .rodata
s_prefix:  db "/recovery-", 0
s_name:    db ".name", 0

section .bss
alignb 8
suffix:    resb 128
data_buf:  resb 4200
name_buf:  resb 4200
note_buf:  resb 4300

section .text

; rec_build(rdi=tag, rsi=ending): "/recovery-" tag ending, in `suffix`
LEAF rec_build
  lea r8, [suffix]
  lea r9, [s_prefix]
.prefix:
  mov al, [r9]
  test al, al
  jz .tag
  mov [r8], al
  inc r8
  inc r9
  jmp .prefix
.tag:
  mov al, [rdi]
  test al, al
  jz .ending
  mov [r8], al
  inc r8
  inc rdi
  jmp .tag
.ending:
  mov al, [rsi]
  mov [r8], al
  inc r8
  inc rsi
  test al, al
  jnz .ending
  ret

PROC recovery_data_path
  call rec_build
  lea rdi, [suffix]
  lea rsi, [data_buf]
  call config_file
  test eax, eax
  jz .none
  lea rax, [data_buf]
  EPILOG
.none:
  xor eax, eax
  EPILOG
ENDPROC recovery_data_path

; rec_name_file(rdi=tag) -> eax=1, name_buf is its path
PROC rec_name_file
  lea rsi, [s_name]
  call rec_build
  lea rdi, [suffix]
  lea rsi, [name_buf]
  call config_file
  EPILOG
ENDPROC rec_name_file

PROC recovery_note
  mov r12, rsi
  call rec_name_file
  test eax, eax
  jz .done
  lea rdi, [note_buf]
  mov byte [rdi], '1'
  inc rdi
.copy:
  mov al, [r12]
  test al, al
  jz .write
  mov [rdi], al
  inc rdi
  inc r12
  jmp .copy
.write:
  lea rsi, [note_buf]
  mov rdx, rdi
  sub rdx, rsi
  lea rdi, [name_buf]
  call pal_write_file
.done:
  EPILOG
ENDPROC recovery_note

PROC recovery_clear
  call rec_name_file
  test eax, eax
  jz .done
  lea rsi, [note_buf]
  mov byte [rsi], '0'
  mov edx, 1
  lea rdi, [name_buf]
  call pal_write_file
.done:
  EPILOG
ENDPROC recovery_clear

PROC recovery_pending
  mov r12, rdx
  mov r13, rdi
  mov r14, rsi
  call rec_name_file
  test eax, eax
  jz .none
  lea rdi, [name_buf]
  call pal_read_file
  test rax, rax
  jz .none
  mov r15, rax                    ; the name file
  cmp rdx, 1
  jb .free_none
  cmp byte [r15], '1'
  jne .free_none
  lea rcx, [r15 + rdx]
  lea rsi, [r15 + 1]
  mov rdi, r12
  mov r8d, 4190
.path:
  cmp rsi, rcx
  jae .path_done
  test r8d, r8d
  jz .path_done
  mov al, [rsi]
  mov [rdi], al
  inc rsi
  inc rdi
  dec r8d
  jmp .path
.path_done:
  mov byte [rdi], 0
  mov rdi, r15
  call heap_free
  mov rdi, r13                    ; and the copy of the document must be there
  mov rsi, r14
  call recovery_data_path
  test rax, rax
  jz .none
  mov rdi, rax
  call pal_read_file
  test rax, rax
  jz .none
  mov rdi, rax
  call heap_free
  mov eax, 1
  EPILOG
.free_none:
  mov rdi, r15
  call heap_free
.none:
  xor eax, eax
  EPILOG
ENDPROC recovery_pending

EXPORT of_recovery_data_path, recovery_data_path
EXPORT of_recovery_note, recovery_note
EXPORT of_recovery_clear, recovery_clear
EXPORT of_recovery_pending, recovery_pending
