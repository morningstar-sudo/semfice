; Charts of a sheet: CHART_SIZE bytes each (see inc/sheet.inc), kept in the sheet.
%include "inc/abi.inc"
%include "inc/sheet.inc"
extern heap_alloc

section .text

; sheet_chart_add(rdi=sheet, rsi=a record) -> eax=its number, or -1 if there are too many
PROC sheet_chart_add
  mov rbx, rdi
  mov r12, rsi
  cmp qword [rbx + SH_CHARTS], 0
  jne .have
  mov edi, MAX_CHARTS * CHART_SIZE
  call heap_alloc
  test rax, rax
  jz .no
  mov [rbx + SH_CHARTS], rax
  mov dword [rbx + SH_NCHARTS], 0
.have:
  mov eax, [rbx + SH_NCHARTS]
  cmp eax, MAX_CHARTS
  jae .no
  imul rdi, rax, CHART_SIZE
  add rdi, [rbx + SH_CHARTS]
  mov rsi, r12
  mov ecx, CHART_SIZE
  rep movsb
  mov eax, [rbx + SH_NCHARTS]
  inc dword [rbx + SH_NCHARTS]
  mov dword [rbx + SH_DIRTY], 1
  EPILOG
.no:
  mov eax, -1
  EPILOG
ENDPROC sheet_chart_add

; sheet_chart_remove(rdi=sheet, esi=number)
PROC sheet_chart_remove
  mov ecx, [rdi + SH_NCHARTS]
  cmp esi, ecx
  jae .done
  dec ecx
  mov [rdi + SH_NCHARTS], ecx
  sub ecx, esi                    ; the ones after it move up
  imul ecx, ecx, CHART_SIZE
  imul rax, rsi, CHART_SIZE
  mov rdx, [rdi + SH_CHARTS]
  add rdx, rax
  mov r8, rdi
  mov rdi, rdx
  lea rsi, [rdx + CHART_SIZE]
  rep movsb
  mov dword [r8 + SH_DIRTY], 1
.done:
  EPILOG
ENDPROC sheet_chart_remove

EXPORT of_sheet_chart_add, sheet_chart_add
EXPORT of_sheet_chart_remove, sheet_chart_remove
