# Kế hoạch: Bộ Office viết bằng Assembly (Word · PPT · Excel)

> Bộ Office gồm 3 ứng dụng soạn văn bản, trình chiếu và bảng tính, viết hoàn toàn bằng **assembly x86-64**.
> Giao diện **tự vẽ 100%**, không dùng widget/UI toolkit của hệ điều hành.
> Cross-compile cho **Windows** và **Linux**. macOS chưa nằm trong phạm vi.

---

## 1. Các quyết định đã chốt

| Nhóm | Quyết định |
|---|---|
| Kiến trúc CPU | **x86-64**. Port AArch64 để sau |
| Yêu cầu SIMD | **Bắt buộc SSE2**. Có AVX2 thì dùng, chọn đường code bằng CPUID lúc chạy |
| Assembler | **NASM** |
| Linker | **LLVM lld** (`lld-link` cho PE, `ld.lld` cho ELF). Build được cho mọi target từ một máy |
| Hệ điều hành | **Windows + Linux**. macOS: chưa làm |
| Linux | **Không dùng libc**, chỉ syscall trực tiếp. Hiển thị qua **giao thức X11 thô** trên Unix socket, không dùng Xlib/XCB |
| Render | **MVP vẽ bằng CPU**. Nâng cao: **GPU là chính, CPU làm dự phòng**. `ui/` và `doc/` chỉ ghi lệnh vào **Render Command Buffer**, không vẽ trực tiếp (mục 3.2) |
| Đa luồng | **ThreadContext** cho từng thread qua TLS tự quản lý: GS base trên Linux, TLS slot trong TEB trên Windows (mục 3.1) |
| Unicode | Chuẩn hóa NFC, **grapheme cluster theo UAX #29**, **ngắt dòng theo UAX #14** |
| Xử lý crash | Stack probe trong macro `proc`. Crash handler ghi log thanh ghi và backtrace (mục 3.3) |
| Đóng gói | **3 file thực thi riêng**, lõi link tĩnh. Dữ liệu lớn ở `assets/`, bộ chuyển đổi và backend nặng ở `plugins/` (mục 3.4) |
| Kiến trúc UI | **Lai**: immediate-mode cho thanh công cụ/dialog. Vùng tài liệu có cache và dirty-rect |
| Phong cách UI | **Ribbon** kiểu Office hiện đại |
| Hộp chọn file | **Windows: hộp thoại của hệ điều hành. Linux: hộp tự vẽ** (đổi theo yêu cầu, ngoại lệ của "tự vẽ 100%") |
| Theme | **Sáng + tối**, quản lý bằng design tokens |
| Ngôn ngữ UI | **Chỉ tiếng Anh**. Nội dung tài liệu hỗ trợ đầy đủ tiếng Việt |
| Font | **Font kèm theo** trong `assets/fonts/` (Noto, OFL, nạp bằng `mmap`) **+ đọc font hệ thống** |
| Bộ gõ | **Nhận IME của OS + bộ gõ Telex/VNI tích hợp, bật/tắt được** |
| Text engine | Piece table dùng chung. Chi tiết ở mục 4 |
| Chữ viết | **Latin + tiếng Việt** trước. Shaping phức tạp, RTL và CJK để giai đoạn nâng cao |
| Thứ tự MVP | **Word → PPT → Excel** |
| Định dạng file MVP | **Native nhị phân + TXT/CSV**. OOXML để giai đoạn nâng cao |
| In ấn | **MVP xuất PDF**. In qua API của OS để giai đoạn nâng cao |
| Giới hạn Excel | **Hàng và cột 32-bit**, vượt giới hạn của Excel |
| Lưu ô Excel | **Hashmap theo chunk 64×64**, bên trong chunk lưu dạng cột (SoA). Text trong ô lưu bằng `string_id` từ String Interning Pool |
| Test | **Python + ctypes** gọi vào `core.dll` / `libcore.so` |
| Quản lý mã | **Git + GitHub Actions** (build + test trên Windows và Linux) |
| Giấy phép | **MIT hoặc Apache-2.0**. Chọn cụ thể khi thêm file LICENSE |

### Quyết định còn để ngỏ
- Backend GPU: D3D11 trên Windows + OpenGL trên Linux, **hoặc** Vulkan cho cả hai. Chốt khi bước vào giai đoạn nâng cao.
- Giấy phép: MIT hay Apache-2.0. Apache-2.0 có thêm điều khoản bảo vệ bằng sáng chế.
- Cách thu hồi bộ nhớ cho B-Tree copy-on-write: đề xuất **epoch-based reclamation**.

---

## 2. Giới hạn của chữ "không dùng thư viện OS"

Mỗi OS bắt buộc có một tầng mỏng tối thiểu (PAL). Tầng này chỉ làm 4 việc: **mở cửa sổ, đẩy pixel lên màn hình, nhận input, đọc/ghi file**.

- **Windows:** `kernel32` (file, bộ nhớ, thread, thời gian), `user32` (`CreateWindowExW`, vòng lặp message, clipboard), `gdi32` (`StretchDIBits`). Không gọi syscall trực tiếp được vì số syscall thay đổi theo từng bản Windows.
- **Linux:** syscall `read/write/openat/mmap/munmap/socket/connect/clock_gettime/clone/rt_sigaction/...`. X11 dùng handshake + `CreateWindow` + **MIT-SHM** (dự phòng: `PutImage`) + event + selection cho clipboard. Chi tiết ở giai đoạn 0.
- **Không dùng** widget, font engine, layout hay control nào của OS.

---

## 3. Kiến trúc phân tầng

```
┌──────────────────────────────────────────────────────────┐
│ apps/    word │ slides │ excel                           │
├──────────────────────────────────────────────────────────┤
│ doc/     text engine (piece table, layout, undo)         │
│          shape/canvas model · formula engine             │
│          file formats (native, txt, csv, pdf → ooxml)    │
├──────────────────────────────────────────────────────────┤
│ ui/      IMGUI + ribbon, menu, button, split button,     │
│          gallery, combo, scrollbar, textbox, dialog,     │
│          tabs, file picker tự vẽ · theme tokens          │
├──────────────────────────────────────────────────────────┤
│          ↓ chỉ ghi lệnh vào Render Command Buffer        │
├──────────────────────────────────────────────────────────┤
│ gfx/     thực thi Command Buffer → backend CPU           │
│          (rasterizer 2D: rect, line, bezier, AA, alpha,  │
│          clip, dirty-rect) · TTF parser + rasterizer ·   │
│          glyph cache · ảnh (BMP → PNG/JPEG)              │
│          [nâng cao: backend GPU + CPU dự phòng]          │
├──────────────────────────────────────────────────────────┤
│ core/    ThreadContext/TLS, allocator (arena +           │
│          free-list), UTF-8/NFC, UAX #29/#14, string      │
│          interning, dynamic array, hashmap, B-Tree,      │
│          float↔string, math, CPUID dispatch, epoch       │
├──────────────────────────────────────────────────────────┤
│ pal/     win64/ · linux/ (syscall + X11)                 │
│          window · framebuffer · input · file · mmap ·    │
│          time · clipboard · thread                       │
└──────────────────────────────────────────────────────────┘
```

### Cấu trúc thư mục

```
Office/
  PLAN.md
  build/               script build cho win64 / linux, target exe + dll/so cho test
  inc/                 macro: proc/endproc, struct, abi, assert, cpuid dispatch
  pal/win64/  pal/linux/
  core/  gfx/  ui/  doc/
  apps/word/  apps/slides/  apps/excel/
  assets/fonts/        Noto Sans / Noto Serif (OFL)
  tests/               Python + ctypes, ảnh golden
  .github/workflows/   CI
```

### Quy ước code
- **ABI nội bộ duy nhất** theo kiểu SysV: tham số `rdi, rsi, rdx, rcx, r8, r9`, trả về `rax`/`xmm0`. Các thanh ghi `rbx, rbp, r12–r15` do hàm được gọi giữ nguyên.
- Chỉ PAL được chuyển sang Win64 ABI, qua macro `wcall` (shadow space 32 byte, `rcx/rdx/r8/r9`).
- Các hàm export cho test (ctypes) có vỏ bọc theo ABI chuẩn của từng OS.
- **Điểm giao cắt với Windows** (entry point, `WndProc`, hàm bắt đầu thread, callback, hàm export của `core.dll`) dùng macro `win_entry`/`win_exit`:
  - Lưu và khôi phục **`rdi`, `rsi`, `xmm6`–`xmm15`**. Đây là thanh ghi non-volatile theo Win64 nhưng là volatile theo ABI nội bộ.
  - Chuyển tham số từ `rcx/rdx/r8/r9` sang `rdi/rsi/rdx/rcx`.
  - Thiếu bước này, khi `WndProc` trả về, code của user32 sẽ thấy `rdi`/`rsi`/`xmm6+` bị đổi và hỏng âm thầm.
  - **Căn stack trong `win_entry`.** Ngay khi vào hàm, `rsp % 16 == 8` vì lệnh `call` đã đẩy địa chỉ trả về. Prologue cố định:
    ```
    push rbp            ; rsp%16 == 0
    mov  rbp, rsp
    push rdi            ; 8
    push rsi            ; 0
    sub  rsp, 160+32    ; 10 × xmm (160 B) + shadow space cho các wcall lồng nhau, vẫn %16 == 0
    movaps [rsp+32+0*16], xmm6 ... movaps [rsp+32+9*16], xmm15
    ```
    - Cố ý dùng `movaps`, không dùng `movups`. Nếu sau này ai sửa prologue làm lệch căn, chương trình sẽ #GP ngay lần chạy đầu thay vì âm thầm lệch stack cho mọi `call` phía sau.
    - Bản debug thêm `ASSERT (rsp & 15) == 0` sau prologue.
    - Unwind code tương ứng: `UWOP_PUSH_NONVOL` cho rbp/rdi/rsi, `UWOP_SET_FPREG`, `UWOP_ALLOC_SMALL`, `UWOP_SAVE_XMM128` ×10. Offset của `UWOP_SAVE_XMM128` bắt buộc chia hết cho 16, và prologue này thỏa điều kiện đó.
    - `win_exit` khôi phục theo thứ tự ngược lại. Epilogue phải đúng dạng chuẩn (`add rsp`/`pop`/`ret`) để unwinder nhận ra được.
- Stack luôn căn 16 byte trước mỗi lệnh `call`. Bản debug có macro `ASSERT` kiểm tra.
- Mỗi hàm có header ghi rõ input, output, thanh ghi bị ghi đè và độ phức tạp.
- Bản debug có debug info: `-g -F cv8` cho Windows, `-F dwarf` cho Linux.
- **Luôn dùng frame pointer** (`push rbp; mov rbp, rsp`) để crash handler lần được backtrace theo chuỗi RBP.
- **Stack probe tự động:** nếu frame của `proc` từ 4096 byte trở lên, macro sinh vòng lặp chạm từng page (`sub rsp, 4096` / `test [rsp], rsp`), tương đương `__chkstk`. Không có bước này, Windows sẽ báo access violation vì bỏ qua guard page. Trên Linux cũng bật để thống nhất.
- **Unwind info cho Windows (`.pdata`/`.xdata`): sinh cho mọi hàm không phải leaf.**
  - Unwind code chỉ mô tả **những gì prologue thực sự làm với stack** (`UWOP_PUSH_NONVOL rbp`, `UWOP_SET_FPREG`, `UWOP_ALLOC_*`), không phụ thuộc quy ước thanh ghi volatile. Vì vậy dùng ABI nội bộ SysV không làm unwind info bị lệch.
  - Prologue của macro `proc` luôn cố định nên unwind code cũng cố định, mỗi hàm tốn khoảng 20 byte.
  - **Không thể chỉ sinh ở điểm giao cắt.** Unwinder của Windows **không lần theo chuỗi RBP**. Hàm không có `.pdata` bị coi là leaf: unwinder lấy `[rsp]` làm địa chỉ trả về. Nếu hàm đó đã có stack frame thì unwind ra địa chỉ rác. Khi đó debugger/WER mất call stack, và dispatcher có thể đánh dấu stack hỏng rồi **bỏ qua** `UnhandledExceptionFilter`.
  - Hàm leaf thật sự (không `call`, không đổi `rsp`) không cần `.pdata`.
  - Code nội bộ không dùng SEH `__except` để chạy tiếp sau lỗi, nên giá trị `rdi`/`rsi` khôi phục khi unwind không bao giờ được dùng.

### 3.1 Thread-local storage: ThreadContext

Không có CRT/libc nên không có `__thread`/`pthread_getspecific`. Mỗi thread có một **`ThreadContext`** cố định:

```
struct ThreadContext          ; căn 64 byte, tránh false sharing
  .self          dq ?         ; offset 0: trỏ về chính nó (cho `mov rax, [gs:0]`)
  .thread_id     dq ?
  .local_epoch   dq ?         ; cho Epoch-Based Reclamation
  .scratch_arena dq ?         ; arena tạm, reset theo frame/tác vụ
  .retire_list   dq ?         ; node B-Tree chờ thu hồi
  .crash_info    dq ?         ; vùng ghi tạm cho crash handler
  ...
```

- **Linux: dùng GS, không dùng FS.**
  - `libcore.so` sẽ được nạp vào tiến trình Python, nơi **glibc đang dùng FS** cho TLS của nó. Ghi đè FS sẽ làm Python crash.
  - Userland x86-64 Linux không dùng GS, nên ta dùng GS cho cả exe lẫn `.so`. Một đường code duy nhất.
  - Thread chính và trampoline của thread mới: `arch_prctl(ARCH_SET_GS, ctx)`, là lệnh đầu tiên trước khi chạy bất kỳ code nào của core. Khi có CPU hỗ trợ FSGSBASE thì có thể dùng `wrgsbase`.
  - Truy cập: `mov rax, [gs:0]` → con trỏ `ThreadContext` (trường `.self`).
  - **Thread mới kế thừa GS base của thread cha.** Vì vậy `ensure_tctx` phải so `ThreadContext.thread_id` với `gettid()`, không chỉ kiểm tra GS khác 0.
  - Ghi chú: `CLONE_SETTLS` chỉ đặt FS nên không dùng ở đây. Khoảng hở chỉ nằm trong trampoline vài lệnh, không chạy code core.
- **Windows:**
  - Không tự đặt GS base được, vì GS luôn trỏ vào TEB.
  - Gọi `TlsAlloc` một lần lúc khởi động, lấy chỉ số slot (phải < 64). Mỗi thread gọi `TlsSetValue(idx, ctx)`.
  - Đường nhanh: đọc thẳng TEB, `mov rax, [gs:0x1480 + idx*8]` (`TlsSlots`), không cần gọi kernel32.
- Macro `GET_TCTX reg` ẩn sự khác biệt giữa 2 OS. `core/` và `doc/` chỉ dùng macro này.
- **Thread do bên ngoài tạo** (thread của Python khi test qua ctypes, thread của OS gọi callback): chưa có `ThreadContext`.
  - Mọi hàm export đi qua `win_entry`/`export_entry`, gọi `ensure_tctx`: nếu slot/GS chưa được đặt thì cấp phát và gắn ngay.
  - Trên Linux kiểm tra bằng `rdgsbase` (nếu CPU hỗ trợ), nếu không thì dùng `arch_prctl(ARCH_GET_GS)`, chỉ trong bản build `.so`.
  - Trên Windows kiểm tra `TlsGetValue` có trả về 0 không.

### 3.2 Render Command Buffer

- `ui/` và `doc/` **không bao giờ ghi pixel**. Chúng chỉ ghi lệnh 16–32 byte vào một buffer tuyến tính (dùng arena của frame):
  - `CMD_RECT`, `CMD_RECT_ROUNDED`, `CMD_LINE`, `CMD_PATH`
  - `CMD_GLYPH_RUN` (font_id, size, tọa độ, trỏ tới mảng glyph)
  - `CMD_IMAGE`, `CMD_TILE_BLIT` (blit tile tài liệu đã cache)
  - `CMD_CLIP_PUSH` / `CMD_CLIP_POP`
- `gfx/` đọc buffer rồi giao cho backend thực thi:
  - **MVP:** backend CPU (rasterizer SSE2/AVX2), có lọc theo dirty-rect.
  - **Nâng cao:** backend GPU đọc **cùng buffer đó**. Không phải sửa `ui/` hay `doc/`. Nếu GPU lỗi thì quay về backend CPU.
- **Tìm dirty-rect theo 2 cơ chế:**
  - **Chrome UI** (ribbon, thanh trạng thái, dialog): mỗi widget là một đoạn lệnh có hash. So hash với frame trước, đoạn nào khác thì đánh dấu dirty vùng bao của nó. Chỉ có vài trăm lệnh nên mất vài micro-giây.
  - **Vùng tài liệu** (trang Word, slide, lưới Excel): **không so Command Buffer**, vì có hàng nghìn `CMD_GLYPH_RUN`. `doc/` tự đánh dấu dirty theo vùng logic, ví dụ sửa dòng 15 trang 2 thì chỉ đánh dấu tile chứa dòng đó. Tile dirty được render lại vào cache, sau đó chỉ phát `CMD_TILE_BLIT`.
- Golden test có thể so cả buffer lệnh, không chỉ so pixel.

### 3.3 Xử lý crash

- **Windows:**
  - **`AddVectoredExceptionHandler` là đường ghi log chính** cho các mã lỗi nghiêm trọng (`ACCESS_VIOLATION`, `ILLEGAL_INSTRUCTION`, `STACK_OVERFLOW`, `INT_DIVIDE_BY_ZERO`, `PRIV_INSTRUCTION`). VEH chạy trước khi dispatcher duyệt stack nên vẫn hoạt động kể cả khi stack hỏng. Code của ta không dùng SEH để chạy tiếp sau lỗi, nên các mã này luôn là lỗi chết.
  - `SetUnhandledExceptionFilter` làm lưới an toàn thứ hai cho các mã lỗi còn lại.
  - Cần thêm một thread dự phòng hoặc reserve stack (`SetThreadStackGuarantee`) để vẫn ghi được log khi tràn stack.
- **Linux:**
  - `rt_sigaction` cho `SIGSEGV`, `SIGBUS`, `SIGILL`, `SIGFPE`, `SIGABRT`.
  - **Bắt buộc tự cung cấp `sa_restorer`** gọi `rt_sigreturn`, kèm cờ `SA_RESTORER`. Không có libc thì không ai làm hộ việc này.
  - Dùng `sigaltstack` để handler vẫn chạy được khi tràn stack. Bật `SA_SIGINFO` để lấy `ucontext`.
  - **`sigaltstack` có hiệu lực theo từng thread.** Trampoline của mỗi thread mới phải cấp alt stack riêng, lưu trong `ThreadContext`. Tương tự trên Windows, `SetThreadStackGuarantee` cũng phải gọi trong từng thread.
- **Nội dung log** (`crash-<time>.log`): mã lỗi, địa chỉ lỗi, RIP, các thanh ghi GPR và một phần XMM, backtrace theo chuỗi RBP, địa chỉ nạp của module (để tra symbol offline).
- Trong handler chỉ dùng syscall/API an toàn: không cấp phát bộ nhớ, không khóa.

### 3.4 Bố cục phân phối: binary, `assets/`, `plugins/`

| Thành phần | Nơi lưu | Cách nạp |
|---|---|---|
| Lõi (`pal`, `core`, `gfx`, `ui`, `doc`) | Thư viện tĩnh `semfice.lib` / `libsemfice.a`, link vào từng binary | Chỉ kéo vào module được dùng (`--gc-sections`, `/OPT:REF`). Đồng thời xuất `core.dll` / `libcore.so` cho test |
| Font, bảng Unicode `.bin`, từ điển, icon, theme | `assets/` cạnh binary | `mmap` chỉ đọc |
| OOXML, xuất PDF, GPU backend | `plugins/` cạnh binary | Nạp lười khi dùng tới |

```
Office/
  word  slides  excel
  assets/    fonts/  unicode/  themes/
  plugins/   ooxml.{so,dll}  pdf.{so,dll}  gpu_vk.{so,dll}
```

- Đường dẫn tính theo vị trí **thật** của file thực thi, kể cả khi chạy qua shortcut hoặc symlink. Linux: `/proc/self/exe` đã giải symlink. Windows: `GetModuleFileNameW` **không** giải symlink, nên phải mở file và hỏi `GetFinalPathNameByHandleW`.
- **Thiếu plugin hoặc asset thì app vẫn chạy:** tính năng tương ứng bị tắt và có thông báo. Đã có test cho trường hợp thiếu font.
- Plugin chỉ nạp bằng đường dẫn đầy đủ trong `plugins/` (tránh DLL hijacking). Entry của plugin trả về **số phiên bản ABI** và bảng con trỏ hàm; app truyền vào bảng hàm lõi (allocator, file...).

Hai ràng buộc (ràng buộc 1 **đã giải quyết** bằng `pal/linux/plugin.asm`; plugin tự link tĩnh phần lõi nó cần, chỉ export hàm `sf_*` qua `PLUGIN_EXPORT`):
1. **Linux không có libc thì không có `dlopen`.** Cần tự viết bộ nạp ELF nhỏ: `mmap` các segment và áp relocation `R_X86_64_RELATIVE`. Cách này chỉ đủ cho plugin của ta, không import thư viện ngoài (`ooxml`, `pdf`).
2. **GPU backend trên Linux mâu thuẫn với "không libc".** `libvulkan` và driver cần glibc cùng dynamic loader của hệ thống, bộ nạp tự viết không nạp được. Chưa chốt: (a) tiến trình phụ liên kết động, đọc Command Buffer qua shared memory, hoặc (b) cho phép binary Linux liên kết động. Trên Windows không vướng.

Ghi chú:
- Dữ liệu nhúng trong `.rodata` cũng được OS nạp theo trang, nên lợi ích chính của `assets/` là file chạy nhỏ và cập nhật riêng được, không phải tiết kiệm RAM.
- Bảng Unicode đặt ở `assets/unicode/*.bin`. Thiếu file thì app lùi về cách xử lý theo codepoint (con trỏ, xoá, ngắt dòng theo khoảng trắng) và báo cho người dùng.

### 3.5 Headless CLI mode (cho AI agent và tự động hoá)

- Entry point kiểm tra tham số **trước khi** khởi tạo cửa sổ. Có subcommand thì không đụng tới `pal/window`, X11/GDI hay `ui/`; chỉ chạy `core/` + `doc/`.
- Kết quả sạch (Markdown / JSON / CSV) ra `stdout`, lỗi ra `stderr`, mã thoát khác 0 khi lỗi.

| App | Subcommand dự kiến | Làm ở |
|---|---|---|
| `word` | `read`, `edit`, `export` | Cuối MVP Word |
| `slides` | `outline`, `export` | Cuối MVP PPT |
| `excel` | `query`, `eval`, `convert` | Cuối MVP Excel |

- CLI mode đồng thời là công cụ **integration test**.
- Windows: app thuộc subsystem GUI. Nếu `stdout` đã được chuyển hướng (pipe, file) thì dùng luôn handle đó; nếu không thì gọi `AttachConsole(ATTACH_PARENT_PROCESS)`. Lưu ý `cmd`/PowerShell không đợi app GUI kết thúc nên khi gõ tay output có thể lẫn với dấu nhắc; agent đọc qua pipe không bị ảnh hưởng.

### 3.6 Add-ins: Plugin ABI, UI dùng lại, đối tượng nhúng

- Mỗi plugin là `.dll` / `.so` trong `<exe_dir>/plugins/`, **chỉ export `office_plugin_init(HostAPI*) -> PluginInfo*`**. Viết được bằng Assembly, C hoặc Rust.
- Nạp lười theo `plugins.cfg`, hoặc nạp nóng qua **Plugin Manager** (GUI và CLI `<app> plugin list | install | enable | disable | remove`). Đóng gói và nhận diện: mục 3.11.
- **`HostAPI`** (bảng con trỏ hàm):
  - UI immediate-mode: `ui_register_ribbon_tab`, `ui_register_ribbon_group`, `ui_button`, `ui_slider`, `ui_combo`, `ui_panel`, `ui_get_theme_tokens` (ăn theo theme sáng/tối).
  - Vẽ: ghi vào Render Command Buffer (`CMD_PATH`, `CMD_LINE`, `CMD_GLYPH_RUN`) hoặc gửi pixel RGBA (`CMD_SURFACE`).
  - Đối tượng nhúng: `doc_register_object_type` (vd. Chart, 3D Viewport) với `on_render` (vào tile dirty), `on_input`, `on_serialize` / `on_deserialize`. Lưu **kèm ảnh preview tĩnh** để máy không có plugin vẫn xem được.

Yêu cầu kỹ thuật:
- **ABI ở ranh giới plugin phải là C ABI của OS** (SysV trên Linux, Win64 trên Windows), không phải ABI nội bộ, nếu muốn nhận plugin C/Rust. Mọi hàm trong `HostAPI` cần vỏ bọc như macro `EXPORT`. Plugin `pdf` đã dùng ABI này (`inc/addin.inc`).
- `HostAPI` và `PluginInfo` bắt đầu bằng `struct_size` và `abi_version` để thêm hàm mà không vỡ plugin cũ.
- **Linux không có `dlopen`:** bộ nạp tự viết chỉ nhận plugin tự chứa (không `DT_NEEDED`, không TLS). Plugin C/Rust phải build freestanding (`-nostdlib -fPIC -fvisibility=hidden -Wl,-Bsymbolic --hash-style=sysv`); bộ nạp cần thêm `R_X86_64_64` / `GLOB_DAT` trỏ nội bộ.
- `plugins.cfg` và plugin do người dùng cài nằm ở thư mục cấu hình riêng của người dùng, vì thư mục cài đặt (vd. `Program Files`) thường không ghi được.

### 3.7 Isolate Workspace: sandbox và quyền

- **Phân loại:** chỉ plugin đi kèm bản phát hành (đối chiếu hash) chạy trong tiến trình chính. Mọi plugin khác mặc định không tin cậy. Code đã nạp vào cùng tiến trình thì không giới hạn được.
- Plugin không tin cậy chạy trong tiến trình **worker**, trao đổi qua **ring buffer trên shared memory** (`memfd_create` / `CreateFileMappingW`).
  - Không truyền con trỏ, chỉ truyền offset. App chính **chép lệnh ra khỏi shared memory rồi mới kiểm tra** (tránh worker sửa dữ liệu sau khi đã kiểm tra), kiểm tra biên mọi trường.
- **Linux:** `PR_SET_NO_NEW_PRIVS` rồi **seccomp-bpf**, áp **sau khi** đã nạp plugin. Cho phép `read, write, mmap, munmap, futex, exit, exit_group, rt_sigreturn`; chặn `mmap` có `PROT_EXEC`; kiểm tra `AUDIT_ARCH_X86_64` (chặn đường x32). Thêm **Landlock** (kernel ≥ 5.13) khi cần cấp quyền đọc theo workspace.
- **Windows:** **AppContainer không cấp capability nào** + **Job Object** (giới hạn tài nguyên, cấm tạo tiến trình con). Restricted Token / Low Integrity **không đủ**: tiến trình Low IL vẫn mở được mạng và vẫn đọc được file của người dùng, chỉ bị chặn ghi.
- **Default-deny capability:** mặc định plugin chỉ đọc vùng chọn và trả về kết quả hoặc lệnh vẽ. Quyền nhạy cảm phải khai báo trong `PluginInfo` và được người dùng xác nhận.
- **Protected View:** file từ nguồn ngoài mở chỉ đọc, khoá macro và plugin cho tới khi người dùng mở khoá. Nhận biết: Windows đọc `Zone.Identifier` (Mark of the Web); Linux không có chuẩn chung, dùng xattr `user.xdg.origin.url` nếu trình tải có ghi.

### 3.8 Thứ tự làm Add-ins và Sandbox

| Bước | Nội dung | Phụ thuộc |
|---|---|---|
| P1 | **Xong:** C ABI ổn định, `office_plugin_init`, `pdf` đã chuyển, CLI `plugin list/enable/disable`. `HostAPI` mới chỉ có tên ứng dụng; chưa nạp plugin ngoài bản phát hành | — |
| P2 | **Phần đầu xong:** `HostAPI` có `add_command`, `insert_text`, `selection`, `theme_color` (Word, View → Add-ins), plugin mẫu `tools`. Chưa có ribbon tab riêng, slider/combo/panel, vẽ từ plugin | `ui/` |
| P3 | Đối tượng nhúng + preview | Định dạng native, tile của vùng tài liệu |
| P4 | Worker + sandbox hai OS | P1 |
| P5 | Protected View, capability prompt | P4, hộp thoại trong `ui/` |

**Chưa nhận plugin của bên thứ ba cho tới khi xong P4.**

---

### 3.11 Đóng gói, khám phá và nhận diện plugin (Hybrid Packaging) — kế hoạch, chưa triển khai

Hai hình thức, cùng một quy trình kiểm duyệt. Mọi plugin **bắt buộc** có bộ nhận diện (manifest) được đọc và kiểm tra **trước khi** chạy bất kỳ mã nào của nó.

**Hình thức 1: thư mục (dạng chuẩn), `plugins/<plugin_id>/`**
- `manifest.json` (hoặc `manifest.bin`, dạng nhị phân cố định cho bộ đọc không cần phân tích văn bản), `<id>.dll` (Windows), `<id>.so` (Linux), và tài nguyên đi kèm: `icon`, `config.json`, `data/`.
- Một thư mục dùng chung cho cả hai hệ: manifest nói binary nào là của hệ nào.

**Hình thức 2: file đơn, `plugins/<id>.dll` hoặc `plugins/<id>.so`**
- Cho plugin gọn nhẹ chỉ gồm một binary.
- Manifest nằm **trong chính binary**, dưới dạng hằng số tĩnh: symbol `OFFICE_PLUGIN_MANIFEST` hoặc section `.semfice_manifest`.
- Lõi đọc nó bằng bộ phân tích PE/ELF nhẹ chỉ đọc bảng section/symbol trên bản chép trong bộ nhớ, **không gọi `LoadLibrary` / `dlopen`**, để `DllMain` và `.init_array` không chạy trước khi kiểm duyệt. (Bộ nạp Linux tự viết hiện chưa có bộ đọc ELF riêng cho việc này; Windows cần bộ đọc PE tương ứng.)

**Nội dung manifest** (cùng một lược đồ cho cả hai hình thức): `id`, `name`, `version`, `abi_version`, `target_apps` (`word`, `slides`, `excel`), `entry_win64`, `entry_linux`, `capabilities` (định dạng file đăng ký, widget UI, lệnh CLI) và `sandbox_profile` (mức cô lập và các syscall được phép trong Isolate Workspace, mục 3.7).

**Nạp và vòng đời (`PluginManager`)**
- **Lọc tĩnh trước khi nạp:** bỏ qua ngay, không tốn bộ nhớ nạp binary và không khởi tạo sandbox, nếu `abi_version` không khớp, `target_apps` không gồm ứng dụng đang chạy, hoặc plugin đang tắt (cờ `.disabled`).
- **CLI thống nhất:** `<app> plugin list | install <path.zip|.dll|.so> | enable | disable | remove`, dùng được cho cả hai hình thức. `install` từ `.zip` giải nén vào `plugins/<id>/` rồi kiểm duyệt manifest; `.dll`/`.so` đơn lẻ chép vào `plugins/`.
- Hiện trạng: chỉ các plugin đi kèm bản phát hành (`pdf`, `tools`) được nạp, danh sách cố định trong `ui/addins.asm`, chưa có manifest, chưa có `install` và `remove`. `plugin install` chỉ có ý nghĩa khi đã có sandbox (mục 3.7, 3.8).

### 3.12 Plugin OOXML (`.docx`, `.xlsx`, `.pptx`) bằng Rust — kế hoạch, chưa triển khai

**Phân vai.** Lõi Assembly giữ định dạng native (`.docf`, `.pptf`, `.excf`; tên cũ `.adoc`, `.asld`, `.asht` vẫn đọc được), `.txt`, `.csv`, `.pdf`. Riêng đọc/ghi OOXML tách thành plugin độc lập `plugins/ooxml/` (`ooxml.dll`, `ooxml.so`) viết bằng Rust, `crate-type = ["cdylib"]`.

**Thư viện:** `zip` (chỉ bật `deflate` thuần Rust, tắt mọi tính năng khác) và `quick-xml` (đọc theo luồng, không sao chép).

**Cấu hình release (nhỏ nhất có thể):** `opt-level = "z"`, `lto = true`, `codegen-units = 1`, `panic = "abort"`, `strip = true`. Bước cross-compile gắn vào `build/build.py`.

**Môi trường build:** Rust chỉ dựng **trong WSL**, không cài lên máy chủ Windows. `build/build.py` gọi `wsl` cho bước này (như đang làm với kiểm thử Linux) và lấy artifact về `out/<target>/plugins/`. CI Linux cài Rust bằng `rustup` trong job; CI Windows dùng artifact đã cross-compile.

**Hợp đồng ABI**
- Export duy nhất: `#[no_mangle] pub extern "C" fn office_plugin_init(host: *const HostAPI) -> *const PluginInfo`, đúng quy ước gọi của OS (`win64` / `sysv64`), `struct_size` và `abi_version` ở đầu cấu trúc.
- Mọi dữ liệu trả về cho lõi đều cấp phát bằng `host.arena_alloc` hoặc ghi vào buffer do Host đưa; plugin không trả con trỏ do allocator của riêng nó cấp.
- Mọi hàm `extern "C"` bọc bằng `catch_unwind`/`panic = "abort"`: không bao giờ để panic hay unwind đi qua ranh giới sang Assembly.
- Xử lý chạy thuần trên buffer hoặc fd Host đã cấp, không tự mở file, không tự mở mạng: vừa khớp Isolate Workspace (`seccomp-bpf` trên Linux, Job Object trên Windows) khi mở file OOXML từ nguồn không tin cậy.

**Mâu thuẫn cần giải quyết trước khi làm (ghi nhận ngày 2026-12-09).** Bộ nạp plugin Linux tự viết chỉ nhận plugin tự chứa: không `DT_NEEDED`, không TLS, không libc (mục 3.6). Crate `zip` và `quick-xml` đều cần `std`, mà `std` kéo theo libc/TLS. Hướng xử lý, theo thứ tự ưu tiên:
1. `#![no_std]` + `alloc`, allocator toàn cục chuyển sang `host.arena_alloc`; thay `zip` bằng `miniz_oxide` (hỗ trợ `no_std`) cùng bộ đọc thư mục ZIP tối giản tự viết; thay `quick-xml` bằng bộ đọc XML kéo (pull parser) tối giản tự viết, hoặc bản `quick-xml` chạy được không `std` nếu có.
2. Chỉ cho Windows dùng `std` (bộ nạp Windows dùng `LoadLibrary` thật), còn Linux theo hướng 1. Hai bản phải cho kết quả giống nhau (cùng bộ test).
3. Mở rộng bộ nạp Linux để hỗ trợ TLS và các relocation cần cho `std`: tốn công nhất, chỉ làm nếu 1 và 2 không đủ.

**Phạm vi hỗ trợ**
- **Word (`.docx`):** đoạn (`<w:p>`), run (`<w:r>`), đậm/nghiêng/gạch chân, cỡ chữ, màu chữ, căn lề, danh sách cơ bản, bảng (`<w:tbl>`).
- **Excel (`.xlsx`):** nhiều sheet, số, chuỗi (`sharedStrings`), công thức (`<f>`), định dạng số cơ bản, độ rộng cột, gộp ô (`<mergeCells>`).
- **Slides (`.pptx`):** danh sách slide, hộp chữ (`<p:sp>` / `<a:txBody>`), định dạng chữ, toạ độ và kích thước hình khối (đổi `EMU` sang `px` / `pt`: 914400 EMU = 1 inch), màu nền và viền.
- Ngoài phạm vi: macro, nhúng OLE, theme/biểu đồ phức tạp, theo dõi thay đổi. Phần không hiểu thì giữ lại hoặc bỏ có báo, không làm hỏng phần còn lại.
- Điều kiện để làm trọn phạm vi này: lõi phải có bảng trong Word, gộp ô trong Excel và định dạng chữ đủ rộng trong Slides (xem mục 5c).

**Kiểm thử** (`tests/test_ooxml_plugin.py`): đọc file mẫu do công cụ khác tạo (Python `python-docx` / `openpyxl` / `python-pptx` hoặc file cố định trong `tests/data`) và so nội dung; round-trip `native → docx/xlsx/pptx → native`; fuzz file hỏng (ZIP bị cắt, XML sai, "zip bomb": tỉ lệ nén và kích thước giải nén bị chặn, đường dẫn `../` trong ZIP bị từ chối); test panic không xuyên qua ranh giới FFI; chạy được trong sandbox khi đã có Isolate Workspace. Chạy trên cả Windows và Linux.

### 3.9 Thư viện ngoài (quyết định ngày 2026-12-09)

Mặc định tự viết bằng asm; chỉ nhúng mã ngoài khi tự viết quá tốn công hoặc quá rủi ro. Quy tắc:

- Chép **mã nguồn** vào `third_party/<tên>/`, kèm `README.md` ghi phiên bản, nguồn, giấy phép và mọi chỗ đã sửa. Không tải khi build.
- **Không libc.** C chỉ được biên dịch `-ffreestanding`; `shim/` chứa vài header giả, `mem*` và bộ nhớ lấy từ heap của chương trình (`heap_alloc`). Không đưa libc vào `pal/linux`.
- Trình biên dịch: `clang`, hoặc `zig cc` trong gói `ziglang` khi máy không có clang (`build/build.py`). CI Linux cài `clang`; CI Windows dùng `ziglang` đã có trong `requirements.txt`.
- Dữ liệu vào từ file lạ: **kiểm tra kích thước trước khi giải mã** (tối đa 8192 px mỗi cạnh, 16 triệu điểm ảnh), và có test fuzz bằng file hỏng và bị cắt (`tests/test_pictures.py`, `SEMFICE_FUZZ_ROUNDS`).
- Khi mã ngoài sai, ưu tiên sửa nhỏ có chú thích `SEMFICE` và ghi vào README, kèm test hồi quy.

Đã dùng: **`stb_image` 2.34, chỉ PNG và JPEG** (BMP vẫn là mã của mình). Chưa dùng: `miniz` (chỉ khi làm `.docx`/`.xlsx`).

**Không làm:** video (ngoài phạm vi). **Hoãn sau mốc production:** sandbox, Protected View, đối tượng nhúng; hiện chỉ nạp plugin đi kèm bản phát hành.

### 3.10 Định dạng native (quyết định ngày 2026-12-09)

Tên: **`.docf`** (Word), **`.pptf`** (Slides), **`.excf`** (Excel). Các đuôi cũ `.adoc`, `.asld`, `.asht` vẫn mở và lưu như cũ (nội dung không đổi).

Nguyên tắc: file giống ảnh chụp bộ nhớ, để mở file ít bước dịch nhất.

- Số nguyên little-endian, bản ghi kích thước cố định, tham chiếu bằng offset thay vì văn bản cần phân tích.
- Mở file = kiểm tra một lần rồi dùng tại chỗ (mmap), không đọc từng phần tử ra cấu trúc khác.
- Cấu trúc trong file là cấu trúc đang chạy: đối tượng slide 32 byte, từ style 32 bit của Word, chunk 64×64 của Excel.

Hiện trạng: `.docf` và `.pptf` đã gần đúng (chữ UTF-8 liền một khối được piece table dùng thẳng không chép; đối tượng slide chép nguyên cấu trúc 28 byte; từ style ghi đúng như trong bộ nhớ). `.excf`: chunk 64×64 chỉ chứa số và đầy từ 1536 ô (37%) được ghi nguyên mảng giá trị và loại ô (bản ghi `kind 8`) và nạp bằng một lần chép; ghi từng ô vẫn dùng cho chunk thưa, chữ, công thức. Một triệu số: 24 MB → 9,4 MB, mở nhanh gấp 3,4. Còn lại: mmap lazy (chunk trỏ thẳng vào file), và bảng chuỗi để chunk có chữ cũng ghi nguyên được.

## 4. Thiết kế text engine (dùng chung cho Word và textbox PPT)

- **Hai vùng nhớ tuyến tính:**
  - **Original Buffer:** `mmap` thẳng từ file, chỉ đọc.
  - **Add Buffer:** chỉ append, chứa mọi đoạn text được chèn thêm.
- **Struct Piece 32 byte:** `buffer_id`, `offset`, `length`, `style_id`, `line_count` và chỗ dự phòng.
  - Định dạng rich-text gắn qua `style_id`, trỏ vào bảng style đã khử trùng lặp.
- **Gộp mảnh liền kề (coalescing):** gộp các piece kề nhau có cùng buffer, liên tục về offset và cùng `style_id`.
- **Textbox PPT:** dùng **Flat Piece Array** để nằm gọn trong L1 cache.
- **Tài liệu Word dài:** dùng **B-Tree Piece Table**.
  - Mỗi node có 16–32 phần tử, cache sẵn **tổng byte** và **tổng số dòng** của nhánh.
  - Truy xuất theo offset hoặc theo dòng trong O(log₃₂ n).
  - **Đọc đa luồng không cần khóa:** node bất biến, sửa bằng copy-on-write đường đi lên gốc, rồi publish gốc mới bằng một lệnh atomic. Layout và render đọc snapshot.
  - **Undo/redo:** giữ lại các gốc cũ. Thu hồi node bằng epoch-based reclamation.
- **Hệ quả cho định dạng native:** phần text gốc phải nằm liền một khối để mở file chỉ cần mmap và tạo một Piece trỏ vào.

---

## 5. Lộ trình MVP

### Giai đoạn 0: Nền móng
- Repo git, workflow GitHub Actions (build Windows + Linux, chạy test Python).
- Script build NASM + lld cho các target: `win64 exe`, `win64 dll`, `linux elf`, `linux so`.
- Macro: `proc/endproc` (frame pointer, **stack probe** khi frame ≥ 4 KB, unwind info Win64), `struct`, `wcall`, `ASSERT`, kiểm tra căn stack, `GET_TCTX`, khung CPUID dispatch.
- PAL Windows: cửa sổ, framebuffer BGRA 32-bit, chuột, bàn phím (`WM_CHAR` Unicode), resize, file, mmap, thread + TLS slot, **crash handler**.
- PAL Linux:
  - Syscall, file, mmap, `clone` với `CLONE_SETTLS`, **crash handler** (`rt_sigaction` + `sa_restorer` + `sigaltstack`).
  - **Handshake X11:**
    - Đọc `image-byte-order`, danh sách pixmap format (bits-per-pixel, scanline pad), depth và `visual_id` từ SetupResponse.
    - Ưu tiên visual TrueColor 24-bit (pad 32 bpp), có mask đúng BGRX. Chỉ chọn visual 32-bit ARGB nếu thực sự cần trong suốt.
    - Nếu format không khớp thì chuyển đổi pixel khi blit.
  - **BIG-REQUESTS:** bật extension này. Nếu không có, `PutImage` phải chia thành nhiều dải, vì giới hạn mặc định của một request chỉ khoảng 256 KB.
  - **MIT-SHM bắt buộc khi chạy local:**
    - Ưu tiên `ShmAttachFd` với `memfd_create` (hợp với XWayland). Nếu không có thì dùng `shmget`/`shmat` + `ShmAttach`.
    - Chỉ quay về `PutImage` khi server ở xa (SSH forwarding) hoặc extension bị tắt.
    - Chỉ đẩy vùng dirty-rect, không đẩy cả frame.
    - Chờ `ShmCompletion` trước khi ghi đè buffer (dùng double buffer).
  - **Clipboard:** `SelectionRequest`/`SelectionNotify` và **giao thức INCR** cho dữ liệu lớn hơn giới hạn request, ở cả hai chiều gửi và nhận. Target: `UTF8_STRING`, `TARGETS`, sau này thêm định dạng rich-text riêng.
- Core: **ThreadContext/TLS** (mục 3.1), allocator (arena theo thread + free-list), chuỗi UTF-8, mảng động, hashmap.
- Test: `core.dll` / `libcore.so` + pytest gọi qua ctypes. Golden-image: render ra BMP rồi so pixel.
- **Ba cột mốc (mỗi cột mốc phải xanh trên CI cho cả Windows và Linux):**
  - **0.1 — Build + Core + Test:**
    - Xong `inc/` (`proc` có stack probe và unwind info, `struct`, `wcall`, `win_entry`, `GET_TCTX`).
    - Script build NASM + lld sinh được `core.dll` / `libcore.so`.
    - Test pytest/ctypes đầu tiên cho allocator và UTF-8 chạy pass trên GitHub Actions.
  - **0.2 — TLS + Crash handler:**
    - Nhiều thread phụ, mỗi thread đọc đúng `ThreadContext` của mình.
    - Hàm có frame 64 KB chạy **không crash** (kiểm tra stack probe).
    - **Test crash chạy trong tiến trình con riêng** (`crashtest.exe` / `crashtest` build từ asm, pytest gọi bằng `subprocess`). Không gây crash trong tiến trình pytest, vì crash handler của ta sẽ thay handler của Python và giết luôn pytest.
    - **Thread phụ** gọi chuỗi `crash_a → crash_b → crash_c` (đều là hàm không phải leaf, có frame), trong đó `crash_c` ghi vào `0x0`. Log phải có đúng RIP trong `crash_c` và **backtrace đủ 3 tầng** theo đúng thứ tự (đối chiếu với file map/symbol).
    - **Đệ quy vô hạn** (tràn stack thật) trên thread phụ cũng sinh log, nhờ `sigaltstack` / `SetThreadStackGuarantee` riêng của thread đó.
    - Test thread do Python tạo gọi vào `core.dll`/`libcore.so`: `ensure_tctx` tự gắn context, và không làm hỏng TLS của Python/glibc.
    - Trên Windows kiểm tra thêm: WinDbg/x64dbg hiển thị đúng call stack qua code asm (`.pdata` hoạt động).
  - **0.3 — PAL Window:**
    - Mở cửa sổ trên cả 2 OS (Linux dùng X11 + MIT-SHM, có dự phòng `PutImage`).
    - Vẽ hình chữ nhật đi theo chuột, chỉ đẩy dirty-rect.
    - Golden-image test xuất BMP. Trên CI, Linux chạy với Xvfb, Windows chạy offscreen.

### Giai đoạn 1: Đồ họa, chữ và UI toolkit
- **Render Command Buffer** (mục 3.2) làm trước rasterizer. Mọi đoạn code vẽ phía sau đều đi qua buffer này.
- Backend CPU: fill rect, line, bezier bậc 2 và 3, AA theo coverage, alpha blend, clip stack, dirty-rect. Blit bằng SSE2, có thêm đường AVX2.
- **Unicode trong `core/`:**
  - **Chính sách chuẩn hóa:**
    - Văn bản lưu trong Piece Table, file và clipboard luôn ở dạng **NFC**: gọn hơn, tìm chuỗi chuẩn, tương thích với app khác.
    - Mọi đầu vào (dán, mở file, IME) đều chuẩn hóa sang NFC trước khi vào Add Buffer.
    - Khi **gõ Telex/VNI** hoặc **tìm kiếm không phân biệt dấu**: tách tạm grapheme cluster đang xử lý sang **NFD** trên stack (tối đa 8 codepoint), thêm/đổi/xóa dấu, rồi ghép lại thành NFC.
    - Bảng phân rã/ghép: MVP chỉ cần dải Latin và tiếng Việt (rất nhỏ). Khi hỗ trợ full Unicode, bảng nén 2 cấp tốn khoảng vài chục KB.
  - **Grapheme cluster theo UAX #29:** là đơn vị để di chuyển con trỏ, Backspace/Delete và chọn vùng. Không bao giờ xóa mất nửa dấu.
  - **Line Breaking theo UAX #14:** không để dấu câu đứng đầu dòng, xử lý đúng dấu ngoặc, gạch nối và khoảng trắng không ngắt.
  - Thuộc tính Unicode (GCB, LB, kết hợp NFC) để trong **bảng tra 2 cấp nén**, khoảng 8–16 KB cho mỗi bảng. Bảng sinh bằng script Python từ dữ liệu Unicode (UCD), xuất ra file `.inc` cho NASM.
  - Test bằng bộ `GraphemeBreakTest.txt` / `LineBreakTest.txt` chính thức, chạy qua ctypes.
- **String Interning Pool** toàn cục: bảng băm chuỗi trả về `string_id` 32-bit. Dùng chung cho tên font, tên style và text trong ô Excel. So sánh bằng nhau trong O(1).
- TrueType: `cmap`, `glyf`, `loca`, `hmtx`, `kern`. Raster glyph có AA, glyph cache. Quét thư mục font hệ thống.
- Tiếng Việt: chuẩn hóa NFC. **Bộ gõ Telex/VNI tích hợp, bật/tắt được**, chạy song song với IME của OS.
- UI lai: immediate-mode + theme tokens (sáng/tối).
- Widget: button, toggle, split button, combo (chọn font/cỡ chữ), gallery, scrollbar, textbox, dialog, tabs, **ribbon**, hộp chọn file tự vẽ.
- Clipboard: Win32 clipboard và X11 `CLIPBOARD` selection, cho text UTF-8.
- **Hoàn thành khi:** có app demo với ribbon, chuyển được theme, gõ được tiếng Việt; hiển thị giống hệt nhau trên cả 2 OS.

### Giai đoạn 2: Word MVP
- Text engine theo mục 4 (B-Tree piece table).
- Định dạng ký tự: đậm, nghiêng, gạch chân, font, cỡ chữ, màu. Định dạng đoạn: căn lề 4 kiểu, giãn dòng, thụt lề.
- Layout: ngắt dòng theo UAX #14, chia trang A4/Letter, lề trang, zoom.
- Con trỏ và chọn vùng **theo grapheme cluster** (UAX #29), Ctrl+mũi tên nhảy theo từ, copy/cut/paste (chuẩn hóa NFC khi dán), undo/redo, tìm và thay thế.
- File: native `.adoc`, nhập/xuất `.txt`, **xuất PDF** (nhúng subset font).
- **CLI mode:** `word read | edit | export` (mục 3.5).
- **Hoàn thành khi:** soạn, lưu và mở lại được tài liệu tiếng Việt 100 trang có định dạng, không giật lag; xuất PDF đúng.

### Giai đoạn 3: PowerPoint MVP
- Danh sách slide có thumbnail, thêm/xóa/sắp xếp slide.
- Đối tượng: textbox (Flat Piece Array, dùng chung layout với Word), hình chữ nhật, ellipse, đường thẳng, mũi tên.
- Chọn, di chuyển, resize bằng handle, màu nền/viền, z-order.
- Ảnh BMP.
- **Chế độ trình chiếu** toàn màn hình, điều khiển bằng phím hoặc chuột.
- File: native `.asld`, xuất PDF (mỗi slide một trang).
- **CLI mode:** `slides outline | export`.

### Giai đoạn 4: Excel MVP
- **Lưu ô theo chunk:**
  - Hashmap với key là `(row >> 6, col >> 6)`, mỗi chunk chứa **64×64 = 4.096 ô**.
  - Trong chunk lưu **dạng cột (SoA)**:
    - `values[4096]`: `double`, sắp theo cột, nên 64 ô cùng cột nằm liền nhau. `SUM`/`AVERAGE` trên một cột chạy được bằng AVX2 (4 số `double` mỗi lệnh).
    - `types[4096]`: 1 byte mỗi ô (rỗng, số, chuỗi, bool, lỗi, công thức).
    - `present_mask[64]`: bitmask 64-bit cho mỗi cột, bỏ qua ô trống bằng `popcnt`/`tzcnt`.
    - Ô text lưu `string_id` (32-bit, từ String Interning Pool) trong slot `values`.
    - Ô công thức có thêm bảng phụ trỏ tới bytecode.
  - **Lazy:** chỉ cấp phát chunk khi có ô đầu tiên được ghi. Khi mở file thì chỉ nạp/giải nén chunk lúc cần.
  - Một chunk đầy đủ tốn khoảng 37 KB. Nếu sheet rất thưa (nhiều chunk chỉ có 1–2 ô), dùng **chunk dạng nhỏ** (danh sách ô đã sắp xếp), tự nâng lên dạng đầy đủ khi số ô vượt ngưỡng.
  - Range `A1:A1000000` duyệt theo chunk, mỗi chunk là một vòng lặp SIMD liên tục.
- Lưới ảo hóa, đổi được độ rộng cột và chiều cao hàng (cây prefix-sum cho kích thước hàng/cột, vì chỉ số là 32-bit).
- Sửa ô, di chuyển bằng phím mũi tên/Tab/Enter, chọn vùng.
- **Engine công thức:**
  - Tokenizer và parser Pratt, sinh bytecode.
  - Tham chiếu `A1`, `$A$1`, vùng `A1:B10`. Tên cột vượt `XFD` khi cần.
  - Đồ thị phụ thuộc, tính lại theo thứ tự topo, phát hiện tham chiếu vòng.
  - Hàm: `SUM AVERAGE MIN MAX COUNT IF ROUND ABS` và các toán tử `+ - * / ^ & = <> < > <= >=`.
- Chuyển số thực sang chuỗi và ngược lại: MVP dùng thuật toán đơn giản cỡ 15 chữ số. Hàm toán dùng x87 (`fyl2x`, `f2xm1`, `fsin`).
- Định dạng số: chung, số thập phân, phần trăm.
- Copy/paste ô có tự điều chỉnh tham chiếu tương đối.
- File: native `.asht`, nhập/xuất CSV, xuất PDF.
- **CLI mode:** `excel query | eval | convert`.

---

## 5b. Trạng thái triển khai

| Cột mốc | Trạng thái |
|---|---|
| 0.1 Build + core + test | Xong |
| 0.2 TLS + crash handler | Xong |
| 0.3 PAL cửa sổ + Command Buffer | Xong |
| 1 Đồ họa, chữ, UI toolkit | Đang làm: TrueType, rasterizer, glyph cache, `CMD_TEXT`, nạp asset, bộ gõ Telex/VNI, grapheme cluster (UAX #29). Đã có UAX #14. Đã có NFC. Còn: string interning, ribbon (Home/View) + theme sáng/tối. Còn: combo, gallery, dialog, hộp chọn file |
| 2 Word | Đã có: **New/Open/Save/Save as với hộp chọn file tự vẽ**, soạn UTF-8, Telex/VNI, undo/redo, bôi chọn, chuột, clipboard, tìm/thay, **định dạng ký tự + `.adoc`**, xuất PDF giữ định dạng, subset font, đọc ra Markdown, CLI `read/edit/export`. Đã có căn lề đoạn, điều hướng theo từ/trang, double-click, thanh cuộn, đếm từ. Đã có màu chữ, danh sách, giãn dòng, zoom. Đã có B-Tree piece table copy-on-write + epoch. Chưa có chọn font, thụt lề, chế độ xem trang |
| 3 PPT | Đã có `slides` lát cắt đầu. Chưa có đường thẳng, mũi tên, ảnh, PDF |
| 4 Excel | Chưa |

Còn nợ từ giai đoạn 0:
- X11: display qua TCP (SSH forwarding), visual khác BGRX 24/32-bit, `ShmAttachFd`, định dạng clipboard rich-text.
- Crash log chưa ghi thanh ghi XMM.
- `ThreadContext` của thread bên ngoài (Python) chưa được giải phóng khi thread kết thúc.
- AVX2 và CPUID dispatch chưa cần dùng.

Điểm phát hiện khi làm:
- Mọi `PROC` luôn push `rbp rbx r12-r15`, nên prologue và unwind info cố định.
- X server có thể chỉ mở **abstract socket** (ví dụ Xvfb trong WSL): thử abstract trước, rồi tới `/tmp/.X11-unix`.
- Repo dùng **SHA-256**, `actions/checkout` chưa hỗ trợ nên CI checkout thủ công.

---

## 5c. Production-Ready MVP: trạng thái

Không làm: SmartArt, WordArt, PivotTable, Track Changes, Mail Merge, macro VBA, animation phức tạp.

Ký hiệu: ✅ có và có test · 🟡 có một phần · ⬜ chưa có.

| Hạng mục | Đã có | Còn thiếu |
|---|---|---|
| ✅ Lõi Word | B-Tree piece table (CoW + epoch), cache dòng theo đoạn; ~1,2 ms/phím ở 113 trang (`word bench`, máy desktop) | Vẫn chép và băm toàn văn bản mỗi phím: tăng tuyến tính theo độ dài (~1,4 ms ở 169 trang) |
| ✅ AVX2 | Pha alpha, `SUM`/`AVERAGE`, dispatch bằng CPUID | |
| 🟡 File picker | Windows `GetOpen/SaveFileNameW` + `OFN_NOCHANGEDIR`; Linux tự vẽ (`getdents64` + `stat`) | Linux dùng `statx` |
| ✅ Giao diện chung | Ribbon có icon vector, Quick Access Toolbar, Backstage + Plugin Manager, theme sáng/tối, nút bộ gõ ở thanh trạng thái cả 3 app | (Zoom ở thanh trạng thái đã có ở cả 3 app) |
| 🟡 Word: trang | A4/Letter, lề, trang trên nền xám có viền và bóng, thước kẻ (kéo để chọn 1 trong 3 mức lề), thanh trạng thái đầy đủ, ngắt trang `Ctrl+Enter` | |
| 🟡 Word: định dạng | B/I/U, cỡ, màu, 4 kiểu căn lề, giãn dòng, thụt lề, danh sách | Dropdown font (có danh sách cỡ chữ; font cả tài liệu chọn ở tab View) |
| 🟡 Word: soạn thảo và file | UAX #29, undo, tìm/thay (tô sáng mọi kết quả), highlight, ảnh BMP/PNG/JPEG trên dòng riêng (lưu trong `.adoc`, có trong PDF), `.adoc`, `.txt`, PDF | (Bảng đã có ở mức hàng một dòng, ô rộng cố định; chưa có ô nhiều dòng, gộp ô, đổi độ rộng cột) |
| 🟡 Slides: quản lý | Thumbnail đánh số, thêm/xoá/nhân bản, kéo thả sắp xếp | (Bố cục tiêu đề/nội dung và ghi chú diễn giả đã có; nền chung cho cả bộ đã có; chưa có mẫu bố cục chung) |
| 🟡 Slides: đối tượng | Textbox, rect, ellipse, line, arrow, ảnh BMP/PNG/JPEG, 8 handle, thứ tự lớp | (Họ font cả tài liệu chọn bằng nút Next font; đã có serif/sans, bullet, B/I/U, cỡ chữ, căn lề, hình chữ nhật bo góc, màu nền và màu viền) |
| ✅ Slides: chiếu và file | Chiếu toàn màn hình (`F5` / `Ctrl+R`), `.asld`, PDF | |
| 🟡 Excel: lưới | Lưới 32-bit, đổi cỡ cột/hàng | (đã có Freeze Panes, gộp ô, gộp ô, thanh cuộn, auto-fit cột, Name Box và `✕ ✓ fx`) |
| 🟡 Excel: định dạng | Đậm, nghiêng, căn ngang, màu, `0.00`, `#,##0`, `0%`, tiền tệ, ngày, tăng/giảm số lẻ | Font từ danh sách (đã có serif/sans, căn dọc, cỡ chữ 4 mức, wrap, gạch chân, viền và gộp ô; gộp ô còn để đường lưới cắt ngang) |
| 🟡 Excel: công thức | `$A$1`, dán tương đối, `SUM AVERAGE MIN MAX COUNT IF ROUND ABS`, `&`, `COUNTA AND OR CONCAT VLOOKUP XLOOKUP`, phát hiện vòng | (đã có fill handle kéo xuống/sang phải) |
| ✅ Excel: dữ liệu | Average, Count, Sum trên thanh trạng thái; Sort A-Z/Z-A (giữ dòng tiêu đề, tối đa 65.536 ô) | |
| 🟡 Excel: file | `.asht`, `.csv`, PDF | Nạp lười chunk: chưa cần, đo ngày 2026-12-09 mở 500 000 ô trong 0,4 s (số, 12 MB) và 0,8 s (chữ, 14 MB); làm khi vượt vài triệu ô (PDF đã vừa chiều ngang khi chỉ rộng hơn trang tới 1,7 lần) |
| 🟡 CLI | `read/edit/export`, `outline`, `query/eval/convert`, `plugin list/enable/disable` | `plugin install` |
| 🟡 Plugin | HostAPI (nút lệnh, chèn chữ, selection, màu theme), plugin PDF | Hoãn sau mốc production: widget chung, đối tượng nhúng, sandbox, Protected View |
| 🟡 Test | Lõi, CLI, golden Word/Slides/ribbon, Windows + Linux | Golden giao diện đầy đủ cho cả 3 app |

### Báo cáo kiểm thử và kích thước (v0.78.0, 2026-12-09)

| Hạng mục | Windows | Linux (WSL, Xvfb) | CI |
|---|---|---|---|
| `pytest` toàn bộ (lõi, 3 app, CLI, golden, fuzz ngắn) | 922 pass, 5 skip | 924 pass, 3 skip | xanh (Windows và Linux) |
| Test lỗi | 0 | 0 | 0 |

Test bỏ qua là các test cần thư viện ngoài tùy chọn (`pypdf` ở máy không có) hoặc chỉ chạy trên một hệ.

| Nhị phân | Windows (byte) | Linux (byte, bản debug có symbol) |
|---|---|---|
| `word` | 203 264 | 503 128 |
| `excel` | 158 720 | 367 544 |
| `slides` | 181 760 | 450 784 |
| lõi (`core.dll` / `libcore.so`) | 210 432 | 499 208 |
| plugin `pdf` | 39 424 | 82 104 |
| plugin `tools` | 4 096 | 4 616 |
| `assets/` (font Noto, bảng Unicode) | 5,5 MB dùng chung | |

Kích thước Linux lớn hơn vì bản dựng mặc định còn giữ thông tin gỡ lỗi; chưa có bước `strip` cho bản phát hành.

Sandbox (`seccomp-bpf` / Job Object) là ranh giới bảo mật: cần người rà soát trước khi tin cậy nó với plugin lạ, kể cả khi test đã xanh.

## 6. Giai đoạn nâng cao (sau MVP)

### Chung

- **Plugin OOXML bằng Rust** (`.docx`, `.xlsx`, `.pptx`) và **đóng gói plugin lai** có manifest: đặc tả ở mục 3.12 và 3.11. Thứ tự: manifest và bộ đọc PE/ELF trước, sandbox, rồi plugin OOXML (cần bảng Word, gộp ô Excel trong lõi).
- **GPU là chính, CPU làm dự phòng:** trừu tượng hóa backend render, chọn D3D11/OpenGL hoặc Vulkan. Nếu khởi tạo GPU lỗi thì tự chuyển sang CPU.
- DEFLATE/inflate, ZIP, XML parser, để **đọc rồi ghi** `.docx` / `.pptx` / `.xlsx`.
  - Khi ghi `.xlsx` phải **cảnh báo** nếu dữ liệu vượt 1.048.576 × 16.384.
- In qua API của OS: GDI print trên Windows, CUPS/IPP trên Linux.
- Ảnh PNG và JPEG baseline.
- Autosave, khôi phục sau crash, template.
- Kiểm tra chính tả Anh/Việt.
- HiDPI, DPI riêng cho từng màn hình.
- Wayland (`wl_shm`).
- Đa luồng: layout, render và tính lại công thức dựa trên snapshot không khóa.
- Text shaping phức tạp (Ả Rập, Ấn Độ, Thái), RTL, CJK, emoji màu.
- macOS: PAL Cocoa (`objc_msgSend`), sau đó port AArch64.

### Word
Bảng, style, header/footer, số trang, bullet/numbering, ảnh có text wrap, chú thích cuối trang, mục lục, track changes, comment.

### PPT
Master/layout, hiệu ứng chuyển slide, animation (dùng GPU), speaker notes, chế độ presenter, biểu đồ và bảng.

### Excel
Nhiều sheet và tham chiếu giữa các sheet, thêm hàm (`VLOOKUP`/`XLOOKUP`, `SUMIF(S)`, ngày giờ, chuỗi), sort, lọc theo giá trị ô (từ 0.91; còn danh sách giá trị chọn nhiều), conditional formatting, **biểu đồ** cột, đường, tròn và đổi cỡ đã có (từ 0.85); còn tiêu đề, trục tên, biểu đồ trong Slides, định dạng số tùy biến, đổi float↔string sang Ryu.

---

## 7. Rủi ro và cách giảm thiểu

| Rủi ro | Cách giảm thiểu |
|---|---|
| Khối lượng code asm rất lớn | Đầu tư macro từ giai đoạn 0. Giữ ABI nội bộ thống nhất. Mỗi module có header mô tả hàm |
| Khó debug | Bật debug info (cv8/dwarf), `ASSERT` trong bản debug, dùng x64dbg/WinDbg/gdb |
| Regression ở phần render | Golden-image test trong CI |
| Bug ở parser (TTF, công thức, file) | Fuzz bằng Python (hypothesis) qua ctypes |
| B-Tree đa luồng sai bộ nhớ | Copy-on-write bất biến cộng epoch reclamation. Stress test đa luồng trong CI |
| IME trên Linux X11 | Bộ gõ Telex/VNI tích hợp |
| OOXML phức tạp | MVP chỉ dùng native. Khi làm OOXML thì làm phần đọc trước, phần ghi sau |
| Phụ thuộc vào GPU | Luôn giữ được đường render CPU. Code vẽ chỉ biết đến Command Buffer |
| Crash do stack > 4 KB trên Windows | Stack probe tự động trong macro `proc` |
| Crash không để lại dấu vết | Crash handler ghi log thanh ghi và backtrace RBP, có unwind info Win64 |
| Xóa mất nửa dấu, ngắt dòng sai | UAX #29 / UAX #14, test bằng bộ test chính thức của Unicode |
| X11 chậm hoặc cắt cụt dữ liệu | MIT-SHM + BIG-REQUESTS + INCR, chỉ đẩy dirty-rect |
| Excel tốn bộ nhớ khi sheet thưa | Hai dạng chunk (nhỏ/đầy đủ), cấp phát lazy |

---

## 8. Việc cần làm ngay

1. `git init`, tạo cấu trúc thư mục, `.gitignore`, LICENSE.
2. **Cột mốc 0.1:** macro `inc/`, script build NASM + lld (exe + dll/so), core allocator + UTF-8, test pytest/ctypes, workflow GitHub Actions.
3. **Cột mốc 0.2:** ThreadContext/TLS cho cả 2 OS, crash handler, test crash (null, tràn stack, thread phụ).
4. **Cột mốc 0.3:** PAL cửa sổ Windows (GDI) và Linux (X11: chọn visual/format, BIG-REQUESTS, MIT-SHM), dirty-rect, golden-image test.
