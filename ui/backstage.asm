; The File tab: a panel of file commands down the left, over the document, and
; a page that turns plugins on and off. Drawing and hit testing are one pass.
%include "inc/abi.inc"
%include "inc/ui.inc"
%include "inc/gfx.inc"
extern cmd_rect
extern cmd_text
extern cmd_font_size
extern draw_icon
extern ui_icon
extern ui_ribbon
extern ui_set_tab
extern ui_tab
extern ui_theme
extern ui_profile
extern recent_count
extern recent_get
extern addin_name
extern addin_disabled
extern store_settings
extern g_tokens

%define PANEL_W    180
%define ROW_H      34
%define FIRST_Y    (TAB_H + 8)
%define ENTRIES    7
%define PAGE_X     (PANEL_W + 24)
%define PLUGIN_Y   (TAB_H + 56)
%define HIT_RECENT 0x400          ; + number: a file of the recent list
%define HIT_PLUGIN 0x200          ; + plugin number: its on/off button
%define TOGGLE_X   (PAGE_X + 190)
%define TOGGLE_W   88

section .rodata
entry_cmd: db CMD_NEW, CMD_OPEN, CMD_SAVE, CMD_SAVEAS, CMD_EXPORT, CMD_PLUGINS, CMD_THEME
entry_ico: db CMD_NEW, CMD_OPEN, CMD_SAVE, CMD_SAVEAS, CMD_EXPORT, CMD_ADDINS, CMD_THEME
s_new:     db "New", 0
s_open:    db "Open", 0
s_save:    db "Save", 0
s_saveas:  db "Save As", 0
s_export:  db "Export PDF", 0
s_plugins: db "Plugins", 0
s_light:   db "Theme: Light", 0
s_dark:    db "Theme: Dark", 0
s_hint:    db "Esc goes back to the document", 0
s_tips:    db "Keyboard shortcuts", 0
s_recent:  db "Recent files", 0
s_nothing: db "Nothing opened yet", 0
tips_word:
  db "Right click: Cut, Copy, Paste, Find, Replace", 0
  db "Ctrl+N New   Ctrl+O Open   Ctrl+S Save   Ctrl+Shift+S Save as   Ctrl+P PDF", 0
  db "Ctrl+Z Undo   Ctrl+Y Redo   Ctrl+X Cut   Ctrl+C Copy   Ctrl+V Paste", 0
  db "Ctrl+A Select all   Ctrl+F Find   Ctrl+H Replace (Tab: next field)", 0
  db "Ctrl+B Bold   Ctrl+I Italic   Ctrl+U Underline   Ctrl+G Larger   Ctrl+K Smaller", 0
  db "Ctrl+L Left   Ctrl+M Centre   Ctrl+R Right   Ctrl+J Justify", 0
  db "Ctrl+Enter Page break   Tab at the start of a line: indent", 0
  db "Tab inside a table moves to the next cell", 0
  db "Ctrl+E Vietnamese input (Telex, VNI)   Ctrl+T Light / dark", 0
  db 0
tips_slides:
  db "Right click an object: Cut, Copy, Paste, order", 0
  db "Ctrl+N New   Ctrl+O Open   Ctrl+S Save   Ctrl+Shift+S Save as   Ctrl+P PDF", 0
  db "Ctrl+Z Undo   Ctrl+Y Redo   Ctrl+X Cut   Ctrl+C Copy   Ctrl+V Paste", 0
  db "Ctrl+M New slide   Ctrl+J Duplicate slide   Ctrl+D Delete slide", 0
  db "Ctrl+B Text box   Ctrl+Q Rectangle   Ctrl+L Ellipse", 0
  db "Arrow keys move the chosen object   Delete removes it", 0
  db "F5 or Ctrl+R shows the slides   Esc stops   Space or Enter: next", 0
  db "Ctrl+E Vietnamese input (Telex, VNI)   Ctrl+T Light / dark", 0
  db 0
tips_excel:
  db "Right click a cell: Cut, Copy, Paste, insert or delete rows and columns", 0
  db "Ctrl+N New   Ctrl+O Open   Ctrl+S Save   Ctrl+Shift+S Save as   Ctrl+P PDF", 0
  db "Ctrl+Z Undo   Ctrl+Y Redo   Ctrl+X Cut   Ctrl+C Copy   Ctrl+V Paste", 0
  db "Ctrl+A Select all   Ctrl+F Find   Ctrl+H Replace (Tab: next field)", 0
  db "Ctrl+B Bold   Ctrl+I Italic   Ctrl+U Underline   Ctrl+D Fill down", 0
  db "Enter or a double click edits a cell   Esc cancels   Tab, Enter: move on", 0
  db "Click a column letter or a row number to select it", 0
  db "Drag the corner of a selection to fill; drag a border to resize", 0
  db "Ctrl+E Vietnamese input (Telex, VNI)   Ctrl+T Light / dark", 0
  db 0
tip_lists: dd tips_word - tip_lists, tips_slides - tip_lists, tips_excel - tip_lists   ; (no absolute addresses in a library)
s_head:    db "Plugins", 0
s_later:   db "A change applies the next time a program starts.", 0
s_on:      db "Enabled", 0
s_off:     db "Disabled", 0
s_turnoff: db "Turn off", 0
s_turnon:  db "Turn on", 0

section .data
align 4
pointer_x:  dd -1                 ; where the mouse is, for hover
pointer_y:  dd -1
last_hit:   dd 0

section .bss
page:       resd 1                ; 1: the plugin page is showing

section .text

; ui_pointer_at() -> eax=x, edx=y of the last ui_pointer
LEAF ui_pointer_at
  mov eax, [pointer_x]
  mov edx, [pointer_y]
  ret

; ui_backstage_open() -> eax=1 while the File tab is showing
PROC ui_backstage_open
  call ui_tab
  cmp eax, 1
  sete al
  movzx eax, al
  EPILOG
ENDPROC ui_backstage_open

; put(rdi=buffer, esi=x, edx=baseline, rcx=cstr, r8d=colour)
PROC bs_text
  mov rbx, rdi
  mov r9d, r8d
  xor r8d, r8d
.length:
  cmp byte [rcx + r8], 0
  je .draw
  inc r8
  jmp .length
.draw:
  mov rdi, rbx
  call cmd_text
  EPILOG
ENDPROC bs_text

%define B_CMDS  LOC
%define B_W     LOC + 8
%define B_H     LOC + 12
%define B_MX    LOC + 16
%define B_MY    LOC + 20
%define B_HIT   LOC + 24
%define B_NAME  LOC + 32

%macro BRECT 5                    ; x, y, w, h, colour
  mov rdi, [B_CMDS]
  mov esi, %1
  mov edx, %2
  mov ecx, %3
  mov r8d, %4
  mov r9d, %5
  call cmd_rect
%endmacro
%macro BTEXT 4                    ; x, baseline, cstr pointer register, token
  mov rcx, %3
  mov esi, %1
  mov edx, %2
  mov rdi, [B_CMDS]
  mov r8d, [g_tokens + %4 * 4]
  call bs_text
%endmacro

; backstage(rdi=command buffer or 0, esi=width, edx=height) -> eax=what is
; under the pointer (pointer_x, pointer_y): a command, HIT_PLUGIN + n or 0
PROC backstage, 48
  mov [B_CMDS], rdi
  mov [B_W], esi
  mov [B_H], edx
  mov eax, [pointer_x]
  mov [B_MX], eax
  mov eax, [pointer_y]
  mov [B_MY], eax
  mov dword [B_HIT], 0
  cmp qword [B_CMDS], 0
  je .entries
  mov eax, [B_H]
  sub eax, TAB_H
  mov r15d, eax
  BRECT 0, TAB_H, [B_W], r15d, [g_tokens + TK_PAPER * 4]
  BRECT 0, TAB_H, PANEL_W, r15d, [g_tokens + TK_RIBBON * 4]
  BRECT PANEL_W, TAB_H, 1, r15d, [g_tokens + TK_BORDER * 4]
  mov rdi, [B_CMDS]
  mov esi, 14
  call cmd_font_size

.entries:
  xor r12d, r12d                  ; entry
.entry:
  imul r13d, r12d, ROW_H
  add r13d, FIRST_Y               ; its top
  xor r14d, r14d                  ; hovered
  mov eax, [B_MX]
  cmp eax, 0
  jl .entry_draw
  cmp eax, PANEL_W
  jge .entry_draw
  mov eax, [B_MY]
  sub eax, r13d
  cmp eax, ROW_H
  jae .entry_draw
  mov r14d, 1
  lea rcx, [entry_cmd]
  movzx eax, byte [rcx + r12]
  mov [B_HIT], eax
.entry_draw:
  cmp qword [B_CMDS], 0
  je .entry_next
  cmp r12d, 5
  jne .not_current
  cmp dword [page], 0
  je .not_current
  mov r14d, 1
.not_current:
  test r14d, r14d
  jz .entry_icon
  BRECT 0, r13d, PANEL_W, ROW_H, [g_tokens + TK_HOVER * 4]
.entry_icon:
  lea rcx, [entry_ico]
  movzx edi, byte [rcx + r12]
  call ui_icon
  lea rcx, [rax + 1]
  mov rdi, [B_CMDS]
  mov esi, 16
  lea edx, [r13 + 9]
  mov r8d, [g_tokens + TK_RIBBON_INK * 4]
  call draw_icon
  lea r15, [s_new]
  cmp r12d, 1
  jb .labelled
  lea r15, [s_open]
  je .labelled
  lea r15, [s_save]
  cmp r12d, 2
  je .labelled
  lea r15, [s_saveas]
  cmp r12d, 3
  je .labelled
  lea r15, [s_export]
  cmp r12d, 4
  je .labelled
  lea r15, [s_plugins]
  cmp r12d, 5
  je .labelled
  call ui_theme
  lea r15, [s_light]
  test eax, eax
  jz .labelled
  lea r15, [s_dark]
.labelled:
  lea ebx, [r13 + 22]
  BTEXT 42, ebx, r15, TK_RIBBON_INK
.entry_next:
  inc r12d
  cmp r12d, ENTRIES
  jb .entry

  cmp dword [page], 0
  jne .plugin_page
  cmp qword [B_CMDS], 0
  je .recent_list
  lea r15, [s_recent]
  BTEXT PAGE_X, TAB_H + 30, r15, TK_INK
.recent_list:
  call recent_count
  mov [B_NAME], eax
  xor r12d, r12d
.recent:
  cmp r12d, [B_NAME]
  jae .recents_done
  imul r13d, r12d, 28
  add r13d, TAB_H + 44            ; this row's top
  xor r14d, r14d
  mov eax, [B_MX]
  sub eax, PAGE_X - 6
  cmp eax, 446
  jae .recent_draw
  mov eax, [B_MY]
  sub eax, r13d
  cmp eax, 26
  jae .recent_draw
  mov r14d, 1
  lea eax, [r12 + HIT_RECENT]
  mov [B_HIT], eax
.recent_draw:
  cmp qword [B_CMDS], 0
  je .recent_next
  test r14d, r14d
  jz .recent_text
  BRECT PAGE_X - 6, r13d, 446, 26, [g_tokens + TK_HOVER * 4]
.recent_text:
  mov edi, r12d
  call recent_get
  mov r15, rax                    ; the name: after the last slash
  mov rcx, rax
.scan:
  mov al, [rcx]
  test al, al
  jz .scanned
  inc rcx
  cmp al, '/'
  je .slash
  cmp al, 0x5C
  jne .scan
.slash:
  mov r15, rcx
  jmp .scan
.scanned:
  lea ebx, [r13 + 18]
  BTEXT PAGE_X, ebx, r15, TK_INK
.recent_next:
  inc r12d
  jmp .recent
.recents_done:
  mov eax, [B_NAME]
  test eax, eax
  jnz .rows_known
  cmp qword [B_CMDS], 0
  je .no_files
  lea r15, [s_nothing]
  BTEXT PAGE_X, TAB_H + 62, r15, TK_MUTED
.no_files:
  mov eax, 1
.rows_known:
  imul r12d, eax, 28
  add r12d, TAB_H + 78            ; where the shortcuts begin
  cmp qword [B_CMDS], 0
  je .done
  lea r15, [s_tips]
  BTEXT PAGE_X, r12d, r15, TK_INK
  add r12d, 38
  call ui_profile
  lea rcx, [tip_lists]
  movsxd rax, dword [rcx + rax * 4]   ; (the list is before the table: a negative offset)
  lea r15, [rcx + rax]
.tip:
  cmp byte [r15], 0
  je .tips_done
  BTEXT PAGE_X, r12d, r15, TK_MUTED
.tip_end:
  inc r15
  cmp byte [r15 - 1], 0
  jne .tip_end
  add r12d, 26
  jmp .tip
.tips_done:
  lea r15, [s_hint]
  mov ebx, [B_H]
  sub ebx, 40
  BTEXT PAGE_X, ebx, r15, TK_MUTED
  jmp .done

.plugin_page:
  cmp qword [B_CMDS], 0
  je .plugins
  lea r15, [s_head]
  BTEXT PAGE_X, TAB_H + 28, r15, TK_INK
  lea r15, [s_later]
  mov ebx, [B_H]
  sub ebx, 40
  BTEXT PAGE_X, ebx, r15, TK_MUTED
.plugins:
  xor r12d, r12d                  ; plugin
.plugin:
  mov edi, r12d
  call addin_name
  test rax, rax
  jz .done
  mov [B_NAME], rax
  imul r13d, r12d, ROW_H
  add r13d, PLUGIN_Y
  xor r14d, r14d
  mov eax, [B_MX]
  sub eax, TOGGLE_X
  cmp eax, TOGGLE_W
  jae .plugin_draw
  mov eax, [B_MY]
  sub eax, r13d
  cmp eax, ROW_H - 8
  jae .plugin_draw
  mov r14d, 1
  lea eax, [r12 + HIT_PLUGIN]
  mov [B_HIT], eax
.plugin_draw:
  cmp qword [B_CMDS], 0
  je .plugin_next
  mov rdi, [B_NAME]
  call addin_disabled
  mov r15d, eax                   ; turned off
  lea ebx, [r13 + 18]
  mov rax, [B_NAME]
  BTEXT PAGE_X, ebx, rax, TK_INK
  lea rax, [s_on]
  lea rcx, [s_off]
  test r15d, r15d
  cmovnz rax, rcx
  BTEXT PAGE_X + 90, ebx, rax, TK_MUTED
  mov eax, [g_tokens + TK_RIBBON * 4]
  test r14d, r14d
  jz .toggle_fill
  mov eax, [g_tokens + TK_HOVER * 4]
.toggle_fill:
  mov [B_NAME], eax               ; the colour, for a moment
  BRECT TOGGLE_X, r13d, TOGGLE_W, ROW_H - 8, [B_NAME]
  lea rax, [s_turnoff]
  lea rcx, [s_turnon]
  test r15d, r15d
  cmovnz rax, rcx
  BTEXT TOGGLE_X + 14, ebx, rax, TK_RIBBON_INK
.plugin_next:
  inc r12d
  jmp .plugin
.done:
  mov eax, [B_HIT]
  EPILOG
ENDPROC backstage

; ui_backstage_draw(rdi=command buffer, esi=width, edx=height)
PROC ui_backstage_draw
  mov rbx, rdi
  mov r12d, esi
  mov r13d, edx
  call ui_backstage_open
  test eax, eax
  jz .done
  mov rdi, rbx
  mov esi, r12d
  mov edx, r13d
  call backstage
.done:
  EPILOG
ENDPROC ui_backstage_draw

; ui_backstage_click(edi=x, esi=y, edx=width, ecx=height) -> eax=-1 when the
; File tab is not showing (or the click is on the tab row), else the command
; to run, 0 for none
PROC ui_backstage_click
  mov [pointer_x], edi
  mov [pointer_y], esi
  mov r12d, edx
  mov r13d, ecx
  cmp esi, TAB_H
  jl .pass
  call ui_backstage_open
  test eax, eax
  jz .pass
  xor edi, edi
  mov esi, r12d
  mov edx, r13d
  call backstage
  cmp eax, CMD_PLUGINS
  jne .not_page
  xor dword [page], 1
  jmp .none
.not_page:
  cmp eax, HIT_RECENT
  jae .recent_file
  cmp eax, HIT_PLUGIN
  jae .toggle
  test eax, eax
  jz .none
  cmp eax, CMD_THEME
  je .run                         ; stay, to see the new colours
  mov r12d, eax
  mov dword [page], 0
  xor edi, edi
  call ui_set_tab
  mov eax, r12d
.run:
  EPILOG
.recent_file:                    ; back to the document, and the program opens the file
  mov r12d, eax
  mov dword [page], 0
  xor edi, edi
  call ui_set_tab
  mov eax, r12d
  EPILOG
.toggle:
  lea edi, [rax - HIT_PLUGIN]
  call addin_name
  test rax, rax
  jz .none
  mov r12, rax
  mov rdi, rax
  call addin_disabled
  xor eax, 1
  mov rdi, r12
  mov esi, eax
  call store_settings
.none:
  xor eax, eax
  EPILOG
.pass:
  mov eax, -1
  EPILOG
ENDPROC ui_backstage_click

; ui_backstage_key(edi=key, esi=modifiers) -> eax=1 if the key is used up:
; Esc goes back, shortcuts go back and still work, the rest does nothing
PROC ui_backstage_key
  mov r12d, edi
  mov r13d, esi
  call ui_backstage_open
  test eax, eax
  jz .done
  cmp r12d, K_ESCAPE
  je .close
  test r13d, MOD_CTRL
  jz .used
  mov dword [page], 0
  xor edi, edi
  call ui_set_tab
  xor eax, eax
  EPILOG
.close:
  mov dword [page], 0
  xor edi, edi
  call ui_set_tab
.used:
  mov eax, 1
.done:
  EPILOG
ENDPROC ui_backstage_key

; ui_pointer(edi=x, esi=y, edx=width, ecx=height) -> eax=1 when what is
; highlighted has changed, so the window needs painting
PROC ui_pointer
  mov [pointer_x], edi
  mov [pointer_y], esi
  mov r12d, edx
  mov r13d, ecx
  xor edi, edi
  mov esi, r12d
  mov edx, [pointer_x]
  mov ecx, [pointer_y]
  call ui_ribbon
  mov ebx, eax
  mov eax, r13d                   ; moving along the status bar
  sub eax, 24
  cmp [pointer_y], eax
  jl .not_status
  mov eax, [pointer_x]
  shr eax, 3
  lea ebx, [rax + 0x10000]
.not_status:
  call ui_backstage_open
  test eax, eax
  jz .compare
  xor edi, edi
  mov esi, r12d
  mov edx, r13d
  call backstage
  or ebx, eax
.compare:
  xor eax, eax
  cmp ebx, [last_hit]
  je .done
  mov [last_hit], ebx
  mov eax, 1
.done:
  EPILOG
ENDPROC ui_pointer

EXPORT of_ui_backstage_draw, ui_backstage_draw
EXPORT of_ui_backstage_click, ui_backstage_click
EXPORT of_ui_pointer, ui_pointer
