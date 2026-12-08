; Colour tokens. Drawing code reads g_tokens, so switching theme needs no
; change elsewhere.
%include "inc/abi.inc"
%include "inc/ui.inc"

section .rodata
align 4
;        paper       ink         accent      selection   ribbon      ribbon ink
light: dd 0xFFFFFFFF, 0xFF1E1E1E, 0xFF2B579A, 0xFFB4D5FE, 0xFFF3F2F1, 0xFF201F1E
;        hover       border      status      status ink  muted       tab strip
       dd 0xFFDCE6F5, 0xFFD2D0CE, 0xFF2B579A, 0xFFFFFFFF, 0xFF707070, 0xFF2B579A
dark:  dd 0xFF1E1E1E, 0xFFE4E4E4, 0xFF6CA0E8, 0xFF264F78, 0xFF2B2B2B, 0xFFE4E4E4
       dd 0xFF3F4A5C, 0xFF454545, 0xFF1F3A5F, 0xFFF0F0F0, 0xFF9A9A9A, 0xFF1F3A5F

section .rodata
align 4
global g_palette
%ifndef WIN64
global g_palette:data hidden
%endif
; text colours; index 0 means the theme's ink
g_palette: dd 0xFF000000, 0xFFC00000, 0xFFE36C09, 0xFF00803C
           dd 0xFF1F6FC4, 0xFF7030A0, 0xFF7F7F7F, 0xFFB58900
global g_fills
%ifndef WIN64
global g_fills:data hidden
%endif
; cell backgrounds; 0 means none
g_fills:   dd 0xFFFFFFFF, 0xFFFFC7CE, 0xFFFCE4D6, 0xFFE2EFDA
           dd 0xFFDDEBF7, 0xFFE4D2F0, 0xFFE7E6E6, 0xFFFFF2CC

section .data
align 4
global g_tokens
%ifndef WIN64
global g_tokens:data hidden
%endif
g_tokens:
  dd 0xFFFFFFFF, 0xFF1E1E1E, 0xFF2B579A, 0xFFB4D5FE, 0xFFF3F2F1, 0xFF201F1E
  dd 0xFFDCE6F5, 0xFFD2D0CE, 0xFF2B579A, 0xFFFFFFFF, 0xFF707070, 0xFF2B579A
theme: dd 0

section .text

; ui_set_theme(edi=0 light, 1 dark)
LEAF ui_set_theme
  and edi, 1
  mov [theme], edi
  lea rsi, [light]
  test edi, edi
  jz .copy
  lea rsi, [dark]
.copy:
  lea rdi, [g_tokens]
  mov ecx, TK_COUNT
  rep movsd
  ret

; ui_theme() -> eax=current theme
LEAF ui_theme
  mov eax, [theme]
  ret

; ui_token(edi=index) -> eax=colour
LEAF ui_token
  xor eax, eax
  cmp edi, TK_COUNT
  jae .done
  lea rax, [g_tokens]
  mov eax, [rax + rdi * 4]
.done:
  ret

EXPORT of_ui_set_theme, ui_set_theme
EXPORT of_ui_token, ui_token
