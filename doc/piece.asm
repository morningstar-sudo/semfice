; Piece table on a copy-on-write B-tree. Positions are byte offsets.
;
; Nodes never change once published: an edit copies the path down to the
; change and swaps in a new root, so a snapshot is just a root (undo), and
; other threads can read a root while one thread edits.
;   - reference counts (touched only by the editing thread) let versions share
;     nodes;
;   - epochs protect readers: a node without references is only retired, and
;     freed once no reader that could have seen it is still reading.
; The original buffer is borrowed, never written (it can be a file mapping);
; inserted text goes to append-only blocks that never move.
%include "inc/abi.inc"
extern heap_alloc
extern heap_free

%define FANOUT   32
%define FEW      8                ; fewer entries than this: merge a neighbour
%define READERS  16

; node header, followed by up to FANOUT entries
%define N_REFS   0
%define N_LEAF   4                ; byte
%define N_COUNT  6                ; word: entries
%define N_BYTES  8                ; totals of the whole subtree
%define N_LINES  16
%define N_PIECES 24
%define N_NEXT   32               ; retired list
%define N_EPOCH  40
%define N_DATA   48

; leaf entry: a piece
%define Q_PTR    0
%define Q_LEN    8                ; u32
%define Q_LINES  12               ; u32: newlines inside
%define Q_STYLE  16
%define Q_SIZE   24

; table
%define T_ROOT    0               ; 0 = empty
%define T_USERS   8               ; the owner plus each snapshot
%define T_BLOCKS  16              ; text blocks {next, used, size, bytes...}
%define T_RETIRED 24
%define T_NRETIRE 32
%define T_NODES   40              ; allocated, retired ones included
%define T_EPOCH   48
%define T_READERS 56              ; epoch of each active reader, 0 = free
%define T_SIZE    (56 + READERS * 8)

%define BLK_NEXT 0
%define BLK_USED 8
%define BLK_SIZE 16
%define BLK_DATA 24

; a snapshot
%define SN_TABLE 0
%define SN_ROOT  8
%define SN_USER  24
%define SN_HDR   32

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

; ------------------------------------------------------------------- nodes
; node_new(rdi=table, esi=leaf, rdx=entries, ecx=count) -> rax=node with no
; references yet. Children of an inner node gain one each.
PROC node_new
  mov rbx, rdi
  mov r12d, esi
  mov r13, rdx
  mov r14d, ecx
  mov edi, N_DATA + FANOUT * Q_SIZE
  test r12d, r12d
  jnz .size
  mov edi, N_DATA + FANOUT * 8
.size:
  call heap_alloc
  test rax, rax
  jz .oom
  mov r15, rax
  inc qword [rbx + T_NODES]
  xor eax, eax
  mov [r15 + N_REFS], eax
  mov [r15 + N_LEAF], r12b
  mov [r15 + N_COUNT], r14w
  mov [r15 + N_NEXT], rax
  mov [r15 + N_EPOCH], rax
  lea rdi, [r15 + N_DATA]
  mov rsi, r13
  mov eax, r14d
  mov ecx, 8
  test r12d, r12d
  jz .copy
  mov ecx, Q_SIZE
.copy:
  imul ecx, eax
  rep movsb
  xor r8d, r8d                    ; bytes
  xor r9d, r9d                    ; lines
  xor r10d, r10d                  ; pieces
  xor ecx, ecx
.sum:
  cmp ecx, r14d
  jae .summed
  test r12d, r12d
  jz .child
  imul eax, ecx, Q_SIZE
  mov edx, [r15 + N_DATA + rax + Q_LEN]
  add r8, rdx
  mov edx, [r15 + N_DATA + rax + Q_LINES]
  add r9, rdx
  inc r10
  inc ecx
  jmp .sum
.child:
  mov rax, [r15 + N_DATA + rcx * 8]
  inc dword [rax + N_REFS]
  add r8, [rax + N_BYTES]
  add r9, [rax + N_LINES]
  add r10, [rax + N_PIECES]
  inc ecx
  jmp .sum
.summed:
  mov [r15 + N_BYTES], r8
  mov [r15 + N_LINES], r9
  mov [r15 + N_PIECES], r10
  mov rax, r15
  EPILOG
.oom:
  ud2
ENDPROC node_new

; node_drop(rdi=table, rsi=node or 0): if nothing refers to it, retire it and
; let go of its children
PROC node_drop
  mov rbx, rdi
  mov r12, rsi
  test r12, r12
  jz .done
  cmp dword [r12 + N_REFS], 0
  jne .done
  cmp byte [r12 + N_LEAF], 0
  jne .retire
  xor r13d, r13d
.child:
  movzx eax, word [r12 + N_COUNT]
  cmp r13d, eax
  jae .retire
  mov rsi, [r12 + N_DATA + r13 * 8]
  inc r13d
  dec dword [rsi + N_REFS]
  jnz .child
  mov rdi, rbx
  call node_drop
  jmp .child
.retire:
  mov rax, [rbx + T_EPOCH]
  mov [r12 + N_EPOCH], rax
  mov rax, [rbx + T_RETIRED]
  mov [r12 + N_NEXT], rax
  mov [rbx + T_RETIRED], r12
  inc qword [rbx + T_NRETIRE]
.done:
  EPILOG
ENDPROC node_drop

; node_unref(rdi=table, rsi=node or 0)
PROC node_unref
  test rsi, rsi
  jz .done
  dec dword [rsi + N_REFS]
  call node_drop
.done:
  EPILOG
ENDPROC node_unref

; tree_reclaim(rdi=table): free the retired nodes no reader can still be using
PROC tree_reclaim
  mov rbx, rdi
  mfence
  mov r12, -1                     ; oldest epoch still being read
  xor ecx, ecx
.reader:
  mov rax, [rbx + T_READERS + rcx * 8]
  test rax, rax
  jz .next_reader
  cmp rax, r12
  cmovb r12, rax
.next_reader:
  inc ecx
  cmp ecx, READERS
  jb .reader
  lea r13, [rbx + T_RETIRED]      ; link to patch
.node:
  mov r14, [r13]
  test r14, r14
  jz .done
  cmp [r14 + N_EPOCH], r12
  jae .keep
  mov rax, [r14 + N_NEXT]
  mov [r13], rax
%ifdef DEBUG
  mov rdi, r14                    ; poison, so a stale reader shows up
  mov al, 0xDD
  mov ecx, N_DATA + FANOUT * 8
  rep stosb
%endif
  mov rdi, r14
  call heap_free
  dec qword [rbx + T_NRETIRE]
  dec qword [rbx + T_NODES]
  jmp .node
.keep:
  lea r13, [r14 + N_NEXT]
  jmp .node
.done:
  EPILOG
ENDPROC tree_reclaim

; tree_publish(rdi=table, rsi=new root or 0): swap it in for the old one
PROC tree_publish
  mov rbx, rdi
  test rsi, rsi
  jz .swap
  inc dword [rsi + N_REFS]
.swap:
  xchg [rbx + T_ROOT], rsi        ; also orders the writes before it
  mov rdi, rbx
  call node_unref
  inc qword [rbx + T_EPOCH]
  mov rdi, rbx
  call tree_reclaim
  EPILOG
ENDPROC tree_publish

; build(rdi=table, esi=leaf, rdx=entries, ecx=count <= 2 * FANOUT)
;     -> rax=node or 0, rdx=second node or 0
PROC build, 16
  mov rbx, rdi
  mov r12d, esi
  mov r13, rdx
  mov r14d, ecx
  xor eax, eax
  xor edx, edx
  test r14d, r14d
  jz .done
  cmp r14d, FANOUT
  ja .two
  mov rdx, r13
  call node_new
  xor edx, edx
.done:
  EPILOG
.two:
  mov r15d, r14d
  shr r15d, 1                     ; entries on the left
  mov ecx, r15d
  mov rdx, r13
  call node_new
  mov [LOC], rax
  mov eax, 8
  test r12d, r12d
  jz .step
  mov eax, Q_SIZE
.step:
  imul eax, r15d
  mov rdi, rbx
  mov esi, r12d
  lea rdx, [r13 + rax]
  mov ecx, r14d
  sub ecx, r15d
  call node_new
  mov rdx, rax
  mov rax, [LOC]
  EPILOG
ENDPROC build

; push_piece(rdi=array, esi=count, rdx=piece) -> eax=new count; a piece that
; continues the previous one in memory and style is joined to it
LEAF push_piece
  cmp dword [rdx + Q_LEN], 0
  jne .real
  mov eax, esi
  ret
.real:
  imul eax, esi, Q_SIZE
  add rdi, rax                    ; free slot
  test esi, esi
  jz .append
  mov rax, [rdi - Q_SIZE + Q_PTR]
  mov ecx, [rdi - Q_SIZE + Q_LEN]
  add rax, rcx
  cmp rax, [rdx + Q_PTR]
  jne .append
  mov eax, [rdi - Q_SIZE + Q_STYLE]
  cmp eax, [rdx + Q_STYLE]
  jne .append
  mov eax, [rdx + Q_LEN]
  add [rdi - Q_SIZE + Q_LEN], eax
  mov eax, [rdx + Q_LINES]
  add [rdi - Q_SIZE + Q_LINES], eax
  mov eax, esi
  ret
.append:
  mov rax, [rdx]
  mov [rdi], rax
  mov rax, [rdx + 8]
  mov [rdi + 8], rax
  mov rax, [rdx + 16]
  mov [rdi + 16], rax
  lea eax, [rsi + 1]
  ret

; cut(rdi=piece, rsi=from, rdx=to, rcx=out): the part [from, to) of a piece,
; with its own newline count
PROC cut
  mov rbx, rdi
  mov r12, rsi
  mov r13, rdx
  mov r14, rcx
  mov rax, [rbx + Q_PTR]
  add rax, r12
  mov [r14 + Q_PTR], rax
  mov rax, r13
  sub rax, r12
  mov [r14 + Q_LEN], eax
  mov eax, [rbx + Q_STYLE]
  mov [r14 + Q_STYLE], rax
  mov eax, [rbx + Q_LINES]
  mov [r14 + Q_LINES], eax
  mov ecx, [rbx + Q_LEN]
  test r12, r12
  jnz .count
  cmp r13, rcx
  je .done                        ; the whole piece: already counted
.count:
  mov rdi, [r14 + Q_PTR]
  mov esi, [r14 + Q_LEN]
  call count_newlines
  mov [r14 + Q_LINES], eax
.done:
  EPILOG
ENDPROC cut

; ---------------------------------------------------------------- editing
; edit(rdi=table, rsi=node, rdx=position, rcx=bytes to delete, r8=piece to
;      insert or 0) -> rax, rdx = the node(s) replacing it
; Either deletes or inserts.
PROC tree_edit, 40 * Q_SIZE + 96
  %define E_POS    LOC
  %define E_END    LOC + 8        ; position + deleted
  %define E_NEW    LOC + 16       ; 0 once placed
  %define E_N      LOC + 24       ; entries gathered
  %define E_PART   LOC + 32       ; one piece
  %define E_LIST   LOC + 64
  mov rbx, rdi
  mov r12, rsi                    ; node
  mov [E_POS], rdx
  add rcx, rdx
  mov [E_END], rcx
  mov [E_NEW], r8
  mov dword [E_N], 0
  xor r13d, r13d                  ; entry
  xor r14d, r14d                  ; where it starts
  cmp byte [r12 + N_LEAF], 0
  je .inner

.piece:
  movzx eax, word [r12 + N_COUNT]
  cmp r13d, eax
  jae .leaf_end
  imul eax, r13d, Q_SIZE
  lea r15, [r12 + N_DATA + rax]
  inc r13d
  ; the part before the position
  mov rdx, [E_POS]
  sub rdx, r14
  jns .head
  xor edx, edx
.head:
  mov eax, [r15 + Q_LEN]
  cmp rdx, rax
  cmova rdx, rax
  mov rdi, r15
  xor esi, esi
  lea rcx, [E_PART]
  call cut
  lea rdi, [E_LIST]
  mov esi, [E_N]
  lea rdx, [E_PART]
  call push_piece
  mov [E_N], eax
  ; the new piece, in the first place that reaches the position
  mov rdx, [E_NEW]
  test rdx, rdx
  jz .tail
  mov eax, [r15 + Q_LEN]
  add rax, r14
  cmp [E_POS], rax
  ja .tail
  lea rdi, [E_LIST]
  mov esi, [E_N]
  call push_piece
  mov [E_N], eax
  mov qword [E_NEW], 0
.tail:                            ; the part after what is deleted
  mov rsi, [E_END]
  sub rsi, r14
  jns .from
  xor esi, esi
.from:
  mov edx, [r15 + Q_LEN]
  add r14, rdx
  cmp rsi, rdx
  jae .piece
  mov rdi, r15
  lea rcx, [E_PART]
  call cut
  lea rdi, [E_LIST]
  mov esi, [E_N]
  lea rdx, [E_PART]
  call push_piece
  mov [E_N], eax
  jmp .piece
.leaf_end:
  mov rdx, [E_NEW]                ; an empty leaf
  test rdx, rdx
  jz .make_leaf
  lea rdi, [E_LIST]
  mov esi, [E_N]
  call push_piece
  mov [E_N], eax
.make_leaf:
  mov rdi, rbx
  mov esi, 1
  lea rdx, [E_LIST]
  mov ecx, [E_N]
  call build
  EPILOG

.inner:
  movzx eax, word [r12 + N_COUNT]
  cmp r13d, eax
  jae .inner_end
  mov r15, [r12 + N_DATA + r13 * 8]
  inc r13d
  mov rax, r14                    ; child covers [r14, rax)
  add rax, [r15 + N_BYTES]
  cmp qword [E_NEW], 0
  je .deleting
  cmp [E_POS], rax
  ja .keep                        ; the insertion comes later
  mov rdi, rbx
  mov rsi, r15
  mov rdx, [E_POS]
  sub rdx, r14
  xor ecx, ecx
  mov r8, [E_NEW]
  mov qword [E_NEW], 0
  jmp .recurse
.deleting:
  mov rcx, [E_END]
  cmp rcx, [E_POS]
  je .keep                        ; nothing (left) to do
  cmp [E_POS], rax
  jae .keep
  cmp rcx, r14
  jbe .keep
  cmp [E_POS], r14
  ja .partly
  cmp rcx, rax
  jae .gone                       ; wholly deleted
.partly:
  mov rdx, [E_POS]
  sub rdx, r14
  jns .start
  xor edx, edx
.start:
  cmp rcx, rax
  cmova rcx, rax
  sub rcx, r14
  sub rcx, rdx                    ; bytes of this child to delete
  mov rdi, rbx
  mov rsi, r15
  xor r8d, r8d
.recurse:
  mov r14, rax
  call tree_edit
  test rax, rax
  jz .inner
  mov ecx, [E_N]
  mov [E_LIST + rcx * 8], rax
  inc ecx
  test rdx, rdx
  jz .stored
  mov [E_LIST + rcx * 8], rdx
  inc ecx
.stored:
  mov [E_N], ecx
  jmp .inner
.gone:
  mov r14, rax
  jmp .inner
.keep:
  mov r14, rax
  mov ecx, [E_N]
  mov [E_LIST + rcx * 8], r15
  inc dword [E_N]
  jmp .inner
.inner_end:
  mov rdi, rbx
  lea rsi, [E_LIST]
  mov edx, [E_N]
  call tree_balance
  mov ecx, eax
  mov rdi, rbx
  xor esi, esi
  lea rdx, [E_LIST]
  call build
  EPILOG
ENDPROC tree_edit

; tree_balance(rdi=table, rsi=children, edx=count <= FANOUT + 4) -> eax=new count:
; a child with few entries is merged with its neighbour
PROC tree_balance, 64 * Q_SIZE + 64
  %define B_N     LOC
  %define B_FIRST LOC + 8
  %define B_PAIR  LOC + 16
  %define B_MERGE LOC + 64
  mov rbx, rdi
  mov r12, rsi
  mov [B_N], edx
  xor r13d, r13d                  ; child
.child:
  cmp r13d, [B_N]
  jae .done
  cmp dword [B_N], 2
  jb .done
  mov rax, [r12 + r13 * 8]
  cmp word [rax + N_COUNT], FEW
  jae .next
  mov eax, r13d                   ; merge with the right neighbour, or left
  inc eax
  cmp eax, [B_N]
  jb .pair
  dec r13d
.pair:
  mov [B_FIRST], r13d
  mov r14, [r12 + r13 * 8]
  mov r15, [r12 + r13 * 8 + 8]
  mov eax, 8
  cmp byte [r14 + N_LEAF], 0
  je .width
  mov eax, Q_SIZE
.width:
  movzx ecx, word [r14 + N_COUNT]
  imul ecx, eax
  lea rdi, [B_MERGE]
  lea rsi, [r14 + N_DATA]
  rep movsb
  movzx ecx, word [r15 + N_COUNT]
  imul ecx, eax
  lea rsi, [r15 + N_DATA]
  rep movsb
  movzx ecx, word [r14 + N_COUNT]
  movzx eax, word [r15 + N_COUNT]
  add ecx, eax
  movzx esi, byte [r14 + N_LEAF]
  mov rdi, rbx
  lea rdx, [B_MERGE]
  call build
  mov [B_PAIR], rax
  mov [B_PAIR + 8], rdx
  mov rdi, rbx                    ; fresh ones that are no longer wanted
  mov rsi, r14
  call node_drop
  mov rdi, rbx
  mov rsi, r15
  call node_drop
  mov ecx, [B_FIRST]
  mov rax, [B_PAIR]
  mov [r12 + rcx * 8], rax
  mov rdx, [B_PAIR + 8]
  test rdx, rdx
  jz .one
  mov [r12 + rcx * 8 + 8], rdx
  lea r13d, [rcx + 2]
  jmp .child
.one:
  lea eax, [rcx + 1]              ; close the gap
.shift:
  lea edx, [rax + 1]
  cmp edx, [B_N]
  jae .shifted
  mov r8, [r12 + rdx * 8]
  mov [r12 + rax * 8], r8
  inc eax
  jmp .shift
.shifted:
  dec dword [B_N]
  mov r13d, [B_FIRST]             ; the merged one may still be small
  jmp .child
.next:
  inc r13d
  jmp .child
.done:
  mov eax, [B_N]
  EPILOG
ENDPROC tree_balance

; tree_restyle(rdi=table, rsi=node, rdx=from, rcx=to, r8d=style) -> rax, rdx
PROC tree_restyle, 40 * Q_SIZE + 96
  %define R_FROM  LOC
  %define R_TO    LOC + 8
  %define R_STYLE LOC + 16
  %define R_N     LOC + 24
  %define R_PART  LOC + 32
  %define R_LIST  LOC + 64
  mov rbx, rdi
  mov r12, rsi
  mov [R_FROM], rdx
  mov [R_TO], rcx
  mov [R_STYLE], r8d
  mov dword [R_N], 0
  xor r13d, r13d
  xor r14d, r14d                  ; start of the entry
  cmp byte [r12 + N_LEAF], 0
  je .inner
.piece:
  movzx eax, word [r12 + N_COUNT]
  cmp r13d, eax
  jae .leaf_end
  imul eax, r13d, Q_SIZE
  lea r15, [r12 + N_DATA + rax]
  inc r13d
%macro PART 3                     ; from, to (registers), tree_restyle?
  cmp %1, %2
  jae %%none
  mov rdi, r15
  mov rsi, %1
  mov rdx, %2
  lea rcx, [R_PART]
  call cut
  %if %3
    mov eax, [R_STYLE]
    mov [R_PART + Q_STYLE], eax
  %endif
  lea rdi, [R_LIST]
  mov esi, [R_N]
  lea rdx, [R_PART]
  call push_piece
  mov [R_N], eax
%%none:
%endmacro
  ; a = clamp(from - start), b = clamp(to - start)
%macro CLAMP 2                    ; destination, bound
  mov %1, %2
  sub %1, r14
  jns %%ok
  xor %1, %1
%%ok:
  mov eax, [r15 + Q_LEN]
  cmp %1, rax
  cmova %1, rax
%endmacro
  CLAMP r8, [R_FROM]
  xor r9d, r9d
  PART r9, r8, 0
  CLAMP r8, [R_FROM]
  CLAMP r9, [R_TO]
  PART r8, r9, 1
  CLAMP r8, [R_TO]
  mov r9d, [r15 + Q_LEN]
  PART r8, r9, 0
  mov eax, [r15 + Q_LEN]
  add r14, rax
  jmp .piece
.leaf_end:
  mov rdi, rbx
  mov esi, 1
  lea rdx, [R_LIST]
  mov ecx, [R_N]
  call build
  EPILOG
.inner:
  movzx eax, word [r12 + N_COUNT]
  cmp r13d, eax
  jae .inner_end
  mov r15, [r12 + N_DATA + r13 * 8]
  inc r13d
  mov rax, r14
  add rax, [r15 + N_BYTES]
  cmp [R_FROM], rax
  jae .keep
  cmp [R_TO], r14
  jbe .keep
  mov rdx, [R_FROM]
  sub rdx, r14
  jns .from
  xor edx, edx
.from:
  mov rcx, [R_TO]
  cmp rcx, rax
  cmova rcx, rax
  sub rcx, r14
  mov r14, rax
  mov rdi, rbx
  mov rsi, r15
  mov r8d, [R_STYLE]
  call tree_restyle
  mov ecx, [R_N]
  mov [R_LIST + rcx * 8], rax
  inc ecx
  test rdx, rdx
  jz .stored
  mov [R_LIST + rcx * 8], rdx
  inc ecx
.stored:
  mov [R_N], ecx
  jmp .inner
.keep:
  mov r14, rax
  mov ecx, [R_N]
  mov [R_LIST + rcx * 8], r15
  inc dword [R_N]
  jmp .inner
.inner_end:
  mov rdi, rbx
  lea rsi, [R_LIST]
  mov edx, [R_N]
  call tree_balance
  mov ecx, eax
  mov rdi, rbx
  xor esi, esi
  lea rdx, [R_LIST]
  call build
  EPILOG
ENDPROC tree_restyle

; install(rdi=table, rax=node or 0, rdx=second): make the result the root,
; growing or shrinking the tree
PROC install, 32
  mov rbx, rdi
  mov r12, rax
  test rdx, rdx
  jz .shrink
  mov [LOC], rax
  mov [LOC + 8], rdx
  xor esi, esi
  lea rdx, [LOC]
  mov ecx, 2
  call node_new
  mov r12, rax
.shrink:                          ; an inner root with one child is not needed
  test r12, r12
  jz .done
  cmp byte [r12 + N_LEAF], 0
  jne .done
  cmp word [r12 + N_COUNT], 1
  jne .done
  mov r13, [r12 + N_DATA]
  inc dword [r13 + N_REFS]        ; keep the child while the root goes
  mov rdi, rbx
  mov rsi, r12
  call node_drop
  dec dword [r13 + N_REFS]
  mov r12, r13
  jmp .shrink
.done:
  mov rdi, rbx
  mov rsi, r12
  call tree_publish
  EPILOG
ENDPROC install

; ------------------------------------------------------------------ table
; store(rdi=table, rsi=text, rdx=length) -> rax=where it was copied, or 0
PROC store
  mov rbx, rdi
  mov r12, rsi
  mov r13, rdx
  mov r14, [rbx + T_BLOCKS]
  test r14, r14
  jz .new
  mov rax, [r14 + BLK_SIZE]
  sub rax, [r14 + BLK_USED]
  cmp r13, rax
  jbe .copy
.new:
  mov r15d, 256                   ; blocks double up to 1 MB
  test r14, r14
  jz .sized
  mov r15, [r14 + BLK_SIZE]
  cmp r15, 1 << 20
  jae .sized
  add r15, r15
.sized:
  cmp r15, r13
  cmovb r15, r13
  lea rdi, [r15 + BLK_DATA]
  call heap_alloc
  test rax, rax
  jz .done
  mov [rax + BLK_NEXT], r14
  mov qword [rax + BLK_USED], 0
  mov [rax + BLK_SIZE], r15
  mov [rbx + T_BLOCKS], rax
  mov r14, rax
.copy:
  mov rdi, [r14 + BLK_USED]
  lea rdi, [r14 + rdi + BLK_DATA]
  mov rax, rdi
  mov rsi, r12
  mov rcx, r13
  rep movsb
  add [r14 + BLK_USED], r13
.done:
  EPILOG
ENDPROC store

; pt_new(rdi=original or 0, rsi=length) -> rax=table or 0
PROC pt_new, 32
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
  mov qword [rbx + T_USERS], 1
  mov qword [rbx + T_EPOCH], 1
  test r13, r13
  jz .ok
  mov [LOC + Q_PTR], r12
  mov [LOC + Q_LEN], r13d
  mov qword [LOC + Q_STYLE], 0
  mov rdi, r12
  mov rsi, r13
  call count_newlines
  mov [LOC + Q_LINES], eax
  mov rdi, rbx
  mov esi, 1
  lea rdx, [LOC]
  mov ecx, 1
  call node_new
  inc dword [rax + N_REFS]
  mov [rbx + T_ROOT], rax
.ok:
  mov rax, rbx
.done:
  EPILOG
ENDPROC pt_new

; release(rdi=table): one user less; the last one takes everything along
PROC release_table
  mov rbx, rdi
  dec qword [rbx + T_USERS]
  jnz .done
  xor esi, esi
  call tree_publish                    ; lets the tree go
.block:
  mov rdi, [rbx + T_BLOCKS]
  test rdi, rdi
  jz .last
  mov rax, [rdi + BLK_NEXT]
  mov [rbx + T_BLOCKS], rax
  call heap_free
  jmp .block
.last:
  mov rdi, rbx
  call heap_free
.done:
  EPILOG
ENDPROC release_table

; pt_free(rdi=table). Snapshots may be freed afterwards.
PROC pt_free
  call release_table
  EPILOG
ENDPROC pt_free

LEAF pt_length
  mov rax, [rdi + T_ROOT]
  test rax, rax
  jz .done
  mov rax, [rax + N_BYTES]
.done:
  ret

LEAF pt_newlines
  mov rax, [rdi + T_ROOT]
  test rax, rax
  jz .done
  mov rax, [rax + N_LINES]
.done:
  ret

LEAF pt_piece_count
  mov rax, [rdi + T_ROOT]
  test rax, rax
  jz .done
  mov rax, [rax + N_PIECES]
.done:
  ret

; pt_insert(rdi=table, rsi=pos, rdx=text, rcx=len, r8d=style) -> eax=1 ok
PROC pt_insert, 32
  mov rbx, rdi
  mov r12, rsi
  mov r13, rdx
  mov r14, rcx
  mov r15d, r8d
  call pt_length
  cmp r12, rax
  ja .fail
  test r14, r14
  jz .ok
  mov rdi, rbx
  mov rsi, r13
  mov rdx, r14
  call store
  test rax, rax
  jz .fail
  mov [LOC + Q_PTR], rax
  mov [LOC + Q_LEN], r14d
  mov [LOC + Q_STYLE], r15
  mov rdi, rax
  mov rsi, r14
  call count_newlines
  mov [LOC + Q_LINES], eax
  mov rsi, [rbx + T_ROOT]
  test rsi, rsi
  jnz .edit
  mov rdi, rbx                    ; the first piece
  mov esi, 1
  lea rdx, [LOC]
  mov ecx, 1
  call node_new
  xor edx, edx
  jmp .install
.edit:
  mov rdi, rbx
  mov rdx, r12
  xor ecx, ecx
  lea r8, [LOC]
  call tree_edit
.install:
  mov rdi, rbx
  call install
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
  call pt_length
  sub rax, r12
  jb .fail
  cmp r13, rax
  ja .fail
  test r13, r13
  jz .ok
  mov rdi, rbx
  mov rsi, [rbx + T_ROOT]
  mov rdx, r12
  mov rcx, r13
  xor r8d, r8d
  call tree_edit
  mov rdi, rbx
  call install
.ok:
  mov eax, 1
  EPILOG
.fail:
  xor eax, eax
  EPILOG
ENDPROC pt_delete

; pt_set_style(rdi=table, rsi=pos, rdx=len, ecx=style) -> eax=1 ok
PROC pt_set_style
  mov rbx, rdi
  mov r12, rsi
  mov r13, rdx
  mov r14d, ecx
  call pt_length
  sub rax, r12
  jb .fail
  cmp r13, rax
  ja .fail
  test r13, r13
  jz .ok
  mov rdi, rbx
  mov rsi, [rbx + T_ROOT]
  mov rdx, r12
  lea rcx, [r12 + r13]
  mov r8d, r14d
  call tree_restyle
  mov rdi, rbx
  call install
.ok:
  mov eax, 1
  EPILOG
.fail:
  xor eax, eax
  EPILOG
ENDPROC pt_set_style

; node_read(rdi=node or 0, rsi=pos, rdx=out, rcx=max) -> rax=bytes copied
PROC node_read, 16
  xor eax, eax
  test rdi, rdi
  jz .done
  mov rbx, rdi
  mov r12, rsi                    ; still to skip
  mov r13, rdx                    ; destination
  mov r14, rcx                    ; room
  xor r15d, r15d                  ; entry
  mov qword [LOC], 0              ; copied
.next:
  test r14, r14
  jz .total
  movzx eax, word [rbx + N_COUNT]
  cmp r15d, eax
  jae .total
  cmp byte [rbx + N_LEAF], 0
  je .child
  imul eax, r15d, Q_SIZE
  inc r15d
  mov ecx, [rbx + N_DATA + rax + Q_LEN]
  cmp r12, rcx
  jae .skip
  mov rsi, [rbx + N_DATA + rax + Q_PTR]
  add rsi, r12
  sub rcx, r12
  xor r12d, r12d
  cmp rcx, r14
  cmova rcx, r14
  mov rdi, r13
  add r13, rcx
  sub r14, rcx
  add [LOC], rcx
  rep movsb
  jmp .next
.child:
  mov rdi, [rbx + N_DATA + r15 * 8]
  inc r15d
  mov rcx, [rdi + N_BYTES]
  cmp r12, rcx
  jae .skip
  mov rsi, r12
  mov rdx, r13
  mov rcx, r14
  call node_read
  xor r12d, r12d
  add r13, rax
  sub r14, rax
  add [LOC], rax
  jmp .next
.skip:
  sub r12, rcx
  jmp .next
.total:
  mov rax, [LOC]
.done:
  EPILOG
ENDPROC node_read

; pt_read(rdi=table, rsi=pos, rdx=out, rcx=max) -> rax=bytes copied
PROC pt_read
  mov rdi, [rdi + T_ROOT]
  call node_read
  EPILOG
ENDPROC pt_read

; pt_style_at(rdi=table, rsi=pos) -> eax=style, -1 past the end
LEAF pt_style_at
  mov rdi, [rdi + T_ROOT]
  test rdi, rdi
  jz .none
  cmp rsi, [rdi + N_BYTES]
  jae .none
.down:
  cmp byte [rdi + N_LEAF], 0
  jne .leaf
  xor ecx, ecx
.child:
  mov rax, [rdi + N_DATA + rcx * 8]
  inc ecx
  cmp rsi, [rax + N_BYTES]
  jb .into
  sub rsi, [rax + N_BYTES]
  jmp .child
.into:
  mov rdi, rax
  jmp .down
.leaf:
  lea rdi, [rdi + N_DATA]
.piece:
  mov eax, [rdi + Q_LEN]
  cmp rsi, rax
  jb .found
  sub rsi, rax
  add rdi, Q_SIZE
  jmp .piece
.found:
  mov eax, [rdi + Q_STYLE]
  ret
.none:
  mov eax, -1
  ret

; node_styles(rdi=node, rsi=out) -> rax=end
PROC node_styles
  mov rbx, rdi
  mov r12, rsi
  xor r13d, r13d
.next:
  movzx eax, word [rbx + N_COUNT]
  cmp r13d, eax
  jae .done
  cmp byte [rbx + N_LEAF], 0
  je .child
  imul eax, r13d, Q_SIZE
  mov ecx, [rbx + N_DATA + rax + Q_LEN]
  mov eax, [rbx + N_DATA + rax + Q_STYLE]
  mov rdi, r12
  rep stosw
  mov r12, rdi
  inc r13d
  jmp .next
.child:
  mov rdi, [rbx + N_DATA + r13 * 8]
  mov rsi, r12
  call node_styles
  mov r12, rax
  inc r13d
  jmp .next
.done:
  mov rax, r12
  EPILOG
ENDPROC node_styles

; pt_read_styles(rdi=table, rsi=out): one 16-bit style per text byte
PROC pt_read_styles
  mov rdi, [rdi + T_ROOT]
  test rdi, rdi
  jz .done
  call node_styles
.done:
  EPILOG
ENDPROC pt_read_styles

; -------------------------------------------------------------- snapshots
; pt_snapshot(rdi=table, rsi=user value) -> rax=snapshot or 0
PROC pt_snapshot
  mov rbx, rdi
  mov r12, rsi
  mov edi, SN_HDR
  call heap_alloc
  test rax, rax
  jz .done
  mov [rax + SN_TABLE], rbx
  mov rcx, [rbx + T_ROOT]
  mov [rax + SN_ROOT], rcx
  test rcx, rcx
  jz .empty
  inc dword [rcx + N_REFS]
.empty:
  mov [rax + SN_USER], r12
  inc qword [rbx + T_USERS]
.done:
  EPILOG
ENDPROC pt_snapshot

; pt_restore(rdi=table, rsi=snapshot of it) -> eax=1
PROC pt_restore
  mov rsi, [rsi + SN_ROOT]
  call tree_publish
  mov eax, 1
  EPILOG
ENDPROC pt_restore

; pt_snapshot_free(rdi=snapshot)
PROC pt_snapshot_free
  mov rbx, rdi
  mov r12, [rbx + SN_TABLE]
  mov rsi, [rbx + SN_ROOT]
  mov rdi, r12
  call node_unref
  mov rdi, r12
  call release_table
  mov rdi, rbx
  call heap_free
  EPILOG
ENDPROC pt_snapshot_free

; ---------------------------------------------------------------- readers
; pt_reader_enter(rdi=table, rsi=*root) -> eax=slot, or -1 if all are taken.
; The root stays readable (pt_node_*) until pt_reader_exit, whatever the
; editing thread does meanwhile.
PROC pt_reader_enter
  mov rbx, rdi
  mov r12, rsi
  xor r13d, r13d
.slot:
  mov r14, [rbx + T_EPOCH]
  xor eax, eax
  lock cmpxchg [rbx + T_READERS + r13 * 8], r14
  je .claimed
  inc r13d
  cmp r13d, READERS
  jb .slot
  mov eax, -1
  EPILOG
.claimed:                         ; announce, then look (the lock is a fence)
  mov rax, [rbx + T_EPOCH]
  cmp rax, r14
  je .stable
  mov r14, rax
  xchg [rbx + T_READERS + r13 * 8], rax
  jmp .claimed
.stable:
  mov rax, [rbx + T_ROOT]
  mov [r12], rax
  mov eax, r13d
  EPILOG
ENDPROC pt_reader_enter

; pt_reader_exit(rdi=table, esi=slot)
LEAF pt_reader_exit
  cmp esi, READERS
  jae .done
  mov esi, esi
  mov qword [rdi + T_READERS + rsi * 8], 0
.done:
  ret

LEAF pt_node_length
  xor eax, eax
  test rdi, rdi
  jz .done
  mov rax, [rdi + N_BYTES]
.done:
  ret

LEAF pt_node_newlines
  xor eax, eax
  test rdi, rdi
  jz .done
  mov rax, [rdi + N_LINES]
.done:
  ret

; ------------------------------------------------------------- inspection
LEAF pt_nodes                     ; allocated, retired included
  mov rax, [rdi + T_NODES]
  ret

LEAF pt_retired                   ; waiting for readers
  mov rax, [rdi + T_NRETIRE]
  ret

; node_check(rdi=node) -> eax=height (>= 1), or 0 if anything is wrong:
; totals, entry counts, references, equal depth
PROC node_check, 48
  mov rbx, rdi
  cmp dword [rbx + N_REFS], 0
  je .bad
  movzx r14d, word [rbx + N_COUNT]
  test r14d, r14d
  jz .bad
  cmp r14d, FANOUT
  ja .bad
  xor eax, eax
  mov [LOC], rax                  ; bytes
  mov [LOC + 8], rax              ; lines
  mov [LOC + 16], rax             ; pieces
  mov [LOC + 24], rax             ; height of the children
  xor r13d, r13d
.entry:
  cmp r13d, r14d
  jae .totals
  cmp byte [rbx + N_LEAF], 0
  je .child
  imul eax, r13d, Q_SIZE
  lea r15, [rbx + N_DATA + rax]
  inc r13d
  mov eax, [r15 + Q_LEN]
  test eax, eax
  jz .bad
  add [LOC], rax
  mov rdi, [r15 + Q_PTR]
  mov rsi, rax
  call count_newlines
  cmp eax, [r15 + Q_LINES]
  jne .bad
  add [LOC + 8], rax
  inc qword [LOC + 16]
  jmp .entry
.child:
  mov r15, [rbx + N_DATA + r13 * 8]
  inc r13d
  mov rdi, r15
  call node_check
  test eax, eax
  jz .bad
  cmp qword [LOC + 24], 0
  je .first
  cmp [LOC + 24], rax
  jne .bad
.first:
  mov [LOC + 24], rax
  mov rax, [r15 + N_BYTES]
  add [LOC], rax
  mov rax, [r15 + N_LINES]
  add [LOC + 8], rax
  mov rax, [r15 + N_PIECES]
  add [LOC + 16], rax
  jmp .entry
.totals:
  mov rax, [LOC]
  cmp rax, [rbx + N_BYTES]
  jne .bad
  mov rax, [LOC + 8]
  cmp rax, [rbx + N_LINES]
  jne .bad
  mov rax, [LOC + 16]
  cmp rax, [rbx + N_PIECES]
  jne .bad
  mov rax, [LOC + 24]
  inc eax
  EPILOG
.bad:
  xor eax, eax
  EPILOG
ENDPROC node_check

; pt_check(rdi=table) -> eax=height of a sound tree (1 for an empty one), or 0
PROC pt_check
  mov rdi, [rdi + T_ROOT]
  mov eax, 1
  test rdi, rdi
  jz .done
  call node_check
.done:
  EPILOG
ENDPROC pt_check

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
EXPORT of_pt_snapshot, pt_snapshot
EXPORT of_pt_restore, pt_restore
EXPORT of_pt_snapshot_free, pt_snapshot_free
EXPORT of_pt_reader_enter, pt_reader_enter
EXPORT of_pt_reader_exit, pt_reader_exit
EXPORT of_pt_node_length, pt_node_length
EXPORT of_pt_node_newlines, pt_node_newlines
EXPORT of_pt_node_read, node_read
EXPORT of_pt_nodes, pt_nodes
EXPORT of_pt_retired, pt_retired
EXPORT of_pt_check, pt_check
