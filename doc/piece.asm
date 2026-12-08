; Flat piece table (PPT text boxes; Word will get the B-tree variant).
; Positions are byte offsets. The original buffer is borrowed, never written
; (it will be a file mapping); inserted text goes to an append-only buffer.
%include "inc/abi.inc"
extern heap_alloc
extern heap_free
extern heap_realloc

; Piece (32 bytes)
%define P_OFF     0
%define P_LEN     8
%define P_BUF     16              ; 0 = original, 1 = add
%define P_STYLE   20
%define P_LINES   24              ; newlines inside the piece
%define P_SIZE    32

; Table
%define T_ORIG    0               ; buffer base, index with P_BUF
%define T_ADD     8
%define T_ADDLEN  16
%define T_ADDCAP  24
%define T_PIECES  32
%define T_COUNT   40
%define T_CAP     48
%define T_LEN     56
%define T_LINES   64
%define T_SIZE    72

section .text

; count_newlines(rdi=ptr, rsi=len) -> rax
LEAF count_newlines
  xor eax, eax
  mov ecx, 0x0A0A0A0A
  movd xmm1, ecx
  pshufd xmm1, xmm1, 0
.wide:
  cmp rsi, 16
  jb .tail
  movdqu xmm0, [rdi]
  pcmpeqb xmm0, xmm1
  pmovmskb edx, xmm0
.bits:
  test edx, edx
  jz .next
  inc rax
  lea ecx, [rdx - 1]
  and edx, ecx
  jmp .bits
.next:
  add rdi, 16
  sub rsi, 16
  jmp .wide
.tail:
  test rsi, rsi
  jz .done
  cmp byte [rdi], 10
  jne .skip
  inc rax
.skip:
  inc rdi
  dec rsi
  jmp .tail
.done:
  ret

; piece_lines(rdi=table, rsi=piece): recompute P_LINES
PROC piece_lines
  mov rbx, rsi
  mov eax, [rbx + P_BUF]
  mov rdi, [rdi + T_ORIG + rax * 8]
  add rdi, [rbx + P_OFF]
  mov rsi, [rbx + P_LEN]
  call count_newlines
  mov [rbx + P_LINES], eax
  EPILOG
ENDPROC piece_lines

; reserve(rdi=table, rsi=extra pieces) -> eax=1 on success
PROC reserve
  mov rbx, rdi
  mov rax, [rbx + T_COUNT]
  add rax, rsi
  cmp rax, [rbx + T_CAP]
  jbe .ok
  mov r12, [rbx + T_CAP]
  add r12, r12
  cmp r12, rax
  cmovb r12, rax
  mov eax, 8
  cmp r12, rax
  cmovb r12, rax
  mov rdi, [rbx + T_PIECES]
  mov rsi, r12
  shl rsi, 5
  call heap_realloc
  test rax, rax
  jz .fail
  mov [rbx + T_PIECES], rax
  mov [rbx + T_CAP], r12
.ok:
  mov eax, 1
  EPILOG
.fail:
  xor eax, eax
  EPILOG
ENDPROC reserve

; open_slot(rdi=table, rsi=index) -> rax=piece; capacity must be reserved
LEAF open_slot
  mov r8, rdi
  mov rax, rsi
  shl rax, 5
  add rax, [r8 + T_PIECES]        ; slot
  mov rcx, [r8 + T_COUNT]
  sub rcx, rsi                    ; pieces to move up
  inc qword [r8 + T_COUNT]
  test rcx, rcx
  jz .done
  shl rcx, 5
  lea rsi, [rax + rcx - 1]
  lea rdi, [rsi + P_SIZE]
  std
  rep movsb
  cld
.done:
  ret

; remove(rdi=table, rsi=first, rdx=n)
LEAF remove
  mov rax, [rdi + T_COUNT]
  sub rax, rsi
  sub rax, rdx                    ; pieces after the hole
  sub [rdi + T_COUNT], rdx
  mov r8, [rdi + T_PIECES]
  shl rsi, 5
  shl rdx, 5
  lea rdi, [r8 + rsi]
  lea rsi, [rdi + rdx]
  mov rcx, rax
  shl rcx, 5
  rep movsb
  ret

; split(rdi=table, rsi=pos <= length) -> rax=index of the piece starting at
; pos. Needs one free slot.
PROC split
  mov rbx, rdi
  mov r12, rsi                    ; remaining offset
  xor r13d, r13d                  ; index
  mov r14, [rbx + T_PIECES]
.find:
  test r12, r12
  jz .at
  cmp r12, [r14 + P_LEN]
  jb .cut
  sub r12, [r14 + P_LEN]
  add r14, P_SIZE
  inc r13
  jmp .find
.at:
  mov rax, r13
  EPILOG
.cut:
  mov rdi, rbx
  lea rsi, [r13 + 1]
  call open_slot
  mov r15, rax                    ; right half
  movups xmm0, [r14]
  movups xmm1, [r14 + 16]
  movups [r15], xmm0
  movups [r15 + 16], xmm1
  add [r15 + P_OFF], r12
  sub [r15 + P_LEN], r12
  mov [r14 + P_LEN], r12
  mov rdi, rbx
  mov rsi, r14
  call piece_lines
  mov eax, [r15 + P_LINES]
  sub eax, [r14 + P_LINES]
  mov [r15 + P_LINES], eax
  lea rax, [r13 + 1]
  EPILOG
ENDPROC split

; try_merge(rdi=table, rsi=i): merge piece i with i-1 when contiguous
PROC try_merge
  test rsi, rsi
  jz .done
  cmp rsi, [rdi + T_COUNT]
  jae .done
  mov rax, rsi
  shl rax, 5
  add rax, [rdi + T_PIECES]       ; right
  lea rcx, [rax - P_SIZE]         ; left
  mov edx, [rax + P_BUF]
  cmp edx, [rcx + P_BUF]
  jne .done
  mov edx, [rax + P_STYLE]
  cmp edx, [rcx + P_STYLE]
  jne .done
  mov rdx, [rcx + P_OFF]
  add rdx, [rcx + P_LEN]
  cmp rdx, [rax + P_OFF]
  jne .done
  mov rdx, [rax + P_LEN]
  add [rcx + P_LEN], rdx
  mov edx, [rax + P_LINES]
  add [rcx + P_LINES], edx
  mov edx, 1
  call remove
.done:
  EPILOG
ENDPROC try_merge

; pt_new(rdi=original or 0, rsi=length) -> rax=table or 0
PROC pt_new
  mov r12, rdi
  mov r13, rsi
  mov edi, T_SIZE
  call heap_alloc
  test rax, rax
  jz .done
  mov rbx, rax
  mov rdi, rax
  mov ecx, T_SIZE / 8
  xor eax, eax
  rep stosq
  mov [rbx + T_ORIG], r12
  test r13, r13
  jz .ok
  mov rdi, rbx
  mov esi, 1
  call reserve
  test eax, eax
  jz .fail
  mov r14, [rbx + T_PIECES]
  xor eax, eax
  mov [r14 + P_OFF], rax
  mov [r14 + P_BUF], rax          ; buffer 0, style 0
  mov [r14 + P_LINES], rax
  mov [r14 + P_LEN], r13
  mov qword [rbx + T_COUNT], 1
  mov [rbx + T_LEN], r13
  mov rdi, rbx
  mov rsi, r14
  call piece_lines
  mov eax, [r14 + P_LINES]
  mov [rbx + T_LINES], rax
.ok:
  mov rax, rbx
.done:
  EPILOG
.fail:
  mov rdi, rbx
  call heap_free
  xor eax, eax
  EPILOG
ENDPROC pt_new

PROC pt_free
  mov rbx, rdi
  mov rdi, [rbx + T_ADD]
  call heap_free
  mov rdi, [rbx + T_PIECES]
  call heap_free
  mov rdi, rbx
  call heap_free
  EPILOG
ENDPROC pt_free

LEAF pt_length
  mov rax, [rdi + T_LEN]
  ret

LEAF pt_newlines
  mov rax, [rdi + T_LINES]
  ret

LEAF pt_piece_count
  mov rax, [rdi + T_COUNT]
  ret

; pt_insert(rdi=table, rsi=pos, rdx=text, rcx=len, r8d=style) -> eax=1 ok
PROC pt_insert, 16
  mov rbx, rdi
  mov r12, rsi                    ; pos
  mov r13, rdx                    ; text
  mov r14, rcx                    ; len
  mov [LOC], r8d
  cmp r12, [rbx + T_LEN]
  ja .fail
  test r14, r14
  jz .ok
  mov esi, 2                      ; split + new piece
  call reserve
  test eax, eax
  jz .fail
  ; grow the add buffer
  mov rax, [rbx + T_ADDLEN]
  add rax, r14
  cmp rax, [rbx + T_ADDCAP]
  jbe .copy
  mov r15, [rbx + T_ADDCAP]
  add r15, r15
  cmp r15, rax
  cmovb r15, rax
  mov rdi, [rbx + T_ADD]
  mov rsi, r15
  call heap_realloc
  test rax, rax
  jz .fail
  mov [rbx + T_ADD], rax
  mov [rbx + T_ADDCAP], r15
.copy:
  mov rdi, [rbx + T_ADD]
  add rdi, [rbx + T_ADDLEN]
  mov rsi, r13
  mov rcx, r14
  rep movsb

  mov rdi, rbx
  mov rsi, r12
  call split
  mov r13, rax                    ; index
  mov rdi, rbx
  mov rsi, r13
  call open_slot
  mov r15, rax
  mov rax, [rbx + T_ADDLEN]
  mov [r15 + P_OFF], rax
  mov [r15 + P_LEN], r14
  mov dword [r15 + P_BUF], 1
  mov eax, [LOC]
  mov [r15 + P_STYLE], eax
  mov qword [r15 + P_LINES], 0
  add [rbx + T_ADDLEN], r14
  add [rbx + T_LEN], r14
  mov rdi, rbx
  mov rsi, r15
  call piece_lines
  mov eax, [r15 + P_LINES]
  add [rbx + T_LINES], rax
  mov rdi, rbx
  lea rsi, [r13 + 1]
  call try_merge
  mov rdi, rbx
  mov rsi, r13
  call try_merge
.ok:
  mov eax, 1
  EPILOG
.fail:
  xor eax, eax
  EPILOG
ENDPROC pt_insert

; pt_delete(rdi=table, rsi=pos, rdx=len) -> eax=1 ok
PROC pt_delete
  mov rbx, rdi
  mov r12, rsi
  mov r13, rdx
  mov rax, [rbx + T_LEN]
  sub rax, r12
  jb .fail
  cmp r13, rax
  ja .fail
  test r13, r13
  jz .ok
  mov esi, 2
  call reserve
  test eax, eax
  jz .fail
  mov rdi, rbx
  mov rsi, r12
  call split
  mov r14, rax                    ; first
  mov rdi, rbx
  lea rsi, [r12 + r13]
  call split
  mov r15, rax                    ; one past last
  sub [rbx + T_LEN], r13
  mov rax, r14
  shl rax, 5
  add rax, [rbx + T_PIECES]
  mov rcx, r14
.lines:
  mov edx, [rax + P_LINES]
  sub [rbx + T_LINES], rdx
  add rax, P_SIZE
  inc rcx
  cmp rcx, r15
  jb .lines
  mov rdi, rbx
  mov rsi, r14
  mov rdx, r15
  sub rdx, r14
  call remove
  mov rdi, rbx
  mov rsi, r14
  call try_merge
.ok:
  mov eax, 1
  EPILOG
.fail:
  xor eax, eax
  EPILOG
ENDPROC pt_delete

; pt_set_style(rdi=table, rsi=pos, rdx=len, ecx=style) -> eax=1 ok
PROC pt_set_style, 16
  mov rbx, rdi
  mov r12, rsi
  mov r13, rdx
  mov [LOC], ecx
  mov rax, [rbx + T_LEN]
  sub rax, r12
  jb .fail
  cmp r13, rax
  ja .fail
  test r13, r13
  jz .ok
  mov esi, 2
  call reserve
  test eax, eax
  jz .fail
  mov rdi, rbx
  mov rsi, r12
  call split
  mov r14, rax
  mov rdi, rbx
  lea rsi, [r12 + r13]
  call split
  mov r15, rax
  mov rax, r14
  shl rax, 5
  add rax, [rbx + T_PIECES]
  mov ecx, [LOC]
  mov rdx, r14
.set:
  mov [rax + P_STYLE], ecx
  add rax, P_SIZE
  inc rdx
  cmp rdx, r15
  jb .set
.merge:                           ; from the right end back to the left edge
  mov rdi, rbx
  mov rsi, r15
  call try_merge
  cmp r15, r14
  je .ok
  dec r15
  jmp .merge
.ok:
  mov eax, 1
  EPILOG
.fail:
  xor eax, eax
  EPILOG
ENDPROC pt_set_style

; pt_read(rdi=table, rsi=pos, rdx=out, rcx=max) -> rax=bytes copied
PROC pt_read
  mov rbx, rdi
  mov r12, rsi                    ; offset still to skip
  mov rdi, rdx                    ; destination
  mov r13, rcx                    ; room
  mov r14, [rbx + T_PIECES]
  mov r15, [rbx + T_COUNT]
  xor eax, eax                    ; copied
.next:
  test r15, r15
  jz .done
  test r13, r13
  jz .done
  mov rcx, [r14 + P_LEN]
  cmp r12, rcx
  jae .skip
  sub rcx, r12
  cmp rcx, r13
  cmova rcx, r13
  mov edx, [r14 + P_BUF]
  mov rsi, [rbx + T_ORIG + rdx * 8]
  add rsi, [r14 + P_OFF]
  add rsi, r12
  xor r12d, r12d
  add rax, rcx
  sub r13, rcx
  rep movsb
  jmp .advance
.skip:
  sub r12, rcx
.advance:
  add r14, P_SIZE
  dec r15
  jmp .next
.done:
  EPILOG
ENDPROC pt_read

; pt_style_at(rdi=table, rsi=pos) -> eax=style, -1 past the end
LEAF pt_style_at
  mov rax, [rdi + T_PIECES]
  mov rcx, [rdi + T_COUNT]
.next:
  test rcx, rcx
  jz .none
  cmp rsi, [rax + P_LEN]
  jb .found
  sub rsi, [rax + P_LEN]
  add rax, P_SIZE
  dec rcx
  jmp .next
.found:
  mov eax, [rax + P_STYLE]
  ret
.none:
  mov eax, -1
  ret

EXPORT of_pt_new, pt_new
EXPORT of_pt_free, pt_free
EXPORT of_pt_length, pt_length
EXPORT of_pt_newlines, pt_newlines
EXPORT of_pt_piece_count, pt_piece_count
EXPORT of_pt_insert, pt_insert
EXPORT of_pt_delete, pt_delete
EXPORT of_pt_set_style, pt_set_style
EXPORT of_pt_read, pt_read
EXPORT of_pt_style_at, pt_style_at

; A snapshot holds only the piece array: the buffers are never rewritten, so
; old pieces stay valid.  {count, length, newlines, user value, pieces...}
%define SN_COUNT  0
%define SN_LEN    8
%define SN_LINES  16
%define SN_USER   24
%define SN_HDR    32

; pt_snapshot(rdi=table, rsi=user value) -> rax=snapshot or 0
PROC pt_snapshot
  mov rbx, rdi
  mov r12, rsi
  mov r13, [rbx + T_COUNT]
  shl r13, 5
  lea rdi, [r13 + SN_HDR]
  call heap_alloc
  test rax, rax
  jz .done
  mov rcx, [rbx + T_COUNT]
  mov [rax + SN_COUNT], rcx
  mov rcx, [rbx + T_LEN]
  mov [rax + SN_LEN], rcx
  mov rcx, [rbx + T_LINES]
  mov [rax + SN_LINES], rcx
  mov [rax + SN_USER], r12
  lea rdi, [rax + SN_HDR]
  mov rsi, [rbx + T_PIECES]
  mov rcx, r13
  rep movsb
.done:
  EPILOG
ENDPROC pt_snapshot

; pt_restore(rdi=table, rsi=snapshot) -> eax=1 ok
PROC pt_restore
  mov rbx, rdi
  mov r12, rsi
  mov rsi, [r12 + SN_COUNT]
  sub rsi, [rbx + T_COUNT]
  jbe .fits
  call reserve
  test eax, eax
  jz .done
.fits:
  mov rcx, [r12 + SN_COUNT]
  mov [rbx + T_COUNT], rcx
  shl rcx, 5
  mov rdi, [rbx + T_PIECES]
  lea rsi, [r12 + SN_HDR]
  rep movsb
  mov rax, [r12 + SN_LEN]
  mov [rbx + T_LEN], rax
  mov rax, [r12 + SN_LINES]
  mov [rbx + T_LINES], rax
  mov eax, 1
.done:
  EPILOG
ENDPROC pt_restore

; pt_read_styles(rdi=table, rsi=out): one 16-bit style per text byte
LEAF pt_read_styles
  mov r8, [rdi + T_PIECES]
  mov r9, [rdi + T_COUNT]
  mov rdi, rsi
.next:
  test r9, r9
  jz .done
  mov eax, [r8 + P_STYLE]
  mov rcx, [r8 + P_LEN]
  rep stosw
  add r8, P_SIZE
  dec r9
  jmp .next
.done:
  ret
