; The add-in interface. A plugin exports only
;     PluginInfo *office_plugin_init(const HostAPI *host);
; Every function on both sides follows the C ABI of the operating system, so a
; plugin can be written in assembly, C or Rust. Both structures start with
; their size and the interface version, so fields can be added at the end.
;
;   struct HostAPI    { uint32_t struct_size, abi_version; const char *app; };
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
;   };
%ifndef ADDIN_INC
%define ADDIN_INC

%define ADDIN_ABI    1

%define HOST_SIZE    0
%define HOST_ABI     4
%define HOST_APP     8
%define HOST_BYTES   16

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
%define PDF_BYTES    40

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
