%ifndef SHEET_INC
%define SHEET_INC

; cell contents
%define T_EMPTY    0
%define T_NUMBER   1
%define T_STRING   2
%define T_BOOL     3
%define T_ERROR    4
%define T_FORMULA  5
%define T_RANGE    6              ; only on the evaluation stack

%define E_DIV0   1
%define E_VALUE  2
%define E_REF    3
%define E_NAME   4
%define E_CYCLE  5
%define E_NUM    6
%define E_SYNTAX 7
%define E_NA     8              ; a lookup found nothing

; a cell, 16 bytes (also the entry of a small chunk, sorted by index)
%define C_INDEX    0              ; (column & 63) << 6 | (row & 63)
%define C_TYPE     2
%define C_NUMERIC  3              ; takes part in SUM and friends
%define C_AUX      4              ; string id, error code or formula number
%define C_VALUE    8              ; the number, also a formula's result
%define C_SIZE     16

; sheet
%define SH_SLOTS    0             ; {key + 1, chunk}[capacity]
%define SH_CAP      8
%define SH_CHUNKS   16
%define SH_FORMULAS 24
%define SH_FCOUNT   32
%define SH_FCAP     40
%define SH_DIRTY    48
%define SH_DEAD     52            ; retired formula records
%define SH_BYTES    56            ; held by chunks
%define SH_WIDTHS   64            ; {u32 column, u32 width}[MAX_WIDTHS] or 0
%define SH_NWIDTHS  72
%define SH_STYLES   80            ; sheet whose numbers are cell styles, or 0
%define SH_HEIGHTS  88            ; like SH_WIDTHS and SH_NWIDTHS, for rows:
%define SH_NHEIGHTS 96            ; the same 24 bytes further on
%define SH_PEERS    104           ; the workbook's sheet pointers, or 0
%define SH_NPEERS   112
%define SH_ID       116           ; "Sheet<id>" in formulas, stable for life
%define SH_NAMELEN  120           ; 0: the usual "Sheet<id>"
%define SH_FROZEN   124           ; rows kept on screen (low 16 bits), columns (high 16)
%define SH_NAME     128
%define SH_MERGES   160           ; {first row, first column, last row, last column}[] or 0
%define SH_NMERGES  168
%define SH_CHARTS   176           ; CHART_SIZE bytes each, or 0
%define SH_NCHARTS  184
%define SH_HIDDEN   192           ; a bit for each of the first MAX_HIDDEN_ROW rows, or 0
%define SH_NHIDDEN  200           ; how many bits are set
%define SH_SIZE     208
%define MAX_HIDDEN_ROW 1048576
%define MAX_CHARTS  16
%define CHART_SIZE  40            ; type, anchor row, anchor column, width, height, first row,
                                  ; first column, last row, last column, (spare)
%define CH_TYPE     0
%define CH_ROW      4
%define CH_COL      8
%define CH_W        12
%define CH_H        16
%define CH_R1       20
%define CH_C1       24
%define CH_R2       28
%define CH_C2       32
%define CHART_COLUMN 1
%define CHART_LINE   2
%define CHART_PIE    3
%define MAX_MERGES  256
%define SHEET_NAME_MAX 31         ; bytes
%define ROWS_AT     (SH_HEIGHTS - SH_WIDTHS)
%define DEFAULT_HEIGHT 22
%define MIN_HEIGHT     16
%define MAX_HEIGHT     400
%define MAX_WIDTHS  1024
%define DEFAULT_WIDTH 96
%define MIN_WIDTH     24
%define MAX_WIDTH_PX  600
; cell style bits
%define CS_BOLD    1
%define CS_ITALIC  2
%define CS_ALIGN   0x0C           ; 0 by type, 1 left, 2 centre, 3 right
%define CS_COLOUR  0x70           ; text colour 0..7
%define CS_FILL    0x380          ; background 0 (none)..7
%define CS_FORMAT  0x3FC00        ; bits 10..17: see number_styled (kind, digits)
%define CS_UNDER   0x40000        ; underlined text
%define CS_BORDER  0x80000        ; a thin line round the cell
%define CS_WRAP    0x100000       ; long text continues on further lines
%define CS_SIZE    0x600000       ; 0 usual, 1 small, 2 large, 3 huge (see size_px)
%define CS_VALIGN  0x1800000      ; 0 bottom, 1 top, 2 middle (<< 23)
%define CS_SERIF   0x2000000      ; the serif family
%define CS_ALL     0x3FFFFFF

; formula record
%define F_ROW      0
%define F_COL      4
%define F_SOURCE   8              ; interned text, starting with '='
%define F_RSTRING  12             ; string result, or the error code
%define F_CODE     16
%define F_CODELEN  24
%define F_STATE    28             ; 0 new, 1 on the evaluation path, 2 done
%define F_RTYPE    29
%define F_LIVE     30
%define F_SIZE     32

; chunk forms
%define K_SMALL    0
%define K_FULL     1
%define CH_KIND    0
%define CH_COUNT   4
%define CH_SPECIAL 8              ; formula and error cells
%define CH_SCAP    12             ; small: capacity
%define CH_DENSE   16             ; full: set while writing a file, see sheet_mark_dense
%define SMALL_ENTRIES 16
%define SMALL_MAX  64
%define FULL_VALUES  64
%define FULL_TYPES   (FULL_VALUES + 4096 * 8)
%define FULL_AUX     (FULL_TYPES + 4096)
%define FULL_NUMERIC (FULL_AUX + 4096 * 4)     ; one qword per column
%define FULL_SIZE    (FULL_NUMERIC + 64 * 8)
; a full chunk of numbers only, as the file keeps it: the values, then the types
%define DENSE_BYTES  (4096 * 8 + 4096)
%define DENSE_MIN    1536         ; fewer cells than this are cheaper written one by one

; accumulator of range functions
%define A_SUM     0               ; four lanes
%define A_COMP    32              ; their compensation
%define A_COUNT   64
%define A_MIN     72
%define A_MAX     80
%define A_ERROR   88              ; first error code met, 0 none
%define A_SIZE    96

; bytecode
%define OP_END     0
%define OP_NUMBER  1              ; f64
%define OP_STRING  2              ; u32 id
%define OP_BOOL    3              ; u8
%define OP_REF     4              ; u32 row, u32 column
%define OP_RANGE   5              ; u32 row0, col0, row1, col1
%define OP_ADD     10
%define OP_SUB     11
%define OP_MUL     12
%define OP_DIV     13
%define OP_POW     14
%define OP_CONCAT  15
%define OP_EQ      16
%define OP_NE      17
%define OP_LT      18
%define OP_GT      19
%define OP_LE      20
%define OP_GE      21
%define OP_NEG     22
%define OP_PERCENT 23
%define OP_CALL    30             ; u8 function, u8 argument count
%define OP_ERROR   31             ; u8 code
%define OP_SHEET   32             ; u32 id: the next reference is to that sheet
%define OP_ARGREF  33             ; like OP_REF, a whole argument of SUM and co.

%define FN_SUM     0
%define FN_AVERAGE 1
%define FN_MIN     2
%define FN_MAX     3
%define FN_COUNT   4
%define FN_IF      5
%define FN_ROUND   6
%define FN_ABS     7
%define FN_COUNTA  8
%define FN_AND     9
%define FN_OR      10
%define FN_CONCAT  11
%define FN_VLOOKUP 12
%define FN_XLOOKUP 13
%define FN_TOTAL   14
%endif
