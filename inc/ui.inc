%ifndef UI_INC
%define UI_INC
%define RIBBON_H     80
%define TAB_H        26

; commands returned by ui_ribbon
%define CMD_SAVE     1
%define CMD_EXPORT   2
%define CMD_UNDO     3
%define CMD_REDO     4
%define CMD_CUT      5
%define CMD_COPY     6
%define CMD_PASTE    7
%define CMD_FIND     8
%define CMD_REPLACE  9
%define CMD_THEME    10
%define CMD_IME      11
%define CMD_BOLD     12
%define CMD_ITALIC   13
%define CMD_UNDERLINE 14
%define CMD_GROW     15
%define CMD_SHRINK   16
%define CMD_NEW      17
%define CMD_OPEN     18
%define CMD_SAVEAS   19
%define CMD_LEFT     20
%define CMD_CENTER   21
%define CMD_RIGHT    22
%define CMD_JUSTIFY  23
%define CMD_BULLETS  24
%define CMD_NUMBERS  25
%define CMD_SPACING  26
%define CMD_ZOOMIN   27
%define CMD_ZOOMOUT  28
%define CMD_INDENT   29
%define CMD_OUTDENT  30
%define CMD_PAGES    31
%define CMD_COLOR    32            ; 32..39: text colour 0..7
; slides
%define CMD_SLIDE_NEW  40
%define CMD_SLIDE_DEL  41
%define CMD_SLIDE_UP   42
%define CMD_SLIDE_DOWN 43
%define CMD_ADD_TEXT   44
%define CMD_ADD_RECT   45
%define CMD_ADD_ELLIPSE 46
%define CMD_FRONT      47
%define CMD_BACKWARD   48
%define CMD_PRESENT    49
; spreadsheet
%define CMD_SUM        50
%define CMD_FILL       51
%define CMD_ADD_LINE   52
%define CMD_ADD_ARROW  53
%define CMD_ADD_PICTURE 54
%define CMD_ROW_INSERT 55
%define CMD_ROW_DELETE 56
%define CMD_COL_INSERT 57
%define CMD_COL_DELETE 58
%define CMD_SERIF      63          ; Word: serif or sans
%define CMD_FMT        59          ; 59..62: general, 0.00, #,##0, 0%
%define CMD_CELLFILL   64          ; 64..71: background 0..7
%define CMD_PAPER      72
%define CMD_MARGINS    73
%define CMD_FONT       74          ; the list of installed families
%define CMD_ADDINS     75          ; the commands of the add-ins
%define CMD_PLUGINS    76          ; the File tab's plugin page
%define CMD_MARK       77          ; Word: highlight
%define CMD_SLIDE_DUP  78
%define CMD_SORT_AZ    79
%define CMD_SORT_ZA    80
%define CMD_PICTURE    81          ; Word: insert a picture
%define CMD_CANCEL_EDIT 82         ; Excel formula bar: cancel, accept
%define CMD_ACCEPT_EDIT 83
%define CMD_CURRENCY   84          ; Excel number formats
%define CMD_DATE_FMT   85
%define CMD_DEC_MORE   86
%define CMD_DEC_LESS   87
%define CMD_ADD_ROUND  88          ; Slides: rounded rectangle
%define CMD_BORDERS    89          ; Excel: lines round the cells
%define CMD_SIZEMENU   90          ; Word: the list of text sizes
%define CMD_FREEZE     91          ; Excel: freeze panes
%define CMD_MERGE      92          ; Excel: merge or unmerge the selection
%define CMD_WRAP       93          ; Excel: wrap text
%define CMD_SIZE_UP    94          ; Excel: larger text in the cell
%define CMD_SIZE_DOWN  95
%define CMD_LINECOL    96          ; 96..103: outline colour 0..7 of a shape
%define CMD_NOLINE     104         ; no outline
%define CMD_VTOP       106         ; Excel: text at the top of the cell
%define CMD_VMID       107
%define CMD_VBOT       108
%define CMD_TABLE      109         ; Word: insert a table
%define CMD_CELL_SERIF 110         ; Excel: serif text in the cell
%define CMD_LAYOUT_TITLE 111       ; Slides: add a title
%define CMD_LAYOUT_BODY  112       ; Slides: add a title and a bulleted body
%define CMD_NEXT_FONT  113         ; Excel, Slides: the next installed font family
%define CMD_XFIND      114         ; Excel: find (an icon only)
%define CMD_XREPLACE   115         ; Excel: find and replace
%define CMD_CHART_COLUMN 116       ; Excel: a column chart of the selected cells
%define CMD_CHART_LINE 117         ; Excel: a line chart
%define CMD_CHART_PIE  118         ; Excel: a pie chart
%define CMD_CHART_BIGGER 119       ; Excel: the chosen chart larger
%define CMD_CHART_SMALLER 120
%define CMD_ORIENT     121         ; Excel: portrait or landscape pages
%define CMD_FILTER     122         ; Excel: hide the rows whose cell in this column differs
%define CMD_UNFILTER   123         ; Excel: show every row again
%define CMD_PAGENUM    124         ; Word: the number of each page, at its foot
%define CMD_HEADER     125         ; Word: the text over every page
%define CMD_FOOTER     126         ; Word: the text under every page
%define UI_RECENT_BASE 0x400       ; the n-th recent file was picked on the File page
%define UI_ZOOM_BASE 0x300         ; zoom step n was picked on the status bar
%define UI_TAB_BASE  0x100        ; tab n was hit

; dialogs and their results
%define DLG_OPEN     1
%define DLG_SAVE     2
%define DLG_UNSAVED  3
%define DLG_REPLACE  4
%define DLG_PENDING  0
%define DLG_ACCEPT   1
%define DLG_CANCEL   2
%define DLG_OTHER    3

; theme tokens (dword colours), index into g_tokens
%define TK_PAPER      0
%define TK_INK        1
%define TK_ACCENT     2
%define TK_SELECTION  3
%define TK_RIBBON     4
%define TK_RIBBON_INK 5
%define TK_HOVER      6
%define TK_BORDER     7
%define TK_STATUS     8
%define TK_STATUS_INK 9
%define TK_MUTED      10
%define TK_TABS       11
%define TK_COUNT      12
%endif
