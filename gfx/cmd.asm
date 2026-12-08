; Render command buffer: ui/ and doc/ only record, backends only replay.
%include "inc/abi.inc"
%include "inc/gfx.inc"
extern heap_alloc
extern heap_free
extern heap_realloc
extern gfx_fill

%define CB_DATA   0
%define CB_COUNT  8
%define CB_CAP    16
%define CB_SIZE   24
%define MAX_CLIP  16

section .text

; cmd_new() -> rax=buffer or 0
PROC cmd_new
  mov edi, CB_SIZE
  call heap_alloc
  test rax, rax
  jz .done
  xor ecx, ecx
  mov [rax + CB_DATA], rcx
  mov [rax + CB_COUNT], rcx
  mov [rax + CB_CAP], rcx
.done:
  EPILOG
ENDPROC cmd_new

; cmd_free(rdi=buffer)
PROC cmd_free
  mov rbx, rdi
  mov rdi, [rbx + CB_DATA]
  call heap_free
  mov rdi, rbx
  call heap_free
  EPILOG
ENDPROC cmd_free

LEAF cmd_reset
  mov qword [rdi + CB_COUNT], 0
  ret

; cmd_reserve(rdi=buffer) -> rax=next record or 0
PROC cmd_reserve
  mov rbx, rdi
  mov rax, [rbx + CB_COUNT]
  cmp rax, [rbx + CB_CAP]
  jb .have
  mov r12, [rbx + CB_CAP]
  add r12, r12
  mov eax, 64
  cmp r12, rax
  cmovb r12, rax
  mov rdi, [rbx + CB_DATA]
  imul rsi, r12, CMD_SIZE
  call heap_realloc
  test rax, rax
  jz .done
  mov [rbx + CB_DATA], rax
  mov [rbx + CB_CAP], r12
.have:
  mov rax, [rbx + CB_COUNT]
  inc qword [rbx + CB_COUNT]
  imul rax, rax, CMD_SIZE
  add rax, [rbx + CB_DATA]
.done:
  EPILOG
ENDPROC cmd_reserve

; cmd_rect(rdi=buffer, esi=x, edx=y, ecx=w, r8d=h, r9d=colour)
PROC cmd_rect, 32
  mov [LOC], esi
  mov [LOC + 4], edx
  mov [LOC + 8], ecx
  mov [LOC + 12], r8d
  mov [LOC + 16], r9d
  call cmd_reserve
  test rax, rax
  jz .done
  mov dword [rax], CMD_RECT
  mov ecx, [LOC + 16]
  mov [rax + 4], ecx
  mov rcx, [LOC]
  mov [rax + 8], rcx
  mov rcx, [LOC + 8]
  mov [rax + 16], rcx
.done:
  EPILOG
ENDPROC cmd_rect

; cmd_clip_push(rdi=buffer, esi=x, edx=y, ecx=w, r8d=h)
PROC cmd_clip_push, 32
  mov [LOC], esi
  mov [LOC + 4], edx
  mov [LOC + 8], ecx
  mov [LOC + 12], r8d
  call cmd_reserve
  test rax, rax
  jz .done
  mov dword [rax], CMD_CLIP_PUSH
  mov rcx, [LOC]
  mov [rax + 8], rcx
  mov rcx, [LOC + 8]
  mov [rax + 16], rcx
.done:
  EPILOG
ENDPROC cmd_clip_push

PROC cmd_clip_pop
  call cmd_reserve
  test rax, rax
  jz .done
  mov dword [rax], CMD_CLIP_POP
.done:
  EPILOG
ENDPROC cmd_clip_pop

; rect_intersect(rdi=clip{x0,y0,x1,y1}, rsi=record{x,y,w,h}, rdx=out{x0,y0,x1,y1})
; 64-bit sums, so huge coordinates cannot wrap.
LEAF rect_intersect
  %assign axis 0
  %rep 2
    movsxd rax, dword [rsi + axis * 4]          ; x
    movsxd rcx, dword [rsi + 8 + axis * 4]      ; w
    add rcx, rax                                ; x + w
    movsxd r8, dword [rdi + axis * 4]
    cmp rax, r8
    cmovl rax, r8
    movsxd r8, dword [rdi + 8 + axis * 4]
    cmp rcx, r8
    cmovg rcx, r8
    cmp rax, r8
    cmovg rax, r8
    cmp rcx, rax
    cmovl rcx, rax                              ; never negative size
    mov [rdx + axis * 4], eax
    mov [rdx + 8 + axis * 4], ecx
    %assign axis axis + 1
  %endrep
  ret

; gfx_execute(rdi=buffer, rsi=surface, rdx=damage {x,y,w,h} or 0)
PROC gfx_execute, (MAX_CLIP + 1) * 16 + 16
  %define CLIPS LOC
  mov rbx, rdi
  mov r12, rsi
  mov dword [CLIPS], 0
  mov dword [CLIPS + 4], 0
  mov eax, [r12 + SF_W]
  mov [CLIPS + 8], eax
  mov eax, [r12 + SF_H]
  mov [CLIPS + 12], eax
  test rdx, rdx
  jz .start
  lea rdi, [CLIPS]
  mov rsi, rdx
  lea rdx, [CLIPS]
  call rect_intersect
.start:
  xor r13d, r13d                  ; clip depth
  xor r14d, r14d                  ; skipped pushes beyond MAX_CLIP
  xor r15d, r15d                  ; command index
.next:
  cmp r15, [rbx + CB_COUNT]
  jae .done
  imul rax, r15, CMD_SIZE
  add rax, [rbx + CB_DATA]
  inc r15
  cmp dword [rax], CMD_RECT
  je .rect
  cmp dword [rax], CMD_CLIP_PUSH
  je .push
  cmp dword [rax], CMD_CLIP_POP
  je .pop
  jmp .next

.rect:
  mov ecx, [rax + 4]
  mov [CLIPS + (MAX_CLIP + 1) * 16], ecx        ; colour
  lea rsi, [rax + 8]
  mov eax, r13d
  shl eax, 4
  lea rdi, [CLIPS + rax]
  lea rdx, [CLIPS + MAX_CLIP * 16]              ; scratch slot
  call rect_intersect
  mov rdi, r12
  mov esi, [CLIPS + MAX_CLIP * 16]
  mov edx, [CLIPS + MAX_CLIP * 16 + 4]
  mov ecx, [CLIPS + MAX_CLIP * 16 + 8]
  mov r8d, [CLIPS + MAX_CLIP * 16 + 12]
  mov r9d, [CLIPS + (MAX_CLIP + 1) * 16]
  call gfx_fill
  jmp .next

.push:
  cmp r13d, MAX_CLIP - 1
  jae .overflow
  lea rsi, [rax + 8]
  mov eax, r13d
  shl eax, 4
  lea rdi, [CLIPS + rax]
  lea rdx, [CLIPS + rax + 16]
  call rect_intersect
  inc r13d
  jmp .next
.overflow:
  inc r14d
  jmp .next
.pop:
  test r14d, r14d
  jz .real_pop
  dec r14d
  jmp .next
.real_pop:
  test r13d, r13d
  jz .next
  dec r13d
  jmp .next
.done:
  EPILOG
ENDPROC gfx_execute

EXPORT of_cmd_new, cmd_new
EXPORT of_cmd_free, cmd_free
EXPORT of_cmd_reset, cmd_reset
EXPORT of_cmd_rect, cmd_rect
EXPORT of_cmd_clip_push, cmd_clip_push
EXPORT of_cmd_clip_pop, cmd_clip_pop
EXPORT of_gfx_execute, gfx_execute
