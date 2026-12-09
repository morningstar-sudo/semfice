; The add-in interface. A plugin exports only
;     PluginInfo *office_plugin_init(const HostAPI *host);
; Every function on both sides follows the C ABI of the operating system, so a
; plugin can be written in assembly, C or Rust. Both structures start with
; their size and the interface version, so fields can be added at the end.
;
;   struct HostAPI    {
;       uint32_t struct_size, abi_version;
;       const char *app;
;       /* the following are offered by word; check struct_size before use */
;       void (*add_command)(const char *label, void (*run)(void));
;       void (*insert_text)(const char *utf8, size_t length);  /* replaces the
;                                      selection, one undo step */
;       size_t (*selection)(char *out, size_t capacity);  /* length of the
;                                      selection; copies it if it fits */
;       uint32_t (*theme_color)(uint32_t token);          /* 0xAARRGGBB */
;   };
;   struct PluginInfo { uint32_t struct_size, abi_version;
;                       const char *name, *version; const void *api; };
;   struct PdfApi     {  /* PluginInfo.api of the "pdf" plugin */
;       uint32_t struct_size, reserved;
;       void *(*export_text)(const char *text, size_t length,
;                            const void *faces, const uint32_t *styles,
;                            size_t *out_length);
;       void *(*draw)(const void *records, const uint32_t *page_ends,
;                     size_t pages, const void *faces, uint32_t size,
;                     size_t *out_length);
;       void (*free)(void *document);
;       void (*set_page)(uint32_t setup);   /* for export_text: paper + 2 *
;                          margins; paper 0 A4, 1 Letter; margins 0 normal,
;                          1 narrow, 2 wide */
;       void (*set_images)(const void *table, uint32_t count);
;                          /* for export_text: the pictures that text marks
;                          with U+FFFC (number n in style bits 20..31 is
;                          entry n - 1); an entry is 32 bytes: u64 pixels,
;                          u32 width, u32 height (0x00RRGGBB, top row first),
;                          the rest the host's own */
;       void (*set_marks)(const char *header, const char *footer);   /* UTF-8, NUL ended, or 0 */
;                          /* for export_text: the text over every page and the text
;                          under it; the number of the page, with bit 16 of the
;                          setup, goes at the foot too */
;   };
%ifndef ADDIN_INC
%define ADDIN_INC

%define ADDIN_ABI    1

%define HOST_SIZE    0
%define HOST_ABI     4
%define HOST_APP     8
%define HOST_ADD     16
%define HOST_INSERT  24
%define HOST_SELECTION 32
%define HOST_THEME   40
%define HOST_BYTES   48
%define HOST_BASIC   16            ; size, version and name only

%define PI_SIZE      0
%define PI_ABI       4
%define PI_NAME      8
%define PI_VERSION   16
%define PI_API       24
%define PI_BYTES     32

%define PDF_SIZE     0
%define PDF_TEXT     8
%define PDF_DRAW     16
%define PDF_FREE     24
%define PDF_PAGE     32
%define PDF_IMAGES   40
%define PDF_MARKS    48
%define PDF_BYTES    56

; CCALL: call the C function in rax with up to six arguments already in
; rdi rsi rdx rcx r8 r9, from inside a PROC frame.
%macro CCALL 0
  %ifdef WIN64
    mov [rsp + 32], r8
    mov [rsp + 40], r9
    mov r9, rcx
    mov r8, rdx
    mov rdx, rsi
    mov rcx, rdi
  %endif
  call rax
%endmacro
%endif
