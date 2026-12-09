; ___chkstk_ms: what the C compiler (MinGW flavour) calls, with the frame size
; in rax, before a function whose frame is more than a page, so that the
; stack's guard page is touched in order. It keeps every register and does not
; move rsp itself.
%include "inc/abi.inc"

section .text

global ___chkstk_ms
align 16
___chkstk_ms:
  push rcx
  push rax
  cmp rax, 0x1000
  lea rcx, [rsp + 24]             ; the stack as the caller sees it
  jb .last
.probe:
  sub rcx, 0x1000
  test [rcx], rcx
  sub rax, 0x1000
  cmp rax, 0x1000
  ja .probe
.last:
  sub rcx, rax
  test [rcx], rcx
  pop rax
  pop rcx
  ret
