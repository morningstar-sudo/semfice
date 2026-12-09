; The file chooser of the operating system (comdlg32).
%include "inc/abi.inc"
extern widen
extern wname
extern hwnd

%define PATH_CHARS 2048

section .rodata
; filter pairs: label, pattern, ..., and an extra NUL
filter_doc:
  dw __utf16__("Documents (*.docf, *.txt)"), 0, __utf16__("*.docf;*.adoc;*.txt"), 0
  dw __utf16__("All files"), 0, __utf16__("*.*"), 0, 0
filter_deck:
  dw __utf16__("Presentations (*.pptf)"), 0, __utf16__("*.pptf;*.asld"), 0
  dw __utf16__("All files"), 0, __utf16__("*.*"), 0, 0
filter_sheet:
  dw __utf16__("Spreadsheets (*.excf, *.csv)"), 0, __utf16__("*.excf;*.asht;*.csv"), 0
  dw __utf16__("All files"), 0, __utf16__("*.*"), 0, 0
ext_sheet: dw __utf16__("excf"), 0
filter_picture:
  dw __utf16__("Pictures (*.bmp, *.png, *.jpg)"), 0, __utf16__("*.bmp;*.png;*.jpg;*.jpeg"), 0
  dw __utf16__("All files"), 0, __utf16__("*.*"), 0, 0
ext_picture: dw __utf16__("bmp"), 0
ext_doc:  dw __utf16__("docf"), 0
ext_deck: dw __utf16__("pptf"), 0

section .bss
alignb 8
ofn:    resb 152                  ; OPENFILENAMEW
wfile:  resw PATH_CHARS
wfull:  resw PATH_CHARS
wdir:   resw PATH_CHARS

section .text

; pal_file_dialog(edi=1 save / 0 open, rsi=current path or "",
;                 edx=0 document, 1 presentation, 2 sheet; rcx=out, r8=capacity)
;   -> eax: 1 chosen (UTF-8 path in out), 0 cancelled, -1 not available
PROC pal_file_dialog, 16
  mov r12d, edi                   ; save?
  mov r13, rsi                    ; current path
  mov r14d, edx                   ; presentation?
  mov r15, rcx                    ; out
  mov [LOC], r8
  mov word [wfile], 0
  mov word [wdir], 0
  cmp byte [r13], 0
  je .prepared
  mov rdi, r13
  call widen
  test eax, eax
  jz .prepared
  ; A path inside lpstrFile does not reliably choose the folder, so the
  ; folder and the name are passed separately.
  lea rcx, [wname]
  mov edx, PATH_CHARS
  lea r8, [wfull]
  xor r9d, r9d
  WCALL GetFullPathNameW
  test eax, eax
  jz .prepared
  cmp eax, PATH_CHARS
  jae .prepared
  mov ecx, eax                    ; length
.separator:
  test ecx, ecx
  jz .prepared
  lea rdx, [wfull]
  cmp word [rdx + rcx * 2 - 2], 0x5C       ; backslash
  je .split
  dec ecx
  jmp .separator
.split:
  mov ebx, ecx                    ; characters of the folder and the backslash
  lea rsi, [wfull]
  lea rdi, [wdir]
  rep movsw
  mov word [rdi], 0
  test r12d, r12d
  jz .prepared                    ; Open starts with an empty name
  lea rdi, [wfile]
.name:
  lodsw
  stosw
  test ax, ax
  jnz .name
.prepared:
  lea rdi, [ofn]
  mov ecx, 152 / 8
  xor eax, eax
  rep stosq
  mov dword [ofn], 152
  mov rax, [hwnd]
  mov [ofn + 8], rax
  lea rax, [filter_doc]
  lea rcx, [ext_doc]
  test r14d, r14d
  jz .filter
  lea rax, [filter_deck]
  lea rcx, [ext_deck]
  cmp r14d, 2
  jne .filter
  lea rax, [filter_sheet]
  lea rcx, [ext_sheet]
  cmp r14d, 3
  jne .filter
  lea rax, [filter_picture]
  lea rcx, [ext_picture]
.filter:
  mov [ofn + 24], rax
  mov [ofn + 104], rcx            ; added to a name without extension
  mov dword [ofn + 44], 1
  lea rax, [wfile]
  mov [ofn + 48], rax
  mov dword [ofn + 56], PATH_CHARS
  cmp word [wdir], 0
  je .no_folder
  lea rax, [wdir]
  mov [ofn + 80], rax             ; lpstrInitialDir
.no_folder:
  ; explorer style, keep the working directory, the path must exist
  mov eax, 0x00080000 | 0x8 | 0x800 | 0x4
  test r12d, r12d
  jz .open_flags
  or eax, 0x2                     ; ask before overwriting
  mov [ofn + 96], eax
  lea rcx, [ofn]
  WCALL GetSaveFileNameW
  jmp .result
.open_flags:
  or eax, 0x1000                  ; the file must exist
  mov [ofn + 96], eax
  lea rcx, [ofn]
  WCALL GetOpenFileNameW
.result:
  test eax, eax
  jz .cancelled
  mov ecx, 65001
  xor edx, edx
  lea r8, [wfile]
  mov r9, -1
  mov [rsp + 32], r15
  mov rax, [LOC]
  mov [rsp + 40], rax
  mov qword [rsp + 48], 0
  mov qword [rsp + 56], 0
  WCALL WideCharToMultiByte
  test eax, eax
  jz .cancelled
  mov eax, 1
  EPILOG
.cancelled:
  xor eax, eax
  EPILOG
ENDPROC pal_file_dialog
