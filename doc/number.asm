; Decimal text <-> double, through the x87 extended format. Parsing is exactly
; rounded for the usual range of exponents; printing gives up to 15
; significant digits like a spreadsheet's general format.
%include "inc/abi.inc"

section .rodata
d_ten:   dq 10.0

section .text

; number_parse(rdi=text, rsi=length, rdx=*double) -> eax=1 if ALL of the text
; is a number: [+-] digits [. digits] [e [+-] digits] [%]
PROC number_parse, 32
  mov r12, rdi                    ; cursor
  lea r13, [rdi + rsi]            ; end
  mov r14, rdx                    ; out
  xor r15d, r15d                  ; mantissa
  xor ebx, ebx                    ; decimal exponent
  xor ecx, ecx                    ; digits seen
  xor r8d, r8d                    ; negative
  cmp r12, r13
  jae .no
  cmp byte [r12], '+'
  je .sign
  cmp byte [r12], '-'
  jne .integer
  mov r8d, 1
.sign:
  inc r12
.integer:
  cmp r12, r13
  jae .after_integer
  movzx eax, byte [r12]
  sub eax, '0'
  cmp eax, 9
  ja .after_integer
  inc ecx
  mov rdx, 100000000000000000     ; 18 digits are kept
  cmp r15, rdx
  jae .drop
  imul r15, r15, 10
  add r15, rax
  jmp .integer_next
.drop:
  inc ebx
.integer_next:
  inc r12
  jmp .integer
.after_integer:
  cmp r12, r13
  jae .exponent_done
  cmp byte [r12], '.'
  jne .exponent
  inc r12
.fraction:
  cmp r12, r13
  jae .exponent_done
  movzx eax, byte [r12]
  sub eax, '0'
  cmp eax, 9
  ja .exponent
  inc ecx
  mov rdx, 100000000000000000
  cmp r15, rdx
  jae .fraction_next
  imul r15, r15, 10
  add r15, rax
  dec ebx
.fraction_next:
  inc r12
  jmp .fraction
.exponent:
  mov al, [r12]
  or al, 32
  cmp al, 'e'
  jne .percent
  test ecx, ecx
  jz .no
  inc r12
  xor r9d, r9d                    ; exponent sign
  cmp r12, r13
  jae .no
  cmp byte [r12], '+'
  je .esign
  cmp byte [r12], '-'
  jne .edigits
  mov r9d, 1
.esign:
  inc r12
.edigits:
  xor r10d, r10d
  xor r11d, r11d                  ; how many
.edigit:
  cmp r12, r13
  jae .edone
  movzx eax, byte [r12]
  sub eax, '0'
  cmp eax, 9
  ja .edone
  inc r11d
  cmp r10d, 10000
  jae .enext
  imul r10d, r10d, 10
  add r10d, eax
.enext:
  inc r12
  jmp .edigit
.edone:
  test r11d, r11d
  jz .no
  test r9d, r9d
  jz .eadd
  neg r10d
.eadd:
  add ebx, r10d
.percent:
  cmp r12, r13
  jae .exponent_done
  cmp byte [r12], '%'
  jne .no
  inc r12
  sub ebx, 2
  cmp r12, r13
  jne .no
.exponent_done:
  test ecx, ecx
  jz .no
  cmp r12, r13
  jne .no
  mov [LOC], r15
  fild qword [LOC]
  ; scale by 10^|e| built in extended precision
  mov eax, ebx
  test eax, eax
  jns .positive
  neg eax
.positive:
  cmp eax, 400
  jle .bounded
  mov eax, 400
.bounded:
  fld1
.power:
  test eax, eax
  jz .scaled
  fmul qword [d_ten]
  dec eax
  jmp .power
.scaled:
  test ebx, ebx
  js .divide
  fmulp st1, st0
  jmp .signed
.divide:
  fdivp st1, st0
.signed:
  test r8d, r8d
  jz .store
  fchs
.store:
  fstp qword [r14]
  mov rax, [r14]
  shr rax, 52
  and eax, 0x7FF
  cmp eax, 0x7FF                  ; overflowed to infinity
  je .no
  mov eax, 1
  EPILOG
.no:
  xor eax, eax
  EPILOG
ENDPROC number_parse

; scale10(st0=x, eax=n) -> st0 = x * 10^n
PROC scale10
  mov ecx, eax
  test ecx, ecx
  jns .positive
  neg ecx
.positive:
  fld1
.power:
  test ecx, ecx
  jz .apply
  fmul qword [d_ten]
  dec ecx
  jmp .power
.apply:
  test eax, eax
  js .divide
  fmulp st1, st0
  EPILOG
.divide:
  fdivp st1, st0
  EPILOG
ENDPROC scale10

; number_format(rdi=*double, rsi=out[32]) -> rax=length
PROC number_format, 64
  mov r12, rsi                    ; out
  mov r13, rsi                    ; cursor
  mov rax, [rdi]
  mov [LOC], rax                  ; value
  mov rcx, rax
  shr rcx, 52
  and ecx, 0x7FF
  cmp ecx, 0x7FF
  jne .finite
  mov dword [r13], "#NUM"
  mov byte [r13 + 4], '!'
  mov eax, 5
  EPILOG
.finite:
  mov rcx, rax
  shl rcx, 1                      ; zero (either sign)?
  jnz .nonzero
  mov byte [r13], '0'
  mov eax, 1
  EPILOG
.nonzero:
  test rax, rax
  jns .magnitude
  mov byte [r13], '-'
  inc r13
  btr rax, 63
  mov [LOC], rax
.magnitude:
  fldlg2                          ; log10(x) = log10(2) * log2(x)
  fld qword [LOC]
  fyl2x
  fistp dword [LOC + 8]           ; rounded: may be one too high
  mov ebx, [LOC + 8]              ; exponent
.digits:
  fld qword [LOC]
  mov eax, 14
  sub eax, ebx
  call scale10
  fistp qword [LOC + 16]
  mov r14, [LOC + 16]             ; 15 digits
  mov rax, 100000000000000        ; 10^14
  cmp r14, rax
  jae .not_small
  dec ebx
  jmp .digits
.not_small:
  mov rax, 1000000000000000       ; 10^15
  cmp r14, rax
  jb .have
  inc ebx
  jmp .digits
.have:
  ; write the digits to a buffer, most significant first
  mov rax, r14
  mov ecx, 15
  mov r8d, 10
.split:
  xor edx, edx
  div r8
  add dl, '0'
  mov [LOC + 32 + rcx - 1], dl
  dec ecx
  jnz .split
  mov r14d, 15                    ; significant digits left after trimming
.trim:
  cmp r14d, 1
  jbe .trimmed
  cmp byte [LOC + 32 + r14 - 1], '0'
  jne .trimmed
  dec r14d
  jmp .trim
.trimmed:
  cmp ebx, 15
  jge .scientific
  cmp ebx, -10
  jl .scientific
  test ebx, ebx
  js .small
  ; fixed, integer part of ebx + 1 digits
  xor ecx, ecx
.whole:
  mov al, '0'
  cmp ecx, r14d
  jae .whole_put
  mov al, [LOC + 32 + rcx]
.whole_put:
  mov [r13], al
  inc r13
  inc ecx
  cmp ecx, ebx
  jle .whole
  cmp ecx, r14d
  jae .done
  mov byte [r13], '.'
  inc r13
.rest:
  mov al, [LOC + 32 + rcx]
  mov [r13], al
  inc r13
  inc ecx
  cmp ecx, r14d
  jb .rest
  jmp .done
.small:                           ; 0.000ddd
  mov word [r13], "0."
  add r13, 2
  mov ecx, ebx
  inc ecx
.zeros:
  test ecx, ecx
  jz .small_digits
  mov byte [r13], '0'
  inc r13
  inc ecx
  jmp .zeros
.small_digits:
  xor ecx, ecx
.small_digit:
  mov al, [LOC + 32 + rcx]
  mov [r13], al
  inc r13
  inc ecx
  cmp ecx, r14d
  jb .small_digit
  jmp .done
.scientific:
  mov al, [LOC + 32]
  mov [r13], al
  inc r13
  cmp r14d, 1
  jbe .exp
  mov byte [r13], '.'
  inc r13
  mov ecx, 1
.mantissa:
  mov al, [LOC + 32 + rcx]
  mov [r13], al
  inc r13
  inc ecx
  cmp ecx, r14d
  jb .mantissa
.exp:
  mov word [r13], "E+"
  mov eax, ebx
  test eax, eax
  jns .exp_digits
  mov byte [r13 + 1], '-'
  neg eax
.exp_digits:
  add r13, 2
  xor ecx, ecx
  mov r8d, 10
.exp_push:
  xor edx, edx
  div r8d
  add dl, '0'
  mov [LOC + 48 + rcx], dl
  inc ecx
  test eax, eax
  jnz .exp_push
.exp_pop:
  dec ecx
  mov al, [LOC + 48 + rcx]
  mov [r13], al
  inc r13
  test ecx, ecx
  jnz .exp_pop
.done:
  mov rax, r13
  sub rax, r12
  EPILOG
ENDPROC number_format

section .rodata
n_hundred: dq 100.0
n_half:    dq 0.5
n_limit:   dq 9.0e15
align 8
n_pow10:   dq 1.0, 10.0, 100.0, 1000.0, 1.0e4, 1.0e5, 1.0e6, 1.0e7, 1.0e8
n_date_max: dq 2958465.0
section .text

; The format of a cell is one number: the kind in bits 0..3 and, in bits 4..7,
; one more than the digits after the point (0: the kind's usual).
%define FMT_GENERAL  0
%define FMT_FIXED    1            ; 0.00
%define FMT_GROUPED  2            ; #,##0
%define FMT_PERCENT  3            ; 0%
%define FMT_CURRENCY 4            ; $#,##0.00
%define FMT_DATE     5            ; dd/mm/yyyy

; number_styled(rdi=*double, esi=format, rdx=out) -> rax=length. Anything else,
; or a value too big, is shown the general way.
PROC number_styled, 64
  mov rbx, rdi
  mov r12d, esi
  mov r13, rdx
  mov eax, r12d
  and eax, 15
  jz .general
  cmp eax, FMT_DATE
  ja .general
  je .date
  mov r15d, eax                   ; kind
  mov eax, r12d
  shr eax, 4
  and eax, 15
  jnz .given
  mov eax, 1                      ; the usual digits: none, but 2 for fixed and currency
  cmp r15d, FMT_FIXED
  je .two_digits
  cmp r15d, FMT_CURRENCY
  jne .given
.two_digits:
  mov eax, 3
.given:
  dec eax
  mov r12d, eax                   ; digits after the point, 0..8
  cmp r12d, 8
  ja .general
  mov rax, [rbx]
  btr rax, 63
  movq xmm0, rax                  ; magnitude
  cmp r15d, FMT_PERCENT
  jne .scale
  mulsd xmm0, [n_hundred]
.scale:
  lea rax, [n_pow10]
  mulsd xmm0, [rax + r12 * 8]
  addsd xmm0, [n_half]
  ucomisd xmm0, [n_limit]
  jp .general
  jae .general
  cvttsd2si rax, xmm0             ; every digit to show, as one integer
  xor r14d, r14d                  ; negative?
  cmp qword [rbx], 0
  jge .digits                     ; the sign bit
  test rax, rax
  setnz r14b
.digits:                          ; backwards into LOC + 48
  lea rdi, [LOC + 48]
  xor ecx, ecx                    ; digits written
  cmp r15d, FMT_PERCENT
  jne .next
  dec rdi
  mov byte [rdi], '%'
.next:
  xor edx, edx
  mov r8d, 10
  div r8
  add dl, '0'
  dec rdi
  mov [rdi], dl
  inc ecx
  test r12d, r12d
  jz .whole
  cmp ecx, r12d
  jne .whole
  dec rdi
  mov byte [rdi], '.'
.whole:
  cmp ecx, r12d
  jbe .more                       ; still in the fraction (a leading zero follows)
  cmp r15d, FMT_GROUPED
  je .group
  cmp r15d, FMT_CURRENCY
  jne .more
.group:
  test rax, rax
  jz .more
  mov r9d, ecx
  sub r9d, r12d                   ; digits of the integer part so far
  imul r9d, r9d, 0xAAAB           ; divisible by three?
  cmp r9w, 0x5555
  ja .next
  dec rdi
  mov byte [rdi], ','
  jmp .next
.more:
  test rax, rax
  jnz .next
  cmp ecx, r12d                   ; "0.00" keeps a digit before the point
  jbe .next
.signed:
  cmp r15d, FMT_CURRENCY
  jne .minus
  dec rdi
  mov byte [rdi], '$'
.minus:
  test r14d, r14d
  jz .copy
  dec rdi
  mov byte [rdi], '-'
.copy:
  mov rsi, rdi
  lea rcx, [LOC + 48]
  sub rcx, rsi
  mov rax, rcx
  mov rdi, r13
  rep movsb
  EPILOG
.date:                            ; serial days: 1 is 1900-01-01
  movsd xmm0, [rbx]
  xorps xmm1, xmm1
  ucomisd xmm0, xmm1
  jp .general
  jbe .general                    ; 0, negative
  cvttsd2si rax, xmm0
  cmp rax, 2958465                ; 9999-12-31 (the time of day does not count)
  ja .general
  cmp rax, 60
  je .general                     ; the day 1900 never had
  mov rdx, 25569                  ; days from 1900 to 1970, counting that day
  jae .counted
  mov rdx, 25568
.counted:
  sub rax, rdx                    ; days since 1970-01-01
  add rax, 719468                 ; since 0000-03-01
  mov rcx, rax
  xor edx, edx
  mov r8d, 146097
  div r8                          ; era
  mov r9, rax
  imul rax, rax, 146097
  sub rcx, rax                    ; day of the era
  mov rax, rcx                    ; year of the era
  mov r8d, 1460
  xor edx, edx
  div r8
  mov r10, rcx
  sub r10, rax
  mov rax, rcx
  mov r8d, 36524
  xor edx, edx
  div r8
  add r10, rax
  mov rax, rcx
  mov r8d, 146096
  xor edx, edx
  div r8
  sub r10, rax
  mov rax, r10
  mov r8d, 365
  xor edx, edx
  div r8
  mov r10, rax                    ; yoe
  imul rax, r9, 400
  add rax, r10                    ; year
  mov r11, rax
  mov rax, r10                    ; day of the year (from March)
  mov r8d, 100
  xor edx, edx
  div r8
  mov r8, rax                     ; yoe / 100
  mov rax, r10
  imul rax, rax, 365
  mov rdx, r10
  shr rdx, 2
  add rax, rdx
  sub rax, r8
  sub rcx, rax                    ; doy
  lea rax, [rcx * 4 + rcx + 2]
  xor edx, edx
  mov r8d, 153
  div r8                          ; month from March, 0..11
  mov r9, rax
  imul rax, rax, 153
  add rax, 2
  xor edx, edx
  mov r8d, 5
  div r8
  sub rcx, rax
  inc rcx                         ; day
  lea r10, [r9 + 3]               ; month
  cmp r9, 10
  jb .month
  lea r10, [r9 - 9]
  inc r11                         ; January and February belong to the next year
.month:
  mov rdi, r13
  mov rax, rcx
  call .two
  mov byte [rdi], '/'
  inc rdi
  mov rax, r10
  call .two
  mov byte [rdi], '/'
  inc rdi
  mov rax, r11
  xor edx, edx
  mov r8d, 1000
  div r8
  add al, '0'
  mov [rdi], al
  mov eax, edx
  xor edx, edx
  mov r8d, 100
  div r8
  add al, '0'
  mov [rdi + 1], al
  mov eax, edx
  xor edx, edx
  mov r8d, 10
  div r8
  add al, '0'
  add dl, '0'
  mov [rdi + 2], al
  mov [rdi + 3], dl
  add rdi, 4
  mov rax, rdi
  sub rax, r13
  EPILOG
.two:                             ; rax=0..99 -> two digits at rdi
  xor edx, edx
  mov r8d, 10
  div r8
  add al, '0'
  add dl, '0'
  mov [rdi], al
  mov [rdi + 1], dl
  add rdi, 2
  ret
.general:
  mov rdi, rbx
  mov rsi, r13
  call number_format
  EPILOG
ENDPROC number_styled

EXPORT of_number_styled, number_styled
EXPORT of_number_parse, number_parse
EXPORT of_number_format, number_format
