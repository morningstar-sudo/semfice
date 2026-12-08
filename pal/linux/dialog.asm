; Linux has no chooser we can call without libraries: ui/dialog.asm is used.
%include "inc/abi.inc"
section .text

; pal_file_dialog(...) -> eax=-1: not available
LEAF pal_file_dialog
  mov eax, -1
  ret
