; TrueType subsetting for embedding. Glyph ids are kept, unused outlines are
; emptied and only the tables a PDF reader needs are written, so the text in
; the PDF does not have to be renumbered.
%include "inc/abi.inc"
%include "inc/font.inc"
extern heap_alloc
extern heap_free
extern find_table
extern font_glyph_data

%define TAG(a,b,c,d) ((a) | ((b) << 8) | ((c) << 16) | ((d) << 24))
%define NTABLES 9

section .rodata
align 4
; in the order the directory must list them
table_tags:
  dd TAG('c','v','t',' '), TAG('f','p','g','m'), TAG('g','l','y','f')
  dd TAG('h','e','a','d'), TAG('h','h','e','a'), TAG('h','m','t','x')
  dd TAG('l','o','c','a'), TAG('m','a','x','p'), TAG('p','r','e','p')

section .bss
alignb 8
font:     resq 1
out:      resq 1
wanted:   resq 1                  ; one byte per glyph
loca_at:  resq 1                  ; where the new loca is being written
glyphs:   resd 1

section .text

; mark_components(): add the parts of wanted composite glyphs
;   -> eax=1 if anything new was marked
PROC mark_components, 16
  xor r15d, r15d                  ; changed
  xor r12d, r12d                  ; glyph
.glyph:
  cmp r12d, [glyphs]
  jae .done
  mov rax, [wanted]
  cmp byte [rax + r12], 0
  je .next
  mov rdi, [font]
  mov esi, r12d
  call font_glyph_data
  test rax, rax
  jz .next
  test byte [rax], 0x80           ; composite?
  jz .next
  lea r13, [rax + 10]             ; first component
  mov ecx, edx
  lea r14, [rax + rcx]            ; end of the record
.component:
  lea rax, [r13 + 4]
  cmp rax, r14
  ja .next
  movzx ebx, word [r13]
  rol bx, 8                       ; flags
  movzx eax, word [r13 + 2]
  rol ax, 8
  movzx eax, ax
  cmp eax, [glyphs]
  jae .skip
  mov rcx, [wanted]
  cmp byte [rcx + rax], 0
  jne .skip
  mov byte [rcx + rax], 1
  mov r15d, 1
.skip:
  add r13, 4
  mov eax, 2
  test ebx, 1
  jz .arguments
  mov eax, 4
.arguments:
  add r13, rax
  xor eax, eax
  test ebx, 8                     ; one scale
  jz .xy
  mov eax, 2
.xy:
  test ebx, 0x40
  jz .matrix
  mov eax, 4
.matrix:
  test ebx, 0x80
  jz .scaled
  mov eax, 8
.scaled:
  add r13, rax
  test ebx, 0x20                  ; more components
  jnz .component
.next:
  inc r12d
  jmp .glyph
.done:
  mov eax, r15d
  EPILOG
ENDPROC mark_components

; checksum(rdi=data, rsi=length) -> eax: sum of big-endian words, zero padded
LEAF checksum
  xor eax, eax
.word:
  cmp rsi, 4
  jb .tail
  mov ecx, [rdi]
  bswap ecx
  add eax, ecx
  add rdi, 4
  sub rsi, 4
  jmp .word
.tail:
  test rsi, rsi
  jz .done
  xor ecx, ecx
  mov edx, 24
.byte:
  movzx r8d, byte [rdi]
  mov r9d, ecx
  mov ecx, edx
  shl r8d, cl
  mov ecx, r9d
  or ecx, r8d
  inc rdi
  sub edx, 8
  dec rsi
  jnz .byte
  add eax, ecx
.done:
  ret

; write_glyf(rdi=destination) -> rax=bytes; fills the new loca as it goes
PROC write_glyf
  mov rbx, rdi                    ; start
  mov r13, rdi                    ; cursor
  xor r12d, r12d
.glyph:
  mov rax, r13
  sub rax, rbx
  bswap eax
  mov rcx, [loca_at]
  mov [rcx + r12 * 4], eax
  cmp r12d, [glyphs]
  jae .done
  mov rax, [wanted]
  cmp byte [rax + r12], 0
  je .next
  mov rdi, [font]
  mov esi, r12d
  call font_glyph_data
  test rax, rax
  jz .next
  mov rsi, rax
  mov rdi, r13
  mov ecx, edx
  rep movsb
.pad:                             ; glyph records stay 4-byte aligned
  mov rax, rdi
  sub rax, rbx
  test eax, 3
  jz .padded
  mov byte [rdi], 0
  inc rdi
  jmp .pad
.padded:
  mov r13, rdi
.next:
  inc r12d
  jmp .glyph
.done:
  mov rax, r13
  sub rax, rbx
  EPILOG
ENDPROC write_glyf

; subset_font(rdi=parsed font, rsi=u32[65536] non-zero for used glyphs)
;   -> rax=new font file (heap) or 0, rdx=length
PROC subset_font, 80
  %define S_USED   LOC
  %define S_CURSOR LOC + 8        ; next free byte
  %define S_RECORD LOC + 16       ; next directory record
  %define S_LOCA   LOC + 24       ; temporary loca
  %define S_HEAD   LOC + 32
  %define S_COUNT  LOC + 40       ; tables written
  mov [font], rdi
  mov [S_USED], rsi
  mov eax, [rdi + F_NGLYPHS]
  mov [glyphs], eax
  mov edi, eax
  inc edi
  call heap_alloc
  test rax, rax
  jz .fail
  mov [wanted], rax
  mov rsi, [S_USED]
  mov ecx, [glyphs]
  xor edx, edx
.initial:
  mov byte [rax + rdx], 0
  cmp edx, 65536
  jae .marked
  cmp dword [rsi + rdx * 4], 0
  je .marked
  mov byte [rax + rdx], 1
.marked:
  inc edx
  cmp edx, ecx
  jb .initial
  mov byte [rax], 1               ; .notdef
  mov ebx, 8                      ; composites may nest
.closure:
  call mark_components
  test eax, eax
  jz .closed
  dec ebx
  jnz .closure
.closed:
  mov edi, [glyphs]
  inc edi
  shl edi, 2
  call heap_alloc
  test rax, rax
  jz .free_wanted
  mov [S_LOCA], rax
  mov [loca_at], rax
  mov rax, [font]
  mov rdi, [rax + F_LEN]
  mov eax, [glyphs]
  lea rdi, [rdi + rax * 8 + 4096] ; never larger than this
  call heap_alloc
  test rax, rax
  jz .free_loca
  mov [out], rax
  mov rdi, rax
  mov ecx, (12 + NTABLES * 16) / 4
  xor eax, eax
  rep stosd
  mov [S_CURSOR], rdi
  mov rax, [out]
  add rax, 12
  mov [S_RECORD], rax
  mov qword [S_COUNT], 0
  mov qword [S_HEAD], 0

  xor ebx, ebx                    ; table index
.table:
  lea rax, [table_tags]
  mov r12d, [rax + rbx * 4]       ; tag
  mov r13, [S_CURSOR]             ; where it goes
  cmp r12d, TAG('g','l','y','f')
  jne .not_glyf
  mov rdi, r13
  call write_glyf
  mov r14, rax                    ; length
  jmp .record
.not_glyf:
  cmp r12d, TAG('l','o','c','a')
  jne .copy
  mov rdi, r13
  mov rsi, [S_LOCA]
  mov ecx, [glyphs]
  inc ecx
  mov r14d, ecx
  shl r14, 2
  rep movsd
  jmp .record
.copy:
  mov rdi, [font]
  mov esi, r12d
  call find_table
  test rax, rax
  jz .next_table                  ; cvt, fpgm and prep are optional
  mov r14d, edx
  mov rsi, rax
  mov rdi, r13
  mov rcx, r14
  rep movsb
  cmp r12d, TAG('h','e','a','d')
  jne .record
  mov [S_HEAD], r13
  mov dword [r13 + 8], 0          ; checkSumAdjustment, set at the end
  mov word [r13 + 50], 0x0100     ; long loca offsets
.record:
  mov rax, r13
  add rax, r14
.pad:
  mov rcx, rax
  sub rcx, [out]
  test ecx, 3
  jz .padded
  mov byte [rax], 0
  inc rax
  jmp .pad
.padded:
  mov [S_CURSOR], rax
  mov rdi, r13
  mov rsi, r14
  call checksum
  mov rcx, [S_RECORD]
  mov [rcx], r12d
  bswap eax
  mov [rcx + 4], eax
  mov rax, r13
  sub rax, [out]
  bswap eax
  mov [rcx + 8], eax
  mov eax, r14d
  bswap eax
  mov [rcx + 12], eax
  add qword [S_RECORD], 16
  inc qword [S_COUNT]
.next_table:
  inc ebx
  cmp ebx, NTABLES
  jb .table

  ; offset table: version 1.0, numTables and the binary search fields
  mov rdi, [out]
  mov dword [rdi], 0x00000100
  mov eax, [S_COUNT]
  mov ecx, eax
  rol cx, 8
  mov [rdi + 4], cx
  bsr ecx, eax                    ; floor(log2 n)
  mov edx, 1
  shl edx, cl
  shl edx, 4                      ; searchRange
  mov r8d, edx
  rol r8w, 8
  mov [rdi + 6], r8w
  mov r8d, ecx
  rol r8w, 8
  mov [rdi + 8], r8w              ; entrySelector
  shl eax, 4
  sub eax, edx
  rol ax, 8
  mov [rdi + 10], ax              ; rangeShift
  ; if optional tables were absent the directory has spare, zeroed room

  mov r13, [S_CURSOR]
  sub r13, [out]                  ; file length
  mov rdi, [out]
  mov rsi, r13
  call checksum
  mov ecx, 0xB1B0AFBA
  sub ecx, eax
  bswap ecx
  mov rax, [S_HEAD]
  test rax, rax
  jz .no_head
  mov [rax + 8], ecx
  mov rdi, [S_LOCA]
  call heap_free
  mov rdi, [wanted]
  call heap_free
  mov rax, [out]
  mov rdx, r13
  EPILOG
.no_head:
  mov rdi, [out]
  call heap_free
.free_loca:
  mov rdi, [S_LOCA]
  call heap_free
.free_wanted:
  mov rdi, [wanted]
  call heap_free
.fail:
  xor eax, eax
  xor edx, edx
  EPILOG
ENDPROC subset_font
