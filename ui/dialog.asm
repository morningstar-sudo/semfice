; Self-drawn modal dialogs: file open, save as, and the two questions.
; Drawing and input share one geometry.
%include "inc/abi.inc"
%include "inc/gfx.inc"
%include "inc/ui.inc"
extern cmd_rect
extern cmd_text
extern cmd_font_size
extern cmd_clip_push
extern cmd_clip_pop
extern text_measure
extern utf8_encode
extern pal_list_dir
extern pal_stat
extern pal_cwd
extern pal_sep
extern pal_file_dialog
extern g_tokens

%define MAX_ENTRIES 1000
%define ENTRY_SIZE  264           ; is_dir byte, name
%define NAME_MAX    255
%define DIR_MAX     2048
%define PATH_MAX    2600
%define ROW_H       22
%define FONT        14

; button ids returned by hit testing
%define B_OK     1
%define B_CANCEL 2
%define B_OTHER  3                ; "Don't save" / "No"
%define B_UP     4

section .rodata
t_open:    db "Open", 0
t_saveas:  db "Save as", 0
t_unsaved: db "Save the changes to this document?", 0
t_replace: db "That file already exists. Replace it?", 0
b_open:    db "Open", 0
b_save:    db "Save", 0
b_cancel:  db "Cancel", 0
b_dont:    db "Don't save", 0
b_yes:     db "Replace", 0
b_no:      db "No", 0
b_up:      db "Up", 0
t_name:    db "File name:", 0
m_missing: db "No file with that name", 0
m_baddir:  db "This folder cannot be read", 0
slash_sfx: db "/", 0
ext_adoc:  db ".docf", 0
dotdot:    db "..", 0

section .bss
alignb 8
extension: resq 1                 ; 5 characters, ".docf" when unset
kind:      resd 1                 ; DLG_*
view_w:    resd 1
view_h:    resd 1
count:     resd 1
selected:  resd 1
scroll:    resd 1
name_len:  resd 1
alignb 8
message:   resq 1
name:      resb NAME_MAX * 8 + 8
folder:    resb DIR_MAX
path:      resb PATH_MAX + 2048
entries:   resb MAX_ENTRIES * ENTRY_SIZE
swapbuf:   resb ENTRY_SIZE

section .text

; dlg_set_extension(rdi=".xxxx"): added to names saved without one
LEAF dlg_set_extension
  mov [extension], rdi
  ret

; dlg_native(edi=DLG_OPEN or DLG_SAVE, rsi=current path) -> eax: -1 to use
; the dialog drawn here, else DLG_ACCEPT (path in dlg_path) or DLG_CANCEL
PROC dlg_native
  xor eax, eax
  cmp edi, DLG_SAVE
  sete al
  mov edi, eax
  xor edx, edx
  mov rax, [extension]
  test rax, rax
  jz .kind_known
  cmp word [rax + 1], "bm"        ; ".bmp" pictures
  jne .office
  mov edx, 3
  jmp .kind_known
.office:
  mov edx, 1                      ; ".pptf" slides
  cmp word [rax + 1], "pp"
  je .kind_known
  mov edx, 2                      ; ".excf" spreadsheet
  cmp word [rax + 1], "ex"
  je .kind_known
  xor edx, edx
.kind_known:
  lea rcx, [path]
  mov r8d, PATH_MAX
  call pal_file_dialog
  cmp eax, -1
  je .done
  mov ecx, eax
  mov eax, DLG_CANCEL
  test ecx, ecx
  jz .done
  mov eax, DLG_ACCEPT
.done:
  EPILOG
ENDPROC dlg_native

; dlg_active() -> eax=DLG_* or 0
LEAF dlg_active
  mov eax, [kind]
  ret

; dlg_path() -> rax=chosen file (valid after DLG_ACCEPT)
LEAF dlg_path
  lea rax, [path]
  ret

; dlg_set_view(edi=width, esi=height)
LEAF dlg_set_view
  mov [view_w], edi
  mov [view_h], esi
  ret

; str_len(rdi) -> rax
LEAF str_len
  xor eax, eax
.loop:
  cmp byte [rdi + rax], 0
  je .done
  inc rax
  jmp .loop
.done:
  ret

; str_copy(rdi=destination, rsi=source, rdx=capacity including NUL)
;   -> rax=end (points at the NUL)
LEAF str_copy
  mov rax, rdi
.loop:
  cmp rdx, 1
  jbe .end
  mov cl, [rsi]
  test cl, cl
  jz .end
  mov [rax], cl
  inc rax
  inc rsi
  dec rdx
  jmp .loop
.end:
  mov byte [rax], 0
  ret

; before(rdi=entry, rsi=entry) -> eax=1 if the first sorts first:
; folders, then names ignoring ASCII case
LEAF before
  mov al, [rdi]
  cmp al, [rsi]
  ja .yes
  jb .no
  inc rdi
  inc rsi
.char:
  mov al, [rdi]
  mov cl, [rsi]
  cmp al, 'A'
  jb .a_done
  cmp al, 'Z'
  ja .a_done
  add al, 32
.a_done:
  cmp cl, 'A'
  jb .c_done
  cmp cl, 'Z'
  ja .c_done
  add cl, 32
.c_done:
  cmp al, cl
  jb .yes
  ja .no
  test al, al
  jz .no
  inc rdi
  inc rsi
  jmp .char
.yes:
  mov eax, 1
  ret
.no:
  xor eax, eax
  ret

; add_entry(rdi=name, esi=is directory): keeps the list sorted
PROC add_entry
  mov r12, rdi
  mov r13d, esi
  mov eax, [count]
  cmp eax, MAX_ENTRIES
  jae .done
  imul rbx, rax, ENTRY_SIZE
  lea rcx, [entries]
  add rbx, rcx                    ; new slot
  mov [rbx], r13b
  lea rdi, [rbx + 1]
  mov rsi, r12
  mov edx, ENTRY_SIZE - 1
  call str_copy
  inc dword [count]
  mov r14d, [count]
  dec r14d                        ; its index
.sift:
  test r14d, r14d
  jz .done
  mov rdi, rbx
  lea rsi, [rbx - ENTRY_SIZE]
  call before
  test eax, eax
  jz .done
  lea rdi, [swapbuf]
  mov rsi, rbx
  mov ecx, ENTRY_SIZE
  rep movsb
  mov rdi, rbx
  lea rsi, [rbx - ENTRY_SIZE]
  mov ecx, ENTRY_SIZE
  rep movsb
  lea rdi, [rbx - ENTRY_SIZE]
  lea rsi, [swapbuf]
  mov ecx, ENTRY_SIZE
  rep movsb
  sub rbx, ENTRY_SIZE
  dec r14d
  jmp .sift
.done:
  EPILOG
ENDPROC add_entry

; relist(): read `folder`
PROC relist
  mov dword [count], 0
  mov dword [selected], -1
  mov dword [scroll], 0
  lea rdi, [folder]
  lea rsi, [add_entry]
  call pal_list_dir
  test eax, eax
  jnz .done
  lea rax, [m_baddir]
  mov [message], rax
.done:
  EPILOG
ENDPROC relist

; is_sep(al) -> ZF set for either separator
%macro IS_SEP 1
  cmp %1, '/'
  je %%yes
  cmp %1, '\'
%%yes:
%endmacro

; go_up(): the parent folder; a root stays itself
PROC go_up
  lea rbx, [folder]
  mov rdi, rbx
  call str_len
  test rax, rax
  jz .done
  mov rcx, rax
  dec rcx
.find:
  test rcx, rcx
  jz .at_start
  mov al, [rbx + rcx - 1]
  IS_SEP al
  je .found
  dec rcx
  jmp .find
.found:
  ; keep the separator of a root ("/" or "C:\")
  cmp rcx, 1
  je .cut
  cmp rcx, 3
  jne .strip
  cmp byte [rbx + 1], ':'
  je .cut
.strip:
  dec rcx
.cut:
  mov byte [rbx + rcx], 0
.at_start:
  call relist
.done:
  EPILOG
ENDPROC go_up

; dlg_open(edi=DLG_*, rsi=file path to start from, or "")
PROC dlg_open
  mov r12d, edi
  mov r13, rsi
  mov [kind], r12d
  mov qword [message], 0
  cmp r12d, DLG_UNSAVED
  jae .done
  mov dword [name_len], 0
  ; folder and name of the starting path
  mov rdi, r13
  call str_len
  mov r14, rax                    ; length
  mov r15, rax
.split:
  test r15, r15
  jz .no_folder
  mov al, [r13 + r15 - 1]
  IS_SEP al
  je .has_folder
  dec r15
  jmp .split
.has_folder:
  lea rdi, [folder]
  mov rsi, r13
  lea rdx, [r15 + 1]              ; including the separator
  mov rax, DIR_MAX
  cmp rdx, rax
  cmova rdx, rax
  call str_copy
  ; drop the trailing separator unless it is a root
  lea rbx, [folder]
  mov rdi, rbx
  call str_len
  cmp rax, 1
  jbe .name
  cmp rax, 3
  jne .trim
  cmp byte [rbx + 1], ':'
  je .name
.trim:
  mov cl, [rbx + rax - 1]
  IS_SEP cl
  jne .name
  mov byte [rbx + rax - 1], 0
  jmp .name
.no_folder:
  lea rdi, [folder]
  mov esi, DIR_MAX
  call pal_cwd
  test rax, rax
  jnz .name
  mov word [folder], "."
.name:
  cmp r12d, DLG_SAVE
  jne .list
  lea rdi, [name]
  lea rsi, [r13 + r15]
  mov edx, NAME_MAX
  call str_copy
  lea rcx, [name]
  sub rax, rcx
  mov [name_len], eax
.list:
  call relist
.done:
  EPILOG
ENDPROC dlg_open

; resolve(): path = the typed name, relative to `folder` unless absolute
PROC resolve
  mov eax, [name_len]
  lea rcx, [name]
  mov byte [rcx + rax], 0
  mov al, [name]
  IS_SEP al
  je .absolute
  cmp byte [name + 1], ':'
  je .absolute
  lea rdi, [path]
  lea rsi, [folder]
  mov edx, DIR_MAX
  call str_copy
  mov rbx, rax                    ; end
  lea rcx, [path]
  cmp rbx, rcx
  je .join
  mov al, [rbx - 1]
  IS_SEP al
  je .join
  call pal_sep
  mov [rbx], al
  inc rbx
.join:
  mov rdi, rbx
  lea rsi, [name]
  mov edx, PATH_MAX - DIR_MAX
  call str_copy
  EPILOG
.absolute:
  lea rdi, [path]
  lea rsi, [name]
  mov edx, PATH_MAX
  call str_copy
  EPILOG
ENDPROC resolve

; activate() -> eax=DLG_PENDING or DLG_ACCEPT: Enter, or the OK button
PROC activate
  mov qword [message], 0
  cmp dword [name_len], 0
  jne .named
  mov eax, [selected]             ; a folder highlighted in the list
  cmp eax, -1
  je .pending
  imul rax, rax, ENTRY_SIZE
  lea rbx, [entries]
  add rbx, rax
  lea rdi, [name]
  lea rsi, [rbx + 1]
  mov edx, NAME_MAX
  call str_copy
  lea rcx, [name]
  sub rax, rcx
  mov [name_len], eax
.named:
  cmp dword [name_len], 2
  jne .not_up
  cmp word [name], ".."
  jne .not_up
  mov dword [name_len], 0
  call go_up
  jmp .pending
.not_up:
  call resolve
  lea rdi, [path]
  call pal_stat
  cmp eax, 2
  jne .file
  lea rdi, [folder]               ; enter the folder
  lea rsi, [path]
  mov edx, DIR_MAX
  call str_copy
  lea rbx, [folder]
  mov rdi, rbx
  call str_len
  cmp rax, 3
  jbe .entered
  mov cl, [rbx + rax - 1]
  IS_SEP cl
  jne .entered
  mov byte [rbx + rax - 1], 0
.entered:
  mov dword [name_len], 0
  call relist
  jmp .pending
.file:
  cmp dword [kind], DLG_SAVE
  je .saving
  cmp eax, 1
  je .accept
  lea rax, [m_missing]
  mov [message], rax
  jmp .pending
.saving:
  ; without an extension the file becomes a document
  lea rbx, [name]
  mov ecx, [name_len]
.dot:
  test ecx, ecx
  jz .extend
  dec ecx
  mov al, [rbx + rcx]
  IS_SEP al
  je .extend
  cmp al, '.'
  jne .dot
  jmp .exists
.extend:
  mov eax, [name_len]
  cmp eax, NAME_MAX - 6
  ja .exists
  lea rdi, [rbx + rax]
  mov rsi, [extension]
  test rsi, rsi
  jnz .chosen
  lea rsi, [ext_adoc]
.chosen:
  mov edx, 6
  call str_copy
  add dword [name_len], 5
  call resolve
.exists:
  lea rdi, [path]
  call pal_stat
  cmp eax, 2
  je .pending
  test eax, eax
  jz .accept
  mov dword [kind], DLG_REPLACE
.pending:
  xor eax, eax
  EPILOG
.accept:
  mov dword [kind], 0
  mov eax, DLG_ACCEPT
  EPILOG
ENDPROC activate

; press(edi=button) -> eax=DLG_PENDING / ACCEPT / CANCEL / OTHER
PROC press
  mov ebx, edi
  cmp ebx, B_UP
  jne .not_up
  mov dword [name_len], 0
  call go_up
  jmp .pending
.not_up:
  cmp dword [kind], DLG_UNSAVED
  je .question
  cmp dword [kind], DLG_REPLACE
  je .replace
  cmp ebx, B_OK
  jne .cancel
  call activate
  EPILOG
.question:
  cmp ebx, B_CANCEL
  je .cancel
  mov dword [kind], 0
  mov eax, DLG_ACCEPT
  cmp ebx, B_OK
  je .done
  mov eax, DLG_OTHER
  EPILOG
.replace:
  cmp ebx, B_OK
  jne .back
  mov dword [kind], 0
  mov eax, DLG_ACCEPT
  EPILOG
.back:
  mov dword [kind], DLG_SAVE
.pending:
  xor eax, eax
.done:
  EPILOG
.cancel:
  mov dword [kind], 0
  mov eax, DLG_CANCEL
  EPILOG
ENDPROC press

; dlg_char(edi=code point): typing a file name
PROC dlg_char
  mov r12d, edi
  cmp dword [kind], DLG_UNSAVED
  jae .done
  cmp r12d, 32
  jb .done
  mov eax, [name_len]
  cmp eax, NAME_MAX - 8
  jae .done
  lea rsi, [name]
  add rsi, rax
  mov edi, r12d
  call utf8_encode
  add [name_len], eax
  mov qword [message], 0
.done:
  EPILOG
ENDPROC dlg_char

; show_selected(): copy a selected file name into the field, keep it visible
PROC show_selected
  cmp dword [selected], -1
  je .done
  call visible_rows
  mov r12d, eax
  mov eax, [selected]
  mov ecx, [scroll]
  cmp eax, ecx
  cmovl ecx, eax
  mov edx, eax
  sub edx, r12d
  inc edx
  cmp ecx, edx
  cmovl ecx, edx
  mov [scroll], ecx
  mov eax, [selected]
  imul rax, rax, ENTRY_SIZE
  lea rbx, [entries]
  add rbx, rax
  mov dword [name_len], 0
  cmp byte [rbx], 0
  jne .done                       ; a folder: Enter uses the selection
  lea rdi, [name]
  lea rsi, [rbx + 1]
  mov edx, NAME_MAX - 8
  call str_copy
  lea rcx, [name]
  sub rax, rcx
  mov [name_len], eax
.done:
  EPILOG
ENDPROC show_selected

; dlg_key(edi=K_*) -> eax=result
PROC dlg_key
  mov ebx, edi
  cmp ebx, K_ESCAPE
  jne .not_escape
  mov edi, B_CANCEL
  call press
  EPILOG
.not_escape:
  cmp ebx, K_ENTER
  jne .not_enter
  mov edi, B_OK
  call press
  EPILOG
.not_enter:
  cmp dword [kind], DLG_UNSAVED
  jae .pending
  cmp ebx, K_BACK
  je .back
  cmp ebx, K_DOWN
  je .down
  cmp ebx, K_UP
  je .up
  jmp .pending
.back:
  mov ecx, [name_len]
  test ecx, ecx
  jz .parent
  lea rax, [name]
.trim:
  dec ecx
  jz .trimmed
  mov dl, [rax + rcx]
  and dl, 0xC0
  cmp dl, 0x80
  je .trim
.trimmed:
  mov [name_len], ecx
  jmp .pending
.parent:
  cmp dword [kind], DLG_OPEN
  jne .pending
  call go_up
  jmp .pending
.down:
  mov eax, [selected]
  inc eax
  cmp eax, [count]
  jge .pending
  jmp .select
.up:
  mov eax, [selected]
  dec eax
  js .pending
.select:
  mov [selected], eax
  call show_selected
.pending:
  xor eax, eax
  EPILOG
ENDPROC dlg_key

; dlg_wheel(edi=notches)
PROC dlg_wheel
  imul edi, edi, -3
  add edi, [scroll]
  call visible_rows
  mov ecx, [count]
  sub ecx, eax
  cmp edi, ecx
  cmovg edi, ecx
  xor eax, eax
  test edi, edi
  cmovs edi, eax
  mov [scroll], edi
  EPILOG
ENDPROC dlg_wheel

; ---- geometry
; file box: 40 px inside the window. question box: 460 x 130, centred.
LEAF box                          ; -> eax=x, edx=y, ecx=w, r8d=h
  cmp dword [kind], DLG_UNSAVED
  jae .question
  mov eax, 40
  mov edx, 40
  mov ecx, [view_w]
  sub ecx, 80
  mov r8d, [view_h]
  sub r8d, 80
  ret
.question:
  mov ecx, 460
  mov r8d, 130
  mov eax, [view_w]
  sub eax, ecx
  sar eax, 1
  mov edx, [view_h]
  sub edx, r8d
  sar edx, 1
  ret

LEAF visible_rows                 ; -> eax (preserves edi, esi)
  mov eax, [view_h]
  sub eax, 80 + 62 + 78
  jns .positive
  xor eax, eax
.positive:
  xor edx, edx
  mov ecx, ROW_H
  div ecx
  test eax, eax
  jnz .done
  inc eax
.done:
  ret

; button_rect(edi=B_*) -> eax=x, edx=y ; every button is 96 x 28
PROC button_rect
  mov r12d, edi
  call box
  mov r13d, eax
  mov r14d, edx
  add edx, r8d
  sub edx, 40                     ; bottom row
  add eax, ecx
  cmp r12d, B_UP
  jne .not_up
  lea eax, [r13 + 12]
  EPILOG
.not_up:
  sub eax, 108                    ; right-most: Cancel
  cmp r12d, B_CANCEL
  je .done
  sub eax, 104
  cmp dword [kind], DLG_UNSAVED
  jb .done                        ; file box: OK next to Cancel
  cmp r12d, B_OTHER
  je .done
  sub eax, 104                    ; question: Save, Don't save, Cancel
.done:
  EPILOG
ENDPROC button_rect

; has_button(edi=B_*) -> eax=1 if the current dialog shows it
LEAF has_button
  mov eax, 1
  cmp edi, B_UP
  jne .not_up
  cmp dword [kind], DLG_UNSAVED
  jb .done
  jmp .no
.not_up:
  cmp edi, B_OTHER
  jne .done
  cmp dword [kind], DLG_UNSAVED
  je .done
.no:
  xor eax, eax
.done:
  ret

; label_of(edi=B_*) -> rax=text
LEAF label_of
  lea rax, [b_cancel]
  cmp edi, B_CANCEL
  je .cancel
  cmp edi, B_UP
  jne .not_up
  lea rax, [b_up]
  ret
.not_up:
  cmp edi, B_OTHER
  jne .ok
  lea rax, [b_dont]
  ret
.ok:
  lea rax, [b_open]
  cmp dword [kind], DLG_OPEN
  je .done
  lea rax, [b_save]
  cmp dword [kind], DLG_REPLACE
  jne .done
  lea rax, [b_yes]
.done:
  ret
.cancel:
  cmp dword [kind], DLG_REPLACE
  jne .done
  lea rax, [b_no]
  ret

; dlg_click(edi=x, esi=y) -> eax=result
PROC dlg_click, 16
  mov r12d, edi
  mov r13d, esi
  mov ebx, B_OK
.button:
  mov edi, ebx
  call has_button
  test eax, eax
  jz .next_button
  mov edi, ebx
  call button_rect
  cmp r12d, eax
  jl .next_button
  add eax, 96
  cmp r12d, eax
  jge .next_button
  cmp r13d, edx
  jl .next_button
  add edx, 28
  cmp r13d, edx
  jge .next_button
  mov edi, ebx
  call press
  EPILOG
.next_button:
  inc ebx
  cmp ebx, B_UP
  jbe .button
  cmp dword [kind], DLG_UNSAVED
  jae .pending
  ; a row of the list
  call box
  mov r14d, eax                   ; box x
  add r14d, ecx
  cmp r12d, r14d
  jge .pending
  cmp r12d, eax
  jl .pending
  add edx, 62                     ; list top
  mov eax, r13d
  sub eax, edx
  js .pending
  xor edx, edx
  mov ecx, ROW_H
  div ecx
  mov r14d, eax                   ; visible row
  call visible_rows
  cmp r14d, eax
  jae .pending
  add r14d, [scroll]
  cmp r14d, [count]
  jge .pending
  cmp r14d, [selected]
  je .again
  mov [selected], r14d
  call show_selected
  jmp .pending
.again:                           ; clicking the selection opens it
  call activate
  EPILOG
.pending:
  xor eax, eax
  EPILOG
ENDPROC dlg_click

; ---- drawing
%define D_CMDS LOC
%define D_X    LOC + 8
%define D_Y    LOC + 12
%define D_W    LOC + 16
%define D_H    LOC + 20
%define D_ROW  LOC + 24
%define D_I    LOC + 28

%macro RECT 5                     ; x, y, w, h, token
  mov esi, %1
  mov edx, %2
  mov ecx, %3
  mov r8d, %4
  mov r9d, [g_tokens + %5 * 4]
  mov rdi, [D_CMDS]
  call cmd_rect
%endmacro

; text_at(rdi=cmds, rsi=text, edx=x, ecx=baseline, r8d=token) -> eax=width
PROC text_at
  mov rbx, rdi
  mov r12, rsi
  mov r13d, edx
  mov r14d, ecx
  mov r15d, r8d
  mov rdi, rsi
  call str_len
  mov rdi, rbx
  mov esi, r13d
  mov edx, r14d
  mov rcx, r12
  mov r8, rax
  lea r9, [g_tokens]
  mov r9d, [r9 + r15 * 4]
  call cmd_text
  mov rdi, r12
  call str_len
  mov rdi, r12
  mov rsi, rax
  mov edx, FONT
  call text_measure
  EPILOG
ENDPROC text_at

%macro TEXT 4                     ; string, x, baseline, token
  mov rsi, %1
  mov edx, %2
  mov ecx, %3
  mov r8d, %4
  mov rdi, [D_CMDS]
  call text_at
%endmacro

; dlg_draw(rdi=command buffer, esi=width, edx=height)
PROC dlg_draw, 48
  mov [D_CMDS], rdi
  mov [view_w], esi
  mov [view_h], edx
  cmp dword [kind], 0
  je .done
  mov esi, FONT
  call cmd_font_size
  call box
  mov [D_X], eax
  mov [D_Y], edx
  mov [D_W], ecx
  mov [D_H], r8d
  mov eax, [D_X]
  dec eax
  mov ebx, [D_Y]
  dec ebx
  mov r12d, [D_W]
  add r12d, 2
  mov r13d, [D_H]
  add r13d, 2
  RECT eax, ebx, r12d, r13d, TK_ACCENT
  RECT [D_X], [D_Y], [D_W], [D_H], TK_RIBBON

  mov ebx, [D_X]
  add ebx, 12                     ; left margin
  mov eax, [D_Y]
  add eax, 22
  mov r12d, eax
  cmp dword [kind], DLG_UNSAVED
  je .unsaved
  cmp dword [kind], DLG_REPLACE
  je .replace
  lea rax, [t_open]
  cmp dword [kind], DLG_OPEN
  je .title
  lea rax, [t_saveas]
.title:
  TEXT rax, ebx, r12d, TK_ACCENT
  mov eax, [D_Y]
  add eax, 44
  mov r12d, eax
  lea rax, [folder]
  TEXT rax, ebx, r12d, TK_MUTED

  ; the list
  mov eax, [D_Y]
  add eax, 62
  mov [D_ROW], eax
  call visible_rows
  imul eax, eax, ROW_H
  mov r12d, eax                   ; list height
  mov r13d, [D_W]
  sub r13d, 24
  RECT ebx, [D_ROW], r13d, r12d, TK_PAPER
  mov rdi, [D_CMDS]
  mov esi, ebx
  mov edx, [D_ROW]
  mov ecx, r13d
  mov r8d, r12d
  call cmd_clip_push
  call visible_rows
  mov r14d, eax                   ; rows
  mov eax, [scroll]
  mov [D_I], eax
.row:
  test r14d, r14d
  jz .rows_done
  mov eax, [D_I]
  cmp eax, [count]
  jge .rows_done
  cmp eax, [selected]
  jne .plain_row
  RECT ebx, [D_ROW], r13d, ROW_H, TK_SELECTION
.plain_row:
  mov eax, [D_I]
  imul rax, rax, ENTRY_SIZE
  lea r15, [entries]
  add r15, rax
  mov eax, [D_ROW]
  add eax, 16
  mov r12d, eax
  lea eax, [rbx + 6]
  mov [D_H], eax
  lea rax, [r15 + 1]
  mov esi, TK_INK
  cmp byte [r15], 0
  je .file_row
  mov esi, TK_ACCENT              ; folders in the accent colour
.file_row:
  mov r8d, esi
  mov rsi, rax
  mov edx, [D_H]
  mov ecx, r12d
  mov rdi, [D_CMDS]
  call text_at
  cmp byte [r15], 0
  je .row_next
  mov r15d, eax
  add r15d, [D_H]
  lea rax, [slash_sfx]
  TEXT rax, r15d, r12d, TK_ACCENT
.row_next:
  add dword [D_ROW], ROW_H
  inc dword [D_I]
  dec r14d
  jmp .row
.rows_done:
  mov rdi, [D_CMDS]
  call cmd_clip_pop

  ; name field
  call box
  mov [D_H], r8d
  mov eax, [D_Y]
  add eax, [D_H]
  sub eax, 72
  mov r12d, eax                   ; field top
  add eax, 17
  mov r14d, eax                   ; baseline
  lea rax, [t_name]
  TEXT rax, ebx, r14d, TK_RIBBON_INK
  mov r15d, ebx
  add r15d, eax
  add r15d, 8
  mov r13d, [D_X]
  add r13d, [D_W]
  sub r13d, r15d
  sub r13d, 12
  RECT r15d, r12d, r13d, 24, TK_PAPER
  mov eax, [name_len]
  lea rcx, [name]
  mov byte [rcx + rax], 0
  add r15d, 4
  lea rax, [name]
  TEXT rax, r15d, r14d, TK_INK
  add r15d, eax
  mov eax, r12d
  add eax, 4
  mov r14d, eax
  RECT r15d, r14d, 2, 16, TK_ACCENT
  mov rax, [message]
  test rax, rax
  jz .buttons
  mov ecx, [D_Y]
  add ecx, [D_H]
  sub ecx, 22
  mov edx, [D_X]
  add edx, 120
  mov r8d, TK_ACCENT
  mov rsi, rax
  mov rdi, [D_CMDS]
  call text_at
  jmp .buttons

.unsaved:
  lea rax, [t_unsaved]
  jmp .ask
.replace:
  lea rax, [t_replace]
.ask:
  mov r13d, [D_Y]
  add r13d, 40
  TEXT rax, ebx, r13d, TK_RIBBON_INK
.buttons:
  mov ebx, B_OK
.button:
  mov edi, ebx
  call has_button
  test eax, eax
  jz .next_button
  mov edi, ebx
  call button_rect
  mov r12d, eax
  mov r13d, edx
  RECT r12d, r13d, 96, 28, TK_HOVER
  mov edi, ebx
  call label_of
  mov r14, rax
  mov rdi, rax
  call str_len
  mov rdi, r14
  mov rsi, rax
  mov edx, FONT
  call text_measure
  mov r15d, 96
  sub r15d, eax
  sar r15d, 1
  add r15d, r12d
  add r13d, 19
  TEXT r14, r15d, r13d, TK_RIBBON_INK
.next_button:
  inc ebx
  cmp ebx, B_UP
  jbe .button
.done:
  EPILOG
ENDPROC dlg_draw
