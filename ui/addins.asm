; Which add-ins are turned off, and "APP plugin list | enable | disable".
; Only the plugins shipped with a release are known: others are not loaded
; before there is a sandbox for them (PLAN.md, 3.7).
%include "inc/abi.inc"
extern pal_getenv
extern pal_mkdir
extern pal_read_file
extern pal_write_file
extern pal_print
extern pal_eprint
extern heap_free

section .rodata
env_override: db "SEMFICE_CONFIG_DIR", 0
%ifdef WIN64
env_base:     db "APPDATA", 0
below_base:   db "/semfice", 0
%else
env_xdg:      db "XDG_CONFIG_HOME", 0
env_base:     db "HOME", 0
below_base:   db "/.config/semfice", 0
below_xdg:    db "/semfice", 0
%endif
file_name:    db "/plugins.cfg", 0
known:        db "pdf", 0, "tools", 0, 0    ; the plugins of this release
w_list:       db "list", 0
w_enable:     db "enable", 0
w_disable:    db "disable", 0
s_enabled:    db " enabled", 10, 0
s_disabled:   db " disabled", 10, 0
e_usage:      db "usage: plugin list | enable NAME | disable NAME", 10, 0
e_unknown:    db "no such plugin in this release", 10, 0
e_write:      db "cannot write the plugin settings", 10, 0

section .bss
folder:  resb 4096
cfg:     resb 4200
list:    resb 4096                ; the new settings
scratch: resb 128

section .text

; append(rdi=cursor, rsi=cstr) -> rax=cursor at the new terminator
LEAF addin_append
.copy:
  mov al, [rsi]
  mov [rdi], al
  test al, al
  jz .done
  inc rdi
  inc rsi
  jmp .copy
.done:
  mov rax, rdi
  ret

LEAF addin_same                   ; rdi, rsi -> eax=1 if equal strings
.next:
  mov al, [rdi]
  cmp al, [rsi]
  jne .no
  inc rdi
  inc rsi
  test al, al
  jnz .next
  mov eax, 1
  ret
.no:
  xor eax, eax
  ret

; settings_path() -> eax=1: fills `folder` and `cfg`
PROC settings_path
  lea rdi, [env_override]
  lea rsi, [folder]
  mov edx, 3900
  call pal_getenv
  test rax, rax
  jnz .have
%ifndef WIN64
  lea rdi, [env_xdg]
  lea rsi, [folder]
  mov edx, 3900
  call pal_getenv
  test rax, rax
  jz .home
  lea rdi, [folder]
  add rdi, rax
  lea rsi, [below_xdg]
  call addin_append
  jmp .have
.home:
%endif
  lea rdi, [env_base]
  lea rsi, [folder]
  mov edx, 3900
  call pal_getenv
  test rax, rax
  jz .none
  lea rdi, [folder]
  add rdi, rax
  lea rsi, [below_base]
  call addin_append
.have:
  lea rdi, [cfg]
  lea rsi, [folder]
  call addin_append
  mov rdi, rax
  lea rsi, [file_name]
  call addin_append
  mov eax, 1
  EPILOG
.none:
  xor eax, eax
  EPILOG
ENDPROC settings_path

; config_file(rdi=name such as "/recent.txt", rsi=buffer of 4200 bytes) -> eax=1, or 0 if
; there is no place for settings
PROC config_file
  mov r12, rdi
  mov r13, rsi
  call settings_path
  test eax, eax
  jz .done
  lea rbx, [folder + 1]           ; the folder, parents first
.parent:
  mov al, [rbx]
  test al, al
  jz .leaf
  cmp al, '/'
  je .cut
  cmp al, 0x5C
  jne .on
.cut:
  mov byte [rbx], 0
  lea rdi, [folder]
  call pal_mkdir
  mov byte [rbx], '/'
.on:
  inc rbx
  jmp .parent
.leaf:
  lea rdi, [folder]
  call pal_mkdir
  mov rdi, r13
  lea rsi, [folder]
  call addin_append
  mov rdi, rax
  mov rsi, r12
  call addin_append
  mov eax, 1
.done:
  EPILOG
ENDPROC config_file

; line_is(rdi=line, rsi=end of the file, rdx=name) -> eax=1 if the line is
; exactly that name, rcx=start of the next line
LEAF line_is
  mov eax, 1
.compare:
  cmp rdi, rsi
  jae .at_end
  mov cl, [rdi]
  cmp cl, 10
  je .at_end
  cmp cl, 13
  je .skip
  cmp cl, [rdx]
  jne .differs
  inc rdx
  inc rdi
  jmp .compare
.skip:
  inc rdi
  jmp .compare
.differs:
  xor eax, eax
.drain:
  cmp rdi, rsi
  jae .done
  cmp byte [rdi], 10
  je .newline
  inc rdi
  jmp .drain
.at_end:
  cmp byte [rdx], 0
  je .newline_or_end
  xor eax, eax
.newline_or_end:
  cmp rdi, rsi
  jae .done
.newline:
  inc rdi
.done:
  mov rcx, rdi
  ret

; addin_disabled(rdi=name) -> eax=1 if the user turned it off
PROC addin_disabled
  mov r12, rdi
  call settings_path
  test eax, eax
  jz .no
  lea rdi, [cfg]
  call pal_read_file
  test rax, rax
  jz .no
  mov r13, rax                    ; the file
  lea r14, [rax + rdx]            ; its end
  mov r15, rax
  xor ebx, ebx
.line:
  cmp r15, r14
  jae .free
  mov rdi, r15
  mov rsi, r14
  mov rdx, r12
  call line_is
  mov r15, rcx
  or ebx, eax
  jmp .line
.free:
  mov rdi, r13
  call heap_free
  mov eax, ebx
  EPILOG
.no:
  xor eax, eax
  EPILOG
ENDPROC addin_disabled

; store_settings(rdi=name, esi=1 turn off) -> eax=1 written
PROC store_settings
  mov r12, rdi
  mov r13d, esi
  lea r14, [list]                 ; one name per line
  lea r15, [known]
.plugin:
  cmp byte [r15], 0
  je .write
  mov rdi, r15
  mov rsi, r12
  call addin_same
  test eax, eax
  jz .other
  mov ebx, r13d
  jmp .decided
.other:
  mov rdi, r15
  call addin_disabled
  mov ebx, eax
.decided:
  test ebx, ebx
  jz .next
  mov rdi, r14
  mov rsi, r15
  call addin_append
  mov byte [rax], 10
  lea r14, [rax + 1]
.next:
  inc r15
  cmp byte [r15 - 1], 0
  jne .next
  jmp .plugin
.write:
  call settings_path
  test eax, eax
  jz .fail
  ; make the folder, parents first
  lea rbx, [folder + 1]
.parent:
  mov al, [rbx]
  test al, al
  jz .leaf
  cmp al, '/'
  je .cut
  cmp al, 0x5C
  jne .on
.cut:
  mov byte [rbx], 0
  lea rdi, [folder]
  call pal_mkdir
  mov byte [rbx], '/'
.on:
  inc rbx
  jmp .parent
.leaf:
  lea rdi, [folder]
  call pal_mkdir
  lea rdi, [cfg]
  lea rsi, [list]
  mov rdx, r14
  sub rdx, rsi
  call pal_write_file
  EPILOG
.fail:
  xor eax, eax
  EPILOG
ENDPROC store_settings

PROC addin_print                  ; rdi=cstr to stdout
  mov rbx, rdi
  xor esi, esi
.length:
  cmp byte [rbx + rsi], 0
  je .out
  inc esi
  jmp .length
.out:
  mov rdi, rbx
  call pal_print
  EPILOG
ENDPROC addin_print

PROC addin_complain               ; rdi=cstr to stderr -> eax=1
  mov rbx, rdi
  xor esi, esi
.length:
  cmp byte [rbx + rsi], 0
  je .out
  inc esi
  jmp .length
.out:
  mov rdi, rbx
  call pal_eprint
  mov eax, 1
  EPILOG
ENDPROC addin_complain

; addin_name(edi=number) -> rax=the plugin's name or 0
LEAF addin_name
  lea rax, [known]
.plugin:
  cmp byte [rax], 0
  je .none
  test edi, edi
  jz .done
.skip:
  inc rax
  cmp byte [rax - 1], 0
  jne .skip
  dec edi
  jmp .plugin
.none:
  xor eax, eax
.done:
  ret

; addin_command(rdi=action, rsi=plugin name) -> eax=exit code, for
; "APP plugin ..."
PROC addin_command
  mov r12, rdi
  mov r14, rsi
  lea rsi, [w_list]
  call addin_same
  test eax, eax
  jnz .list
  mov r13d, 0                     ; enable
  mov rdi, r12
  lea rsi, [w_enable]
  call addin_same
  test eax, eax
  jnz .change
  mov r13d, 1
  mov rdi, r12
  lea rsi, [w_disable]
  call addin_same
  test eax, eax
  jz .usage
.change:
  cmp byte [r14], 0
  je .usage
  lea r15, [known]
.find:
  cmp byte [r15], 0
  je .unknown
  mov rdi, r15
  mov rsi, r14
  call addin_same
  test eax, eax
  jnz .found
.skip:
  inc r15
  cmp byte [r15 - 1], 0
  jne .skip
  jmp .find
.found:
  mov rdi, r14
  mov esi, r13d
  call store_settings
  test eax, eax
  jz .unwritable
  xor eax, eax
  EPILOG
.list:
  lea r15, [known]
.each:
  cmp byte [r15], 0
  je .listed
  mov rdi, r15
  call addin_print
  mov rdi, r15
  call addin_disabled
  lea rdi, [s_enabled]
  test eax, eax
  jz .state
  lea rdi, [s_disabled]
.state:
  call addin_print
.advance:
  inc r15
  cmp byte [r15 - 1], 0
  jne .advance
  jmp .each
.listed:
  xor eax, eax
  EPILOG
.usage:
  lea rdi, [e_usage]
  call addin_complain
  EPILOG
.unknown:
  lea rdi, [e_unknown]
  call addin_complain
  EPILOG
.unwritable:
  lea rdi, [e_write]
  call addin_complain
  EPILOG
ENDPROC addin_command
