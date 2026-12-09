; The files opened or saved last, kept in <config folder>/recent.txt, one path a line,
; newest first.
;   recent_watch(rdi=the file name now): notes it when it is new (call it every redraw)
;   recent_count() -> eax
;   recent_get(edi=number) -> rax=path, or 0
%include "inc/abi.inc"
extern config_file
extern pal_read_file
extern pal_write_file
extern heap_free

%define MAX_RECENT 6
%define PATH_MAX   520

section .rodata
recent_name: db "/recent.txt", 0

section .bss
alignb 8
paths:       resb MAX_RECENT * PATH_MAX
count:       resd 1
loaded:      resd 1
last:        resb PATH_MAX            ; what recent_watch saw last
file:        resb 4200
out:         resb MAX_RECENT * (PATH_MAX + 1) + 16

section .text

; copy(rdi=to, rsi=from) -> rax=the terminator in `to`; stops at PATH_MAX - 1
LEAF copy
  mov ecx, PATH_MAX - 1
.next:
  mov al, [rsi]
  mov [rdi], al
  test al, al
  jz .done
  inc rsi
  inc rdi
  dec ecx
  jnz .next
  mov byte [rdi], 0
.done:
  mov rax, rdi
  ret

; same(rdi, rsi) -> eax=1 if equal
LEAF same
.next:
  mov al, [rdi]
  cmp al, [rsi]
  jne .no
  test al, al
  jz .yes
  inc rdi
  inc rsi
  jmp .next
.yes:
  mov eax, 1
  ret
.no:
  xor eax, eax
  ret

; load_list(): once
PROC load_list
  cmp dword [loaded], 0
  jne .done
  mov dword [loaded], 1
  lea rdi, [recent_name]
  lea rsi, [file]
  call config_file
  test eax, eax
  jz .done
  lea rdi, [file]
  call pal_read_file
  test rax, rax
  jz .done
  mov r12, rax                    ; the text
  lea r13, [rax + rdx]
  mov r14, r12
.line:
  cmp dword [count], MAX_RECENT
  jae .free
  cmp r14, r13
  jae .free
  mov r15, r14                    ; where the line ends
.end:
  cmp r15, r13
  jae .have
  cmp byte [r15], 10
  je .have
  cmp byte [r15], 13
  je .have
  inc r15
  jmp .end
.have:
  mov rcx, r15
  sub rcx, r14
  jz .next
  cmp rcx, PATH_MAX - 1
  jae .next
  mov eax, [count]
  imul rdi, rax, PATH_MAX
  lea rdx, [paths]
  add rdi, rdx
  mov rsi, r14
  rep movsb
  mov byte [rdi], 0
  inc dword [count]
.next:
  lea r14, [r15 + 1]
  jmp .line
.free:
  mov rdi, r12
  call heap_free
.done:
  EPILOG
ENDPROC load_list

; save_list()
PROC save_list
  lea rdi, [recent_name]
  lea rsi, [file]
  call config_file
  test eax, eax
  jz .done
  lea rdi, [out]
  xor r12d, r12d
.each:
  cmp r12d, [count]
  jae .write
  imul rsi, r12, PATH_MAX
  lea rax, [paths]
  add rsi, rax
  call copy
  mov byte [rax], 10
  lea rdi, [rax + 1]
  inc r12d
  jmp .each
.write:
  lea rsi, [out]
  mov rdx, rdi
  sub rdx, rsi
  lea rdi, [file]
  call pal_write_file
.done:
  EPILOG
ENDPROC save_list

; recent_note(rdi=path): first in the list now
PROC recent_note
  mov r12, rdi
  cmp byte [rdi], 0
  je .done
  call load_list
  xor r13d, r13d                  ; where it is in the list already
.find:
  cmp r13d, [count]
  jae .absent
  imul rdi, r13, PATH_MAX
  lea rax, [paths]
  add rdi, rax
  mov rsi, r12
  call same
  test eax, eax
  jnz .present
  inc r13d
  jmp .find
.absent:
  cmp dword [count], MAX_RECENT
  jae .full
  inc dword [count]
.full:
  mov r13d, [count]
  dec r13d                        ; the last place goes: everything moves down
.present:
  ; paths[1 .. r13] = paths[0 .. r13 - 1]
  imul rcx, r13, PATH_MAX
  test rcx, rcx
  jz .put
  lea rdx, [paths]
  lea rdi, [rdx + rcx + PATH_MAX - 1]
  lea rsi, [rdx + rcx - 1]
  std
  rep movsb
  cld
.put:
  lea rdi, [paths]
  mov rsi, r12
  call copy
  call save_list
.done:
  EPILOG
ENDPROC recent_note

; recent_watch(rdi=the file name now)
PROC recent_watch
  mov r12, rdi
  lea rsi, [last]
  call same
  test eax, eax
  jnz .done
  lea rdi, [last]
  mov rsi, r12
  call copy
  mov rdi, r12
  call recent_note
.done:
  EPILOG
ENDPROC recent_watch

; recent_count() -> eax
PROC recent_count
  call load_list
  mov eax, [count]
  EPILOG
ENDPROC recent_count

; recent_get(edi=number) -> rax=path, or 0
PROC recent_get
  mov ebx, edi
  call load_list
  xor eax, eax
  cmp ebx, [count]
  jae .done
  imul rax, rbx, PATH_MAX
  lea rcx, [paths]
  add rax, rcx
.done:
  EPILOG
ENDPROC recent_get

; recent_copy(edi=number, rsi=buffer of 4200 bytes) -> eax=1 if there is such a file
PROC recent_copy
  mov r12, rsi
  call recent_get
  test rax, rax
  jz .none
  mov rsi, rax
  mov rdi, r12
.copy:
  mov al, [rsi]
  mov [rdi], al
  inc rsi
  inc rdi
  test al, al
  jnz .copy
  mov eax, 1
  EPILOG
.none:
  xor eax, eax
  EPILOG
ENDPROC recent_copy

EXPORT of_recent_note, recent_note
EXPORT of_recent_count, recent_count
EXPORT of_recent_get, recent_get
