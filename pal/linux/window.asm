; Window, back buffer and input: raw X11 protocol over a Unix socket.
; MIT-SHM when the server accepts it, PutImage strips otherwise.
; Limits for now: local displays only, TrueColor 24/32-bit BGRX, little endian.
%include "inc/abi.inc"
%include "inc/gfx.inc"
extern os_alloc
extern heap_alloc
extern heap_free
extern heap_realloc
extern os_free
extern ev_push
extern ev_pop
extern fmt_str

%define SYS_read     0
%define SYS_write    1
%define SYS_open     2
%define SYS_close    3
%define SYS_shmget   29
%define SYS_shmat    30
%define SYS_shmctl   31
%define SYS_socket   41
%define SYS_connect  42
%define SYS_shmdt    67
%define SYS_poll     7

%define EXTRA_MAX    16384
%define SETUP_MAX    65536
%define STAGE_MAX    262144
%define AUTH_MAX     16384

section .rodata
align 4
; keysyms in the order of K_LEFT .. K_ENTER
sym_table: dd 0xFF51, 0xFF53, 0xFF52, 0xFF54, 0xFF50, 0xFF57, 0xFFFF, 0xFF08, 0xFF0D, 0xFF1B, 0xFF55, 0xFF56, 0xFFC2
e_display:   db "DISPLAY=", 0
e_xauth:     db "XAUTHORITY=", 0
e_home:      db "HOME=", 0
s_sockdir:   db "/tmp/.X11-unix/X", 0
s_xauthfile: db "/.Xauthority", 0
s_cookie:    db "MIT-MAGIC-COOKIE-1"
cookie_len   equ $ - s_cookie
s_shm:       db "MIT-SHM"
shm_len      equ $ - s_shm
s_wmproto:   db "WM_PROTOCOLS"
wmproto_len  equ $ - s_wmproto
s_wmdelete:  db "WM_DELETE_WINDOW"
wmdelete_len equ $ - s_wmdelete

section .bss
mouse_mods: resd 1
alignb 16
global g_surface:data hidden
global g_envp:data hidden
g_envp:      resq 1
g_surface:   resb SF_SIZE
sock:        resd 1
root:        resd 1
rid_base:    resd 1
rid_shift:   resd 1
win_id:      resd 1
gc_id:       resd 1
seg_id:      resd 1
depth:       resd 1
max_req:     resd 1               ; bytes
shm_off:     resd 1               ; forced off
use_shm:     resd 1
shm_major:   resd 1
shm_event:   resd 1
xerror:      resd 1
dead:        resd 1
pend_w:      resd 1
pend_h:      resd 1
wm_proto:    resd 1
wm_delete:   resd 1
display_num: resd 1
fb_bytes:    resq 1
min_key:     resd 1
screen_w:    resd 1
screen_h:    resd 1
old_w:       resd 1
old_h:       resd 1
is_full:     resd 1
timer_ms:    resd 1
alignb 8
next_tick:   resq 1
max_key:     resd 1
per_key:     resd 1
keymap:      resd EXTRA_MAX / 4
sockaddr:    resb 112
path:        resb 512
req:         resb 512
pkt:         resb 32
extra:       resb EXTRA_MAX
auth:        resb AUTH_MAX
setup:       resb SETUP_MAX
stage:       resb STAGE_MAX + 64

section .text

; env_get(rdi="NAME=") -> rax=value or 0
LEAF env_get
  mov r8, [g_envp]
  test r8, r8
  jz .none
.var:
  mov rsi, [r8]
  test rsi, rsi
  jz .none
  mov rdx, rdi
.cmp:
  mov al, [rdx]
  test al, al
  jz .found
  cmp al, [rsi]
  jne .next
  inc rdx
  inc rsi
  jmp .cmp
.next:
  add r8, 8
  jmp .var
.found:
  mov rax, rsi
  ret
.none:
  xor eax, eax
  ret

; x_send(rdi=buffer, rsi=length)
PROC x_send
  mov rbx, rdi
  mov r12, rsi
.loop:
  test r12, r12
  jz .done
  mov edi, [sock]
  mov rsi, rbx
  mov rdx, r12
  mov eax, SYS_write
  syscall
  cmp rax, -4                     ; EINTR
  je .loop
  test rax, rax
  jle .dead
  add rbx, rax
  sub r12, rax
  jmp .loop
.dead:
  mov dword [dead], 1
.done:
  EPILOG
ENDPROC x_send

; x_recv(rdi=buffer, rsi=length) -> eax=1 when completely filled
PROC x_recv
  mov rbx, rdi
  mov r12, rsi
.loop:
  test r12, r12
  jz .ok
  mov edi, [sock]
  mov rsi, rbx
  mov rdx, r12
  mov eax, SYS_read
  syscall
  cmp rax, -4
  je .loop
  test rax, rax
  jle .dead
  add rbx, rax
  sub r12, rax
  jmp .loop
.ok:
  mov eax, 1
  EPILOG
.dead:
  mov dword [dead], 1
  xor eax, eax
  EPILOG
ENDPROC x_recv

; x_packet() -> eax=packet code (0=error, 1=reply, else event), -1 if closed
PROC x_packet
  lea rdi, [pkt]
  mov esi, 32
  call x_recv
  test eax, eax
  jz .dead
  movzx ebx, byte [pkt]
  and ebx, 0x7F
  cmp ebx, 1
  je .long
  cmp ebx, 35                     ; GenericEvent
  jne .done
.long:
  mov r12d, [pkt + 4]
  shl r12, 2
  mov r13d, EXTRA_MAX
  cmp r12, r13
  cmovb r13, r12
  lea rdi, [extra]
  mov rsi, r13
  call x_recv
  sub r12, r13
.drain:
  test r12, r12
  jz .done
  mov r13d, STAGE_MAX
  cmp r12, r13
  cmovb r13, r12
  lea rdi, [stage]
  mov rsi, r13
  call x_recv
  test eax, eax
  jz .dead
  sub r12, r13
  jmp .drain
.done:
  mov eax, ebx
  EPILOG
.dead:
  mov eax, -1
  EPILOG
ENDPROC x_packet

; key_syms(edi=keycode) -> eax=plain keysym, edx=shifted keysym
LEAF key_syms
  xor eax, eax
  xor edx, edx
  sub edi, [min_key]
  js .done
  imul edi, [per_key]
  lea ecx, [rdi + 1]
  cmp ecx, EXTRA_MAX / 4
  jae .done
  lea r8, [keymap]
  mov eax, [r8 + rdi * 4]
  cmp dword [per_key], 2
  jb .done
  mov edx, [r8 + rdi * 4 + 4]
.done:
  ret

; x_key(edi=keycode, esi=state): translate into EV_CHAR / EV_KEY
PROC x_key
  mov r12d, esi                   ; Shift 1, Lock 2, Control 4
  call key_syms
  mov ecx, eax
  sub ecx, 'a'
  cmp ecx, 25
  ja .not_letter
  test r12d, 4
  jnz .ctrl
  mov ecx, r12d
  shr ecx, 1
  xor ecx, r12d                   ; shift xor caps lock
  test ecx, 1
  jz .char
  sub eax, 32
  jmp .char
.ctrl:
  lea r13d, [rax - 32]
  mov edi, EV_KEY
  mov esi, r12d
  and esi, 1
  lea esi, [rsi * 2 + MOD_CTRL]   ; Shift as well
  xor edx, edx
  mov ecx, r13d
  call ev_push
  jmp .done
.not_letter:
  test r12d, 1
  jz .unshifted
  test edx, edx
  cmovnz eax, edx
.unshifted:
  xor ecx, ecx
  lea r8, [sym_table]
.special:
  cmp [r8 + rcx * 4], eax
  je .is_special
  inc ecx
  cmp ecx, 13
  jb .special
  cmp eax, 0xFF8D                 ; keypad Enter
  jne .not_kp_enter
  mov ecx, 8
  jmp .is_special
.not_kp_enter:
  cmp eax, 0xFF09                 ; Tab
  jne .not_tab
  mov eax, 9
  jmp .char
.not_tab:
  mov ecx, eax
  sub ecx, 0xFFB0                 ; keypad digits
  cmp ecx, 9
  ja .printable
  lea eax, [rcx + '0']
  jmp .char
.printable:
  cmp eax, 0x20
  jb .done
  cmp eax, 0x7E
  jbe .char
  cmp eax, 0xA0
  jb .done
  cmp eax, 0xFF
  jbe .char
  sub eax, 0x01000000             ; directly encoded Unicode keysyms
  jb .done
  cmp eax, 0x10FFFF
  ja .done
.char:
  mov ecx, eax
  mov edi, EV_CHAR
  xor esi, esi
  xor edx, edx
  call ev_push
  jmp .done
.is_special:
  add ecx, K_LEFT
  mov esi, r12d
  shr esi, 2
  and esi, MOD_CTRL
  mov eax, r12d
  and eax, 1
  lea esi, [rsi + rax * 2]        ; MOD_SHIFT
  mov edi, EV_KEY
  xor edx, edx
  call ev_push
.done:
  EPILOG
ENDPROC x_key

; load_keymap(): GetKeyboardMapping for the whole keycode range
PROC load_keymap
  mov dword [req], 101 | (2 << 16)
  mov eax, [min_key]
  mov ecx, [max_key]
  sub ecx, eax
  inc ecx
  mov [req + 4], al
  mov [req + 5], cl
  mov word [req + 6], 0
  lea rdi, [req]
  mov esi, 8
  call x_send
  call x_wait_reply
  test eax, eax
  jz .done
  movzx eax, byte [pkt + 1]
  mov [per_key], eax
  lea rsi, [extra]
  lea rdi, [keymap]
  mov ecx, EXTRA_MAX / 4
  rep movsd
.done:
  EPILOG
ENDPROC load_keymap

; x_dispatch(edi=packet code): turn the packet in `pkt` into queued events
PROC x_dispatch
  cmp edi, -1
  je .closed
  test edi, edi
  jz .error
  cmp edi, 2                      ; KeyPress
  je .key
  cmp edi, 4
  je .down
  cmp edi, 5
  je .up
  cmp edi, 6
  je .move
  cmp edi, 12
  je .expose
  cmp edi, 22
  je .configure
  cmp edi, 33
  je .client
  cmp edi, 28
  je .property
  cmp edi, 29
  je .cleared
  cmp edi, 30
  je .requested
  jmp .done
.property:
  call incr_send
  jmp .done
.cleared:
  mov dword [owned], 0
  mov dword [inc_active], 0
  jmp .done
.requested:
  call selection_request
  jmp .done
.error:
  mov dword [xerror], 1
  jmp .done
.key:
  movzx edi, byte [pkt + 1]
  movzx esi, word [pkt + 28]
  call x_key
  jmp .done
.down:
  movzx eax, word [pkt + 28]      ; the state of the modifiers: ControlMask is 4
  shr eax, 2
  and eax, 1
  mov [mouse_mods], eax
  mov edi, EV_MOUSEDOWN
  mov al, [pkt + 1]
  cmp al, 4                       ; buttons 4 and 5 are the wheel
  je .wheel_up
  cmp al, 5
  je .wheel_down
  jmp .pointer
.up:
  mov edi, EV_MOUSEUP
  mov al, [pkt + 1]
  sub al, 4
  cmp al, 1
  jbe .done
  jmp .pointer
.wheel_up:
  mov edx, 1
  jmp .wheel
.wheel_down:
  mov edx, -1
.wheel:
  mov edi, EV_WHEEL
  xor esi, esi
  xor ecx, ecx
  call ev_push
  jmp .done
.move:
  mov edi, EV_MOUSEMOVE
.pointer:
  movsx esi, word [pkt + 24]
  movsx edx, word [pkt + 26]
  movzx ecx, byte [pkt + 1]       ; button or keycode
  call ev_push
  jmp .done
.expose:
  cmp word [pkt + 16], 0          ; only the last of a series
  jne .done
  mov edi, EV_EXPOSE
  jmp .simple
.configure:
  movzx eax, word [pkt + 20]
  movzx ecx, word [pkt + 22]
  cmp eax, [g_surface + SF_W]
  jne .resized
  cmp ecx, [g_surface + SF_H]
  je .done
.resized:
  mov [pend_w], eax               ; applied outside of any reply wait
  mov [pend_h], ecx
  jmp .done
.client:
  mov eax, [pkt + 12]
  cmp eax, [wm_delete]
  jne .done
.closed:
  mov edi, EV_CLOSE
.simple:
  xor esi, esi
  xor edx, edx
  xor ecx, ecx
  call ev_push
.done:
  EPILOG
ENDPROC x_dispatch

; x_wait_reply() -> eax=1 once a reply is in pkt/extra, 0 if closed.
; Errors seen on the way set `xerror`; events are queued.
PROC x_wait_reply
.next:
  call x_packet
  cmp eax, 1
  je .done
  cmp eax, -1
  je .closed
  mov edi, eax
  call x_dispatch
  jmp .next
.closed:
  xor eax, eax
.done:
  EPILOG
ENDPROC x_wait_reply

; x_sync(): GetInputFocus round trip, so earlier errors have arrived
PROC x_sync
  mov dword [req], 43 | (1 << 16)
  lea rdi, [req]
  mov esi, 4
  call x_send
  call x_wait_reply
  EPILOG
ENDPROC x_sync

; x_named(edi=opcode, rsi=name, edx=length) : InternAtom / QueryExtension
PROC x_named
  mov ebx, edi
  mov r12d, edx
  lea rdi, [req + 8]
  mov ecx, edx
  rep movsb
  mov eax, r12d
  add eax, 3
  shr eax, 2
  add eax, 2                      ; request length in words
  mov byte [req], bl
  mov byte [req + 1], 0
  mov [req + 2], ax
  mov [req + 4], r12w
  mov word [req + 6], 0
  shl eax, 2
  mov esi, eax
  lea rdi, [req]
  call x_send
  call x_wait_reply
  EPILOG
ENDPROC x_named

; load_auth() -> rax=pointer to a 16-byte cookie for this display, or 0
PROC load_auth
  lea rdi, [e_xauth]
  call env_get
  test rax, rax
  jnz .open
  lea rdi, [e_home]
  call env_get
  test rax, rax
  jz .none
  mov rsi, rax
  lea rdi, [path]
  mov ecx, 400
.copy:
  mov al, [rsi]
  test al, al
  jz .suffix
  mov [rdi], al
  inc rsi
  inc rdi
  dec ecx
  jnz .copy
.suffix:
  lea rsi, [s_xauthfile]
  call fmt_str
  mov byte [rax], 0
  lea rax, [path]
.open:
  mov rdi, rax
  xor esi, esi
  xor edx, edx
  mov eax, SYS_open
  syscall
  test rax, rax
  js .none
  mov rbx, rax
  mov rdi, rax
  lea rsi, [auth]
  mov edx, AUTH_MAX
  mov eax, SYS_read
  syscall
  mov r12, rax
  mov rdi, rbx
  mov eax, SYS_close
  syscall
  test r12, r12
  jle .none
  lea r13, [auth]
  add r12, r13                    ; end of data
.entry:
  ; family(2) then four fields of {big-endian u16 length, bytes}:
  ; address, display number, protocol name, data
  lea rax, [r13 + 4]
  cmp rax, r12
  ja .none
  add r13, 2
  %macro NEXT_FIELD 2             ; ptr reg, length reg
    lea rax, [r13 + 2]
    cmp rax, r12
    ja .none
    movzx %2d, word [r13]
    rol %2w, 8
    lea %1, [r13 + 2]
    lea r13, [r13 + %2 + 2]
    cmp r13, r12
    ja .none
  %endmacro
  NEXT_FIELD rbx, r8              ; address (ignored)
  NEXT_FIELD r14, r9              ; display number text
  NEXT_FIELD r15, r10             ; protocol name
  NEXT_FIELD rbx, r11             ; data
  cmp r10d, cookie_len
  jne .entry
  cmp r11d, 16
  jne .entry
  mov rsi, r15
  lea rdi, [s_cookie]
  mov ecx, cookie_len
  repe cmpsb
  jne .entry
  test r9d, r9d
  jz .match
  xor eax, eax                    ; parse the display number
  xor ecx, ecx
.num:
  movzx edx, byte [r14 + rcx]
  sub edx, '0'
  imul eax, eax, 10
  add eax, edx
  inc ecx
  cmp ecx, r9d
  jb .num
  cmp eax, [display_num]
  jne .entry
.match:
  mov rax, rbx
  EPILOG
.none:
  xor eax, eax
  EPILOG
ENDPROC load_auth

; x_connect() -> eax=1 when connected and the setup reply is parsed
PROC x_connect
  lea rdi, [e_display]
  call env_get
  test rax, rax
  jz .fail
  mov rsi, rax
  cmp byte [rsi], ':'
  je .colon
  cmp dword [rsi], "unix"
  jne .fail                       ; TCP displays are not supported yet
  add rsi, 4
  cmp byte [rsi], ':'
  jne .fail
.colon:
  inc rsi
  mov r12, rsi                    ; digits
  xor eax, eax
.digits:
  movzx edx, byte [rsi]
  sub edx, '0'
  cmp edx, 9
  ja .digits_done
  imul eax, eax, 10
  add eax, edx
  inc rsi
  jmp .digits
.digits_done:
  cmp rsi, r12
  je .fail
  mov r13, rsi                    ; end of digits
  mov [display_num], eax

  ; path at sockaddr+3: first the abstract namespace (leading NUL, as
  ; libxcb does), then the socket file
  mov word [sockaddr], 1          ; AF_UNIX
  mov byte [sockaddr + 2], 0
  lea rdi, [sockaddr + 3]
  lea rsi, [s_sockdir]
  call fmt_str
  mov rdi, rax
  mov rsi, r12
  mov rcx, r13
  sub rcx, r12
  cmp rcx, 8
  ja .fail
  rep movsb
  mov byte [rdi], 0
  lea r14, [sockaddr + 3]
  neg r14
  add r14, rdi                    ; path length

  mov edi, 1
  mov esi, 1                      ; SOCK_STREAM
  xor edx, edx
  mov eax, SYS_socket
  syscall
  test rax, rax
  js .fail
  mov [sock], eax
  mov edi, eax
  lea rsi, [sockaddr]
  lea rdx, [r14 + 3]
  mov eax, SYS_connect
  syscall
  test rax, rax
  jns .connected
  lea rdi, [sockaddr + 2]
  lea rsi, [sockaddr + 3]
  lea rcx, [r14 + 1]
  rep movsb
  mov edi, [sock]
  lea rsi, [sockaddr]
  lea rdx, [r14 + 3]
  mov eax, SYS_connect
  syscall
  test rax, rax
  js .fail
.connected:

  ; setup request, with the cookie when we have one
  mov dword [req], 'l' | (11 << 16)
  mov dword [req + 4], 0
  mov dword [req + 8], 0
  mov ebx, 12
  call load_auth
  test rax, rax
  jz .send_setup
  mov r12, rax
  mov word [req + 6], cookie_len
  mov word [req + 8], 16
  lea rdi, [req + 12]
  lea rsi, [s_cookie]
  mov ecx, cookie_len
  rep movsb
  mov word [rdi], 0               ; pad name to 20
  lea rdi, [req + 32]
  mov rsi, r12
  mov ecx, 16
  rep movsb
  mov ebx, 48
.send_setup:
  lea rdi, [req]
  mov rsi, rbx
  call x_send
  lea rdi, [setup]
  mov esi, 8
  call x_recv
  test eax, eax
  jz .fail
  cmp byte [setup], 1
  jne .fail
  movzx r12d, word [setup + 6]
  shl r12d, 2
  cmp r12d, SETUP_MAX
  ja .fail
  lea rdi, [setup]
  mov esi, r12d
  call x_recv
  test eax, eax
  jz .fail

  lea rbx, [setup]
  mov eax, [rbx + 4]
  mov [rid_base], eax
  bsf ecx, dword [rbx + 8]
  mov [rid_shift], ecx
  movzx eax, byte [rbx + 26]
  mov [min_key], eax
  movzx eax, byte [rbx + 27]
  mov [max_key], eax
  movzx eax, word [rbx + 18]
  shl eax, 2
  mov ecx, STAGE_MAX
  cmp eax, ecx
  cmova eax, ecx
  mov [max_req], eax
  cmp byte [rbx + 22], 0          ; image byte order: LSB first
  jne .fail
  movzx eax, word [rbx + 16]      ; vendor length
  add eax, 3
  and eax, -4
  lea r13, [rbx + 32 + rax]       ; pixmap formats
  movzx r14d, byte [rbx + 21]
  lea r15, [r13 + r14 * 8]        ; first screen
  movzx eax, word [r15 + 20]
  mov [screen_w], eax
  movzx eax, word [r15 + 22]
  mov [screen_h], eax
  mov eax, [r15]
  mov [root], eax
  movzx eax, byte [r15 + 38]      ; root depth
  mov [depth], eax
  cmp eax, 24
  je .depth_ok
  cmp eax, 32
  jne .fail
.depth_ok:
  ; the pixmap format for that depth must use 32 bits per pixel
.format:
  test r14d, r14d
  jz .fail
  cmp [r13], al
  je .format_found
  add r13, 8
  dec r14d
  jmp .format
.format_found:
  cmp byte [r13 + 1], 32
  jne .fail
  ; the root visual must be TrueColor with BGRX masks
  mov r12d, [r15 + 32]            ; root visual id
  movzx ecx, byte [r15 + 39]      ; number of depths
  lea rsi, [r15 + 40]
.depths:
  test ecx, ecx
  jz .fail
  movzx edx, word [rsi + 2]
  add rsi, 8
.visuals:
  test edx, edx
  jz .depth_next
  cmp [rsi], r12d
  je .visual_found
  add rsi, 24
  dec edx
  jmp .visuals
.depth_next:
  dec ecx
  jmp .depths
.visual_found:
  cmp byte [rsi + 4], 4           ; TrueColor
  jne .fail
  cmp dword [rsi + 8], 0xFF0000
  jne .fail
  cmp dword [rsi + 12], 0x00FF00
  jne .fail
  cmp dword [rsi + 16], 0x0000FF
  jne .fail
  mov eax, 1
  EPILOG
.fail:
  xor eax, eax
  EPILOG
ENDPROC x_connect

; new_id(edi=n) -> eax=resource id
LEAF new_id
  mov eax, edi
  mov ecx, [rid_shift]
  shl eax, cl
  or eax, [rid_base]
  ret

; fb_release(): free the current back buffer
PROC fb_release
  mov rbx, [g_surface + SF_PIXELS]
  test rbx, rbx
  jz .done
  cmp dword [use_shm], 0
  je .plain
  mov eax, [shm_major]
  mov byte [req], al
  mov byte [req + 1], 2           ; ShmDetach
  mov word [req + 2], 2
  mov eax, [seg_id]
  mov [req + 4], eax
  lea rdi, [req]
  mov esi, 8
  call x_send
  mov rdi, rbx
  mov eax, SYS_shmdt
  syscall
  jmp .cleared
.plain:
  mov rdi, rbx
  mov rsi, [fb_bytes]
  call os_free
.cleared:
  mov qword [g_surface + SF_PIXELS], 0
.done:
  EPILOG
ENDPROC fb_release

; fb_shm() -> eax=1 if a shared segment was created and attached
PROC fb_shm
  xor edi, edi                    ; IPC_PRIVATE
  mov rsi, [fb_bytes]
  mov edx, 0o1600                 ; IPC_CREAT | owner read/write
  mov eax, SYS_shmget
  syscall
  test rax, rax
  js .fail
  mov r12, rax                    ; shmid
  mov rdi, rax
  xor esi, esi
  xor edx, edx
  mov eax, SYS_shmat
  syscall
  cmp rax, -4095
  jae .remove_fail
  mov r13, rax

  mov eax, [shm_major]
  mov byte [req], al
  mov byte [req + 1], 1           ; ShmAttach
  mov word [req + 2], 4
  mov eax, [seg_id]
  mov [req + 4], eax
  mov [req + 8], r12d
  mov dword [req + 12], 0
  mov dword [xerror], 0
  lea rdi, [req]
  mov esi, 16
  call x_send
  call x_sync

  mov rdi, r12                    ; segment dies with its last user
  xor esi, esi                    ; IPC_RMID
  xor edx, edx
  mov eax, SYS_shmctl
  syscall
  cmp dword [xerror], 0
  jne .detach_fail
  mov [g_surface + SF_PIXELS], r13
  mov eax, 1
  EPILOG
.detach_fail:
  mov rdi, r13
  mov eax, SYS_shmdt
  syscall
  jmp .fail
.remove_fail:
  mov rdi, r12
  xor esi, esi
  xor edx, edx
  mov eax, SYS_shmctl
  syscall
.fail:
  xor eax, eax
  EPILOG
ENDPROC fb_shm

; fb_resize(edi=width, esi=height)
PROC fb_resize
  mov r12d, edi
  mov r13d, esi
  mov eax, 1
  cmp r12d, eax
  cmovl r12d, eax
  cmp r13d, eax
  cmovl r13d, eax
  call fb_release
  mov eax, r12d
  imul eax, r13d
  shl rax, 2
  mov [fb_bytes], rax
  mov [g_surface + SF_W], r12d
  mov [g_surface + SF_H], r13d
  mov [g_surface + SF_STRIDE], r12d
  cmp dword [use_shm], 0
  je .plain
  call fb_shm
  test eax, eax
  jnz .done
  mov dword [use_shm], 0          ; refused: fall back for good
.plain:
  mov rdi, [fb_bytes]
  call os_alloc
  mov [g_surface + SF_PIXELS], rax
  test rax, rax
  jz .fail
.done:
  EPILOG
.fail:
  ud2
ENDPROC fb_resize

; pal_ticks() -> rax=milliseconds since an arbitrary start
PROC pal_ticks, 16
  mov edi, 1                      ; CLOCK_MONOTONIC
  lea rsi, [LOC]
  mov eax, 228                    ; clock_gettime
  syscall
  mov rax, [LOC + 8]
  xor edx, edx
  mov ecx, 1000000
  div rcx
  imul rcx, [LOC], 1000
  add rax, rcx
  EPILOG
ENDPROC pal_ticks

; win_set_topmost(): nothing to do, the self test runs on a bare X server
LEAF win_set_topmost
  ret

; resize_to(edi=width, esi=height): ConfigureWindow at the origin
PROC resize_to
  mov r12d, edi
  mov r13d, esi
  mov dword [req], 12 | (7 << 16)
  mov eax, [win_id]
  mov [req + 4], eax
  mov dword [req + 8], 0x0F       ; x, y, width, height
  mov dword [req + 12], 0
  mov dword [req + 16], 0
  mov [req + 20], r12d
  mov [req + 24], r13d
  lea rdi, [req]
  mov esi, 28
  call x_send
  EPILOG
ENDPROC resize_to

; win_fullscreen(edi=1 on, 0 off): ask the window manager, and set the size
; as well for servers without one
PROC win_fullscreen
  mov ebx, edi
  cmp ebx, [is_full]
  je .done
  mov [is_full], ebx
  mov dword [req], 25 | (11 << 16)          ; SendEvent to the root window
  mov eax, [root]
  mov [req + 4], eax
  mov dword [req + 8], 0x180000
  lea rdi, [req + 12]
  mov ecx, 8
  xor eax, eax
  rep stosd
  mov byte [req + 12], 33         ; ClientMessage
  mov byte [req + 13], 32
  mov eax, [win_id]
  mov [req + 16], eax
  mov eax, [a_net_state]
  mov [req + 20], eax
  mov [req + 24], ebx             ; add or remove
  mov eax, [a_net_full]
  mov [req + 28], eax
  mov dword [req + 36], 1
  lea rdi, [req]
  mov esi, 44
  call x_send
  test ebx, ebx
  jz .restore
  mov eax, [g_surface + SF_W]
  mov [old_w], eax
  mov eax, [g_surface + SF_H]
  mov [old_h], eax
  mov edi, [screen_w]
  mov esi, [screen_h]
  call resize_to
  EPILOG
.restore:
  mov edi, [old_w]
  mov esi, [old_h]
  call resize_to
.done:
  EPILOG
ENDPROC win_fullscreen

; win_set_timer(edi=milliseconds): deliver EV_TIMER repeatedly
PROC win_set_timer
  mov [timer_ms], edi
  mov ebx, edi
  call pal_ticks
  add rax, rbx
  mov [next_tick], rax
  EPILOG
ENDPROC win_set_timer

; win_disable_shm(): must be called before win_open
LEAF win_disable_shm
  mov dword [shm_off], 1
  ret

; win_open(edi=width, esi=height, rdx=title) -> eax=0 on success
PROC win_open
  mov r12d, edi
  mov r13d, esi
  mov r14, rdx
  call x_connect
  test eax, eax
  jz .fail
  mov edi, 1
  call new_id
  mov [win_id], eax
  mov edi, 2
  call new_id
  mov [gc_id], eax
  mov edi, 3
  call new_id
  mov [seg_id], eax

  ; CreateWindow
  mov dword [req], 1 | (9 << 16)
  mov eax, [win_id]
  mov [req + 4], eax
  mov eax, [root]
  mov [req + 8], eax
  mov dword [req + 12], 0         ; x, y
  mov [req + 16], r12w
  mov [req + 18], r13w
  mov dword [req + 20], 1 << 16   ; border 0, InputOutput
  mov dword [req + 24], 0         ; visual: copy from parent
  mov dword [req + 28], 0x800     ; CWEventMask
  ; key, button, motion, exposure, structure
  mov dword [req + 32], 0x0042804F    ; and property changes
  lea rdi, [req]
  mov esi, 36
  call x_send

  ; CreateGC with graphics-exposures off
  mov dword [req], 55 | (5 << 16)
  mov eax, [gc_id]
  mov [req + 4], eax
  mov eax, [win_id]
  mov [req + 8], eax
  mov dword [req + 12], 0x10000
  mov dword [req + 16], 0
  lea rdi, [req]
  mov esi, 20
  call x_send

  ; title (WM_NAME, STRING)
  mov rsi, r14
  lea rdi, [req + 24]
  xor ebx, ebx
.title:
  mov al, [rsi + rbx]
  test al, al
  jz .titled
  mov [rdi + rbx], al
  inc ebx
  cmp ebx, 200
  jb .title
.titled:
  mov byte [req], 18              ; ChangeProperty, replace
  mov byte [req + 1], 0
  lea eax, [rbx + 3]
  shr eax, 2
  add eax, 6
  mov [req + 2], ax
  shl eax, 2
  mov r15d, eax
  mov eax, [win_id]
  mov [req + 4], eax
  mov dword [req + 8], 39
  mov dword [req + 12], 31
  mov dword [req + 16], 8
  mov [req + 20], ebx
  lea rdi, [req]
  mov esi, r15d
  call x_send

  ; ask the window manager to send a message instead of killing us
  mov edi, 16
  lea rsi, [s_wmproto]
  mov edx, wmproto_len
  call x_named
  mov eax, [pkt + 8]
  mov [wm_proto], eax
  mov edi, 16
  lea rsi, [s_wmdelete]
  mov edx, wmdelete_len
  call x_named
  mov eax, [pkt + 8]
  mov [wm_delete], eax
  mov dword [req], 18 | (7 << 16)
  mov eax, [win_id]
  mov [req + 4], eax
  mov eax, [wm_proto]
  mov [req + 8], eax
  mov dword [req + 12], 4         ; ATOM
  mov dword [req + 16], 32
  mov dword [req + 20], 1
  mov eax, [wm_delete]
  mov [req + 24], eax
  lea rdi, [req]
  mov esi, 28
  call x_send

  call load_keymap
  call clip_atoms
  cmp dword [shm_off], 0
  jne .map
  mov edi, 98                     ; QueryExtension
  lea rsi, [s_shm]
  mov edx, shm_len
  call x_named
  cmp byte [pkt + 8], 0
  je .map
  movzx eax, byte [pkt + 9]
  mov [shm_major], eax
  movzx eax, byte [pkt + 10]
  mov [shm_event], eax
  mov dword [use_shm], 1
.map:
  mov edi, r12d
  mov esi, r13d
  call fb_resize
  mov dword [req], 8 | (2 << 16)  ; MapWindow
  mov eax, [win_id]
  mov [req + 4], eax
  lea rdi, [req]
  mov esi, 8
  call x_send
  mov eax, [dead]
  EPILOG
.fail:
  mov eax, 1
  EPILOG
ENDPROC win_open

LEAF win_surface
  lea rax, [g_surface]
  ret

; win_present(edi=x, esi=y, edx=w, ecx=h), inside the surface
PROC win_present
  mov r12d, edi
  mov r13d, esi
  mov r14d, edx
  mov r15d, ecx
  test r14d, r14d
  jle .done
  test r15d, r15d
  jle .done
  cmp dword [use_shm], 0
  je .strips

  mov eax, [shm_major]
  mov byte [req], al
  mov byte [req + 1], 3           ; ShmPutImage
  mov word [req + 2], 10
  mov eax, [win_id]
  mov [req + 4], eax
  mov eax, [gc_id]
  mov [req + 8], eax
  mov eax, [g_surface + SF_STRIDE]
  mov [req + 12], ax
  mov eax, [g_surface + SF_H]
  mov [req + 14], ax
  mov [req + 16], r12w
  mov [req + 18], r13w
  mov [req + 20], r14w
  mov [req + 22], r15w
  mov [req + 24], r12w
  mov [req + 26], r13w
  mov eax, [depth]
  mov [req + 28], al
  mov byte [req + 29], 2          ; ZPixmap
  mov byte [req + 30], 1          ; send completion event
  mov byte [req + 31], 0
  mov eax, [seg_id]
  mov [req + 32], eax
  mov dword [req + 36], 0
  mov dword [xerror], 0
  lea rdi, [req]
  mov esi, 40
  call x_send
.wait:                            ; the server still reads our pixels
  call x_packet
  cmp eax, [shm_event]
  je .done
  mov ebx, eax
  mov edi, eax
  call x_dispatch
  cmp ebx, -1
  je .done
  cmp dword [xerror], 0
  je .wait
  jmp .done

.strips:
  mov eax, [max_req]
  sub eax, 24
  xor edx, edx
  mov ecx, r14d
  shl ecx, 2
  div ecx
  mov ebx, eax                    ; rows per request
  test ebx, ebx
  jz .done
.strip:
  test r15d, r15d
  jle .done
  cmp ebx, r15d
  cmovg ebx, r15d
  ; copy the rows into the staging buffer behind the header
  lea rdi, [stage + 24]
  mov eax, r13d
  imul eax, [g_surface + SF_STRIDE]
  add eax, r12d
  mov rsi, [g_surface + SF_PIXELS]
  lea rsi, [rsi + rax * 4]
  mov edx, ebx
.row:
  mov r8, rsi
  mov ecx, r14d
  rep movsd
  mov eax, [g_surface + SF_STRIDE]
  lea rsi, [r8 + rax * 4]
  dec edx
  jnz .row
  mov byte [stage], 72            ; PutImage
  mov byte [stage + 1], 2         ; ZPixmap
  mov eax, r14d
  imul eax, ebx
  add eax, 6
  mov [stage + 2], ax
  mov eax, [win_id]
  mov [stage + 4], eax
  mov eax, [gc_id]
  mov [stage + 8], eax
  mov [stage + 12], r14w
  mov [stage + 14], bx
  mov [stage + 16], r12w
  mov [stage + 18], r13w
  mov byte [stage + 20], 0
  mov eax, [depth]
  mov [stage + 21], al
  mov word [stage + 22], 0
  mov eax, r14d
  imul eax, ebx
  shl eax, 2
  lea esi, [rax + 24]
  lea rdi, [stage]
  call x_send
  add r13d, ebx
  sub r15d, ebx
  jmp .strip
.done:
  EPILOG
ENDPROC win_present

; win_wait_event(rdi=out): blocks
PROC win_wait_event
  mov rbx, rdi
.again:
  cmp dword [pend_w], 0
  je .queued
  mov edi, [pend_w]
  mov esi, [pend_h]
  mov dword [pend_w], 0
  mov r12d, edi
  mov r13d, esi
  call fb_resize
  mov edi, EV_RESIZE
  mov esi, r12d
  mov edx, r13d
  xor ecx, ecx
  call ev_push
.queued:
  mov rdi, rbx
  call ev_pop
  test eax, eax
  jnz .done
  cmp dword [dead], 0
  jne .closed
  cmp dword [timer_ms], 0
  je .read
  call pal_ticks                  ; wait no longer than the next tick
  mov rcx, [next_tick]
  sub rcx, rax
  jle .tick
  mov eax, [sock]
  mov [pollfd], eax
  mov dword [pollfd + 4], 1       ; POLLIN
  lea rdi, [pollfd]
  mov esi, 1
  mov edx, ecx
  mov eax, SYS_poll
  syscall
  test rax, rax
  jz .tick
  js .again                       ; interrupted
.read:
  call x_packet
  mov edi, eax
  call x_dispatch
  jmp .again
.tick:
  call pal_ticks
  mov ecx, [timer_ms]
  add rax, rcx
  mov [next_tick], rax
  mov edi, EV_TIMER
  xor esi, esi
  xor edx, edx
  xor ecx, ecx
  call ev_push
  jmp .again
.closed:
  mov dword [rbx], EV_CLOSE
.done:
  EPILOG
ENDPROC win_wait_event

; set_name(edi=property, esi=type, rdx=UTF-8, ecx=length)
PROC set_name
  mov r12d, edi
  mov r13d, esi
  mov r14, rdx
  mov r15d, ecx
  mov byte [req], 18              ; ChangeProperty, replace
  mov byte [req + 1], 0
  lea eax, [r15 + 3]
  shr eax, 2
  add eax, 6
  mov [req + 2], ax
  shl eax, 2
  mov ebx, eax
  mov eax, [win_id]
  mov [req + 4], eax
  mov [req + 8], r12d
  mov [req + 12], r13d
  mov dword [req + 16], 8
  mov [req + 20], r15d
  lea rdi, [req + 24]
  mov rsi, r14
  mov ecx, r15d
  rep movsb
  lea rdi, [req]
  mov esi, ebx
  call x_send
  EPILOG
ENDPROC set_name

; win_set_title(rdi=UTF-8)
PROC win_set_title
  mov r12, rdi
  xor r13d, r13d
.length:
  cmp byte [r12 + r13], 0
  je .known
  inc r13d
  cmp r13d, 200
  jb .length
.known:
  mov edi, 39                     ; WM_NAME, for old window managers
  mov esi, 31
  mov rdx, r12
  mov ecx, r13d
  call set_name
  mov edi, [a_net_name]
  mov esi, [a_utf8]
  mov rdx, r12
  mov ecx, r13d
  call set_name
  EPILOG
ENDPROC win_set_title

; win_test_key(edi=character below 0x100, or K_*): a synthetic KeyPress
; sent through the server (self test)
PROC win_test_key
  mov r12d, edi                   ; wanted keysym
  cmp edi, 0x100
  jb .search
  lea rax, [sym_table]
  mov r12d, [rax + rdi * 4 - K_LEFT * 4]
.search:
  mov ebx, [min_key]
.scan:
  cmp ebx, [max_key]
  ja .done
  mov edi, ebx
  call key_syms
  xor r13d, r13d                  ; modifier state
  cmp eax, r12d
  je .send
  mov r13d, 1                     ; needs Shift
  cmp edx, r12d
  je .send
  inc ebx
  jmp .scan
.send:
  mov byte [req], 25              ; SendEvent
  mov byte [req + 1], 0
  mov word [req + 2], 11
  mov eax, [win_id]
  mov [req + 4], eax
  mov dword [req + 8], 1          ; KeyPressMask
  lea rdi, [req + 12]
  mov ecx, 8
  xor eax, eax
  rep stosd
  mov byte [req + 12], 2          ; KeyPress
  mov [req + 13], bl
  mov eax, [root]
  mov [req + 20], eax
  mov eax, [win_id]
  mov [req + 24], eax
  mov [req + 40], r13w
  mov byte [req + 42], 1
  lea rdi, [req]
  mov esi, 44
  call x_send
.done:
  EPILOG
ENDPROC win_test_key

; warp(edi=x, esi=y): WarpPointer relative to our window
PROC warp
  mov dword [req], 41 | (6 << 16)
  mov dword [req + 4], 0
  mov eax, [win_id]
  mov [req + 8], eax
  mov qword [req + 12], 0
  mov [req + 20], di
  mov [req + 22], si
  lea rdi, [req]
  mov esi, 24
  call x_send
  EPILOG
ENDPROC warp

; win_test_pointer(edi=x, esi=y): real pointer motion (self test)
PROC win_test_pointer
  mov r12d, edi
  mov r13d, esi
  inc edi                         ; guarantees the next warp moves
  inc esi
  call warp
  mov edi, r12d
  mov esi, r13d
  call warp
  EPILOG
ENDPROC win_test_pointer

; win_readback(edi=x, esi=y) -> eax=0x00RRGGBB held by the server
PROC win_readback
  mov dword [req], 73 | (2 << 8) | (5 << 16)   ; GetImage, ZPixmap
  mov eax, [win_id]
  mov [req + 4], eax
  mov [req + 8], di
  mov [req + 10], si
  mov dword [req + 12], 1 | (1 << 16)
  mov dword [req + 16], -1
  mov dword [xerror], 0
  lea rdi, [req]
  mov esi, 20
  call x_send
.wait:
  call x_packet
  cmp eax, 1
  je .reply
  cmp eax, -1
  je .fail
  mov edi, eax
  call x_dispatch
  cmp dword [xerror], 0
  je .wait
.fail:
  mov eax, -1
  EPILOG
.reply:
  mov eax, [extra]
  and eax, 0x00FFFFFF
  EPILOG
ENDPROC win_readback

PROC win_close
  call fb_release
  mov edi, [sock]
  mov eax, SYS_close
  syscall
  EPILOG
ENDPROC win_close

; ---------------------------------------------------------------- clipboard
; CLIPBOARD selection, with the INCR protocol for large transfers.

%define CHUNK         65536
%define CLIP_LIMIT    0x10000000

section .rodata
n_clipboard: db "CLIPBOARD"
n_utf8:      db "UTF8_STRING"
n_targets:   db "TARGETS"
n_incr:      db "INCR"
n_prop:      db "SEMFICE_CLIP"
n_net_name:  db "_NET_WM_NAME"
n_net_state: db "_NET_WM_STATE"
n_net_full:  db "_NET_WM_STATE_FULLSCREEN"

section .bss
alignb 8
a_clipboard: resd 1
a_utf8:      resd 1
a_targets:   resd 1
a_incr:      resd 1
a_prop:      resd 1
a_net_name:  resd 1
a_net_state: resd 1
a_net_full:  resd 1
owned:       resd 1
own_data:    resq 1
own_len:     resq 1
inc_active:  resd 1
inc_window:  resd 1
inc_prop:    resd 1
alignb 8
inc_pos:     resq 1
in_data:     resq 1
in_len:      resq 1
in_cap:      resq 1
pollfd:      resb 8
selreq:      resb CHUNK + 64

section .text

PROC clip_atoms
  %macro ATOM 3
    mov edi, 16
    lea rsi, [%1]
    mov edx, %2
    call x_named
    mov eax, [pkt + 8]
    mov [%3], eax
  %endmacro
  ATOM n_clipboard, 9, a_clipboard
  ATOM n_utf8, 11, a_utf8
  ATOM n_targets, 7, a_targets
  ATOM n_incr, 4, a_incr
  ATOM n_prop, 12, a_prop
  ATOM n_net_name, 12, a_net_name
  ATOM n_net_state, 13, a_net_state
  ATOM n_net_full, 24, a_net_full
  EPILOG
ENDPROC clip_atoms

; set_property(edi=window, esi=property, edx=type, ecx=format, r8=data,
;              r9=bytes <= CHUNK)
PROC set_property
  mov byte [selreq], 18           ; ChangeProperty, replace
  mov byte [selreq + 1], 0
  mov [selreq + 4], edi
  mov [selreq + 8], esi
  mov [selreq + 12], edx
  mov [selreq + 16], ecx
  mov eax, r9d
  cmp ecx, 32
  jne .units
  shr eax, 2
.units:
  mov [selreq + 20], eax
  lea eax, [r9 + 3]
  shr eax, 2
  add eax, 6
  mov [selreq + 2], ax
  shl eax, 2
  mov ebx, eax
  lea rdi, [selreq + 24]
  mov rsi, r8
  mov rcx, r9
  rep movsb
  lea rdi, [selreq]
  mov esi, ebx
  call x_send
  EPILOG
ENDPROC set_property

; selection_request(): another client wants our clipboard (event in pkt)
PROC selection_request, 64
  mov r12d, [pkt + 12]            ; requestor
  mov r13d, [pkt + 20]            ; target
  mov r14d, [pkt + 24]            ; property
  test r14d, r14d
  jnz .have_property
  mov r14d, r13d
.have_property:
  mov eax, [pkt + 4]
  mov [LOC], eax                  ; time
  mov eax, [pkt + 16]
  mov [LOC + 4], eax              ; selection
  cmp eax, [a_clipboard]
  jne .refuse
  cmp dword [owned], 0
  je .refuse
  cmp r13d, [a_targets]
  je .targets
  cmp r13d, [a_utf8]
  jne .refuse
  cmp qword [own_len], CHUNK
  ja .incr
  mov edi, r12d
  mov esi, r14d
  mov edx, r13d
  mov ecx, 8
  mov r8, [own_data]
  mov r9, [own_len]
  call set_property
  jmp .notify
.targets:
  mov eax, [a_targets]
  mov [LOC + 16], eax
  mov eax, [a_utf8]
  mov [LOC + 20], eax
  mov edi, r12d
  mov esi, r14d
  mov edx, 4                      ; ATOM
  mov ecx, 32
  lea r8, [LOC + 16]
  mov r9d, 8
  call set_property
  jmp .notify
.incr:
  ; watch the requestor: it deletes the property to ask for each chunk
  mov dword [selreq], 2 | (4 << 16)
  mov [selreq + 4], r12d
  mov dword [selreq + 8], 0x800   ; event mask
  mov dword [selreq + 12], 0x400000
  lea rdi, [selreq]
  mov esi, 16
  call x_send
  mov dword [inc_active], 1
  mov [inc_window], r12d
  mov [inc_prop], r14d
  mov qword [inc_pos], 0
  mov eax, [own_len]
  mov [LOC + 16], eax
  mov edi, r12d
  mov esi, r14d
  mov edx, [a_incr]
  mov ecx, 32
  lea r8, [LOC + 16]
  mov r9d, 4
  call set_property
  jmp .notify
.refuse:
  xor r14d, r14d                  ; property None
.notify:
  mov dword [selreq], 25 | (11 << 16)       ; SendEvent
  mov [selreq + 4], r12d
  mov dword [selreq + 8], 0
  lea rdi, [selreq + 12]
  mov ecx, 8
  xor eax, eax
  rep stosd
  mov byte [selreq + 12], 31      ; SelectionNotify
  mov eax, [LOC]
  mov [selreq + 16], eax
  mov [selreq + 20], r12d
  mov eax, [LOC + 4]
  mov [selreq + 24], eax
  mov [selreq + 28], r13d
  mov [selreq + 32], r14d
  lea rdi, [selreq]
  mov esi, 44
  call x_send
  EPILOG
ENDPROC selection_request

; incr_send(): the requestor took a chunk (PropertyNotify in pkt)
PROC incr_send
  cmp dword [inc_active], 0
  je .done
  mov eax, [pkt + 4]
  cmp eax, [inc_window]
  jne .done
  mov eax, [pkt + 8]
  cmp eax, [inc_prop]
  jne .done
  cmp byte [pkt + 16], 1          ; deleted
  jne .done
  mov rbx, [own_len]
  sub rbx, [inc_pos]
  mov eax, CHUNK
  cmp rbx, rax
  cmova rbx, rax
  mov edi, [inc_window]
  mov esi, [inc_prop]
  mov edx, [a_utf8]
  mov ecx, 8
  mov r8, [own_data]
  add r8, [inc_pos]
  mov r9, rbx
  call set_property
  add [inc_pos], rbx
  test rbx, rbx
  jnz .done
  mov dword [inc_active], 0       ; the empty chunk ends the transfer
.done:
  EPILOG
ENDPROC incr_send

; x_wait(edi=event code) -> eax=1 when it is in pkt, 0 after 2 s of silence
PROC x_wait
  mov ebx, edi
.next:
  mov eax, [sock]
  mov [pollfd], eax
  mov dword [pollfd + 4], 1       ; POLLIN
  lea rdi, [pollfd]
  mov esi, 1
  mov edx, 2000
  mov eax, SYS_poll
  syscall
  cmp rax, -4
  je .next
  test rax, rax
  jle .timeout
  call x_packet
  cmp eax, ebx
  je .found
  cmp eax, -1
  je .timeout
  mov edi, eax
  call x_dispatch
  jmp .next
.found:
  mov eax, 1
  EPILOG
.timeout:
  xor eax, eax
  EPILOG
ENDPROC x_wait

; take_property() -> rax=bytes appended to in_data (the property is deleted),
; edx=property type; rax=-1 on failure
PROC take_property
  xor r12d, r12d                  ; offset in 4-byte units
  xor r13d, r13d                  ; appended
  xor r14d, r14d                  ; type
.next:
  mov dword [selreq], 20 | (1 << 8) | (6 << 16)   ; GetProperty, delete
  mov eax, [win_id]
  mov [selreq + 4], eax
  mov eax, [a_prop]
  mov [selreq + 8], eax
  mov dword [selreq + 12], 0
  mov [selreq + 16], r12d
  mov dword [selreq + 20], EXTRA_MAX / 4
  lea rdi, [selreq]
  mov esi, 24
  call x_send
  call x_wait_reply
  test eax, eax
  jz .fail
  mov r14d, [pkt + 8]             ; type
  cmp r14d, [a_incr]
  je .done
  movzx eax, byte [pkt + 1]       ; format
  shr eax, 3
  imul eax, [pkt + 16]            ; bytes in this reply
  cmp eax, EXTRA_MAX
  ja .fail
  mov r15d, eax
  mov rax, [in_len]
  add rax, r15
  cmp rax, CLIP_LIMIT
  ja .fail
  cmp rax, [in_cap]
  jbe .fits
  lea rbx, [rax * 2 + EXTRA_MAX]
  mov rdi, [in_data]
  mov rsi, rbx
  call heap_realloc
  test rax, rax
  jz .fail
  mov [in_data], rax
  mov [in_cap], rbx
.fits:
  mov rdi, [in_data]
  add rdi, [in_len]
  lea rsi, [extra]
  mov ecx, r15d
  rep movsb
  add [in_len], r15
  add r13, r15
  mov eax, r15d
  shr eax, 2
  add r12d, eax
  cmp dword [pkt + 12], 0         ; bytes after
  jne .next
.done:
  mov rax, r13
  mov edx, r14d
  EPILOG
.fail:
  mov rax, -1
  EPILOG
ENDPROC take_property

; copy_out(rdi=source, rsi=length) -> rax=heap copy, rdx=length (0,0 if empty)
PROC copy_out
  mov r12, rdi
  mov r13, rsi
  test r13, r13
  jz .none
  mov rdi, r13
  call heap_alloc
  test rax, rax
  jz .none
  mov rbx, rax
  mov rdi, rax
  mov rsi, r12
  mov rcx, r13
  rep movsb
  mov rax, rbx
  mov rdx, r13
  EPILOG
.none:
  xor eax, eax
  xor edx, edx
  EPILOG
ENDPROC copy_out

; clip_set(rdi=UTF-8 text, rsi=length) -> eax=1 ok
PROC clip_set
  mov r12, rdi
  mov r13, rsi
  cmp r13, CLIP_LIMIT
  ja .fail
  call copy_out
  test r13, r13
  jz .store
  test rax, rax
  jz .fail
.store:
  mov rbx, rax
  mov dword [inc_active], 0
  mov rdi, [own_data]
  call heap_free
  mov [own_data], rbx
  mov [own_len], r13
  mov dword [selreq], 22 | (4 << 16)        ; SetSelectionOwner
  mov eax, [win_id]
  mov [selreq + 4], eax
  mov eax, [a_clipboard]
  mov [selreq + 8], eax
  mov dword [selreq + 12], 0
  lea rdi, [selreq]
  mov esi, 16
  call x_send
  mov dword [owned], 1
  mov eax, 1
  EPILOG
.fail:
  xor eax, eax
  EPILOG
ENDPROC clip_set

; clip_get() -> rax=heap UTF-8 or 0, rdx=length
PROC clip_get
  cmp dword [owned], 0
  je .ask
  mov rdi, [own_data]
  mov rsi, [own_len]
  call copy_out
  EPILOG
.ask:
  mov qword [in_len], 0
  mov dword [selreq], 24 | (6 << 16)        ; ConvertSelection
  mov eax, [win_id]
  mov [selreq + 4], eax
  mov eax, [a_clipboard]
  mov [selreq + 8], eax
  mov eax, [a_utf8]
  mov [selreq + 12], eax
  mov eax, [a_prop]
  mov [selreq + 16], eax
  mov dword [selreq + 20], 0
  lea rdi, [selreq]
  mov esi, 24
  call x_send
  mov edi, 31                     ; SelectionNotify
  call x_wait
  test eax, eax
  jz .none
  cmp dword [pkt + 20], 0         ; nobody owns it, or no text
  je .none
  call take_property
  cmp rax, -1
  je .none
  cmp edx, [a_incr]
  jne .finish
.chunk:                           ; wait for each new value of the property
  mov edi, 28
  call x_wait
  test eax, eax
  jz .none                        ; incomplete: better nothing than a part
  mov eax, [pkt + 4]
  cmp eax, [win_id]
  jne .chunk
  mov eax, [pkt + 8]
  cmp eax, [a_prop]
  jne .chunk
  cmp byte [pkt + 16], 0          ; new value
  jne .chunk
  call take_property
  cmp rax, -1
  je .none
  test rax, rax
  jnz .chunk
.finish:
  mov rdi, [in_data]
  mov rsi, [in_len]
  call copy_out
  EPILOG
.none:
  xor eax, eax
  xor edx, edx
  EPILOG
ENDPROC clip_get

; win_mouse_mods() -> eax=1 if Ctrl was down at the last press of the mouse
LEAF win_mouse_mods
  mov eax, [mouse_mods]
  ret
