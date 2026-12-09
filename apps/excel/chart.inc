; Charts of the sheet: a column or a line chart of a range, hanging from a cell.
; The first column of the range is the labels (when there are two or more), the
; others are series; a first row of text names the series.

%define CHART_MAX_CAT 40
%define CHART_MAX_SER 6
%define CHART_LEFT    48               ; room for the numbers beside the axis
%define CHART_TOP     14
%define CHART_RIGHT   14
%define CHART_FOOT    26               ; room for the labels under the bars
%define CHART_LEGEND  18

section .rodata
chart_colours: dd 4, 2, 3, 1, 5, 7                  ; palette numbers of the series
chart_four:    dq 4.0
chart_ten:     dq 10.0
chart_tenth:   dq 0.1
chart_one:     dq 1.0
chart_half:    dq 0.5
chart_huge:    dq 1.0e300

section .bss
alignb 8
chart_sel:     resd 1                  ; the chosen chart + 1, 0 for none
chart_drag:    resd 1
chart_dx:      resd 1                  ; where in the chart it was grabbed
chart_dy:      resd 1
chart_nser:    resd 1
chart_ncat:    resd 1
chart_catcol:  resd 1                  ; the column of the labels, -1 for none
chart_first:   resd 1                  ; the first row of data
chart_hdr:     resd 1                  ; 1 if the row above it names the series
alignb 8
chart_top:     resq 1                  ; the scale: highest line, lowest, step
chart_bot:     resq 1
chart_step:    resq 1
chart_vals:    resq CHART_MAX_CAT * CHART_MAX_SER
chart_label:   resb 64
chart_tmp:     resq 2

section .text

; chart_rect(edi=number) -> eax=x, edx=y, ecx=width, r8d=height on the screen
PROC chart_rect
  mov rbx, [sheet]
  imul rax, rdi, CHART_SIZE
  add rax, [rbx + SH_CHARTS]
  mov r13, rax
  mov edi, [r13 + CH_COL]
  call column_x
  mov r14d, eax
  mov edi, [r13 + CH_ROW]
  call row_y
  mov r15d, eax
  mov eax, [r13 + CH_W]
  ZOOMED
  mov ebx, eax
  mov eax, [r13 + CH_H]
  ZOOMED
  mov r8d, eax
  mov eax, r14d
  mov edx, r15d
  mov ecx, ebx
  EPILOG
ENDPROC chart_rect

; chart_at(edi=x, esi=y) -> eax=the chart under the pointer + 1, 0 if none (the last
; one drawn wins)
PROC chart_at
  mov r12d, edi
  mov r13d, esi
  mov rax, [sheet]
  mov r14d, [rax + SH_NCHARTS]
  test r14d, r14d
  jz .none
.next:
  dec r14d
  mov edi, r14d
  call chart_rect
  mov r9d, r12d
  sub r9d, eax
  js .skip
  cmp r9d, ecx
  jge .skip
  mov r9d, r13d
  sub r9d, edx
  js .skip
  cmp r9d, r8d
  jge .skip
  lea eax, [r14 + 1]
  EPILOG
.skip:
  test r14d, r14d
  jnz .next
.none:
  xor eax, eax
  EPILOG
ENDPROC chart_at

; chart_value(esi=row, edx=column) -> xmm0=its number, or 0; eax=1 if it is a number
PROC chart_value, 32
  mov rdi, [sheet]
  lea rcx, [LOC]
  call sheet_value
  xor eax, eax
  cmp dword [LOC], T_NUMBER
  jne .zero
  mov eax, 1
  EPILOG
.zero:
  xorpd xmm0, xmm0
  EPILOG
ENDPROC chart_value

; chart_gather(rdi=chart) -> eax=1 if there is something to draw. Reads the values,
; and works out the scale: lines at round numbers, zero always inside.
PROC chart_gather, 32
  mov r12, rdi
  mov r13d, [r12 + CH_C2]
  sub r13d, [r12 + CH_C1]
  inc r13d                        ; columns
  mov dword [chart_catcol], -1
  mov ebx, [r12 + CH_C1]          ; the first series column
  mov r14d, r13d                  ; series
  cmp r13d, 2
  jb .columns_known
  mov eax, [r12 + CH_C1]
  mov [chart_catcol], eax
  inc ebx
  dec r14d
.columns_known:
  cmp r14d, CHART_MAX_SER
  jbe .series_ok
  mov r14d, CHART_MAX_SER
.series_ok:
  mov [chart_nser], r14d
  mov esi, [r12 + CH_R1]          ; a row of text above the numbers names the series
  mov edx, ebx
  call chart_value
  xor ecx, ecx
  test eax, eax
  jnz .has_hdr
  mov rdi, [sheet]                ; (an empty cell is not a name)
  mov esi, [r12 + CH_R1]
  mov edx, ebx
  lea rcx, [chart_label]
  mov r8d, 8
  call sheet_display
  xor ecx, ecx
  test rax, rax
  setnz cl
.has_hdr:
  mov [chart_hdr], ecx
  mov eax, [r12 + CH_R1]
  add eax, ecx
  mov [chart_first], eax
  mov r15d, [r12 + CH_R2]
  sub r15d, eax
  jb .nothing
  inc r15d                        ; categories
  cmp r15d, CHART_MAX_CAT
  jbe .cat_ok
  mov r15d, CHART_MAX_CAT
.cat_ok:
  mov [chart_ncat], r15d
  test r15d, r15d
  jz .nothing
  test r14d, r14d
  jz .nothing
  pxor xmm6, xmm6                 ; lowest, highest: zero is always there
  pxor xmm7, xmm7
  xor r8d, r8d                    ; series
.series:
  cmp r8d, r14d
  jae .scale
  xor r9d, r9d
.category:
  cmp r9d, r15d
  jae .next_series
  mov [LOC + 8], r8d
  mov [LOC + 12], r9d
  mov esi, [chart_first]
  add esi, r9d
  lea edx, [rbx + r8]
  movsd [LOC + 16], xmm6
  movsd [LOC + 24], xmm7
  call chart_value
  movsd xmm6, [LOC + 16]
  movsd xmm7, [LOC + 24]
  movq rax, xmm0                  ; not a number, or too large to draw: nothing
  btr rax, 63
  movq xmm1, rax
  ucomisd xmm1, xmm1
  jp .nothing_here
  ucomisd xmm1, [chart_huge]
  jbe .finite
.nothing_here:
  xorpd xmm0, xmm0
.finite:
  mov r8d, [LOC + 8]
  mov r9d, [LOC + 12]
  imul eax, r8d, CHART_MAX_CAT
  add eax, r9d
  lea rcx, [chart_vals]
  movsd [rcx + rax * 8], xmm0
  minsd xmm6, xmm0
  maxsd xmm7, xmm0
  inc r9d
  jmp .category
.next_series:
  inc r8d
  jmp .series
.scale:
  movapd xmm0, xmm7
  subsd xmm0, xmm6
  xorpd xmm1, xmm1
  ucomisd xmm0, xmm1
  ja .have_range
  movsd xmm7, [chart_one]         ; all zero: a unit
  movapd xmm0, xmm7
.have_range:
  divsd xmm0, [chart_four]        ; about four lines
  movsd xmm2, [chart_one]         ; the power of ten it is in
  mov ecx, 700                    ; (the numbers are finite, but never loop for long)
.big:
  ucomisd xmm0, [chart_ten]
  jb .small
  dec ecx
  jz .normal
  mulsd xmm2, [chart_ten]
  divsd xmm0, [chart_ten]
  jmp .big
.small:
  ucomisd xmm0, [chart_one]
  jae .normal
  dec ecx
  jz .normal
  mulsd xmm0, [chart_ten]
  mulsd xmm2, [chart_tenth]
  jmp .small
.normal:
  movsd xmm3, [chart_one]         ; the step: 1, 2, 5 or 10 of it
  ucomisd xmm0, xmm3
  jbe .stepped
  mov rax, 0x4000000000000000     ; 2.0
  movq xmm3, rax
  ucomisd xmm0, xmm3
  jbe .stepped
  mov rax, 0x4014000000000000     ; 5.0
  movq xmm3, rax
  ucomisd xmm0, xmm3
  jbe .stepped
  movsd xmm3, [chart_ten]
.stepped:
  mulsd xmm3, xmm2
  movsd [chart_step], xmm3
  movapd xmm0, xmm7               ; the top: the next line over the highest
  divsd xmm0, xmm3
  cvttsd2si rax, xmm0
  cvtsi2sd xmm1, rax
  ucomisd xmm0, xmm1
  jbe .top_done
  inc rax
.top_done:
  cvtsi2sd xmm0, rax
  mulsd xmm0, xmm3
  movsd [chart_top], xmm0
  movapd xmm0, xmm6               ; and the line under the lowest
  divsd xmm0, xmm3
  cvttsd2si rax, xmm0
  cvtsi2sd xmm1, rax
  ucomisd xmm0, xmm1
  jae .bottom_done
  dec rax
.bottom_done:
  cvtsi2sd xmm0, rax
  mulsd xmm0, xmm3
  movsd [chart_bot], xmm0
  mov eax, 1
  EPILOG
.nothing:
  xor eax, eax
  EPILOG
ENDPROC chart_gather

; chart_y(xmm0=value, esi=top of the plot, edx=its height) -> eax=pixel row
LEAF chart_y
  movsd xmm1, [chart_bot]
  subsd xmm0, xmm1
  movsd xmm2, [chart_top]
  subsd xmm2, xmm1
  divsd xmm0, xmm2
  cvtsi2sd xmm3, edx
  mulsd xmm0, xmm3
  cvttsd2si eax, xmm0
  sub edx, eax
  lea eax, [rsi + rdx]
  ret

; draw_chart(rdi=chart, esi=x, edx=y, ecx=width, r8d=height, r9d=1 when chosen)
PROC draw_chart, 160
  %define C_X     LOC
  %define C_Y     LOC + 4
  %define C_W     LOC + 8
  %define C_H     LOC + 12
  %define C_PX    LOC + 16
  %define C_PY    LOC + 20
  %define C_PW    LOC + 24
  %define C_PH    LOC + 28
  %define C_REC   LOC + 32
  %define C_GW    LOC + 40
  %define C_K     LOC + 44
  %define C_S     LOC + 48
  %define C_Z     LOC + 52           ; pixel row of zero
  %define C_PREV  LOC + 56           ; a line chart: where the last point was
  %define C_PREVY LOC + 60
  %define C_LINE  LOC + 64           ; x0 y0 x1 y1
  %define C_NUM   LOC + 80
  %define C_LI    LOC + 96            ; the line being drawn, and how many there are
  %define C_LN    LOC + 100
  mov [C_REC], rdi
  mov [C_X], esi
  mov [C_Y], edx
  mov [C_W], ecx
  mov [C_H], r8d
  mov r15d, r9d
  RECT [C_X], [C_Y], [C_W], [C_H], 0xFFFFFFFF
  mov rdi, [C_REC]
  call chart_gather
  mov r14d, [g_tokens + TK_BORDER * 4]
  test eax, eax
  jz .frame
  mov eax, [C_X]
  add eax, CHART_LEFT
  mov [C_PX], eax
  mov eax, [C_Y]
  add eax, CHART_TOP
  mov [C_PY], eax
  mov eax, [C_W]
  sub eax, CHART_LEFT + CHART_RIGHT
  mov [C_PW], eax
  mov eax, [C_H]
  sub eax, CHART_TOP + CHART_FOOT
  cmp dword [chart_nser], 1
  jbe .no_legend
  sub eax, CHART_LEGEND
.no_legend:
  mov [C_PH], eax
  cmp dword [C_PW], 20
  jl .frame
  cmp dword [C_PH], 20
  jl .frame
  mov rdi, [cmds]
  mov esi, 12
  call cmd_font_size
  ; the lines and their numbers
  movsd xmm0, [chart_top]
  subsd xmm0, [chart_bot]
  divsd xmm0, [chart_step]
  addsd xmm0, [chart_half]
  cvttsd2si eax, xmm0
  cmp eax, 12
  jbe .few_lines
  mov eax, 12
.few_lines:
  mov [C_LN], eax
  mov dword [C_LI], 0
.line:
  mov eax, [C_LI]
  cmp eax, [C_LN]
  ja .lines_done
  cvtsi2sd xmm0, eax
  mulsd xmm0, [chart_step]
  addsd xmm0, [chart_bot]
  movsd [C_NUM + 8], xmm0
  mov esi, [C_PY]
  mov edx, [C_PH]
  call chart_y
  mov ebx, eax
  RECT [C_PX], ebx, [C_PW], 1, 0xFFD8D8D8
  lea rdi, [C_NUM + 8]
  lea rsi, [chart_label]
  call number_format
  mov r12, rax
  lea rdi, [chart_label]
  mov rsi, r12
  mov edx, 12
  call text_measure
  mov edx, [C_PX]
  sub edx, eax
  sub edx, 6
  lea ecx, [rbx + 4]
  lea rdi, [chart_label]
  mov rsi, r12
  mov r8d, [g_tokens + TK_MUTED * 4]
  call draw_str
  inc dword [C_LI]
  jmp .line
.lines_done:
  pxor xmm0, xmm0                 ; the line of zero
  mov esi, [C_PY]
  mov edx, [C_PH]
  call chart_y
  mov [C_Z], eax
  RECT [C_PX], eax, [C_PW], 1, [g_tokens + TK_INK * 4]
  ; the width of what each label owns
  mov eax, [C_PW]
  xor edx, edx
  div dword [chart_ncat]
  mov [C_GW], eax
  mov dword [C_S], 0
.series:
  mov eax, [C_S]
  cmp eax, [chart_nser]
  jae .labels
  lea rcx, [chart_colours]
  mov eax, [rcx + rax * 4]
  lea rcx, [g_palette]
  mov r13d, [rcx + rax * 4]       ; this series' colour
  mov dword [C_PREV], 0
  mov dword [C_K], 0
.point:
  mov eax, [C_K]
  cmp eax, [chart_ncat]
  jae .next_series
  imul ecx, [C_S], CHART_MAX_CAT
  add ecx, eax
  lea rdx, [chart_vals]
  movsd xmm0, [rdx + rcx * 8]
  movsd [C_NUM], xmm0
  mov rax, [C_REC]
  cmp dword [rax + CH_TYPE], CHART_LINE
  je .a_line
  ; a column: from zero to the value
  mov eax, [C_GW]                 ; the bar: 70% of the label's room shared by the series
  imul eax, eax, 7
  xor edx, edx
  mov ecx, 10
  div ecx
  xor edx, edx
  div dword [chart_nser]
  cmp eax, 2
  jae .bar_wide
  mov eax, 2
.bar_wide:
  mov r12d, eax                   ; its width
  mov eax, [chart_nser]
  imul eax, r12d
  mov ecx, [C_GW]
  sub ecx, eax
  sar ecx, 1                      ; room at the left of the group
  mov eax, [C_K]
  imul eax, [C_GW]
  add eax, [C_PX]
  add eax, ecx
  mov ebx, [C_S]
  imul ebx, r12d
  add ebx, eax                    ; the bar's left edge
  movsd xmm0, [C_NUM]
  mov esi, [C_PY]
  mov edx, [C_PH]
  call chart_y
  mov ecx, eax                    ; the value's row
  mov eax, [C_Z]
  cmp ecx, eax
  jle .bar_up
  xchg eax, ecx                   ; a negative value hangs under zero
.bar_up:
  sub eax, ecx
  cmp eax, 1
  jge .bar_tall
  mov eax, 1
.bar_tall:
  RECT ebx, ecx, r12d, eax, r13d
  jmp .next_point
.a_line:
  mov eax, [C_GW]
  shr eax, 1
  mov ebx, eax
  mov eax, [C_K]
  imul eax, [C_GW]
  add ebx, eax
  add ebx, [C_PX]                 ; x of the point
  movsd xmm0, [C_NUM]
  mov esi, [C_PY]
  mov edx, [C_PH]
  call chart_y
  mov r12d, eax                   ; y of the point
  cmp dword [C_K], 0
  je .marker
  mov eax, [C_PREV]
  mov [C_LINE], eax
  mov eax, [C_PREVY]
  mov [C_LINE + 4], eax
  mov [C_LINE + 8], ebx
  mov [C_LINE + 12], r12d
  mov rdi, [cmds]
  lea rsi, [C_LINE]
  mov edx, r13d
  mov ecx, 2
  call cmd_line
.marker:
  lea esi, [rbx - 2]
  lea edx, [r12 - 2]
  RECT esi, edx, 5, 5, r13d
  mov [C_PREV], ebx
  mov [C_PREVY], r12d
.next_point:
  inc dword [C_K]
  jmp .point
.next_series:
  inc dword [C_S]
  jmp .series
.labels:
  mov dword [C_K], 0
.label:
  mov eax, [C_K]
  cmp eax, [chart_ncat]
  jae .legend
  mov ebx, [C_K]
  imul ebx, [C_GW]
  add ebx, [C_PX]                 ; the label's room starts here
  cmp dword [chart_catcol], -1
  je .number_label
  mov rdi, [sheet]
  mov esi, [chart_first]
  add esi, [C_K]
  mov edx, [chart_catcol]
  lea rcx, [chart_label]
  mov r8d, 40
  call sheet_display
  mov r12, rax
  jmp .have_label
.number_label:
  lea rdi, [chart_label]
  mov esi, [C_K]
  inc esi
  call fmt_dec
  lea rdx, [chart_label]
  sub rax, rdx
  mov r12, rax
.have_label:
  mov rdi, [cmds]
  mov esi, ebx
  mov edx, [C_PY]
  add edx, [C_PH]
  mov ecx, [C_GW]
  mov r8d, 22
  call cmd_clip_push
  lea rdi, [chart_label]
  mov rsi, r12
  mov edx, 12
  call text_measure
  mov edx, [C_GW]
  sub edx, eax
  sar edx, 1
  jns .centred
  xor edx, edx
.centred:
  add edx, ebx
  mov ecx, [C_PY]
  add ecx, [C_PH]
  add ecx, 15
  lea rdi, [chart_label]
  mov rsi, r12
  mov r8d, [g_tokens + TK_INK * 4]
  call draw_str
  mov rdi, [cmds]
  call cmd_clip_pop
  inc dword [C_K]
  jmp .label
.legend:
  cmp dword [chart_nser], 1
  jbe .restore
  mov ebx, [C_PX]
  mov dword [C_S], 0
.entry:
  mov eax, [C_S]
  cmp eax, [chart_nser]
  jae .restore
  lea rcx, [chart_colours]
  mov eax, [rcx + rax * 4]
  lea rcx, [g_palette]
  mov r13d, [rcx + rax * 4]
  mov eax, [C_Y]
  add eax, [C_H]
  sub eax, 14
  mov r12d, eax
  RECT ebx, r12d, 9, 9, r13d
  mov rdi, [sheet]
  mov rax, [C_REC]
  mov esi, [rax + CH_R1]
  mov edx, [chart_catcol]
  cmp edx, -1
  je .first_series
  mov edx, [rax + CH_C1]
  inc edx
  jmp .name_col
.first_series:
  mov edx, [rax + CH_C1]
.name_col:
  add edx, [C_S]
  lea rcx, [chart_label]
  mov r8d, 20
  cmp dword [chart_hdr], 0
  jne .named
  lea rdi, [chart_label]          ; no names: "1", "2", ...
  mov esi, [C_S]
  inc esi
  call fmt_dec
  lea rdx, [chart_label]
  sub rax, rdx
  jmp .have_name
.named:
  call sheet_display
.have_name:
  mov r13, rax
  lea edx, [rbx + 14]
  lea ecx, [r12 + 9]
  lea rdi, [chart_label]
  mov rsi, r13
  mov r8d, [g_tokens + TK_INK * 4]
  call draw_str
  lea rdi, [chart_label]
  mov rsi, r13
  mov edx, 12
  call text_measure
  lea ebx, [rbx + rax + 30]
  inc dword [C_S]
  jmp .entry
.restore:
  mov rdi, [cmds]
  mov esi, FONT
  call cmd_font_size
.frame:
  test r15d, r15d
  jz .plain_frame
  mov r14d, [g_tokens + TK_ACCENT * 4]
.plain_frame:
  mov eax, [C_X]
  mov ebx, [C_Y]
  mov ecx, [C_W]
  mov edx, [C_H]
  RECT eax, ebx, ecx, 1, r14d
  lea esi, [rbx + rdx - 1]
  mov eax, [C_X]
  RECT eax, esi, ecx, 1, r14d
  mov eax, [C_X]
  RECT eax, ebx, 1, edx, r14d
  mov eax, [C_X]
  lea eax, [rax + rcx - 1]
  RECT eax, ebx, 1, edx, r14d
  EPILOG
ENDPROC draw_chart

; draw_charts(): every chart of the sheet, over the cells, under the headers
PROC draw_charts
  mov rax, [sheet]
  mov r12d, [rax + SH_NCHARTS]
  test r12d, r12d
  jz .done
  mov rdi, [cmds]
  mov esi, HEAD_W
  mov edx, GRID_Y
  mov ecx, [view_w]
  sub ecx, HEAD_W
  mov r8d, [view_h]
  sub r8d, GRID_Y + STATUS_H
  call cmd_clip_push
  xor r13d, r13d
.chart:
  cmp r13d, r12d
  jae .out
  mov edi, r13d
  call chart_rect
  mov r14d, eax
  mov r15d, edx
  mov ebx, ecx
  mov r9d, r8d
  cmp eax, [view_w]
  jge .next
  mov rax, [sheet]
  imul rdi, r13, CHART_SIZE
  add rdi, [rax + SH_CHARTS]
  mov esi, r14d
  mov edx, r15d
  mov ecx, ebx
  mov r8d, r9d
  xor r9d, r9d
  lea eax, [r13 + 1]
  cmp eax, [chart_sel]
  jne .draw
  mov r9d, 1
.draw:
  call draw_chart
.next:
  inc r13d
  jmp .chart
.out:
  mov rdi, [cmds]
  call cmd_clip_pop
.done:
  EPILOG
ENDPROC draw_charts

; insert_chart(edi=CHART_COLUMN or CHART_LINE): of the selected cells
PROC insert_chart, 64
  mov r12d, edi
  call commit
  lea rdi, [LOC + 48]
  call selection
  mov eax, [LOC + 56]
  cmp eax, [LOC + 48]
  jne .have
  mov eax, [LOC + 60]
  cmp eax, [LOC + 52]
  jne .have
  lea rax, [s_chart_select]
  mov [message], rax
  EPILOG
.have:
  mov [LOC + CH_TYPE], r12d
  mov eax, [LOC + 48]
  mov [LOC + CH_R1], eax
  mov eax, [LOC + 52]
  mov [LOC + CH_C1], eax
  mov eax, [LOC + 56]
  mov [LOC + CH_R2], eax
  mov eax, [LOC + 60]
  mov [LOC + CH_C2], eax
  mov eax, [LOC + 48]             ; beside the data, at its top
  mov [LOC + CH_ROW], eax
  mov eax, [LOC + 60]
  add eax, 2
  mov [LOC + CH_COL], eax
  mov dword [LOC + CH_W], 380
  mov dword [LOC + CH_H], 230
  mov rdi, [sheet]
  lea rsi, [LOC]
  call sheet_chart_add
  cmp eax, -1
  jne .added
  lea rax, [s_chart_many]
  mov [message], rax
  EPILOG
.added:
  inc eax
  mov [chart_sel], eax
  mov qword [message], 0
  EPILOG
ENDPROC insert_chart

; chart_press(edi=x, esi=y) -> eax=1 if a chart took the click (chosen, ready to be dragged)
PROC chart_press
  mov r12d, edi
  mov r13d, esi
  cmp esi, GRID_Y
  jl .no
  cmp edi, HEAD_W
  jl .no
  call chart_at
  test eax, eax
  jz .no
  mov [chart_sel], eax
  lea edi, [rax - 1]
  call chart_rect
  mov r8d, r12d
  sub r8d, eax
  mov [chart_dx], r8d
  mov r8d, r13d
  sub r8d, edx
  mov [chart_dy], r8d
  mov dword [chart_drag], 1
  mov eax, 1
  EPILOG
.no:
  mov dword [chart_sel], 0
  xor eax, eax
  EPILOG
ENDPROC chart_press

; chart_move(edi=x, esi=y): the chosen chart hangs from the cell under its corner
PROC chart_move
  sub edi, [chart_dx]
  sub esi, [chart_dy]
  cmp edi, HEAD_W
  jge .x
  mov edi, HEAD_W
.x:
  cmp esi, GRID_Y
  jge .y
  mov esi, GRID_Y
.y:
  add edi, 2
  add esi, 2
  call cell_at                    ; eax=row, edx=column
  mov rcx, [sheet]
  mov r8d, [chart_sel]
  dec r8d
  imul r8d, r8d, CHART_SIZE
  add r8, [rcx + SH_CHARTS]
  mov [r8 + CH_ROW], eax
  mov [r8 + CH_COL], edx
  mov dword [rcx + SH_DIRTY], 1
  mov dword [dirty], 1
  EPILOG
ENDPROC chart_move

; chart_delete(): the chosen chart goes
PROC chart_delete
  mov esi, [chart_sel]
  test esi, esi
  jz .done
  dec esi
  mov rdi, [sheet]
  call sheet_chart_remove
  mov dword [chart_sel], 0
  mov dword [dirty], 1
.done:
  EPILOG
ENDPROC chart_delete

; page_charts(edi=first column, esi=end column, edx=first row, ecx=end row): the charts
; that hang from a cell of this page, at their place on it
PROC page_charts, 48
  %define Q_C0 LOC
  %define Q_C1 LOC + 4
  %define Q_R0 LOC + 8
  %define Q_R1 LOC + 12
  %define Q_X  LOC + 16
  %define Q_Y  LOC + 20
  mov [Q_C0], edi
  mov [Q_C1], esi
  mov [Q_R0], edx
  mov [Q_R1], ecx
  mov rax, [sheet]
  mov r12d, [rax + SH_NCHARTS]
  xor r13d, r13d
.chart:
  cmp r13d, r12d
  jae .done
  mov rax, [sheet]
  imul r14, r13, CHART_SIZE
  add r14, [rax + SH_CHARTS]
  inc r13d
  mov eax, [r14 + CH_ROW]
  cmp eax, [Q_R0]
  jb .chart
  cmp eax, [Q_R1]
  jae .chart
  mov eax, [r14 + CH_COL]
  cmp eax, [Q_C0]
  jb .chart
  cmp eax, [Q_C1]
  jae .chart
  mov r15d, [Q_C0]                ; where its cell is on the page
  mov dword [Q_X], MARGIN
.across:
  cmp r15d, [r14 + CH_COL]
  jae .down
  mov edi, r15d
  call width_of
  add [Q_X], eax
  inc r15d
  jmp .across
.down:
  mov r15d, [Q_R0]
  mov dword [Q_Y], MARGIN
.rows:
  cmp r15d, [r14 + CH_ROW]
  jae .place
  mov edi, r15d
  call height_of
  add [Q_Y], eax
  inc r15d
  jmp .rows
.place:
  mov rdi, [cmds]
  mov esi, MARGIN
  mov edx, MARGIN
  mov ecx, PAGE_W - 2 * MARGIN
  mov r8d, PAGE_H - 2 * MARGIN
  call cmd_clip_push
  mov eax, [r14 + CH_W]
  ZOOMED
  mov ebx, eax
  mov eax, [r14 + CH_H]
  ZOOMED
  mov r8d, eax
  mov rdi, r14
  mov esi, [Q_X]
  mov edx, [Q_Y]
  mov ecx, ebx
  xor r9d, r9d
  call draw_chart
  mov rdi, [cmds]
  call cmd_clip_pop
  jmp .chart
.done:
  EPILOG
ENDPROC page_charts

; chart_bounds(rdi={last row, last column}): reach the anchors of the charts too
PROC chart_bounds
  mov rax, [sheet]
  mov ecx, [rax + SH_NCHARTS]
  mov rdx, [rax + SH_CHARTS]
.next:
  test ecx, ecx
  jz .done
  dec ecx
  mov eax, [rdx + CH_ROW]
  cmp eax, [rdi]
  jle .row_ok                    ; (the last row is -1 on an empty sheet)
  mov [rdi], eax
.row_ok:
  mov eax, [rdx + CH_COL]
  cmp eax, [rdi + 4]
  jle .col_ok
  mov [rdi + 4], eax
.col_ok:
  add rdx, CHART_SIZE
  jmp .next
.done:
  EPILOG
ENDPROC chart_bounds
