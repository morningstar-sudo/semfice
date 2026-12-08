; Vietnamese input method (Telex and VNI).
; Stateless: the caller keeps the keys of the current syllable and asks for
; the composed text again after every key, so editing stays predictable.
%include "inc/abi.inc"
extern utf8_encode

%define TELEX     1
%define VNI       2
%define MAX_KEYS  32

; letter record (4 bytes)
%define L_BASE   0                ; lower case ASCII
%define L_MOD    1
%define L_UPPER  2
%define L_FROMW  3                ; 'u horn' typed as a lone w

%define MOD_NONE   0
%define MOD_CIRC   1              ; â ê ô
%define MOD_BREVE  2              ; ă
%define MOD_HORN   3              ; ơ ư
%define MOD_STROKE 4              ; đ

section .rodata
align 2
viet_table:
%include "inc/viet.inc"
tone_telex: db "sfrxj"            ; tone 1..5

section .bss
letters: resb (MAX_KEYS + 1) * 4
count:   resd 1
tone:    resd 1
literal: resd 1                   ; after an undo, keys are taken as typed

section .text

; is_vowel(al=base) -> ZF set if vowel; preserves everything
%macro IS_VOWEL 0
  cmp al, 'a'
  je %%yes
  cmp al, 'e'
  je %%yes
  cmp al, 'i'
  je %%yes
  cmp al, 'o'
  je %%yes
  cmp al, 'u'
  je %%yes
  cmp al, 'y'
%%yes:
%endmacro

; vowel_group() -> eax=first, edx=end (exclusive) of the last vowel run,
; not counting the u of "qu" or the i of "gi" before another vowel.
; eax == edx when there is no vowel.
PROC vowel_group
  lea r8, [letters]
  mov ecx, [count]
.back:                            ; skip final consonants
  test ecx, ecx
  jz .none
  mov al, [r8 + rcx * 4 - 4]
  IS_VOWEL
  je .have_end
  dec ecx
  jmp .back
.have_end:
  mov edx, ecx
.run:
  test ecx, ecx
  jz .have_start
  mov al, [r8 + rcx * 4 - 4]
  IS_VOWEL
  jne .have_start
  dec ecx
  jmp .run
.have_start:
  mov eax, ecx
  ; qu / gi: the glide belongs to the initial when more vowels follow
  cmp eax, 1
  jne .done
  lea ecx, [rax + 1]
  cmp ecx, edx
  jae .done
  cmp byte [r8], 'q'
  jne .not_q
  cmp byte [r8 + 4], 'u'
  jne .done
  jmp .skip
.not_q:
  cmp byte [r8], 'g'
  jne .done
  cmp byte [r8 + 4], 'i'
  jne .done
.skip:
  inc eax
.done:
  EPILOG
.none:
  xor eax, eax
  xor edx, edx
  EPILOG
ENDPROC vowel_group

; append(edi=base, esi=mod, edx=upper)
LEAF append
  mov eax, [count]
  cmp eax, MAX_KEYS
  jae .full
  lea r8, [letters]
  mov [r8 + rax * 4 + L_BASE], dil
  mov [r8 + rax * 4 + L_MOD], sil
  mov [r8 + rax * 4 + L_UPPER], dl
  mov byte [r8 + rax * 4 + L_FROMW], 0
  inc dword [count]
.full:
  ret

; set_tone(edi=tone 1..5) -> eax: 1 handled, 0 no vowel, 2 undone
PROC set_tone
  mov ebx, edi
  call vowel_group
  cmp eax, edx
  je .no_vowel
  cmp [tone], ebx
  je .undo
  mov [tone], ebx
  mov eax, 1
  EPILOG
.undo:
  mov dword [tone], 0
  mov eax, 2
  EPILOG
.no_vowel:
  xor eax, eax
  EPILOG
ENDPROC set_tone

; circumflex(edi=base or 0 for any of a e o) -> eax: 1, 0 not applicable,
; 2 undone
PROC circumflex
  mov ebx, edi
  call vowel_group
  lea r8, [letters]
.back:
  cmp edx, eax
  jbe .none
  dec edx
  mov cl, [r8 + rdx * 4 + L_BASE]
  test ebx, ebx
  jz .any
  cmp cl, bl
  jne .back
  jmp .found
.any:
  cmp cl, 'a'
  je .found
  cmp cl, 'e'
  je .found
  cmp cl, 'o'
  jne .back
.found:
  cmp byte [r8 + rdx * 4 + L_MOD], MOD_CIRC
  je .undo
  mov byte [r8 + rdx * 4 + L_MOD], MOD_CIRC
  mov eax, 1
  EPILOG
.undo:
  mov byte [r8 + rdx * 4 + L_MOD], MOD_NONE
  mov eax, 2
  EPILOG
.none:
  xor eax, eax
  EPILOG
ENDPROC circumflex

; horn(edi=allow horn, esi=allow breve) -> eax: 1, 0 not applicable, 2 undone
PROC horn
  mov r12d, edi
  mov r13d, esi
  call vowel_group
  mov r14d, eax                   ; first
  mov r15d, edx                   ; end
  cmp r14d, r15d
  je .none
  lea rbx, [letters]
  test r12d, r12d
  jz .single
  ; "uo" takes two horns; "ua" puts the horn on the u
  mov ecx, r14d
.pair:
  lea eax, [rcx + 1]
  cmp eax, r15d
  jae .single
  cmp byte [rbx + rcx * 4], 'u'
  jne .next_pair
  cmp byte [rbx + rcx * 4 + 4], 'o'
  je .uo
  cmp byte [rbx + rcx * 4 + 4], 'a'
  je .one
.next_pair:
  inc ecx
  jmp .pair
.uo:
  cmp byte [rbx + rcx * 4 + L_MOD], MOD_HORN
  jne .set_uo
  cmp byte [rbx + rcx * 4 + 4 + L_MOD], MOD_HORN
  je .undo_uo
.set_uo:
  mov byte [rbx + rcx * 4 + L_MOD], MOD_HORN
  mov byte [rbx + rcx * 4 + 4 + L_MOD], MOD_HORN
  mov eax, 1
  EPILOG
.undo_uo:
  mov byte [rbx + rcx * 4 + L_MOD], MOD_NONE
  mov byte [rbx + rcx * 4 + 4 + L_MOD], MOD_NONE
  mov eax, 2
  EPILOG

.single:                          ; last a (breve), o or u (horn)
  mov ecx, r15d
.back:
  cmp ecx, r14d
  jbe .none
  dec ecx
  mov al, [rbx + rcx * 4]
  cmp al, 'a'
  jne .not_a
  test r13d, r13d
  jz .back
  mov edx, MOD_BREVE
  jmp .apply
.not_a:
  test r12d, r12d
  jz .back
  cmp al, 'o'
  je .one
  cmp al, 'u'
  jne .back
.one:
  mov edx, MOD_HORN
.apply:
  cmp [rbx + rcx * 4 + L_MOD], dl
  je .undo
  mov [rbx + rcx * 4 + L_MOD], dl
  mov eax, 1
  EPILOG
.undo:
  mov byte [rbx + rcx * 4 + L_MOD], MOD_NONE
  mov eax, 2
  EPILOG
.none:
  xor eax, eax
  EPILOG
ENDPROC horn

; stroke() -> eax: 1 made đ, 0 not applicable, 2 undone
LEAF stroke
  xor eax, eax
  cmp dword [count], 0
  je .done
  cmp byte [letters + L_BASE], 'd'
  jne .done
  cmp byte [letters + L_MOD], MOD_STROKE
  je .undo
  mov byte [letters + L_MOD], MOD_STROKE
  mov eax, 1
.done:
  ret
.undo:
  mov byte [letters + L_MOD], MOD_NONE
  mov eax, 2
  ret

; feed(edi=lower case key or digit, esi=upper, edx=method)
PROC feed
  mov r12d, edi
  mov r13d, esi
  mov r14d, edx
  cmp dword [literal], 0
  jne .plain
  cmp r14d, VNI
  je .vni
  cmp r14d, TELEX
  jne .plain

  ; ---- Telex ----
  xor ecx, ecx
  lea r8, [tone_telex]
.tone_key:
  cmp [r8 + rcx], r12b
  je .telex_tone
  inc ecx
  cmp ecx, 5
  jb .tone_key
  cmp r12d, 'z'
  je .remove_tone
  cmp r12d, 'a'
  je .double
  cmp r12d, 'e'
  je .double
  cmp r12d, 'o'
  je .double
  cmp r12d, 'd'
  je .telex_d
  cmp r12d, 'w'
  je .telex_w
  jmp .plain
.telex_tone:
  lea edi, [rcx + 1]
  jmp .tone
.double:
  mov edi, r12d
  call circumflex
  jmp .result
.telex_d:
  call stroke
  jmp .result
.telex_w:
  mov eax, [count]
  test eax, eax
  jz .lone_w
  lea r8, [letters]
  cmp byte [r8 + rax * 4 - 4 + L_FROMW], 0
  jne .ww
  mov edi, 1
  mov esi, 1
  call horn
  test eax, eax
  jnz .result
.lone_w:
  mov edi, 'u'
  mov esi, MOD_HORN
  mov edx, r13d
  call append
  mov eax, [count]
  lea r8, [letters]
  mov byte [r8 + rax * 4 - 4 + L_FROMW], 1
  jmp .done
.ww:                              ; w w -> w
  mov byte [r8 + rax * 4 - 4 + L_BASE], 'w'
  mov byte [r8 + rax * 4 - 4 + L_MOD], MOD_NONE
  mov byte [r8 + rax * 4 - 4 + L_FROMW], 0
  mov [r8 + rax * 4 - 4 + L_UPPER], r13b
  mov dword [literal], 1
  jmp .done

  ; ---- VNI ----
.vni:
  mov eax, r12d
  sub eax, '0'
  cmp eax, 9
  ja .plain
  test eax, eax
  jz .remove_tone
  cmp eax, 5
  ja .vni_mark
  mov edi, eax
  jmp .tone
.vni_mark:
  cmp eax, 6
  je .vni_6
  cmp eax, 7
  je .vni_7
  cmp eax, 8
  je .vni_8
  call stroke
  jmp .result
.vni_6:
  xor edi, edi
  call circumflex
  jmp .result
.vni_7:
  mov edi, 1
  xor esi, esi
  call horn
  jmp .result
.vni_8:
  xor edi, edi
  mov esi, 1
  call horn
  jmp .result

.tone:
  call set_tone
  jmp .result
.remove_tone:
  cmp dword [tone], 0
  je .plain
  mov dword [tone], 0
  jmp .done
.result:                          ; 1 consumed, 0 plain letter, 2 undone
  cmp eax, 1
  je .done
  cmp eax, 2
  jne .plain
  mov dword [literal], 1
.plain:
  mov edi, r12d
  xor esi, esi
  mov edx, r13d
  call append
.done:
  EPILOG
ENDPROC feed

; tone_position() -> eax=letter index that carries the tone, -1 if none
PROC tone_position
  call vowel_group
  cmp eax, edx
  je .none
  lea r8, [letters]
  mov ecx, edx
.modded:                          ; the last vowel with a mark wins
  cmp ecx, eax
  jbe .plain_group
  dec ecx
  cmp byte [r8 + rcx * 4 + L_MOD], MOD_NONE
  je .modded
  mov eax, ecx
  EPILOG
.plain_group:
  mov ecx, edx
  sub ecx, eax                    ; vowels in the group
  cmp ecx, 1
  je .done
  cmp edx, [count]
  jb .closed
  cmp ecx, 3
  jae .middle
  EPILOG                          ; open pair: first (hòa, thủy)
.closed:
  lea eax, [rdx - 1]
  EPILOG
.middle:
  inc eax
.done:
  EPILOG
.none:
  mov eax, -1
  EPILOG
ENDPROC tone_position

; vowel_form(al=base, ah=mod) -> eax=row of viet_table or -1
LEAF vowel_form
  movzx ecx, ah                   ; mod
  mov edx, -1
  cmp al, 'a'
  jne .e
  xor edx, edx
  cmp ecx, MOD_BREVE
  jne .a_circ
  mov edx, 1
.a_circ:
  cmp ecx, MOD_CIRC
  jne .done
  mov edx, 2
  jmp .done
.e:
  cmp al, 'e'
  jne .i
  mov edx, 3
  cmp ecx, MOD_CIRC
  jne .done
  mov edx, 4
  jmp .done
.i:
  cmp al, 'i'
  jne .o
  mov edx, 5
  jmp .done
.o:
  cmp al, 'o'
  jne .u
  mov edx, 6
  cmp ecx, MOD_CIRC
  jne .o_horn
  mov edx, 7
.o_horn:
  cmp ecx, MOD_HORN
  jne .done
  mov edx, 8
  jmp .done
.u:
  cmp al, 'u'
  jne .y
  mov edx, 9
  cmp ecx, MOD_HORN
  jne .done
  mov edx, 10
  jmp .done
.y:
  cmp al, 'y'
  jne .done
  mov edx, 11
.done:
  mov eax, edx
  ret

; ime_compose(rdi=keys, rsi=count, edx=method, rcx=out) -> rax=bytes written
; out needs 4 bytes per key.
PROC ime_compose, 16
  mov r12, rdi
  mov r13, rsi
  mov r14d, edx
  mov r15, rcx                    ; output cursor
  mov [LOC], rcx
  mov dword [count], 0
  mov dword [tone], 0
  mov dword [literal], 0
  mov eax, MAX_KEYS
  cmp r13, rax
  cmova r13, rax
  xor ebx, ebx
.key:
  cmp rbx, r13
  jae .emit
  movzx edi, byte [r12 + rbx]
  xor esi, esi
  mov eax, edi
  sub eax, 'A'
  cmp eax, 25
  ja .lower
  add edi, 32
  mov esi, 1
.lower:
  mov edx, r14d
  call feed
  inc rbx
  jmp .key
.emit:
  call tone_position
  mov r13d, eax                   ; tone carrier
  xor ebx, ebx
.letter:
  cmp ebx, [count]
  jae .done
  lea r8, [letters]
  movzx eax, word [r8 + rbx * 4]  ; al=base, ah=mod
  movzx r12d, byte [r8 + rbx * 4 + L_UPPER]
  cmp ah, MOD_STROKE
  jne .vowel
  mov edi, 0x0111                 ; đ
  sub edi, r12d                   ; Đ = U+0110
  jmp .put
.vowel:
  movzx r14d, al                  ; keep the base
  call vowel_form
  cmp eax, -1
  je .consonant
  imul eax, eax, 12
  cmp ebx, r13d
  jne .no_tone
  mov ecx, [tone]
  lea eax, [rax + rcx * 2]
.no_tone:
  add eax, r12d
  lea r8, [viet_table]
  movzx edi, word [r8 + rax * 2]
  jmp .put
.consonant:
  mov edi, r14d
  cmp r12d, 0
  je .put
  cmp edi, 'a'
  jb .put
  cmp edi, 'z'
  ja .put
  sub edi, 32
.put:
  mov rsi, r15
  call utf8_encode
  add r15, rax
  inc ebx
  jmp .letter
.done:
  mov rax, r15
  sub rax, [LOC]
  EPILOG
ENDPROC ime_compose

EXPORT of_ime_compose, ime_compose
