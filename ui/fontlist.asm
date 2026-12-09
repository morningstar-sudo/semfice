; The TrueType families installed on this computer. Scanned once, when first
; asked for. SEMFICE_FONT_DIR replaces the system's folders.
%include "inc/abi.inc"
%include "inc/font.inc"
extern pal_getenv
extern pal_list_dir
extern pal_read_file
extern heap_alloc
extern heap_free
extern font_open
extern font_name
extern font_rights
extern fmt_dec
extern ttc_count
extern ttc_extract
extern text_set_face

%define MAX_FAMILIES 800
%define MAX_PENDING  8000
%define NAME_BYTES   64
%define PATH_BYTES   300
; a family: name, "may be embedded", one path per style (bold | italic << 1)
%define FM_NAME   0
%define FM_EMBED  NAME_BYTES
%define FM_PATHS  (NAME_BYTES + 8)
%define FM_SIZE   (FM_PATHS + 4 * PATH_BYTES)

section .rodata
env_dir:     db "SEMFICE_FONT_DIR", 0
%ifdef WIN64
env_windir:  db "WINDIR", 0
below_win:   db "/Fonts", 0
%else
dir_share:   db "/usr/share/fonts", 0
dir_local:   db "/usr/local/share/fonts", 0
env_home:    db "HOME", 0
below_dot:   db "/.fonts", 0
below_data:  db "/.local/share/fonts", 0
%endif

section .bss
alignb 8
families:    resq 1               ; FM_SIZE records
family_n:    resd 1
scanned:     resd 1
pending:     resq 1               ; {path pointer}[MAX_PENDING]: folders and files
kinds:       resq 1               ; byte each: 0 file, 1.. folder at that depth
pending_n:   resd 1
here_depth:  resd 1
here:        resb 1024            ; folder being listed
root_buf:    resb 1024
name_tmp:    resb NAME_BYTES
order:       resw MAX_FAMILIES    ; by name

section .text

; queue(rdi=path, esi=kind): remember a copy
PROC queue
  mov r12, rdi
  mov r13d, esi
  cmp dword [pending_n], MAX_PENDING
  jae .done
  xor ebx, ebx
.length:
  cmp byte [r12 + rbx], 0
  je .copy
  inc ebx
  cmp ebx, PATH_BYTES - 1
  jb .length
  jmp .done                       ; too long to keep
.copy:
  lea rdi, [rbx + 1]
  call heap_alloc
  test rax, rax
  jz .done
  mov rdi, rax
  mov rsi, r12
  lea rcx, [rbx + 1]
  rep movsb
  mov ecx, [pending_n]
  mov rdx, [pending]
  mov [rdx + rcx * 8], rax
  mov rdx, [kinds]
  mov [rdx + rcx], r13b
  inc dword [pending_n]
.done:
  EPILOG
ENDPROC queue

; entry(rdi=name, esi=is a folder): called by pal_list_dir for `here`
PROC entry, 1040
  mov r12, rdi
  mov r13d, esi
  lea rdi, [LOC]
  lea rsi, [here]
  xor ecx, ecx
.folder:
  mov al, [rsi + rcx]
  test al, al
  jz .slash
  mov [rdi + rcx], al
  inc ecx
  cmp ecx, 700
  jb .folder
  EPILOG
.slash:
  mov byte [rdi + rcx], '/'
  inc ecx
  xor edx, edx
.name:
  mov al, [r12 + rdx]
  mov [rdi + rcx], al
  test al, al
  jz .joined
  inc ecx
  inc edx
  cmp ecx, 1020
  jb .name
  EPILOG
.joined:
  test r13d, r13d
  jz .file
  mov eax, [here_depth]
  inc eax
  cmp eax, 4                      ; folders four deep are plenty
  ja .done
  mov esi, eax
  lea rdi, [LOC]
  call queue
  EPILOG
.file:
  cmp edx, 5
  jb .done
  mov eax, [r12 + rdx - 4]
  or eax, 0x20202000
  cmp eax, ".ttf"
  je .a_font
  cmp eax, ".otf"
  je .a_font
  cmp eax, ".ttc"
  jne .done
.a_font:
  xor esi, esi
  lea rdi, [LOC]
  call queue
.done:
  EPILOG
ENDPROC entry

; add_face(rdi=name of one face: "file" or "file|3" for a face of a collection)
PROC add_face, 64
  mov r12, rdi
  call font_read
  test rax, rax
  jz .done
  mov r13, rax                    ; data
  mov r14, rdx
  mov rdi, rax
  mov rsi, rdx
  call font_open
  test rax, rax
  jz .free_data
  mov r15, rax                    ; font
  mov rdi, rax
  mov esi, 1                      ; family name
  lea rdx, [name_tmp]
  mov ecx, NAME_BYTES
  call font_name
  test rax, rax
  jz .free_font
  mov rdi, r15
  call font_rights
  mov [LOC], eax                  ; may be embedded
  mov [LOC + 4], edx              ; style
  ; the family, new or known
  xor ebx, ebx
.find:
  cmp ebx, [family_n]
  jae .new
  imul rdi, rbx, FM_SIZE
  add rdi, [families]
  lea rsi, [name_tmp]
.compare:
  mov al, [rsi]
  cmp al, [rdi]
  jne .next
  inc rsi
  inc rdi
  test al, al
  jnz .compare
  jmp .found
.next:
  inc ebx
  jmp .find
.new:
  cmp ebx, MAX_FAMILIES
  jae .free_font
  imul rdi, rbx, FM_SIZE
  add rdi, [families]
  mov rdx, rdi
  mov ecx, FM_SIZE
  xor eax, eax
  rep stosb
  mov rdi, rdx
  lea rsi, [name_tmp]
  mov ecx, NAME_BYTES
  rep movsb
  mov dword [rdx + FM_EMBED], 1
  inc dword [family_n]
.found:
  imul rdi, rbx, FM_SIZE
  add rdi, [families]
  mov eax, [LOC]
  and [rdi + FM_EMBED], eax       ; every face must allow it
  imul eax, dword [LOC + 4], PATH_BYTES
  lea rdi, [rdi + rax + FM_PATHS]
  cmp byte [rdi], 0
  jne .free_font                  ; the first file of a style wins
  mov rsi, r12
.path:
  mov al, [rsi]
  mov [rdi], al
  inc rsi
  inc rdi
  test al, al
  jnz .path
.free_font:
  mov rdi, r15
  call heap_free
.free_data:
  mov rdi, r13
  call heap_free
.done:
  EPILOG
ENDPROC add_face

; font_read(rdi=face name) -> rax=a TrueType font on the heap or 0, rdx=length
PROC font_read, 16
  mov r12, rdi
  mov r13d, -1                    ; face of a collection
  xor ecx, ecx
.end:
  cmp byte [r12 + rcx], 0
  je .look
  inc ecx
  cmp ecx, PATH_BYTES
  jb .end
  jmp .fail
.look:                            ; digits after a last "|"
  mov edx, ecx
.digit:
  test edx, edx
  jz .whole
  movzx eax, byte [r12 + rdx - 1]
  dec edx
  cmp eax, '|'
  je .indexed
  sub eax, '0'
  cmp eax, 9
  jbe .digit
  jmp .whole
.indexed:
  lea eax, [rdx + 1]
  cmp eax, ecx
  jae .whole
  xor r13d, r13d
.number:
  movzx esi, byte [r12 + rax]
  sub esi, '0'
  imul r13d, r13d, 10
  add r13d, esi
  inc eax
  cmp eax, ecx
  jb .number
  mov byte [r12 + rdx], 0         ; the file name alone, for a moment
  mov [LOC], rdx
.whole:
  mov rdi, r12
  call pal_read_file
  cmp r13d, -1
  je .read
  mov rcx, [LOC]
  mov byte [r12 + rcx], '|'
.read:
  test rax, rax
  jz .fail
  mov r14, rax
  mov r15, rdx
  cmp r15, 0x4000000              ; 64 MB
  ja .drop
  cmp r13d, -1
  je .plain
  mov rdi, r14
  mov rsi, r15
  mov edx, r13d
  call ttc_extract
  mov r15, rax
  mov rbx, rdx
  mov rdi, r14
  call heap_free
  mov rax, r15
  mov rdx, rbx
  EPILOG
.plain:
  mov rax, r14
  mov rdx, r15
  EPILOG
.drop:
  mov rdi, r14
  call heap_free
.fail:
  xor eax, eax
  xor edx, edx
  EPILOG
ENDPROC font_read

; add_file(rdi=path): one face, or every face of a collection
PROC add_file, 352
  mov r12, rdi
  xor ecx, ecx
.length:
  cmp byte [r12 + rcx], 0
  je .measured
  inc ecx
  jmp .length
.measured:
  cmp ecx, 4
  jb .single
  mov eax, [r12 + rcx - 4]
  or eax, 0x20202000
  cmp eax, ".ttc"
  jne .single
  mov ebx, ecx                    ; length of the path
  mov rdi, r12
  call pal_read_file
  test rax, rax
  jz .done
  mov r14, rax
  mov rdi, rax
  mov rsi, rdx
  call ttc_count
  mov r13d, eax
  mov rdi, r14
  call heap_free
  cmp ebx, PATH_BYTES - 8
  jae .done
  lea rdi, [LOC]
  mov rsi, r12
  mov ecx, ebx
  rep movsb
  mov byte [rdi], '|'
  lea r15, [rdi + 1]              ; where the face number goes
  cmp r13d, 64
  jbe .counted
  mov r13d, 64
.counted:
  xor r14d, r14d
.face:
  cmp r14d, r13d
  jae .done
  mov rdi, r15
  mov esi, r14d
  call fmt_dec
  mov byte [rax], 0
  lea rdi, [LOC]
  call add_face
  inc r14d
  jmp .face
.single:
  mov rdi, r12
  call add_face
.done:
  EPILOG
ENDPROC add_file

; add_root(rdi=environment variable or 0, rsi=folder or the part below it)
PROC add_root
  mov r12, rsi
  xor ebx, ebx                    ; length of the first part
  test rdi, rdi
  jz .append
  lea rsi, [root_buf]
  mov edx, 600
  call pal_getenv
  test rax, rax
  jz .done
  mov rbx, rax
.append:
  lea rdi, [root_buf]
  add rdi, rbx
.copy:
  mov al, [r12]
  mov [rdi], al
  inc r12
  inc rdi
  test al, al
  jnz .copy
  lea rdi, [root_buf]
  mov esi, 1
  call queue
.done:
  EPILOG
ENDPROC add_root

; by_name(edi=a, esi=b) -> eax<0, 0, >0 comparing family names
LEAF by_name
  imul rdi, rdi, FM_SIZE
  add rdi, [families]
  imul rsi, rsi, FM_SIZE
  add rsi, [families]
.next:
  movzx eax, byte [rdi]
  movzx ecx, byte [rsi]
  inc rdi
  inc rsi
  sub eax, ecx
  jnz .done
  test ecx, ecx
  jnz .next
.done:
  ret

; fonts_scan() -> eax=families found. Does the work only once.
PROC fonts_scan, 32
  cmp dword [scanned], 0
  jne .have
  mov edi, MAX_FAMILIES * FM_SIZE
  call heap_alloc
  test rax, rax
  jz .have
  mov [families], rax
  mov edi, MAX_PENDING * 8
  call heap_alloc
  test rax, rax
  jz .have
  mov [pending], rax
  mov edi, MAX_PENDING
  call heap_alloc
  test rax, rax
  jz .have
  mov [kinds], rax
  mov dword [scanned], 1
  lea rdi, [env_dir]
  lea rsi, [root_buf]
  mov edx, 600
  call pal_getenv
  test rax, rax
  jz .system
  lea rdi, [root_buf]
  mov esi, 1
  call queue
  jmp .walk
.system:
%ifdef WIN64
  lea rdi, [env_windir]
  lea rsi, [below_win]
  call add_root
%else
  xor edi, edi
  lea rsi, [dir_share]
  call add_root
  xor edi, edi
  lea rsi, [dir_local]
  call add_root
  lea rdi, [env_home]
  lea rsi, [below_dot]
  call add_root
  lea rdi, [env_home]
  lea rsi, [below_data]
  call add_root
%endif
.walk:
  xor r12d, r12d                  ; next in the queue
.item:
  cmp r12d, [pending_n]
  jae .sort
  mov rax, [pending]
  mov r13, [rax + r12 * 8]
  mov rax, [kinds]
  movzx r14d, byte [rax + r12]
  inc r12d
  test r14d, r14d
  jz .file
  mov [here_depth], r14d
  lea rdi, [here]
  mov rsi, r13
.here:
  mov al, [rsi]
  mov [rdi], al
  inc rsi
  inc rdi
  test al, al
  jnz .here
  lea rdi, [here]
  lea rsi, [entry]
  call pal_list_dir
  jmp .drop
.file:
  mov rdi, r13
  call add_file
.drop:
  mov rdi, r13
  call heap_free
  jmp .item
.sort:                            ; insertion sort of the order
  mov rdi, [pending]
  call heap_free
  mov rdi, [kinds]
  call heap_free
  xor r12d, r12d
.insert:
  cmp r12d, [family_n]
  jae .have
  mov r13d, r12d                  ; place
.shift:
  test r13d, r13d
  jz .place
  lea rax, [order]
  movzx edi, word [rax + r13 * 2 - 2]
  mov r14d, edi
  mov esi, r12d
  call by_name
  test eax, eax
  jle .place
  lea rax, [order]
  mov [rax + r13 * 2], r14w
  dec r13d
  jmp .shift
.place:
  lea rax, [order]
  mov [rax + r13 * 2], r12w
  inc r12d
  jmp .insert
.have:
  mov eax, [family_n]
  EPILOG
ENDPROC fonts_scan

; family_record(edi=position in name order) -> rax
LEAF family_record
  lea rax, [order]
  movzx eax, word [rax + rdi * 2]
  imul rax, rax, FM_SIZE
  add rax, [families]
  ret

; fonts_name(edi=position) -> rax=zero terminated family name
LEAF fonts_name
  jmp family_record

; fonts_find(rdi=name) -> eax=position or -1
PROC fonts_find
  mov r12, rdi
  call fonts_scan
  xor r13d, r13d
.family:
  cmp r13d, [family_n]
  jae .none
  mov edi, r13d
  call family_record
  mov rsi, r12
.compare:
  mov cl, [rsi]
  cmp cl, [rax]
  jne .next
  inc rsi
  inc rax
  test cl, cl
  jnz .compare
  mov eax, r13d
  EPILOG
.next:
  inc r13d
  jmp .family
.none:
  mov eax, -1
  EPILOG
ENDPROC fonts_find

; fonts_path(edi=position, esi=style) -> rax=file of that style, else of the
; regular one, else of whichever style the family does have
LEAF fonts_path
  mov r8d, esi
  call family_record
  imul ecx, r8d, PATH_BYTES
  lea rdx, [rax + rcx + FM_PATHS]
  cmp byte [rdx], 0
  jne .have
  lea rdx, [rax + FM_PATHS]       ; regular first, then the others
  xor ecx, ecx
.other:
  cmp byte [rdx], 0
  jne .have
  add rdx, PATH_BYTES
  inc ecx
  cmp ecx, 3
  jb .other
.have:
  mov rax, rdx
  ret

; fonts_embeddable(edi=position) -> eax
LEAF fonts_embeddable
  call family_record
  mov eax, [rax + FM_EMBED]
  ret

; fonts_apply(rdi=family name or "", rsi=face files {pointer, length} x 4 for the PDF,
;             rdx=the built-in files, same shape, rcx=4 pointers to the loaded fonts)
;   -> eax: 0 done, 1 no such family, 2 shown but not for a PDF
; The document's family goes into the faces 8..11 (regular, bold, italic, bold
; italic); an empty name restores the built-in ones.
PROC fonts_apply, 48
  mov [LOC], rdi
  mov [LOC + 8], rsi
  mov [LOC + 16], rdx
  mov [LOC + 24], rcx
  xor ebx, ebx
.release:
  mov ecx, ebx
  shl ecx, 4
  mov rax, [LOC + 16]
  mov rsi, [rax + rcx]
  mov rdx, [rax + rcx + 8]
  mov rax, [LOC + 8]
  mov [rax + rcx], rsi
  mov [rax + rcx + 8], rdx
  lea edi, [rbx + 8]
  call text_set_face
  mov rax, [LOC + 24]
  mov rdi, [rax + rbx * 8]
  mov qword [rax + rbx * 8], 0
  call heap_free
  inc ebx
  cmp ebx, 4
  jb .release
  mov rdi, [LOC]
  cmp byte [rdi], 0
  je .done
  call fonts_find
  cmp eax, -1
  je .missing
  mov r12d, eax
  mov edi, eax
  call fonts_embeddable
  mov r13d, eax
  xor ebx, ebx
.face:
  mov edi, r12d
  mov esi, ebx
  call fonts_path
  cmp byte [rax], 0
  je .next
  mov rdi, rax
  call font_read
  test rax, rax
  jz .next
  mov r14, rax
  mov r15, rdx
  mov rcx, [LOC + 24]
  mov [rcx + rbx * 8], rax
  lea edi, [rbx + 8]
  mov rsi, rax
  call text_set_face
  test r13d, r13d
  jz .next
  mov ecx, ebx
  shl ecx, 4
  mov rax, [LOC + 8]
  mov [rax + rcx], r14
  mov [rax + rcx + 8], r15
.next:
  inc ebx
  cmp ebx, 4
  jb .face
  xor eax, eax
  test r13d, r13d
  jnz .out
  mov eax, 2
  jmp .out
.missing:
  mov eax, 1
  jmp .out
.done:
  xor eax, eax
.out:
  EPILOG
ENDPROC fonts_apply

EXPORT of_fonts_scan, fonts_scan
EXPORT of_fonts_name, fonts_name
EXPORT of_fonts_find, fonts_find
EXPORT of_fonts_path, fonts_path
EXPORT of_fonts_embeddable, fonts_embeddable
