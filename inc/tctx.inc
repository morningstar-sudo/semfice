; Per-thread context. GS-based on both OSes (glibc owns FS on Linux).
%ifndef TCTX_INC
%define TCTX_INC

%define TC_SELF      0
%define TC_ID        8
%define TC_EPOCH     16
%define TC_SCRATCH   24
%define TC_RETIRE    32
%define TC_STACK_LO  40
%define TC_STACK_HI  48
%define TC_ALTSTACK  56
%define TC_SIZE      64

%define TEB_TLS_SLOTS 0x1480

; GET_TCTX reg64, reg32  -> context of the calling thread
%macro GET_TCTX 2
  %ifdef WIN64
    extern g_tls_index
    mov %2, [g_tls_index]
    mov %1, [gs: %1 * 8 + TEB_TLS_SLOTS]
  %else
    mov %1, [gs: abs 0]
  %endif
%endmacro

%endif
