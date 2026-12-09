; Window, back buffer and input (Windows: user32 + gdi32 only).
%include "inc/abi.inc"
%include "inc/gfx.inc"
extern os_alloc
extern os_free
extern ev_push
extern ev_pop
extern heap_alloc
extern heap_free

section .rodata
; virtual keys in the order of K_LEFT .. K_ENTER
vk_table: db 0x25, 0x27, 0x26, 0x28, 0x24, 0x23, 0x2E, 0x08, 0x0D, 0x1B, 0x21, 0x22, 0x74
align 8
class_name: dw 's','e','m','f','i','c','e', 0

section .data
align 8
bmi:  dd 40, 0, 0
      dw 1, 32
      dd 0, 0, 0, 0, 0, 0

section .bss
mouse_mods: resd 1
alignb 8
global g_surface
g_surface: resb SF_SIZE
global hwnd
hwnd:      resq 1
old_style: resq 1
old_rect:  resd 4
is_full:   resd 1
high_sur:  resd 1
hinst:     resq 1
fb_bytes:  resq 1
msg:       resb 48
paint:     resb 72
wtitle:    resw 128

section .text

; fb_resize(edi=width, esi=height)
PROC fb_resize
  mov r12d, edi
  mov r13d, esi
  mov eax, 1
  cmp r12d, eax
  cmovl r12d, eax
  cmp r13d, eax
  cmovl r13d, eax
  mov rdi, [g_surface + SF_PIXELS]
  test rdi, rdi
  jz .alloc
  mov rsi, [fb_bytes]
  call os_free
.alloc:
  mov eax, r12d
  imul eax, r13d
  shl rax, 2
  mov [fb_bytes], rax
  mov rdi, rax
  call os_alloc
  mov [g_surface + SF_PIXELS], rax
  test rax, rax
  jz .fail
  mov [g_surface + SF_W], r12d
  mov [g_surface + SF_H], r13d
  mov [g_surface + SF_STRIDE], r12d
  EPILOG
.fail:
  ud2
ENDPROC fb_resize

; blit(rdi=hdc, esi=x, edx=y, ecx=w, r8d=h): back buffer -> window
; The rectangle must lie inside the surface.
PROC blit
  mov rbx, rdi
  mov r12d, esi
  mov r13d, edx
  mov r14d, ecx
  mov r15d, r8d
  mov eax, [g_surface + SF_W]
  mov [bmi + 4], eax
  mov eax, r15d
  neg eax                         ; top-down DIB holding just these rows
  mov [bmi + 8], eax
  mov eax, r13d
  imul eax, [g_surface + SF_STRIDE]
  mov rcx, [g_surface + SF_PIXELS]
  lea rax, [rcx + rax * 4]
  mov [rsp + 72], rax             ; bits
  lea rax, [bmi]
  mov [rsp + 80], rax
  mov qword [rsp + 88], 0         ; DIB_RGB_COLORS
  mov qword [rsp + 56], 0         ; start scan
  mov eax, r15d
  mov [rsp + 64], rax             ; scan lines
  mov qword [rsp + 48], 0         ; ySrc
  mov eax, r12d
  mov [rsp + 40], rax             ; xSrc
  mov eax, r15d
  mov [rsp + 32], rax             ; height
  mov rcx, rbx
  mov edx, r12d
  mov r8d, r13d
  mov r9d, r14d
  WCALL SetDIBitsToDevice
  EPILOG
ENDPROC blit

; win_mouse_mods() -> eax=MOD_CTRL if Ctrl was down at the last press of the mouse
LEAF win_mouse_mods
  mov eax, [mouse_mods]
  ret

; wndproc(rdi=hwnd, esi=msg, rdx=wparam, rcx=lparam) -> rax
PROC wndproc
  mov rbx, rdi
  mov r12d, esi
  mov r13, rdx
  mov r14, rcx
  movsx esi, r14w                 ; mouse x
  mov eax, r14d
  sar eax, 16
  mov r15d, eax                   ; mouse y

  cmp r12d, 0x0200                ; WM_MOUSEMOVE
  je .move
  cmp r12d, 0x0201
  je .down
  cmp r12d, 0x0202
  je .up
  cmp r12d, 0x0204                ; WM_RBUTTONDOWN
  je .right_down
  cmp r12d, 0x0113                ; WM_TIMER
  je .timer
  cmp r12d, 0x020A                ; WM_MOUSEWHEEL
  je .wheel
  cmp r12d, 0x0100                ; WM_KEYDOWN
  je .key
  cmp r12d, 0x0102                ; WM_CHAR
  je .char
  cmp r12d, 0x000F                ; WM_PAINT
  je .paint
  cmp r12d, 0x0005                ; WM_SIZE
  je .size
  cmp r12d, 0x0010                ; WM_CLOSE
  je .close
  cmp r12d, 0x0014                ; WM_ERASEBKGND
  je .one
.default:
  mov rcx, rbx
  mov edx, r12d
  mov r8, r13
  mov r9, r14
  WCALL DefWindowProcW
  EPILOG
.move:
  mov edi, EV_MOUSEMOVE
  jmp .mouse
.down:
  mov eax, r13d                   ; MK_CONTROL (8) says whether Ctrl is down
  and eax, 8
  shr eax, 3
  mov [mouse_mods], eax
  mov r13d, esi
  mov rcx, rbx                    ; keep getting moves while dragging
  WCALL SetCapture
  mov esi, r13d
  mov edi, EV_MOUSEDOWN
  jmp .mouse
.right_down:                      ; the right button: a press of button 3
  mov edi, EV_MOUSEDOWN
  mov edx, r15d
  mov ecx, 3
  call ev_push
  jmp .zero
.up:
  mov r13d, esi
  WCALL ReleaseCapture
  mov esi, r13d
  mov edi, EV_MOUSEUP
.mouse:
  mov edx, r15d
  mov ecx, 1
  call ev_push
  jmp .zero
.key:
  lea rax, [vk_table]
  xor ecx, ecx
.vk:
  cmp [rax + rcx], r13b
  je .special
  inc ecx
  cmp ecx, 13
  jb .vk
  cmp r13d, 'A'                   ; Ctrl+letter (not AltGr)
  jb .default
  cmp r13d, 'Z'
  ja .default
  mov ecx, 0x11                   ; VK_CONTROL
  WCALL GetKeyState
  test ax, 0x8000
  jz .default
  mov ecx, 0x12                   ; VK_MENU
  WCALL GetKeyState
  test ax, 0x8000
  jnz .default
  mov r12d, MOD_CTRL
  mov ecx, 0x10                   ; Shift as well?
  WCALL GetKeyState
  test ax, 0x8000
  jz .ctrl_only
  or r12d, MOD_SHIFT
.ctrl_only:
  mov edi, EV_KEY
  mov esi, r12d
  xor edx, edx
  mov ecx, r13d
  call ev_push
  jmp .zero
.special:
  lea r15d, [rcx + K_LEFT]
  xor r12d, r12d                  ; modifiers
  mov ecx, 0x11
  WCALL GetKeyState
  test ax, 0x8000
  jz .no_ctrl
  or r12d, MOD_CTRL
.no_ctrl:
  mov ecx, 0x10                   ; VK_SHIFT
  WCALL GetKeyState
  test ax, 0x8000
  jz .no_shift
  or r12d, MOD_SHIFT
.no_shift:
  mov edi, EV_KEY
  mov esi, r12d
  xor edx, edx
  mov ecx, r15d
  call ev_push
  jmp .zero
.timer:
  mov edi, EV_TIMER
  xor esi, esi
  xor edx, edx
  xor ecx, ecx
  call ev_push
  jmp .zero
.wheel:
  mov eax, r13d
  sar eax, 16                     ; +-120 per notch
  cdq
  mov ecx, 120
  idiv ecx
  mov edi, EV_WHEEL
  xor esi, esi
  mov edx, eax
  xor ecx, ecx
  call ev_push
  jmp .zero
.char:                            ; control codes arrive as EV_KEY instead
  mov eax, r13d
  cmp eax, 9
  jne .not_tab
  mov ecx, 0x11                   ; Ctrl+I also arrives as a tab character
  WCALL GetKeyState
  test ax, 0x8000
  jnz .zero
  mov eax, 9
  jmp .printable
.not_tab:
  cmp eax, 32
  jb .zero
  cmp eax, 127
  je .zero
  mov ecx, eax
  sub ecx, 0xD800
  cmp ecx, 0x400
  jae .low
  mov [high_sur], eax
  jmp .zero
.low:
  sub ecx, 0x400
  cmp ecx, 0x400
  jae .printable
  mov edx, [high_sur]
  mov dword [high_sur], 0
  test edx, edx
  jz .zero
  sub edx, 0xD800
  shl edx, 10
  lea eax, [rdx + rcx + 0x10000]
.printable:
  mov edi, EV_CHAR
  xor esi, esi
  xor edx, edx
  mov ecx, eax
  call ev_push
  jmp .zero
.close:
  mov edi, EV_CLOSE
  xor esi, esi
  xor edx, edx
  xor ecx, ecx
  call ev_push
  jmp .zero
.size:
  movzx edi, r14w
  mov eax, r14d
  shr eax, 16
  mov esi, eax
  test edi, edi
  jz .zero                        ; minimised
  mov r12d, edi
  mov r13d, esi
  call fb_resize
  mov edi, EV_RESIZE
  mov esi, r12d
  mov edx, r13d
  xor ecx, ecx
  call ev_push
  jmp .zero
.paint:
  mov rcx, rbx
  lea rdx, [paint]
  WCALL BeginPaint
  mov rdi, rax
  xor esi, esi
  xor edx, edx
  mov ecx, [g_surface + SF_W]
  mov r8d, [g_surface + SF_H]
  call blit
  mov rcx, rbx
  lea rdx, [paint]
  WCALL EndPaint
  mov edi, EV_EXPOSE
  xor esi, esi
  xor edx, edx
  xor ecx, ecx
  call ev_push
  jmp .zero
.one:
  mov eax, 1
  EPILOG
.zero:
  xor eax, eax
  EPILOG
ENDPROC wndproc

EXPORT cb_wndproc, wndproc

; win_open(edi=width, esi=height, rdx=title ASCII) -> eax=0 on success
PROC win_open, 112
  mov r12d, edi
  mov r13d, esi
  lea rdi, [wtitle]
  mov ecx, 127
.title:
  movzx eax, byte [rdx]
  test eax, eax
  jz .titled
  mov [rdi], ax
  add rdi, 2
  inc rdx
  dec ecx
  jnz .title
.titled:
  mov edi, r12d
  mov esi, r13d
  call fb_resize

  xor ecx, ecx
  WCALL GetModuleHandleW
  mov [hinst], rax

  ; WNDCLASSEXW (80 bytes)
  lea rdi, [LOC]
  mov ecx, 80 / 8
  xor eax, eax
  rep stosq
  mov dword [LOC], 80
  mov dword [LOC + 4], 3          ; CS_HREDRAW | CS_VREDRAW
  lea rax, [cb_wndproc]
  mov [LOC + 8], rax
  mov rax, [hinst]
  mov [LOC + 24], rax
  xor ecx, ecx
  mov edx, 32512                  ; IDC_ARROW
  WCALL LoadCursorW
  mov [LOC + 40], rax
  lea rax, [class_name]
  mov [LOC + 64], rax
  lea rcx, [LOC]
  WCALL RegisterClassExW

  ; outer size for the wanted client area
  mov dword [LOC + 80], 0
  mov dword [LOC + 84], 0
  mov [LOC + 88], r12d
  mov [LOC + 92], r13d
  lea rcx, [LOC + 80]
  mov edx, 0x00CF0000             ; WS_OVERLAPPEDWINDOW
  xor r8d, r8d
  WCALL AdjustWindowRect

  xor ecx, ecx
  lea rdx, [class_name]
  lea r8, [wtitle]
  mov r9d, 0x10CF0000             ; overlapped | visible
  mov qword [rsp + 32], 40        ; x
  mov qword [rsp + 40], 40        ; y
  mov eax, [LOC + 88]
  sub eax, [LOC + 80]
  mov [rsp + 48], rax
  mov eax, [LOC + 92]
  sub eax, [LOC + 84]
  mov [rsp + 56], rax
  mov qword [rsp + 64], 0
  mov qword [rsp + 72], 0
  mov rax, [hinst]
  mov [rsp + 80], rax
  mov qword [rsp + 88], 0
  WCALL CreateWindowExW
  mov [hwnd], rax
  test rax, rax
  jz .fail
  mov rcx, [hwnd]
  WCALL UpdateWindow
  xor eax, eax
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
  mov rcx, [hwnd]
  WCALL GetDC
  mov rbx, rax
  mov rdi, rax
  mov esi, r12d
  mov edx, r13d
  mov ecx, r14d
  mov r8d, r15d
  call blit
  mov rcx, [hwnd]
  mov rdx, rbx
  WCALL ReleaseDC
.done:
  EPILOG
ENDPROC win_present

; win_wait_event(rdi=out): blocks
PROC win_wait_event
  mov rbx, rdi
.again:
  mov rdi, rbx
  call ev_pop
  test eax, eax
  jnz .done
  lea rcx, [msg]
  xor edx, edx
  xor r8d, r8d
  xor r9d, r9d
  WCALL GetMessageW
  test eax, eax
  jle .quit
  lea rcx, [msg]
  WCALL TranslateMessage
  lea rcx, [msg]
  WCALL DispatchMessageW
  jmp .again
.quit:
  mov dword [rbx], EV_CLOSE
.done:
  EPILOG
ENDPROC win_wait_event

; win_test_pointer(edi=x, esi=y): inject a mouse move (self test)
PROC win_test_pointer
  mov eax, esi
  shl eax, 16
  mov ax, di
  mov rcx, [hwnd]
  mov edx, 0x0200
  xor r8d, r8d
  mov r9d, eax
  WCALL PostMessageW
  EPILOG
ENDPROC win_test_pointer

; win_readback(edi=x, esi=y) -> eax=0x00RRGGBB as shown on screen
PROC win_readback
  mov r12d, edi
  mov r13d, esi
  WCALL GdiFlush
  mov rcx, [hwnd]
  WCALL GetDC
  mov rbx, rax
  mov rcx, rax
  mov edx, r12d
  mov r8d, r13d
  WCALL GetPixel
  mov r14d, eax                   ; 0x00BBGGRR
  mov rcx, [hwnd]
  mov rdx, rbx
  WCALL ReleaseDC
  mov eax, r14d
  cmp eax, -1
  je .done
  bswap eax
  shr eax, 8
.done:
  EPILOG
ENDPROC win_readback

; win_set_title(rdi=UTF-8)
PROC win_set_title
  mov ecx, 65001
  xor edx, edx
  mov r8, rdi
  mov r9, -1
  lea rax, [wtitle]
  mov [rsp + 32], rax
  mov qword [rsp + 40], 127
  WCALL MultiByteToWideChar
  test eax, eax
  jnz .set
  mov word [wtitle + 254], 0      ; too long: show what fitted
.set:
  mov rcx, [hwnd]
  lea rdx, [wtitle]
  WCALL SetWindowTextW
  EPILOG
ENDPROC win_set_title

; win_test_key(edi=character below 0x100, or K_*): inject (self test)
PROC win_test_key
  mov r9d, 1
  mov edx, 0x0102                 ; WM_CHAR
  mov r8d, edi
  cmp edi, 0x100
  jb .post
  lea rax, [vk_table]
  movzx r8d, byte [rax + rdi - K_LEFT]
  mov edx, 0x0100                 ; WM_KEYDOWN
.post:
  mov rcx, [hwnd]
  WCALL PostMessageW
  EPILOG
ENDPROC win_test_key

; pal_ticks() -> rax=milliseconds since an arbitrary start
PROC pal_ticks
  WCALL GetTickCount64
  EPILOG
ENDPROC pal_ticks

; win_set_topmost(): only for the pixel read-back self test, which must not
; be covered. Applications never call this.
PROC win_set_topmost
  mov rcx, [hwnd]
  mov rdx, -1                     ; HWND_TOPMOST
  xor r8d, r8d
  xor r9d, r9d
  mov qword [rsp + 32], 0
  mov qword [rsp + 40], 0
  mov qword [rsp + 48], 0x43      ; NOSIZE | NOMOVE | SHOWWINDOW
  WCALL SetWindowPos
  EPILOG
ENDPROC win_set_topmost

; win_fullscreen(edi=1 on, 0 off): the primary monitor, not always-on-top
PROC win_fullscreen
  mov ebx, edi
  cmp ebx, [is_full]
  je .done
  mov [is_full], ebx
  test ebx, ebx
  jz .restore
  mov rcx, [hwnd]
  lea rdx, [old_rect]
  WCALL GetWindowRect
  mov rcx, [hwnd]
  mov edx, -16                    ; GWL_STYLE
  WCALL GetWindowLongPtrW
  mov [old_style], rax
  mov rcx, [hwnd]
  mov edx, -16
  mov r8d, 0x90000000             ; WS_POPUP | WS_VISIBLE
  WCALL SetWindowLongPtrW
  xor ecx, ecx
  WCALL GetSystemMetrics
  mov r12d, eax
  mov ecx, 1
  WCALL GetSystemMetrics
  mov r13d, eax
  mov rcx, [hwnd]
  xor edx, edx                    ; HWND_TOP
  xor r8d, r8d
  xor r9d, r9d
  mov [rsp + 32], r12
  mov [rsp + 40], r13
  mov qword [rsp + 48], 0x60      ; FRAMECHANGED | SHOWWINDOW
  WCALL SetWindowPos
  EPILOG
.restore:
  mov rcx, [hwnd]
  mov edx, -16
  mov r8, [old_style]
  WCALL SetWindowLongPtrW
  mov rcx, [hwnd]
  xor edx, edx
  mov r8d, [old_rect]
  mov r9d, [old_rect + 4]
  mov eax, [old_rect + 8]
  sub eax, [old_rect]
  mov [rsp + 32], rax
  mov eax, [old_rect + 12]
  sub eax, [old_rect + 4]
  mov [rsp + 40], rax
  mov qword [rsp + 48], 0x60
  WCALL SetWindowPos
.done:
  EPILOG
ENDPROC win_fullscreen

; win_set_timer(edi=milliseconds): deliver EV_TIMER repeatedly
PROC win_set_timer
  mov r8d, edi
  mov rcx, [hwnd]
  mov edx, 1
  xor r9d, r9d
  WCALL SetTimer
  EPILOG
ENDPROC win_set_timer

; win_disable_shm(): only meaningful on X11
LEAF win_disable_shm
  ret

; clip_set(rdi=UTF-8 text with LF line ends, rsi=length) -> eax=1 ok
PROC clip_set
  mov r12, rdi
  mov r13, rsi
  cmp r13, 0x10000000
  ja .fail
  lea rdi, [r13 * 2 + 1]          ; Windows wants CRLF
  call heap_alloc
  test rax, rax
  jz .fail
  mov r14, rax
  mov rdi, rax
  mov rsi, r12
  mov rcx, r13
.copy:
  test rcx, rcx
  jz .copied
  mov al, [rsi]
  inc rsi
  dec rcx
  cmp al, 10
  jne .put
  mov byte [rdi], 13
  inc rdi
.put:
  mov [rdi], al
  inc rdi
  jmp .copy
.copied:
  sub rdi, r14
  mov r15, rdi                    ; bytes
  xor r13d, r13d                  ; UTF-16 units
  test r15, r15
  jz .alloc
  mov ecx, 65001
  xor edx, edx
  mov r8, r14
  mov r9d, r15d
  mov qword [rsp + 32], 0
  mov qword [rsp + 40], 0
  WCALL MultiByteToWideChar
  mov r13d, eax
.alloc:
  mov ecx, 2                      ; GMEM_MOVEABLE
  lea rdx, [r13 * 2 + 2]
  WCALL GlobalAlloc
  test rax, rax
  jz .free_fail
  mov rbx, rax
  mov rcx, rax
  WCALL GlobalLock
  test rax, rax
  jz .release_fail
  mov r12, rax
  mov word [rax + r13 * 2], 0
  test r13, r13
  jz .filled
  mov ecx, 65001
  xor edx, edx
  mov r8, r14
  mov r9d, r15d
  mov [rsp + 32], r12
  mov [rsp + 40], r13
  WCALL MultiByteToWideChar
.filled:
  mov rcx, rbx
  WCALL GlobalUnlock
  mov rcx, [hwnd]
  WCALL OpenClipboard
  test eax, eax
  jz .release_fail
  WCALL EmptyClipboard
  mov ecx, 13                     ; CF_UNICODETEXT
  mov rdx, rbx
  WCALL SetClipboardData
  mov r12, rax
  WCALL CloseClipboard
  test r12, r12
  jz .release_fail                ; otherwise the system owns the memory
  mov rdi, r14
  call heap_free
  mov eax, 1
  EPILOG
.release_fail:
  mov rcx, rbx
  WCALL GlobalFree
.free_fail:
  mov rdi, r14
  call heap_free
.fail:
  xor eax, eax
  EPILOG
ENDPROC clip_set

; clip_get() -> rax=heap UTF-8 or 0, rdx=length (may contain CRLF)
PROC clip_get
  mov rcx, [hwnd]
  WCALL OpenClipboard
  test eax, eax
  jz .none
  xor r14d, r14d                  ; result
  xor r15d, r15d                  ; length
  mov ecx, 13
  WCALL GetClipboardData
  test rax, rax
  jz .close
  mov rbx, rax
  mov rcx, rax
  WCALL GlobalLock
  test rax, rax
  jz .close
  mov r12, rax
  mov rcx, rbx                    ; never trust a terminator to be there
  WCALL GlobalSize
  shr rax, 1
  xor r13d, r13d
.length:
  cmp r13, rax
  jae .measured
  cmp word [r12 + r13 * 2], 0
  je .measured
  inc r13
  jmp .length
.measured:
  test r13, r13
  jz .unlock
  cmp r13, 0x10000000
  ja .unlock
  mov ecx, 65001
  xor edx, edx
  mov r8, r12
  mov r9d, r13d
  mov qword [rsp + 32], 0
  mov qword [rsp + 40], 0
  mov qword [rsp + 48], 0
  mov qword [rsp + 56], 0
  WCALL WideCharToMultiByte
  test eax, eax
  jz .unlock
  mov r15d, eax
  mov edi, eax
  call heap_alloc
  test rax, rax
  jz .unlock
  mov r14, rax
  mov ecx, 65001
  xor edx, edx
  mov r8, r12
  mov r9d, r13d
  mov [rsp + 32], r14
  mov [rsp + 40], r15
  mov qword [rsp + 48], 0
  mov qword [rsp + 56], 0
  WCALL WideCharToMultiByte
.unlock:
  mov rcx, rbx
  WCALL GlobalUnlock
.close:
  WCALL CloseClipboard
  mov rax, r14
  mov rdx, r15
  test rax, rax
  jnz .done
.none:
  xor eax, eax
  xor edx, edx
.done:
  EPILOG
ENDPROC clip_get

PROC win_close
  mov rcx, [hwnd]
  WCALL DestroyWindow
  EPILOG
ENDPROC win_close
