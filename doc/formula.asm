; Formulas: tokenizer, Pratt parser to bytecode, evaluation in dependency
; order without recursion, and the sheet's text interface.
%include "inc/abi.inc"
%include "inc/sheet.inc"
extern heap_alloc
extern heap_free
extern heap_realloc
extern intern
extern nfc_normalize
extern intern_get
extern utf8_next
extern fold
extern number_parse
extern number_format
extern scale10
extern cell_get
extern sheet_named
extern cell_put
extern range_scan

%define CODE_MAX   4096
%define NEST_MAX   64
%define STACK_MAX  256
%define VAL_SIZE   40
%define V_TYPE     0
%define V_FROMREF  1              ; byte: text and TRUE/FALSE are skipped
%define V_AUX      4              ; string id or error code
%define V_NUM      8
%define V_RANGE    16             ; four dwords
%define V_SHEET    32             ; where the range is
%define TEXT_MAX   8192

; tokens
%define TK_END     0
%define TK_NUMBER  1
%define TK_STRING  2
%define TK_REF     3
%define TK_NAME    4
%define TK_OP      5              ; tok_op holds an OP_* or one of these
%define TK_LPAREN  6
%define TK_RPAREN  7
%define TK_COMMA   8
%define TK_COLON   9
%define TK_BAD     10
%define TK_SHEET   11             ; "Name!" or "'A name'!": in tok_name
%define TK_LOST    12             ; "#REF!"

extern extra_function

section .rodata
fn_names: db "SUM", 0, "AVERAGE", 0, "MIN", 0, "MAX", 0, "COUNT", 0
          db "IF", 0, "ROUND", 0, "ABS", 0
          db "COUNTA", 0, "AND", 0, "OR", 0, "CONCAT", 0, "VLOOKUP", 0, "XLOOKUP", 0, 0
; fewest and most arguments of each function
arity:    db 0, 64,  0, 64,  0, 64,  0, 64,  0, 64
          db 2, 3,   2, 2,   1, 1
          db 1, 64,  1, 64,  1, 64,  1, 64,  3, 4,   3, 4
err_names:
  db 0
e1: db "#DIV/0!", 0
e2: db "#VALUE!", 0
e3: db "#REF!", 0
e4: db "#NAME?", 0
e5: db "#CYCLE!", 0
e6: db "#NUM!", 0
e7: db "#ERROR!", 0
e8: db "#N/A", 0
err_at: dw e1 - err_names, e1 - err_names, e2 - err_names, e3 - err_names
        dw e4 - err_names, e5 - err_names, e6 - err_names, e7 - err_names
        dw e8 - err_names
s_true:  db "TRUE", 0
s_false: db "FALSE", 0
d_half:  dq 0.5
d_inf:   dq 0x7FF0000000000000
d_ninf:  dq 0xFFF0000000000000
d_hundred: dq 100.0

section .bss
alignb 16
; parser
src:       resq 1
src_end:   resq 1
tok_start: resq 1
tok_kind:  resd 1
tok_op:    resd 1
tok_num:   resq 1
tok_row:   resd 1
tok_col:   resd 1
tok_abs:   resd 1                 ; bit 0 row, bit 1 column
tok_len:   resq 1                 ; of a name or string
code_len:  resq 1
nesting:   resd 1
failed:    resd 1
alignb 16
code:      resb CODE_MAX + 64
strbuf:    resb TEXT_MAX
textbuf:   resb TEXT_MAX
; evaluation
sp_vals:   resq 1                 ; number of values on the stack
values:    resb STACK_MAX * VAL_SIZE
acc:       resb A_SIZE
work:      resq 1                 ; formula indexes still to evaluate
work_cap:  resq 1
work_len:  resq 1
numbuf:    resb 64
ref_sheet: resq 1                 ; from OP_SHEET: 0 own, 1 missing, else it
adjust_own: resd 1                ; sheet_adjust: 0 = the formula's own cells
pending_len: resq 1               ; of a "Name!" just read, 0 none
pending_at:  resq 1
adjust_len:  resq 1
adjust_name: resb 40              ; the sheet that changes
tok_name:    resq 1
tok_namelen: resq 1
concat:    resb TEXT_MAX * 2

section .text

; -------------------------------------------------------------------- tokens
; is_letter(al) -> CF-free test: eax=1 if A-Z or a-z
LEAF is_letter
  or al, 32
  sub al, 'a'
  cmp al, 26
  setb al
  movzx eax, al
  ret

LEAF is_digit
  sub al, '0'
  cmp al, 10
  setb al
  movzx eax, al
  ret

; try_ref(rdi=cursor, rsi=end) -> rax=end of a cell reference or 0, and sets
; tok_row, tok_col, tok_abs
PROC try_ref
  mov r12, rdi
  mov r13, rsi
  xor ebx, ebx                    ; absolute bits
  cmp r12, r13
  jae .no
  cmp byte [r12], '$'
  jne .letters
  or ebx, 2
  inc r12
.letters:
  xor r14d, r14d                  ; column, 1-based
  xor ecx, ecx
.letter:
  cmp r12, r13
  jae .no
  movzx eax, byte [r12]
  or eax, 32
  sub eax, 'a'
  cmp eax, 25
  ja .digits
  imul r14, r14, 26
  lea r14, [r14 + rax + 1]
  inc r12
  inc ecx
  cmp ecx, 7
  ja .no
  jmp .letter
.digits:
  test ecx, ecx
  jz .no
  cmp byte [r12], '$'
  jne .row
  or ebx, 1
  inc r12
.row:
  xor r15d, r15d
  xor ecx, ecx
.digit:
  cmp r12, r13
  jae .end
  movzx eax, byte [r12]
  sub eax, '0'
  cmp eax, 9
  ja .end
  imul r15, r15, 10
  add r15, rax
  inc r12
  inc ecx
  cmp ecx, 10
  ja .no
  jmp .digit
.end:
  test ecx, ecx
  jz .no
  test r15, r15
  jz .no
  mov rax, 0xFFFFFFFF
  cmp r15, rax
  ja .no
  cmp r14, rax
  ja .no
  cmp r12, r13                    ; "A1B" or "LOG10(" are names
  jae .ok
  mov al, [r12]
  cmp al, '_'
  je .no
  cmp al, '('
  je .no
  call is_letter
  test eax, eax
  jnz .no
.ok:
  dec r15d
  mov [tok_row], r15d
  dec r14d
  mov [tok_col], r14d
  mov [tok_abs], ebx
  mov rax, r12
  EPILOG
.no:
  xor eax, eax
  EPILOG
ENDPROC try_ref

; formula_token()
PROC formula_token
  mov r12, [src]
  mov r13, [src_end]
.space:
  cmp r12, r13
  jae .end
  cmp byte [r12], ' '
  jne .start
  inc r12
  jmp .space
.start:
  mov [tok_start], r12
  ; a sheet prefix, before "Q1!" can be taken for a cell
  movzx eax, byte [r12]
  cmp eax, 0x27
  jne .bare_name
  lea rcx, [r12 + 1]              ; 'quoted name'!
.quoted:
  lea rax, [rcx + 1]
  cmp rax, r13
  jae .lost
  cmp byte [rcx], 0x27
  je .quote_end
  inc rcx
  jmp .quoted
.quote_end:
  cmp byte [rcx + 1], '!'
  jne .lost
  lea rax, [r12 + 1]
  mov [tok_name], rax
  mov rdx, rcx
  sub rdx, rax
  add rcx, 2
  jmp .prefix
.bare_name:
  mov edx, eax
  or edx, 32
  sub edx, 'a'
  cmp edx, 25
  jbe .name_start
  cmp eax, '_'
  je .name_start
  cmp eax, 0x80
  jb .lost
.name_start:
  mov rcx, r12
.name_byte:
  cmp rcx, r13
  jae .lost
  movzx eax, byte [rcx]
  cmp eax, '!'
  je .name_prefix
  cmp eax, '_'
  je .name_next
  cmp eax, 0x80
  jae .name_next
  lea edx, [rax - '0']
  cmp edx, 9
  jbe .name_next
  or eax, 32
  sub eax, 'a'
  cmp eax, 25
  ja .lost
.name_next:
  inc rcx
  jmp .name_byte
.name_prefix:
  mov [tok_name], r12
  mov rdx, rcx
  sub rdx, r12
  inc rcx
.prefix:
  test rdx, rdx
  jz .lost
  cmp rdx, 31
  ja .lost
  mov [tok_namelen], rdx
  mov dword [tok_kind], TK_SHEET
  mov [src], rcx
  EPILOG
.lost:
  lea rax, [r12 + 5]
  cmp rax, r13
  ja .plain
  cmp dword [r12], "#REF"
  jne .plain
  cmp byte [r12 + 4], '!'
  jne .plain
  lea rax, [r12 + 5]
  cmp rax, r13
  ja .plain
  mov dword [tok_kind], TK_LOST
  mov [src], rax
  EPILOG
.plain:
  mov rdi, r12
  mov rsi, r13
  call try_ref
  test rax, rax
  jz .not_ref
  mov dword [tok_kind], TK_REF
  mov [src], rax
  EPILOG
.not_ref:
  movzx ebx, byte [r12]
  mov al, bl
  call is_digit
  test eax, eax
  jnz .number
  cmp ebx, '.'
  je .number
  mov al, bl
  call is_letter
  test eax, eax
  jnz .name
  cmp ebx, '"'
  je .string
  inc r12
  mov [src], r12
  mov dword [tok_kind], TK_OP
  %macro SINGLE 2                 ; character, op
    cmp ebx, %1
    jne %%skip
    mov dword [tok_op], %2
    EPILOG
%%skip:
  %endmacro
  SINGLE '+', OP_ADD
  SINGLE '-', OP_SUB
  SINGLE '*', OP_MUL
  SINGLE '/', OP_DIV
  SINGLE '^', OP_POW
  SINGLE '&', OP_CONCAT
  SINGLE '=', OP_EQ
  SINGLE '%', OP_PERCENT
  cmp ebx, '<'
  jne .not_less
  mov dword [tok_op], OP_LT
  cmp r12, r13
  jae .done
  cmp byte [r12], '='
  jne .not_le
  mov dword [tok_op], OP_LE
  jmp .two
.not_le:
  cmp byte [r12], '>'
  jne .done
  mov dword [tok_op], OP_NE
.two:
  inc qword [src]
  EPILOG
.not_less:
  cmp ebx, '>'
  jne .punct
  mov dword [tok_op], OP_GT
  cmp r12, r13
  jae .done
  cmp byte [r12], '='
  jne .done
  mov dword [tok_op], OP_GE
  jmp .two
.punct:
  mov dword [tok_kind], TK_LPAREN
  cmp ebx, '('
  je .done
  mov dword [tok_kind], TK_RPAREN
  cmp ebx, ')'
  je .done
  mov dword [tok_kind], TK_COMMA
  cmp ebx, ','
  je .done
  cmp ebx, ';'
  je .done
  mov dword [tok_kind], TK_COLON
  cmp ebx, ':'
  je .done
  mov dword [tok_kind], TK_BAD
.done:
  EPILOG
.end:
  mov [src], r12
  mov dword [tok_kind], TK_END
  EPILOG

.number:                          ; digits . digits [e [+-] digits]
  mov r14, r12
.mantissa:
  cmp r14, r13
  jae .number_end
  mov al, [r14]
  cmp al, '.'
  je .more
  call is_digit
  test eax, eax
  jz .exponent
.more:
  inc r14
  jmp .mantissa
.exponent:
  mov al, [r14]
  or al, 32
  cmp al, 'e'
  jne .number_end
  inc r14
  cmp r14, r13
  jae .number_end
  cmp byte [r14], '+'
  je .esign
  cmp byte [r14], '-'
  jne .edigit
.esign:
  inc r14
.edigit:
  cmp r14, r13
  jae .number_end
  mov al, [r14]
  call is_digit
  test eax, eax
  jz .number_end
  inc r14
  jmp .edigit
.number_end:
  mov [src], r14
  mov rdi, r12
  mov rsi, r14
  sub rsi, r12
  lea rdx, [tok_num]
  call number_parse
  mov dword [tok_kind], TK_NUMBER
  test eax, eax
  jnz .done
  mov dword [tok_kind], TK_BAD
  EPILOG

.name:
  mov r14, r12
.name_char:
  cmp r14, r13
  jae .name_end
  mov al, [r14]
  cmp al, '_'
  je .name_more
  call is_letter
  test eax, eax
  jnz .name_more
  mov al, [r14]
  call is_digit
  test eax, eax
  jz .name_end
.name_more:
  inc r14
  jmp .name_char
.name_end:
  mov [src], r14
  mov rax, r14
  sub rax, r12
  mov [tok_len], rax
  mov dword [tok_kind], TK_NAME
  EPILOG

.string:                          ; "..." with "" for a quote
  inc r12
  xor ebx, ebx                    ; length
  lea r14, [strbuf]
.char:
  cmp r12, r13
  jae .unterminated
  mov al, [r12]
  cmp al, '"'
  jne .keep
  inc r12
  cmp r12, r13
  jae .string_end
  cmp byte [r12], '"'
  jne .string_end
.keep:
  cmp ebx, TEXT_MAX
  jae .unterminated
  mov al, [r12]
  mov [r14 + rbx], al
  inc rbx
  inc r12
  jmp .char
.string_end:
  mov [src], r12
  mov [tok_len], rbx
  mov dword [tok_kind], TK_STRING
  EPILOG
.unterminated:
  mov [src], r13
  mov dword [tok_kind], TK_BAD
  EPILOG
ENDPROC formula_token

; ------------------------------------------------------------------ compiler
; emit(rdi=bytes, rsi=count)
LEAF emit
  mov rax, [code_len]
  lea rcx, [rax + rsi]
  cmp rcx, CODE_MAX
  ja .full
  mov [code_len], rcx
  lea r8, [code]
  add r8, rax
.byte:
  test rsi, rsi
  jz .done
  mov al, [rdi]
  mov [r8], al
  inc rdi
  inc r8
  dec rsi
  jmp .byte
.full:
  mov dword [failed], E_SYNTAX
.done:
  ret

PROC emit_op, 16                  ; edi=opcode
  mov [LOC], dil
  lea rdi, [LOC]
  mov esi, 1
  call emit
  EPILOG
ENDPROC emit_op

; precedence(edi=op) -> eax (0 if not binary)
LEAF precedence
  xor eax, eax
  cmp edi, OP_ADD
  jb .done
  mov eax, 3
  cmp edi, OP_SUB
  jbe .done
  mov eax, 4
  cmp edi, OP_DIV
  jbe .done
  mov eax, 5
  cmp edi, OP_POW
  je .done
  mov eax, 2
  cmp edi, OP_CONCAT
  je .done
  mov eax, 1
  cmp edi, OP_GE
  jbe .done
  xor eax, eax
.done:
  ret

; primary(): one operand, with prefix and postfix operators
PROC primary, 64
  cmp dword [failed], 0
  jne .done
  mov eax, [tok_kind]
  cmp eax, TK_NUMBER
  je .number
  cmp eax, TK_STRING
  je .string
  cmp eax, TK_REF
  je .ref
  cmp eax, TK_SHEET
  je .sheet
  cmp eax, TK_LOST
  je .lost_ref
  cmp eax, TK_NAME
  je .name
  cmp eax, TK_LPAREN
  je .group
  cmp eax, TK_OP
  jne .syntax
  cmp dword [tok_op], OP_SUB
  je .negate
  cmp dword [tok_op], OP_ADD
  jne .syntax
  call formula_token
  call primary
  EPILOG
.negate:
  call formula_token
  inc dword [nesting]
  cmp dword [nesting], NEST_MAX
  ja .syntax
  call primary
  dec dword [nesting]
  mov edi, OP_NEG
  call emit_op
  EPILOG
.number:
  mov byte [LOC], OP_NUMBER
  mov rax, [tok_num]
  mov [LOC + 1], rax
  lea rdi, [LOC]
  mov esi, 9
  call emit
  jmp .advance
.string:
  lea rdi, [strbuf]
  mov rsi, [tok_len]
  call intern
  mov byte [LOC], OP_STRING
  mov [LOC + 1], eax
  lea rdi, [LOC]
  mov esi, 5
  call emit
  jmp .advance
.sheet:
  mov rdi, [tok_name]
  mov rsi, [tok_namelen]
  call intern
  mov byte [LOC], OP_SHEET
  mov [LOC + 1], eax
  lea rdi, [LOC]
  mov esi, 5
  call emit
  call formula_token
  cmp dword [tok_kind], TK_LOST
  je .lost_ref
  cmp dword [tok_kind], TK_REF
  jne .syntax
.ref:
  mov eax, [tok_row]
  mov [LOC + 1], eax
  mov eax, [tok_col]
  mov [LOC + 5], eax
  call formula_token
  cmp dword [tok_kind], TK_COLON
  je .range
  mov byte [LOC], OP_REF
  lea rdi, [LOC]
  mov esi, 9
  call emit
  jmp .postfix
.lost_ref:
  mov byte [LOC], OP_ERROR
  mov byte [LOC + 1], E_REF
  lea rdi, [LOC]
  mov esi, 2
  call emit
  jmp .advance
.range:
  call formula_token
  cmp dword [tok_kind], TK_REF
  jne .syntax
  mov byte [LOC], OP_RANGE
  mov eax, [LOC + 1]              ; order the corners
  mov ecx, [tok_row]
  mov edx, ecx
  cmp eax, ecx
  cmovb ecx, eax
  cmova edx, eax
  mov [LOC + 1], ecx
  mov [LOC + 9], edx
  mov eax, [LOC + 5]
  mov ecx, [tok_col]
  mov edx, ecx
  cmp eax, ecx
  cmovb ecx, eax
  cmova edx, eax
  mov [LOC + 5], ecx
  mov [LOC + 13], edx
  lea rdi, [LOC]
  mov esi, 17
  call emit
  jmp .advance
.group:
  call formula_token
  xor edi, edi
  inc dword [nesting]
  cmp dword [nesting], NEST_MAX
  ja .syntax
  call expression
  dec dword [nesting]
  cmp dword [tok_kind], TK_RPAREN
  jne .syntax
  jmp .advance
.name:
  ; TRUE, FALSE or a function
  mov r12, [tok_start]
  mov r13, [tok_len]
  lea rsi, [s_true]
  call .is_word
  mov ebx, 1
  test eax, eax
  jnz .boolean
  lea rsi, [s_false]
  call .is_word
  xor ebx, ebx
  test eax, eax
  jnz .boolean
  lea r14, [fn_names]
  xor r15d, r15d
.function:
  cmp byte [r14], 0
  je .unknown
  mov rsi, r14
  call .is_word
  test eax, eax
  jnz .call
.skip_name:
  inc r14
  cmp byte [r14 - 1], 0
  jne .skip_name
  inc r15d
  jmp .function

; .is_word: rsi=upper case name -> eax=1 if the token equals it
.is_word:
  xor ecx, ecx
.compare:
  mov al, [rsi + rcx]
  test al, al
  jz .at_end
  cmp rcx, r13
  jae .different
  mov dl, [r12 + rcx]
  cmp dl, 'a'
  jb .folded
  cmp dl, 'z'
  ja .folded
  sub dl, 32
.folded:
  cmp al, dl
  jne .different
  inc rcx
  jmp .compare
.at_end:
  xor eax, eax
  cmp rcx, r13
  sete al
  ret
.different:
  xor eax, eax
  ret

.boolean:
  mov byte [LOC], OP_BOOL
  mov [LOC + 1], bl
  lea rdi, [LOC]
  mov esi, 2
  call emit
  jmp .advance
.unknown:
  mov dword [failed], E_NAME
  EPILOG
.call:
  call formula_token
  cmp dword [tok_kind], TK_LPAREN
  jne .syntax
  call formula_token
  xor ebx, ebx                    ; arguments
  cmp dword [tok_kind], TK_RPAREN
  je .called
.argument:
  mov rax, [code_len]
  mov [LOC + 40], rax             ; where its code starts
  xor edi, edi
  inc dword [nesting]
  cmp dword [nesting], NEST_MAX
  ja .syntax
  call expression
  dec dword [nesting]
  cmp r15d, FN_AND                ; they skip text found in cells too
  je .may_mark
  cmp r15d, FN_OR
  je .may_mark
  cmp r15d, FN_COUNT              ; SUM AVERAGE MIN MAX COUNT come first
  ja .not_reference
.may_mark:
  mov rax, [code_len]
  mov rcx, [LOC + 40]
  sub rax, rcx
  lea rdx, [code]
  add rdx, rcx
  cmp rax, 14
  jne .bare
  cmp byte [rdx], OP_SHEET
  jne .not_reference
  add rdx, 5
  jmp .reference
.bare:
  cmp rax, 9
  jne .not_reference
.reference:
  cmp byte [rdx], OP_REF
  jne .not_reference
  mov byte [rdx], OP_ARGREF
.not_reference:
  inc ebx
  cmp ebx, 64
  ja .syntax
  cmp dword [tok_kind], TK_COMMA
  jne .arguments_done
  call formula_token
  jmp .argument
.arguments_done:
  cmp dword [tok_kind], TK_RPAREN
  jne .syntax
.called:
  lea rax, [arity]
  cmp bl, [rax + r15 * 2]
  jb .syntax
  cmp bl, [rax + r15 * 2 + 1]
  ja .syntax
  mov byte [LOC], OP_CALL
  mov [LOC + 1], r15b
  mov [LOC + 2], bl
  lea rdi, [LOC]
  mov esi, 3
  call emit
.advance:
  call formula_token
.postfix:
  cmp dword [tok_kind], TK_OP
  jne .done
  cmp dword [tok_op], OP_PERCENT
  jne .done
  mov edi, OP_PERCENT
  call emit_op
  jmp .advance
.syntax:
  cmp dword [failed], 0
  jne .done
  mov dword [failed], E_SYNTAX
.done:
  EPILOG
ENDPROC primary

; expression(edi=minimum precedence)
PROC expression
  mov r12d, edi
  call primary
.operator:
  cmp dword [failed], 0
  jne .done
  cmp dword [tok_kind], TK_OP
  jne .done
  mov edi, [tok_op]
  mov r13d, edi
  call precedence
  test eax, eax
  jz .done
  cmp eax, r12d
  jbe .done                       ; left associative
  mov r14d, eax
  call formula_token
  mov edi, r14d
  call expression
  mov edi, r13d
  call emit_op
  jmp .operator
.done:
  EPILOG
ENDPROC expression

; compile(rdi=text after '=', rsi=length) -> rax=bytecode (heap), rdx=length
PROC compile
  mov [src], rdi
  add rsi, rdi
  mov [src_end], rsi
  mov qword [code_len], 0
  mov dword [nesting], 0
  mov dword [failed], 0
  call formula_token
  xor edi, edi
  call expression
  cmp dword [failed], 0
  jne .error
  cmp dword [tok_kind], TK_END
  je .finish
  mov dword [failed], E_SYNTAX
.error:
  mov qword [code_len], 0
  mov byte [code], OP_ERROR
  mov eax, [failed]
  mov [code + 1], al
  mov qword [code_len], 2
.finish:
  mov rax, [code_len]
  lea rcx, [code]
  mov byte [rcx + rax], OP_END
  inc rax
  mov rbx, rax
  mov rdi, rax
  call heap_alloc
  test rax, rax
  jz .done
  mov rdi, rax
  lea rsi, [code]
  mov rcx, rbx
  rep movsb
  mov rdx, rbx
.done:
  EPILOG
ENDPROC compile

; op_length(al=opcode) -> eax
LEAF op_length
  cmp al, OP_NUMBER
  je .nine
  cmp al, OP_REF
  je .nine
  cmp al, OP_ARGREF
  je .nine
  cmp al, OP_RANGE
  je .seventeen
  cmp al, OP_STRING
  je .five
  cmp al, OP_BOOL
  je .two
  cmp al, OP_ERROR
  je .two
  cmp al, OP_SHEET
  je .five
  cmp al, OP_CALL
  je .three
  mov eax, 1
  ret
.two:
  mov eax, 2
  ret
.three:
  mov eax, 3
  ret
.five:
  mov eax, 5
  ret
.nine:
  mov eax, 9
  ret
.seventeen:
  mov eax, 17
  ret

; ---------------------------------------------------------------- the sheet
; formula_at(rdi=sheet, esi=number) -> rax=record
LEAF formula_at
  mov eax, esi
  shl rax, 5
  add rax, [rdi + SH_FORMULAS]
  ret

; drop_formula(rdi=sheet, esi=row, edx=column): retire what the cell held
PROC drop_formula, 16
  mov rbx, rdi
  lea rcx, [LOC]
  call cell_get
  cmp byte [LOC + C_TYPE], T_FORMULA
  jne .done
  mov rdi, rbx
  mov esi, [LOC + C_AUX]
  call formula_at
  mov byte [rax + F_LIVE], 0
  inc dword [rbx + SH_DEAD]
  mov r12, rax
  mov rdi, [rax + F_CODE]
  call heap_free
  mov qword [r12 + F_CODE], 0
.done:
  EPILOG
ENDPROC drop_formula

; new_formula(rdi=sheet) -> eax=number of a record, -1 if out of memory.
; Retired records are reused.
PROC new_formula
  mov rbx, rdi
  xor r12d, r12d
  cmp dword [rbx + SH_DEAD], 0
  jne .search
  mov r12, [rbx + SH_FCOUNT]
.search:
  cmp r12, [rbx + SH_FCOUNT]
  jae .append
  mov rdi, rbx
  mov esi, r12d
  call formula_at
  cmp byte [rax + F_LIVE], 0
  je .reuse
  inc r12
  jmp .search
.reuse:
  dec dword [rbx + SH_DEAD]
  mov eax, r12d
  EPILOG
.append:
  cmp r12, [rbx + SH_FCAP]
  jb .room
  lea r13, [r12 * 2 + 16]
  mov rdi, [rbx + SH_FORMULAS]
  mov rsi, r13
  shl rsi, 5
  call heap_realloc
  test rax, rax
  jz .fail
  mov [rbx + SH_FORMULAS], rax
  mov [rbx + SH_FCAP], r13
.room:
  inc qword [rbx + SH_FCOUNT]
  mov eax, r12d
  EPILOG
.fail:
  mov eax, -1
  EPILOG
ENDPROC new_formula

; sheet_typed(rdi=sheet, esi=row, edx=column, rcx=out, r8=capacity) -> length
; What to type to get this cell again: its input, with an apostrophe only when
; the text alone would be read as something else.
PROC sheet_typed, 48
  mov rbx, rdi
  mov r12d, esi
  mov r13d, edx
  mov r14, rcx
  mov r15, r8
  test r15, r15
  jz .none
  lea rcx, [LOC]
  call cell_get
  lea rcx, [r14 + 1]              ; room for the apostrophe
  lea r8, [r15 - 1]
  mov rdi, rbx
  mov esi, r12d
  mov edx, r13d
  call sheet_input
  mov rbx, rax                    ; length
  cmp byte [LOC + C_TYPE], T_STRING
  jne .plain
  test rbx, rbx
  jz .quote
  cmp byte [r14 + 1], '='
  je .quote
  cmp byte [r14 + 1], 0x27
  je .quote
  lea rdi, [r14 + 1]
  mov rsi, rbx
  lea rdx, [LOC + 16]
  call number_parse
  test eax, eax
  jnz .quote
  cmp rbx, 4
  jne .five
  mov eax, [r14 + 1]
  or eax, 0x20202020
  cmp eax, "true"
  je .quote
  jmp .plain
.five:
  cmp rbx, 5
  jne .plain
  mov eax, [r14 + 1]
  or eax, 0x20202020
  cmp eax, "fals"
  jne .plain
  mov al, [r14 + 5]
  or al, 32
  cmp al, 'e'
  jne .plain
.quote:
  mov byte [r14], 0x27
  lea rax, [rbx + 1]
  EPILOG
.plain:
  mov rdi, r14
  lea rsi, [r14 + 1]
  mov rcx, rbx
  rep movsb
  mov rax, rbx
  EPILOG
.none:
  xor eax, eax
  EPILOG
ENDPROC sheet_typed

; sheet_set(rdi=sheet, esi=row, edx=column, rcx=text, r8=length) -> eax=1 ok
; The text is stored in normalisation form C.
PROC sheet_set, 32
  mov rbx, rdi
  mov r12d, esi
  mov r13d, edx
  mov r14, rcx
  mov r15, r8
  mov rdi, rcx
  mov rsi, r8
  call nfc_normalize
  mov [LOC], rax                  ; a new copy, or 0
  test rax, rax
  jz .set
  mov r14, rax
  mov r15, rdx
.set:
  mov rdi, rbx
  mov esi, r12d
  mov edx, r13d
  mov rcx, r14
  mov r8, r15
  call sheet_store
  mov ebx, eax
  mov rdi, [LOC]
  call heap_free
  mov eax, ebx
  EPILOG
ENDPROC sheet_set

; sheet_store(same arguments): the text as it is
; "=..." is a formula; numbers, TRUE and FALSE are recognised; a leading
; apostrophe forces text; empty text clears the cell.
PROC sheet_store, 48
  %define SS_CELL LOC
  mov rbx, rdi
  mov r12d, esi
  mov r13d, edx
  mov r14, rcx
  mov r15, r8
  cmp r15, TEXT_MAX
  ja .fail
  mov dword [rbx + SH_DIRTY], 1
  call drop_formula
  xor eax, eax
  mov [SS_CELL], rax
  mov [SS_CELL + 8], rax
  test r15, r15
  jz .put
  cmp byte [r14], '='
  jne .constant
  cmp r15, 1
  je .text
  mov rdi, rbx
  call new_formula
  cmp eax, -1
  je .fail
  mov [LOC + 16], eax
  mov rdi, rbx
  mov esi, eax
  call formula_at
  mov [LOC + 24], rax
  mov qword [rax], 0
  mov qword [rax + 8], 0
  mov qword [rax + 16], 0
  mov qword [rax + 24], 0
  mov [rax + F_ROW], r12d
  mov [rax + F_COL], r13d
  mov byte [rax + F_LIVE], 1
  mov rdi, r14
  mov rsi, r15
  call intern
  mov rcx, [LOC + 24]
  mov [rcx + F_SOURCE], eax
  lea rdi, [r14 + 1]
  lea rsi, [r15 - 1]
  call compile
  mov rcx, [LOC + 24]
  mov [rcx + F_CODE], rax
  mov [rcx + F_CODELEN], edx
  test rax, rax
  jz .fail
  mov byte [SS_CELL + C_TYPE], T_FORMULA
  mov eax, [LOC + 16]
  mov [SS_CELL + C_AUX], eax
  jmp .put
.constant:
  cmp byte [r14], 0x27            ; apostrophe
  jne .number
  inc r14
  dec r15
  jmp .text
.number:
  mov rdi, r14
  mov rsi, r15
  lea rdx, [SS_CELL + C_VALUE]
  call number_parse
  test eax, eax
  jz .boolean
  mov byte [SS_CELL + C_TYPE], T_NUMBER
  mov byte [SS_CELL + C_NUMERIC], 1
  jmp .put
.boolean:
  mov qword [SS_CELL + C_VALUE], 0
  cmp r15, 4
  jne .not_true
  mov eax, [r14]
  or eax, 0x20202020
  cmp eax, "true"
  jne .text
  mov dword [SS_CELL + C_AUX], 1
  jmp .bool_cell
.not_true:
  cmp r15, 5
  jne .text
  mov eax, [r14]
  or eax, 0x20202020
  cmp eax, "fals"
  jne .text
  mov al, [r14 + 4]
  or al, 32
  cmp al, 'e'
  jne .text
.bool_cell:
  mov byte [SS_CELL + C_TYPE], T_BOOL
  jmp .put
.text:
  mov rdi, r14
  mov rsi, r15
  call intern
  test eax, eax
  jz .fail
  mov [SS_CELL + C_AUX], eax
  mov byte [SS_CELL + C_TYPE], T_STRING
.put:
  mov rdi, rbx
  mov esi, r12d
  mov edx, r13d
  lea rcx, [SS_CELL]
  call cell_put
  EPILOG
.fail:
  xor eax, eax
  EPILOG
ENDPROC sheet_store

; ---------------------------------------------------------------- evaluation
; value_ptr(eax=index from the top: 0 = top) -> rax
LEAF value_ptr
  mov rcx, [sp_vals]
  dec rcx
  sub rcx, rax
  imul rax, rcx, VAL_SIZE
  lea rcx, [values]
  add rax, rcx
  ret

; push_slot() -> rax=a cleared new value, or 0 when the stack is full
LEAF push_slot
  mov rcx, [sp_vals]
  cmp rcx, STACK_MAX
  jae .full
  imul rax, rcx, VAL_SIZE
  lea rdx, [values]
  add rax, rdx
  inc qword [sp_vals]
  xor ecx, ecx
  mov [rax], rcx
  mov [rax + 8], rcx
  mov [rax + 16], rcx
  mov [rax + 24], rcx
  mov [rax + 32], rcx
  ret
.full:
  xor eax, eax
  ret

; load_cell(rdi=sheet, esi=row, edx=column, rcx=value): what a reference sees
PROC load_cell, 32
  mov rbx, rdi
  mov r12, rcx
  lea rcx, [LOC]
  call cell_get
  mov al, [LOC + C_TYPE]
  mov [r12 + V_TYPE], al
  mov ecx, [LOC + C_AUX]
  mov [r12 + V_AUX], ecx
  mov rcx, [LOC + C_VALUE]
  mov [r12 + V_NUM], rcx
  cmp al, T_BOOL
  jne .not_bool
  cvtsi2sd xmm0, dword [LOC + C_AUX]
  movsd [r12 + V_NUM], xmm0
.not_bool:
  cmp al, T_FORMULA
  jne .done
  mov rdi, rbx
  mov esi, [LOC + C_AUX]
  call formula_at
  mov cl, [rax + F_RTYPE]
  mov [r12 + V_TYPE], cl
  mov ecx, [rax + F_RSTRING]
  mov [r12 + V_AUX], ecx
  cmp byte [rax + F_RTYPE], T_BOOL
  jne .done
  cvtsi2sd xmm0, ecx
  movsd [r12 + V_NUM], xmm0
.done:
  EPILOG
ENDPROC load_cell

; set_error(rdi=value, esi=code)
LEAF set_error
  mov byte [rdi + V_TYPE], T_ERROR
  mov [rdi + V_AUX], esi
  ret

LEAF set_number                   ; rdi=value, xmm0
  mov byte [rdi + V_TYPE], T_NUMBER
  movsd [rdi + V_NUM], xmm0
  movq rax, xmm0
  shr rax, 52
  and eax, 0x7FF
  cmp eax, 0x7FF
  jne .done
  mov byte [rdi + V_TYPE], T_ERROR
  mov dword [rdi + V_AUX], E_NUM
.done:
  ret

; as_number(rdi=value) -> eax=0 and xmm0, or eax=error code
PROC as_number
  mov rbx, rdi
  mov al, [rbx + V_TYPE]
  xorps xmm0, xmm0
  cmp al, T_EMPTY
  je .ok
  cmp al, T_NUMBER
  je .value
  cmp al, T_BOOL
  je .value
  cmp al, T_ERROR
  je .error
  cmp al, T_STRING
  jne .bad
  mov edi, [rbx + V_AUX]
  lea rsi, [numbuf + 48]
  call intern_get
  test rax, rax
  jz .bad
  mov rdi, rax
  mov rsi, [numbuf + 48]
  lea rdx, [numbuf + 56]
  call number_parse
  test eax, eax
  jz .bad
  movsd xmm0, [numbuf + 56]
  jmp .ok
.value:
  movsd xmm0, [rbx + V_NUM]
.ok:
  xor eax, eax
  EPILOG
.error:
  mov eax, [rbx + V_AUX]
  EPILOG
.bad:
  mov eax, E_VALUE                ; also a range used as a single value
  EPILOG
ENDPROC as_number

; as_text(rdi=value, rsi=out) -> rax=end of the bytes written
PROC as_text, 32
  mov rbx, rdi
  mov r12, rsi
  mov al, [rbx + V_TYPE]
  cmp al, T_NUMBER
  je .number
  cmp al, T_STRING
  je .string
  cmp al, T_BOOL
  je .boolean
  cmp al, T_ERROR
  je .error
  mov rax, r12
  EPILOG
.number:
  lea rdi, [rbx + V_NUM]
  mov rsi, r12
  call number_format
  add rax, r12
  EPILOG
.string:
  mov edi, [rbx + V_AUX]
  lea rsi, [LOC]
  call intern_get
  test rax, rax
  jz .none
  mov rsi, rax
  mov rdi, r12
  mov rcx, [LOC]
  rep movsb
  mov rax, rdi
  EPILOG
.boolean:
  lea rsi, [s_true]
  cmp dword [rbx + V_AUX], 0
  jne .copy
  lea rsi, [s_false]
  jmp .copy
.error:
  mov eax, [rbx + V_AUX]
  and eax, 15
  lea rcx, [err_at]
  movzx eax, word [rcx + rax * 2]
  lea rsi, [err_names]
  add rsi, rax
.copy:
  mov al, [rsi]
  test al, al
  jz .copied
  mov [r12], al
  inc rsi
  inc r12
  jmp .copy
.copied:
.none:
  mov rax, r12
  EPILOG
ENDPROC as_text

; compare(rdi=left, rsi=right) -> eax=-1, 0, 1 ; numbers < text < booleans
PROC compare, 32
  mov r12, rdi
  mov r13, rsi
  ; an empty side takes the type of the other
  %macro CLASS 2                  ; value register, result register
    movzx %2, byte [%1 + V_TYPE]
    cmp %2, T_STRING
    jne %%not_string
    mov %2, 1
    jmp %%done
%%not_string:
    cmp %2, T_BOOL
    jne %%not_bool
    mov %2, 2
    jmp %%done
%%not_bool:
    cmp %2, T_EMPTY
    mov %2, 0
    jne %%done
    mov %2, -1
%%done:
  %endmacro
  CLASS r12, r14d
  CLASS r13, r15d
  cmp r14d, -1
  jne .left_set
  mov r14d, r15d
.left_set:
  cmp r15d, -1
  jne .right_set
  mov r15d, r14d
.right_set:
  cmp r14d, r15d
  jl .less
  jg .greater
  cmp r14d, 1
  je .text
  movsd xmm0, [r12 + V_NUM]
  comisd xmm0, [r13 + V_NUM]
  jb .less
  ja .greater
  jmp .equal
.text:                            ; ignoring case
  xor r14d, r14d                  ; left bytes
  xor r15d, r15d
  mov qword [LOC], 0
  mov qword [LOC + 8], 0
  cmp byte [r12 + V_TYPE], T_STRING
  jne .no_left
  mov edi, [r12 + V_AUX]
  lea rsi, [LOC]
  call intern_get
  mov r14, rax
.no_left:
  cmp byte [r13 + V_TYPE], T_STRING
  jne .no_right
  mov edi, [r13 + V_AUX]
  lea rsi, [LOC + 8]
  call intern_get
  mov r15, rax
.no_right:
  mov r12, r14
  add r14, [LOC]                  ; left end
  mov r13, r15
  add r15, [LOC + 8]
.char:
  cmp r12, r14
  jae .left_end
  cmp r13, r15
  jae .greater
  mov rdi, r12
  mov rsi, r14
  call utf8_next
  add r12, rdx
  call fold
  mov ebx, eax
  mov rdi, r13
  mov rsi, r15
  call utf8_next
  add r13, rdx
  call fold
  cmp ebx, eax
  jb .less
  ja .greater
  jmp .char
.left_end:
  cmp r13, r15
  jb .less
.equal:
  xor eax, eax
  EPILOG
.less:
  mov eax, -1
  EPILOG
.greater:
  mov eax, 1
  EPILOG
ENDPROC compare

; binary(edi=op): combine the two values on top of the stack
PROC binary, 32
  mov r12d, edi
  mov eax, 1
  call value_ptr
  mov r13, rax                    ; left, receives the result
  xor eax, eax
  call value_ptr
  mov r14, rax                    ; right
  dec qword [sp_vals]
  cmp byte [r13 + V_TYPE], T_ERROR
  je .done
  cmp byte [r14 + V_TYPE], T_ERROR
  jne .no_error
  mov rdi, r13
  mov esi, [r14 + V_AUX]
  call set_error
  EPILOG
.no_error:
  cmp r12d, OP_CONCAT
  je .concat
  cmp r12d, OP_EQ
  jae .relation
  mov rdi, r13
  call as_number
  test eax, eax
  jnz .fail
  movsd [LOC], xmm0
  mov rdi, r14
  call as_number
  test eax, eax
  jnz .fail
  movsd [LOC + 8], xmm0
  movsd xmm0, [LOC]
  cmp r12d, OP_ADD
  jne .sub
  addsd xmm0, [LOC + 8]
  jmp .number
.sub:
  cmp r12d, OP_SUB
  jne .mul
  subsd xmm0, [LOC + 8]
  jmp .number
.mul:
  cmp r12d, OP_MUL
  jne .div
  mulsd xmm0, [LOC + 8]
  jmp .number
.div:
  cmp r12d, OP_DIV
  jne .pow
  xorps xmm1, xmm1
  ucomisd xmm1, [LOC + 8]
  jne .divide
  jp .divide
  mov eax, E_DIV0
  jmp .fail
.divide:
  divsd xmm0, [LOC + 8]
  jmp .number
.pow:
  lea rdi, [LOC]
  lea rsi, [LOC + 8]
  call power
  test eax, eax
  jnz .fail
.number:
  mov rdi, r13
  call set_number
  EPILOG
.fail:
  mov rdi, r13
  mov esi, eax
  call set_error
.done:
  EPILOG
.concat:
  mov rdi, r13
  lea rsi, [concat]
  call as_text
  mov rdi, r14
  mov rsi, rax
  call as_text
  lea rdi, [concat]
  mov rsi, rax
  sub rsi, rdi
  cmp rsi, TEXT_MAX
  ja .too_long
  call intern
  mov byte [r13 + V_TYPE], T_STRING
  mov [r13 + V_AUX], eax
  EPILOG
.too_long:
  mov eax, E_VALUE
  jmp .fail
.relation:
  mov rdi, r13
  mov rsi, r14
  call compare
  xor ecx, ecx
  cmp r12d, OP_EQ
  jne .ne
  test eax, eax
  sete cl
.ne:
  cmp r12d, OP_NE
  jne .lt
  test eax, eax
  setne cl
.lt:
  cmp r12d, OP_LT
  jne .gt
  cmp eax, 0
  setl cl
.gt:
  cmp r12d, OP_GT
  jne .le
  cmp eax, 0
  setg cl
.le:
  cmp r12d, OP_LE
  jne .ge
  cmp eax, 0
  setle cl
.ge:
  cmp r12d, OP_GE
  jne .boolean
  cmp eax, 0
  setge cl
.boolean:
  mov byte [r13 + V_TYPE], T_BOOL
  mov [r13 + V_AUX], ecx
  cvtsi2sd xmm0, ecx
  movsd [r13 + V_NUM], xmm0
  EPILOG
ENDPROC binary

; power(rdi=*base, rsi=*exponent) -> eax=0 and xmm0, or an error code
PROC power, 32
  movsd xmm0, [rdi]
  movsd xmm1, [rsi]
  movsd [LOC], xmm0
  movsd [LOC + 8], xmm1
  cvtsd2si rax, xmm1              ; whole exponents are computed by squaring
  cvtsi2sd xmm2, rax
  ucomisd xmm2, xmm1
  jne .fraction
  mov rcx, rax
  test rcx, rcx
  jns .positive
  neg rcx
.positive:
  cmp rcx, 10000
  ja .fraction
  movsd xmm1, [LOC]
  cvtsi2sd xmm0, dword [rel one]
.square:
  test rcx, rcx
  jz .squared
  test rcx, 1
  jz .even
  mulsd xmm0, xmm1
.even:
  mulsd xmm1, xmm1
  shr rcx, 1
  jmp .square
.squared:
  test rax, rax
  jns .ok
  cvtsi2sd xmm1, dword [rel one]
  divsd xmm1, xmm0
  movapd xmm0, xmm1
  jmp .ok
.fraction:
  xorps xmm2, xmm2
  movsd xmm0, [LOC]
  ucomisd xmm0, xmm2
  je .zero_base
  jb .bad                         ; a negative number to a fractional power
  fld qword [LOC + 8]             ; y
  fld qword [LOC]                 ; x
  fyl2x                           ; y * log2 x
  fld st0
  frndint
  fsub st1, st0
  fxch st1
  f2xm1
  fld1
  faddp st1, st0
  fscale
  fstp st1
  fstp qword [LOC + 16]
  movsd xmm0, [LOC + 16]
.ok:
  xor eax, eax
  EPILOG
.zero_base:
  xorps xmm0, xmm0
  xor eax, eax
  EPILOG
.bad:
  mov eax, E_NUM
  EPILOG
ENDPROC power

; fold_argument(rdi=value, rsi=sheet, edx=function): add it to `acc`
PROC fold_argument, 16
  mov rbx, rdi
  mov r12, rsi
  mov r13d, edx
  cmp byte [rbx + V_TYPE], T_RANGE
  jne .single
  mov rdi, [rbx + V_SHEET]
  lea rsi, [rbx + V_RANGE]
  lea rdx, [acc]
  xor ecx, ecx
  cmp r13d, FN_MIN
  je .minmax
  cmp r13d, FN_MAX
  jne .scan
.minmax:
  mov ecx, 1
.scan:
  call range_scan
  EPILOG
.single:
  cmp byte [rbx + V_FROMREF], 0
  je .typed_in
  cmp byte [rbx + V_TYPE], T_ERROR
  je .typed_in
  cmp byte [rbx + V_TYPE], T_NUMBER
  jne .done                       ; text, TRUE or nothing in the cell
.typed_in:
  cmp r13d, FN_COUNT
  jne .value
  cmp byte [rbx + V_TYPE], T_NUMBER
  jne .done
.value:
  mov rdi, rbx
  call as_number
  test eax, eax
  jnz .error
  lea rdi, [acc]
  inc qword [rdi + A_COUNT]
  movsd xmm1, [rdi + A_MIN]
  minsd xmm1, xmm0
  movsd [rdi + A_MIN], xmm1
  movsd xmm1, [rdi + A_MAX]
  maxsd xmm1, xmm0
  movsd [rdi + A_MAX], xmm1
  movapd xmm1, xmm0
  subsd xmm1, [rdi + A_COMP]
  movsd xmm2, [rdi + A_SUM]
  movapd xmm3, xmm2
  addsd xmm3, xmm1
  movapd xmm4, xmm3
  subsd xmm4, xmm2
  subsd xmm4, xmm1
  movsd [rdi + A_COMP], xmm4
  movsd [rdi + A_SUM], xmm3
  EPILOG
.error:
  cmp dword [acc + A_ERROR], 0
  jne .done
  mov [acc + A_ERROR], eax
.done:
  EPILOG
ENDPROC fold_argument

; total() -> xmm0: the four compensated lanes added up
LEAF total
  xorps xmm0, xmm0                ; sum
  xorps xmm1, xmm1                ; compensation
  xor ecx, ecx
  lea rdx, [acc]
.lane:
  movsd xmm2, [rdx + A_SUM + rcx * 8]
  %rep 2
    subsd xmm2, xmm1
    movapd xmm3, xmm0
    addsd xmm3, xmm2
    movapd xmm1, xmm3
    subsd xmm1, xmm0
    subsd xmm1, xmm2
    movapd xmm0, xmm3
    xorps xmm2, xmm2
    subsd xmm2, [rdx + A_COMP + rcx * 8]
  %endrep
  inc ecx
  cmp ecx, 4
  jb .lane
  ret

; call_function(edi=function, esi=arguments, rdx=sheet)
PROC call_function, 48
  mov r12d, edi
  mov r13d, esi                   ; argument count
  mov r14, rdx
  ; r15 = first argument; the result replaces it
  mov rax, [sp_vals]
  sub rax, r13
  imul r15, rax, VAL_SIZE
  lea rax, [values]
  add r15, rax
  test r13d, r13d
  jnz .have_args
  call push_slot
  test rax, rax
  jz .done
.have_args:
  cmp r12d, FN_IF
  je .if
  cmp r12d, FN_ROUND
  je .round
  cmp r12d, FN_ABS
  je .abs
  cmp r12d, FN_COUNTA
  jb .aggregate
  mov edi, r12d
  mov esi, r13d
  mov rdx, r15
  mov rcx, r14
  call extra_function
  call .collapse
  EPILOG
.aggregate:                       ; SUM AVERAGE MIN MAX COUNT
  lea rdi, [acc]
  mov ecx, A_SIZE / 8
  xor eax, eax
  rep stosq
  mov rax, [d_inf]
  mov [acc + A_MIN], rax
  mov rax, [d_ninf]
  mov [acc + A_MAX], rax
  xor ebx, ebx
.argument:
  cmp ebx, r13d
  jae .aggregated
  imul rdi, rbx, VAL_SIZE
  add rdi, r15
  mov rsi, r14
  mov edx, r12d
  call fold_argument
  inc ebx
  jmp .argument
.aggregated:
  call .collapse
  cmp r12d, FN_COUNT
  jne .not_count
  cvtsi2sd xmm0, qword [acc + A_COUNT]
  jmp .number
.not_count:
  mov eax, [acc + A_ERROR]
  test eax, eax
  jnz .error
  cmp r12d, FN_SUM
  jne .not_sum
  call total
  jmp .number
.not_sum:
  cmp r12d, FN_AVERAGE
  jne .not_average
  cmp qword [acc + A_COUNT], 0
  jne .average
  mov eax, E_DIV0
  jmp .error
.average:
  call total
  cvtsi2sd xmm1, qword [acc + A_COUNT]
  divsd xmm0, xmm1
  jmp .number
.not_average:
  xorps xmm0, xmm0
  cmp qword [acc + A_COUNT], 0
  je .number
  movsd xmm0, [acc + A_MIN]
  cmp r12d, FN_MIN
  je .number
  movsd xmm0, [acc + A_MAX]
  jmp .number

.if:
  mov rdi, r15
  call as_number
  test eax, eax
  jnz .error_collapse
  xorps xmm1, xmm1
  ucomisd xmm0, xmm1
  lea rbx, [r15 + VAL_SIZE]       ; then
  jne .chosen
  cmp r13d, 3
  jb .no_else
  lea rbx, [r15 + VAL_SIZE * 2]
.chosen:
  movups xmm0, [rbx]
  movups xmm1, [rbx + 16]
  movups [r15], xmm0
  movups [r15 + 16], xmm1
  mov rax, [rbx + V_SHEET]
  mov [r15 + V_SHEET], rax
  call .collapse
  EPILOG
.no_else:
  mov byte [r15 + V_TYPE], T_BOOL
  mov dword [r15 + V_AUX], 0
  mov qword [r15 + V_NUM], 0
  call .collapse
  EPILOG
.abs:
  mov rdi, r15
  call as_number
  test eax, eax
  jnz .error_collapse
  movq rax, xmm0
  btr rax, 63
  movq xmm0, rax
  call .collapse
  jmp .number
.round:
  mov rdi, r15
  call as_number
  test eax, eax
  jnz .error_collapse
  movsd [LOC], xmm0               ; x
  lea rdi, [r15 + VAL_SIZE]
  call as_number
  test eax, eax
  jnz .error_collapse
  cvttsd2si ebx, xmm0             ; digits
  call .collapse
  cmp ebx, 308
  jg .keep
  cmp ebx, -308
  jl .zero
  fld qword [LOC]
  mov eax, ebx
  call scale10
  fstp qword [LOC + 8]
  movsd xmm0, [LOC + 8]
  ; half away from zero, then truncate (large values are already whole)
  movq rax, xmm0
  mov rcx, rax
  btr rcx, 63
  mov rdx, 0x4330000000000000     ; 2^52
  cmp rcx, rdx
  jae .keep
  movsd xmm1, [d_half]
  test rax, rax
  jns .add_half
  movq rcx, xmm1
  bts rcx, 63
  movq xmm1, rcx
.add_half:
  addsd xmm0, xmm1
  cvttsd2si rax, xmm0
  cvtsi2sd xmm0, rax
  movsd [LOC + 8], xmm0
  fld qword [LOC + 8]
  mov eax, ebx
  neg eax
  call scale10
  fstp qword [LOC + 8]
  movsd xmm0, [LOC + 8]
  jmp .number
.keep:
  movsd xmm0, [LOC]
  jmp .number
.zero:
  xorps xmm0, xmm0
.number:
  mov rdi, r15
  call set_number
.done:
  EPILOG
.error_collapse:
  mov ebx, eax
  call .collapse
  mov eax, ebx
.error:
  mov rdi, r15
  mov esi, eax
  call set_error
  EPILOG
; drop every argument but the first, which holds the result
.collapse:
  mov rax, r15
  lea rcx, [values]
  sub rax, rcx
  xor edx, edx
  mov ecx, VAL_SIZE
  div rcx
  inc rax
  mov [sp_vals], rax
  ret
ENDPROC call_function

; peer_of(rdi=sheet, esi=interned name) -> rax=sheet or 0
PROC peer_of, 16
  mov rbx, rdi
  mov edi, esi
  lea rsi, [LOC]
  call intern_get
  test rax, rax
  jz .done
  mov rdi, rbx
  mov rsi, rax
  mov rdx, [LOC]
  call sheet_named
.done:
  EPILOG
ENDPROC peer_of

; run(rdi=sheet, rsi=bytecode): leaves the result as the only stack value
PROC run
  mov rbx, rdi
  mov r12, rsi
  mov qword [sp_vals], 0
  mov qword [ref_sheet], 0
.op:
  movzx r13d, byte [r12]
  cmp r13d, OP_END
  je .done
  cmp r13d, OP_SHEET
  jne .other
  mov rdi, rbx
  mov esi, [r12 + 1]
  call peer_of
  test rax, rax
  jnz .found
  mov eax, 1                      ; no such sheet
.found:
  mov [ref_sheet], rax
  add r12, 5
  jmp .op
.other:
  cmp r13d, OP_ARGREF
  jne .not_argument
  call push_slot
  test rax, rax
  jz .overflow
  mov r14, rax
  jmp .ref                        ; load it, then mark it
.not_argument:
  cmp r13d, OP_REF
  ja .not_push
  call push_slot
  test rax, rax
  jz .overflow
  mov r14, rax
  cmp r13d, OP_NUMBER
  jne .string
  mov rax, [r12 + 1]
  mov [r14 + V_NUM], rax
  mov byte [r14 + V_TYPE], T_NUMBER
  add r12, 9
  jmp .op
.string:
  cmp r13d, OP_STRING
  jne .bool
  mov eax, [r12 + 1]
  mov [r14 + V_AUX], eax
  mov byte [r14 + V_TYPE], T_STRING
  add r12, 5
  jmp .op
.bool:
  cmp r13d, OP_BOOL
  jne .ref
  movzx eax, byte [r12 + 1]
  mov [r14 + V_AUX], eax
  cvtsi2sd xmm0, eax
  movsd [r14 + V_NUM], xmm0
  mov byte [r14 + V_TYPE], T_BOOL
  add r12, 2
  jmp .op
.ref:
  mov rdi, rbx
  mov rax, [ref_sheet]
  mov qword [ref_sheet], 0
  cmp rax, 1
  je .no_sheet
  test rax, rax
  cmovnz rdi, rax
  mov esi, [r12 + 1]
  mov edx, [r12 + 5]
  mov rcx, r14
  call load_cell
  cmp byte [r12], OP_ARGREF
  jne .loaded
  mov byte [r14 + V_FROMREF], 1
.loaded:
  add r12, 9
  jmp .op
.no_sheet:
  mov rdi, r14
  mov esi, E_REF
  call set_error
  add r12, 9
  jmp .op
.not_push:
  cmp r13d, OP_RANGE
  jne .not_range
  call push_slot
  test rax, rax
  jz .overflow
  mov byte [rax + V_TYPE], T_RANGE
  movups xmm0, [r12 + 1]
  movups [rax + V_RANGE], xmm0
  mov rcx, [ref_sheet]
  mov qword [ref_sheet], 0
  test rcx, rcx
  cmovz rcx, rbx
  mov [rax + V_SHEET], rcx
  cmp rcx, 1
  jne .ranged
  mov rdi, rax
  mov esi, E_REF
  call set_error
.ranged:
  add r12, 17
  jmp .op
.not_range:
  cmp r13d, OP_CALL
  jne .not_call
  movzx edi, byte [r12 + 1]
  movzx esi, byte [r12 + 2]
  mov rdx, rbx
  call call_function
  add r12, 3
  jmp .op
.not_call:
  cmp r13d, OP_ERROR
  jne .not_error
  call push_slot
  mov rdi, rax
  movzx esi, byte [r12 + 1]
  call set_error
  add r12, 2
  jmp .op
.not_error:
  cmp r13d, OP_NEG
  je .unary
  cmp r13d, OP_PERCENT
  je .unary
  mov edi, r13d
  call binary
  inc r12
  jmp .op
.unary:
  xor eax, eax
  call value_ptr
  mov r14, rax
  mov rdi, rax
  call as_number
  test eax, eax
  jnz .unary_error
  cmp r13d, OP_NEG
  jne .percent
  movq rax, xmm0
  btc rax, 63
  movq xmm0, rax
  jmp .unary_store
.percent:
  divsd xmm0, [d_hundred]
.unary_store:
  mov rdi, r14
  call set_number
  inc r12
  jmp .op
.unary_error:
  mov rdi, r14
  mov esi, eax
  call set_error
  inc r12
  jmp .op
.overflow:
  mov qword [sp_vals], 0
  call push_slot
  mov rdi, rax
  mov esi, E_SYNTAX
  call set_error
.done:
  EPILOG
ENDPROC run

; ------------------------------------------------------------ recalculation
; A work item is (place of the sheet in the workbook) << 26 | formula number.
%define F_BITS 26

section .bss
alignb 8
rc_sheets: resq 1                 ; the workbook being recalculated
rc_alone:  resq 1                 ; a sheet that is in none
rc_count:  resd 1
section .text

; work_push(edi=item)
PROC work_push
  mov r12d, edi
  mov rax, [work_len]
  cmp rax, [work_cap]
  jb .room
  lea r13, [rax * 2 + 1024]
  mov rdi, [work]
  lea rsi, [r13 * 4]
  call heap_realloc
  test rax, rax
  jz .done
  mov [work], rax
  mov [work_cap], r13
  mov rax, [work_len]
.room:
  mov rcx, [work]
  mov [rcx + rax * 4], r12d
  inc qword [work_len]
.done:
  EPILOG
ENDPROC work_push

; place_of(rdi=sheet) -> eax=its place << F_BITS
LEAF place_of
  mov rdx, [rc_sheets]
  mov ecx, [rc_count]
.next:
  sub ecx, 1
  jc .first
  cmp [rdx + rcx * 8], rdi
  jne .next
  mov eax, ecx
  shl eax, F_BITS
  ret
.first:
  xor eax, eax
  ret

; depend(rdi=sheet, esi=row, edx=column) -> eax=1 if it is a formula on the
; current path (a cycle); pushes it if it still needs evaluating
PROC depend, 16
  mov rbx, rdi
  lea rcx, [LOC]
  call cell_get
  cmp byte [LOC + C_TYPE], T_FORMULA
  jne .no
  mov rdi, rbx
  mov esi, [LOC + C_AUX]
  call formula_at
  cmp byte [rax + F_STATE], 2
  je .no
  cmp byte [rax + F_STATE], 1
  je .cycle
  mov rdi, rbx
  call place_of
  mov edi, eax
  or edi, [LOC + C_AUX]
  call work_push
.no:
  xor eax, eax
  EPILOG
.cycle:
  mov eax, 1
  EPILOG
ENDPROC depend

; expand(rdi=sheet, rsi=formula record) -> eax=1 if it closes a cycle
; Pushes every formula it refers to that is not evaluated yet.
PROC expand, 48
  mov [LOC], rdi                  ; the formula's own sheet
  mov rbx, rdi                    ; the sheet of the next reference
  mov r12, [rsi + F_CODE]
  xor r13d, r13d                  ; cycle found
.op:
  movzx eax, byte [r12]
  cmp al, OP_END
  je .done
  cmp al, OP_SHEET
  jne .not_sheet
  mov rdi, [LOC]
  mov esi, [r12 + 1]
  call peer_of
  mov rbx, rax                    ; 0: nothing to depend on
  add r12, 5
  jmp .op
.not_sheet:
  cmp al, OP_ARGREF
  je .a_reference
  cmp al, OP_REF
  jne .not_ref
.a_reference:
  test rbx, rbx
  jz .next
  mov rdi, rbx
  mov esi, [r12 + 1]
  mov edx, [r12 + 5]
  call depend
  or r13d, eax
  jmp .next
.not_ref:
  cmp al, OP_RANGE
  jne .keep
  test rbx, rbx
  jz .next
  ; every live formula inside the range
  xor r14d, r14d
.formula:
  cmp r14, [rbx + SH_FCOUNT]
  jae .next
  mov rdi, rbx
  mov esi, r14d
  call formula_at
  inc r14
  cmp byte [rax + F_LIVE], 0
  je .formula
  mov ecx, [rax + F_ROW]
  cmp ecx, [r12 + 1]
  jb .formula
  cmp ecx, [r12 + 9]
  ja .formula
  mov ecx, [rax + F_COL]
  cmp ecx, [r12 + 5]
  jb .formula
  cmp ecx, [r12 + 13]
  ja .formula
  cmp byte [rax + F_STATE], 2
  je .formula
  cmp byte [rax + F_STATE], 1
  jne .push
  mov r13d, 1
  jmp .formula
.push:
  mov rdi, rbx
  call place_of
  lea edi, [r14 - 1]
  or edi, eax
  call work_push
  jmp .formula
.next:
  mov rbx, [LOC]                  ; a prefix covers one reference only
.keep:
  mov al, [r12]
  call op_length
  add r12, rax
  jmp .op
.done:
  mov eax, r13d
  EPILOG
ENDPROC expand

; finish(rdi=sheet, esi=formula number, edx=1 for a cycle): evaluate and store
PROC finish, 48
  mov rbx, rdi
  mov r12d, esi
  mov r13d, edx
  call formula_at
  mov r14, rax
  test r13d, r13d
  jz .evaluate
  mov byte [r14 + F_RTYPE], T_ERROR
  mov dword [r14 + F_RSTRING], E_CYCLE
  xorps xmm0, xmm0
  jmp .store
.evaluate:
  mov rdi, rbx
  mov rsi, [r14 + F_CODE]
  call run
  mov qword [sp_vals], 1
  xor eax, eax
  call value_ptr
  mov r15, rax
  mov al, [r15 + V_TYPE]
  cmp al, T_RANGE                 ; a bare range is not a value
  jne .not_range
  mov rdi, r15
  mov esi, E_VALUE
  call set_error
  mov al, T_ERROR
.not_range:
  cmp al, T_EMPTY                 ; =A1 of an empty cell shows 0
  jne .typed
  mov al, T_NUMBER
.typed:
  mov [r14 + F_RTYPE], al
  mov ecx, [r15 + V_AUX]
  mov [r14 + F_RSTRING], ecx
  movsd xmm0, [r15 + V_NUM]
.store:
  mov byte [r14 + F_STATE], 2
  ; the cell keeps the number, so range functions can add it directly
  mov byte [LOC + C_TYPE], T_FORMULA
  xor eax, eax
  cmp byte [r14 + F_RTYPE], T_NUMBER
  sete al
  mov [LOC + C_NUMERIC], al
  mov [LOC + C_AUX], r12d
  movsd [LOC + C_VALUE], xmm0
  mov rdi, rbx
  mov esi, [r14 + F_ROW]
  mov edx, [r14 + F_COL]
  lea rcx, [LOC]
  call cell_put
  EPILOG
ENDPROC finish

; sheet_recalc(rdi=sheet): evaluate every formula of its workbook, what it
; depends on first
PROC sheet_recalc, 48
  %define RC_I LOC                ; sheet being walked
  mov rax, [rdi + SH_PEERS]
  mov ecx, [rdi + SH_NPEERS]
  test rax, rax
  jnz .book
  mov [rc_alone], rdi
  lea rax, [rc_alone]
  mov ecx, 1
.book:
  mov [rc_sheets], rax
  mov [rc_count], ecx
  xor edx, edx                    ; anything changed?
.dirty:
  sub ecx, 1
  jc .checked
  mov r8, [rax + rcx * 8]
  or edx, [r8 + SH_DIRTY]
  jmp .dirty
.checked:
  test edx, edx
  jz .done
  mov dword [RC_I], 0
.reset_sheet:
  mov eax, [RC_I]
  cmp eax, [rc_count]
  jae .evaluate_all
  mov rcx, [rc_sheets]
  mov rbx, [rcx + rax * 8]
  inc dword [RC_I]
  xor r12d, r12d
.reset:
  cmp r12, [rbx + SH_FCOUNT]
  jae .reset_sheet
  mov rdi, rbx
  mov esi, r12d
  call formula_at
  mov byte [rax + F_STATE], 0
  inc r12
  jmp .reset
.evaluate_all:
  mov dword [RC_I], 0
.sheet:
  mov eax, [RC_I]
  cmp eax, [rc_count]
  jae .clean
  mov rcx, [rc_sheets]
  mov r15, [rcx + rax * 8]
  xor r12d, r12d
.formula:
  cmp r12, [r15 + SH_FCOUNT]
  jae .next_sheet
  mov rdi, r15
  mov esi, r12d
  call formula_at
  inc r12
  cmp byte [rax + F_LIVE], 0
  je .formula
  cmp byte [rax + F_STATE], 2
  je .formula
  mov qword [work_len], 0
  mov edi, [RC_I]
  shl edi, F_BITS
  lea eax, [r12 - 1]
  or edi, eax
  call work_push
.drain:                           ; depth first, without recursion
  mov rax, [work_len]
  test rax, rax
  jz .formula
  mov rcx, [work]
  mov r13d, [rcx + rax * 4 - 4]
  mov eax, r13d
  shr eax, F_BITS
  mov rcx, [rc_sheets]
  mov rbx, [rcx + rax * 8]        ; its sheet
  and r13d, (1 << F_BITS) - 1
  mov rdi, rbx
  mov esi, r13d
  call formula_at
  mov r14, rax
  cmp byte [r14 + F_STATE], 2
  je .pop
  cmp byte [r14 + F_STATE], 1
  je .ready
  mov byte [r14 + F_STATE], 1     ; on the path: expand its inputs
  mov rdi, rbx
  mov rsi, r14
  call expand
  test eax, eax
  jz .drain
  mov rdi, rbx
  mov esi, r13d
  mov edx, 1
  call finish
  jmp .drain
.ready:
  mov rdi, rbx
  mov esi, r13d
  xor edx, edx
  call finish
.pop:
  dec qword [work_len]
  jmp .drain
.next_sheet:
  inc dword [RC_I]
  jmp .sheet
.clean:
  mov rax, [rc_sheets]
  mov ecx, [rc_count]
.mark:
  sub ecx, 1
  jc .done
  mov rdx, [rax + rcx * 8]
  mov dword [rdx + SH_DIRTY], 0
  jmp .mark
.done:
  EPILOG
ENDPROC sheet_recalc

; ------------------------------------------------------------ reading cells
; sheet_value(rdi=sheet, esi=row, edx=column, rcx=*type or 0) -> xmm0=number
PROC sheet_value, 64
  mov rbx, rdi
  mov r12d, esi
  mov r13d, edx
  mov r14, rcx
  call sheet_recalc
  mov rdi, rbx
  mov esi, r12d
  mov edx, r13d
  lea rcx, [LOC]
  call load_cell
  test r14, r14
  jz .value
  movzx eax, byte [LOC + V_TYPE]
  mov [r14], eax
.value:
  movsd xmm0, [LOC + V_NUM]
  EPILOG
ENDPROC sheet_value

; sheet_display(rdi=sheet, esi=row, edx=column, rcx=out, r8=capacity)
;   -> rax=length of what the cell shows
PROC sheet_display, 64
  mov rbx, rdi
  mov r12d, esi
  mov r13d, edx
  mov r14, rcx
  mov r15, r8
  call sheet_recalc
  mov rdi, rbx
  mov esi, r12d
  mov edx, r13d
  lea rcx, [LOC]
  call load_cell
  lea rdi, [LOC]
  lea rsi, [textbuf]
  call as_text
  lea rsi, [textbuf]
  sub rax, rsi
  cmp rax, r15
  cmova rax, r15
  mov rcx, rax
  mov rdi, r14
  rep movsb
  EPILOG
ENDPROC sheet_display

; sheet_input(same arguments) -> rax=length of what was typed into the cell
PROC sheet_input, 64
  mov rbx, rdi
  mov r12d, esi
  mov r13d, edx
  mov r14, rcx
  mov r15, r8
  lea rcx, [LOC + 32]
  call cell_get
  cmp byte [LOC + 32 + C_TYPE], T_FORMULA
  jne .value
  mov rdi, rbx
  mov esi, [LOC + 32 + C_AUX]
  call formula_at
  mov edi, [rax + F_SOURCE]
  lea rsi, [LOC]
  call intern_get
  mov rsi, rax
  mov rax, [LOC]
  jmp .copy
.value:
  mov rdi, rbx
  mov esi, r12d
  mov edx, r13d
  lea rcx, [LOC]
  call load_cell
  lea rdi, [LOC]
  lea rsi, [textbuf]
  call as_text
  lea rsi, [textbuf]
  sub rax, rsi
.copy:
  cmp rax, r15
  cmova rax, r15
  mov rcx, rax
  mov rdi, r14
  rep movsb
  EPILOG
ENDPROC sheet_input

; ------------------------------------------------------------------- copying
; put_column(rdi=out, esi=column from 0) -> rax=end
PROC put_column, 16
  mov eax, esi
  inc rax                         ; 1-based, bijective base 26
  xor ecx, ecx
  mov r8d, 26
.digit:
  dec rax
  xor edx, edx
  div r8
  add dl, 'A'
  mov [LOC + rcx], dl
  inc ecx
  test rax, rax
  jnz .digit
.out:
  dec ecx
  mov al, [LOC + rcx]
  mov [rdi], al
  inc rdi
  test ecx, ecx
  jnz .out
  mov rax, rdi
  EPILOG
ENDPROC put_column

; put_ref(rdi=out, esi=row, edx=column, ecx=abs bits) -> rax=end
PROC put_ref
  mov r14, rdi
  mov r15d, esi
  mov ebx, edx
  mov r12d, ecx
  test r12d, 2
  jz .column
  mov byte [r14], '$'
  inc r14
.column:
  mov rdi, r14
  mov esi, ebx
  call put_column
  mov r14, rax
  test r12d, 1
  jz .row
  mov byte [r14], '$'
  inc r14
.row:
  mov eax, r15d
  inc rax
  cvtsi2sd xmm0, rax
  lea rdi, [numbuf]
  movsd [rdi], xmm0
  mov rsi, r14
  call number_format
  add rax, r14
  EPILOG
ENDPROC put_ref

; moved(eax=coordinate, edi=at, esi=delta, edx=role 0 single, 1 low end of a
; range, 2 high end) -> rax=new coordinate, -1 if it is gone
LEAF moved
  mov eax, eax
  mov edi, edi
  cmp rax, rdi
  jb .done
  movsxd rcx, esi
  test rcx, rcx
  js .deleting
  add rax, rcx
.done:
  ret
.deleting:
  mov r8, rdi
  sub r8, rcx                     ; first coordinate that survives above
  cmp rax, r8
  jb .inside
  add rax, rcx
  ret
.inside:
  cmp edx, 1
  jne .not_low
  mov rax, rdi                    ; the range now starts after the hole
  ret
.not_low:
  cmp edx, 2
  jne .gone
  lea rax, [rdi - 1]              ; ... or ends before it
  ret
.gone:
  mov rax, -1
  ret

; sheet_adjust_scope(edi=0 if the formula lives on the sheet whose lines
; move, 1 if elsewhere, rsi=that sheet's name, rdx=its length)
LEAF sheet_adjust_scope
  mov [adjust_own], edi
  mov eax, 31
  cmp rdx, rax
  cmova rdx, rax
  mov [adjust_len], rdx
  mov rcx, rdx
  lea rdi, [adjust_name]
  rep movsb
  ret

; same_prefix(rdi=name, rsi=length) -> eax=1 if it names the changed sheet
LEAF same_prefix
  xor eax, eax
  cmp rsi, [adjust_len]
  jne .done
  lea r8, [adjust_name]
  xor ecx, ecx
.next:
  cmp rcx, rsi
  jae .yes
  movzx edx, byte [rdi + rcx]
  movzx r9d, byte [r8 + rcx]
  inc rcx
  lea r10d, [rdx - 'A']
  cmp r10d, 25
  ja .a
  or edx, 32
.a:
  lea r10d, [r9 - 'A']
  cmp r10d, 25
  ja .b
  or r9d, 32
.b:
  cmp edx, r9d
  je .next
  ret
.yes:
  mov eax, 1
.done:
  ret

; sheet_rename_refs(rdi=formula, rsi=length, rdx=old name, rcx=new name (both
;     zero terminated), r8=out) -> rax=length: "old!" becomes "new!"
PROC sheet_rename_refs, 48
  mov [LOC], r8                   ; start of the output
  mov [LOC + 8], rcx              ; new name
  mov r14, r8                     ; cursor
  mov [src], rdi
  add rsi, rdi
  mov [src_end], rsi
  mov r12, rdi                    ; copied up to here
  xor eax, eax                    ; length of the old name
.old:
  cmp byte [rdx + rax], 0
  je .scope
  inc eax
  jmp .old
.scope:
  mov edi, 1
  mov rsi, rdx
  mov edx, eax
  call sheet_adjust_scope
.token:
  call formula_token
  cmp dword [tok_kind], TK_END
  je .tail
  cmp dword [tok_kind], TK_SHEET
  jne .token
  mov rdi, [tok_name]
  mov rsi, [tok_namelen]
  call same_prefix
  test eax, eax
  jz .token
  mov rsi, r12                    ; text before the prefix
  mov rcx, [tok_start]
  sub rcx, rsi
  mov rdi, r14
  rep movsb
  mov r14, rdi
  mov r12, [src]                  ; continue after the "!"
  ; quotes unless it reads as one word that starts with no digit
  mov r15, [LOC + 8]
  xor ebx, ebx                    ; quote?
  movzx eax, byte [r15]
  sub eax, '0'
  cmp eax, 9
  ja .scan
  mov ebx, 1
.scan:
  movzx eax, byte [r15]
  test eax, eax
  jz .write
  inc r15
  cmp eax, '_'
  je .scan
  cmp eax, 0x80
  jae .scan
  lea ecx, [rax - '0']
  cmp ecx, 9
  jbe .scan
  or eax, 32
  sub eax, 'a'
  cmp eax, 25
  jbe .scan
  mov ebx, 1
  jmp .scan
.write:
  test ebx, ebx
  jz .name
  mov byte [r14], 0x27
  inc r14
.name:
  mov r15, [LOC + 8]
.byte:
  mov al, [r15]
  test al, al
  jz .close
  mov [r14], al
  inc r14
  inc r15
  jmp .byte
.close:
  test ebx, ebx
  jz .bang
  mov byte [r14], 0x27
  inc r14
.bang:
  mov byte [r14], '!'
  inc r14
  jmp .token
.tail:
  mov rsi, r12
  mov rcx, [src_end]
  sub rcx, rsi
  mov rdi, r14
  rep movsb
  mov rax, rdi
  sub rax, [LOC]
  EPILOG
ENDPROC sheet_rename_refs

; sheet_adjust(rdi=formula, rsi=length, edx=0 rows / 1 columns, ecx=where,
;              r8d=lines inserted (> 0) or deleted (< 0), r9=out)
;     -> rax=length: references follow the cells after rows or columns move
PROC sheet_adjust, 128
  %define J_AXIS  LOC
  %define J_AT    LOC + 4
  %define J_DELTA LOC + 8
  %define J_OUT   LOC + 16
  %define J_A     LOC + 24        ; first reference: row, column, abs
  %define J_B     LOC + 40        ; second one of a range
  %define J_MID   LOC + 56        ; the text between them
  %define J_MIDN  LOC + 64
  %define J_RANGE LOC + 72
  mov [J_AXIS], edx
  mov [J_AT], ecx
  mov [J_DELTA], r8d
  mov [J_OUT], r9
  mov r13, r9                     ; cursor
  mov [src], rdi
  add rsi, rdi
  mov [src_end], rsi
  mov r12, rdi                    ; copied up to here
  mov qword [pending_len], 0
.token:
  call formula_token
  cmp dword [tok_kind], TK_END
  je .tail
  cmp dword [tok_kind], TK_SHEET
  jne .not_prefix
  mov rax, [tok_name]
  mov [pending_at], rax
  mov rax, [tok_namelen]
  mov [pending_len], rax
  jmp .token
.not_prefix:
  mov rcx, [pending_len]
  mov qword [pending_len], 0
  cmp dword [tok_kind], TK_REF
  jne .token
  ; does this reference point at the sheet that is changing?
  test ecx, ecx
  jnz .named
  cmp dword [adjust_own], 0
  je .affected
  jmp .elsewhere
.named:
  mov rdi, [pending_at]
  mov rsi, rcx
  call same_prefix
  test eax, eax
  jnz .affected
.elsewhere:                       ; leave it, with the other end of a range
  mov rax, [src]
.skip_space:
  cmp rax, [src_end]
  jae .token
  cmp byte [rax], ' '
  jne .skip_colon
  inc rax
  jmp .skip_space
.skip_colon:
  cmp byte [rax], ':'
  jne .token
  call formula_token
  call formula_token
  jmp .token
.affected:
  mov rsi, r12                    ; text before the reference
  mov rcx, [tok_start]
  sub rcx, rsi
  mov rdi, r13
  rep movsb
  mov r13, rdi
  mov r12, [src]
  mov eax, [tok_row]
  mov [J_A], eax
  mov eax, [tok_col]
  mov [J_A + 4], eax
  mov eax, [tok_abs]
  mov [J_A + 8], eax
  mov dword [J_RANGE], 0
  mov rax, [src]                  ; "A1 : B2" ?
.space:
  cmp rax, [src_end]
  jae .mapped
  cmp byte [rax], ' '
  jne .colon
  inc rax
  jmp .space
.colon:
  cmp byte [rax], ':'
  jne .mapped
  mov r14, [src]                  ; to go back if no reference follows
  call formula_token              ; the colon
  call formula_token
  cmp dword [tok_kind], TK_REF
  je .second
  mov [src], r14
  jmp .mapped
.second:
  mov [J_MID], r14
  mov rax, [tok_start]
  sub rax, r14
  mov [J_MIDN], rax
  mov eax, [tok_row]
  mov [J_B], eax
  mov eax, [tok_col]
  mov [J_B + 4], eax
  mov eax, [tok_abs]
  mov [J_B + 8], eax
  mov dword [J_RANGE], 1
  mov r12, [src]
.mapped:
  mov ebx, [J_AXIS]               ; offset of the coordinate that moves
  shl ebx, 2
  mov r14d, [J_A + rbx]
  cmp dword [J_RANGE], 0
  jne .range
  mov eax, r14d
  mov edi, [J_AT]
  mov esi, [J_DELTA]
  xor edx, edx
  call moved
  cmp rax, -1
  je .gone
  mov [J_A + rbx], eax
  jmp .write_a
.range:
  mov r15d, [J_B + rbx]
  mov edx, 1                      ; which end is the low one
  mov r8d, 2
  cmp r14d, r15d
  jbe .ends
  xchg edx, r8d
.ends:
  mov [LOC + 80], r8d
  mov eax, r14d
  mov edi, [J_AT]
  mov esi, [J_DELTA]
  call moved
  mov r14, rax
  mov eax, r15d
  mov edi, [J_AT]
  mov esi, [J_DELTA]
  mov edx, [LOC + 80]
  call moved
  mov r15, rax
  cmp r14, -1
  je .gone
  cmp r15, -1
  je .gone
  ; a range wholly inside the hole has its ends crossed
  mov eax, [J_A + rbx]
  cmp eax, [J_B + rbx]
  jbe .ordered
  cmp r15, r14
  jg .gone
  jmp .store
.ordered:
  cmp r14, r15
  jg .gone
.store:
  mov [J_A + rbx], r14d
  mov [J_B + rbx], r15d
.write_a:
  mov rdi, r13
  mov esi, [J_A]
  mov edx, [J_A + 4]
  mov ecx, [J_A + 8]
  call put_ref
  mov r13, rax
  cmp dword [J_RANGE], 0
  je .token
  mov rsi, [J_MID]
  mov rcx, [J_MIDN]
  mov rdi, r13
  rep movsb
  mov rsi, rdi
  mov r13, rdi
  mov rdi, r13
  mov esi, [J_B]
  mov edx, [J_B + 4]
  mov ecx, [J_B + 8]
  call put_ref
  mov r13, rax
  jmp .token
.gone:
  mov dword [r13], "#REF"
  mov byte [r13 + 4], '!'
  add r13, 5
  jmp .token
.tail:
  mov rsi, r12
  mov rcx, [src_end]
  sub rcx, rsi
  mov rdi, r13
  rep movsb
  mov rax, rdi
  sub rax, [J_OUT]
  EPILOG
ENDPROC sheet_adjust

; shift_formula(rdi=source, rsi=length, edx=row delta, ecx=column delta,
;               r8=out) -> rax=length: relative references move, $ ones stay
PROC shift_formula, 48
  mov [LOC], edx
  mov [LOC + 4], ecx
  mov [LOC + 8], r8               ; start of the output
  mov r14, r8                     ; cursor
  mov [src], rdi
  add rsi, rdi
  mov [src_end], rsi
  mov r12, rdi                    ; copied up to here
.token:
  call formula_token
  cmp dword [tok_kind], TK_END
  je .tail
  cmp dword [tok_kind], TK_REF
  jne .token
  mov rsi, r12                    ; text before the reference
  mov rcx, [tok_start]
  sub rcx, rsi
  mov rdi, r14
  rep movsb
  mov r14, rdi
  mov r12, [src]                  ; continue after it
  movsxd r13, dword [LOC]
  mov eax, [tok_row]
  test dword [tok_abs], 1
  jnz .row_kept
  add rax, r13
.row_kept:
  mov r15, rax                    ; new row
  movsxd r13, dword [LOC + 4]
  mov eax, [tok_col]
  test dword [tok_abs], 2
  jnz .col_kept
  add rax, r13
.col_kept:
  mov rbx, rax                    ; new column
  test r15, r15
  js .gone
  test rbx, rbx
  js .gone
  test dword [tok_abs], 2
  jz .column
  mov byte [r14], '$'
  inc r14
.column:
  mov rdi, r14
  mov esi, ebx
  call put_column
  mov r14, rax
  test dword [tok_abs], 1
  jz .row
  mov byte [r14], '$'
  inc r14
.row:
  lea rax, [r15 + 1]
  lea rdi, [numbuf]
  cvtsi2sd xmm0, rax
  movsd [rdi], xmm0
  mov rsi, r14
  call number_format
  add r14, rax
  jmp .token
.gone:
  mov dword [r14], "#REF"
  mov byte [r14 + 4], '!'
  add r14, 5
  jmp .token
.tail:
  mov rsi, r12
  mov rcx, [src_end]
  sub rcx, rsi
  mov rdi, r14
  rep movsb
  mov rax, rdi
  sub rax, [LOC + 8]
  EPILOG
ENDPROC shift_formula

; sheet_copy(rdi=sheet, esi=from row, edx=from column, ecx=to row,
;            r8d=to column) -> eax=1 ok
PROC sheet_copy, 48
  mov rbx, rdi
  mov r12d, esi
  mov r13d, edx
  mov r14d, ecx
  mov r15d, r8d
  mov edi, TEXT_MAX * 3
  call heap_alloc
  test rax, rax
  jz .fail
  mov [LOC], rax                  ; source text
  mov rdi, rbx
  mov esi, r12d
  mov edx, r13d
  mov rcx, rax
  mov r8d, TEXT_MAX
  call sheet_input
  mov [LOC + 8], rax              ; length
  mov rdi, rbx
  mov esi, r12d
  mov edx, r13d
  lea rcx, [LOC + 16]
  call cell_get
  cmp byte [LOC + 16 + C_TYPE], T_FORMULA
  jne .plain
  mov rdi, [LOC]
  mov rsi, [LOC + 8]
  mov edx, r14d
  sub edx, r12d
  mov ecx, r15d
  sub ecx, r13d
  mov r8, [LOC]
  add r8, TEXT_MAX
  call shift_formula
  mov r8, rax
  mov rcx, [LOC]
  add rcx, TEXT_MAX
  jmp .set
.plain:
  mov rcx, [LOC]
  mov r8, [LOC + 8]
  cmp byte [LOC + 16 + C_TYPE], T_STRING
  jne .set
  ; keep text that looks like a number or formula as text
  mov rax, [LOC]
  lea rdi, [rax + r8]
.up:
  mov dl, [rdi - 1]
  mov [rdi], dl
  dec rdi
  cmp rdi, rax
  ja .up
  mov byte [rax], 0x27
  inc r8
.set:
  mov rdi, rbx
  mov esi, r14d
  mov edx, r15d
  call sheet_set
  mov ebx, eax
  mov rdi, [LOC]
  call heap_free
  mov eax, ebx
  EPILOG
.fail:
  xor eax, eax
  EPILOG
ENDPROC sheet_copy

section .rodata
one: dd 1
section .text

; sheet_range_total(rdi=sheet, rsi={row0, col0, row1, col1}) -> xmm0=sum of
; the numbers, rax=how many there are (for the status bar)
PROC sheet_range_total
  mov rbx, rdi
  mov r12, rsi
  call sheet_recalc
  lea rdi, [acc]
  mov ecx, A_SIZE / 8
  xor eax, eax
  rep stosq
  mov rdi, rbx
  mov rsi, r12
  lea rdx, [acc]
  xor ecx, ecx
  call range_scan
  call total
  mov rax, [acc + A_COUNT]
  EPILOG
ENDPROC sheet_range_total

EXPORT of_sheet_typed, sheet_typed
EXPORT of_sheet_adjust, sheet_adjust
EXPORT of_sheet_adjust_scope, sheet_adjust_scope
EXPORT of_sheet_rename_refs, sheet_rename_refs
EXPORT of_sheet_set, sheet_set
EXPORT of_sheet_value, sheet_value
EXPORT of_sheet_display, sheet_display
EXPORT of_sheet_input, sheet_input
EXPORT of_sheet_copy, sheet_copy
EXPORT of_sheet_recalc, sheet_recalc
