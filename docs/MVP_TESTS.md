# Ma trận chức năng và test MVP

Mỗi mã test là một hàm pytest, chạy trên GitHub Actions cho Windows và Linux.
**Đạt** = có test thật và đang pass. **Một phần** = pass cho phần đã có, phần còn lại ghi rõ. **Chưa** = test bị `skip` kèm lý do (CI in lý do bằng `-rs`), không có gì giả pass.

## Giai đoạn 0: nền móng

| ID | Test | Trạng thái | File | Ghi chú |
|---|---|---|---|---|
| T0.1 | Giữ thanh ghi qua ranh giới ABI | Đạt | `test_stage0.py` | Tự đặt giá trị canh vào thanh ghi rồi gọi hàm export bằng ABI của OS |
| T0.2 | Frame 64 KB | Đạt | `test_stage0.py` | Cả trên thread mới |
| T0.3 | Free-list và Arena | Đạt | `test_stage0.py` | Heap căn 16 byte; arena căn tới 4096 |
| T0.4 | TLS cô lập giữa các thread | Đạt | `test_stage0.py` | |
| T0.5 | Crash null 3 tầng | Đạt | `test_crash.py` | |
| T0.6 | Tràn stack thật | Đạt | `test_crash.py` | |
| T0.7 | Framebuffer, dirty-rect, golden | Đạt | `test_window.py`, `test_render.py` | Đọc lại pixel từ màn hình; cả đường `PutImage` |
| T0.8 | Clipboard 1 MB | Đạt | `test_clipboard.py` | Đối chiếu với `xclip` / PowerShell; chỉ chạy trên CI |

Khác với danh sách chức năng đề ra:
- X11 chưa dùng `BIG-REQUESTS` (chia dải `PutImage`) và dùng `shmget` thay vì `memfd_create` + `ShmAttachFd`.
- Windows dùng `SetDIBitsToDevice` thay cho `StretchDIBits`.
- Chưa có arena riêng gắn sẵn cho từng thread (`ThreadContext.scratch_arena` còn trống).

## Giai đoạn 1: đồ họa, Unicode, bộ gõ, UI

| ID | Test | Trạng thái | File | Ghi chú |
|---|---|---|---|---|
| T1.1 | SSE2 và AVX2 khớp nhau | Đạt | `test_stage1.py` | Phần pha alpha của hình chữ nhật; chọn đường bằng CPUID + `xgetbv` |
| T1.2 | UAX #29 | Đạt | `test_grapheme.py` | Bộ test chính thức Unicode 16.0 |
| T1.3 | UAX #14 | Đạt | `test_stage1.py` | Toàn bộ 16.672 ca của `LineBreakTest.txt` 16.0. Word đã dùng; plugin PDF vẫn ngắt theo khoảng trắng |
| T1.4 | Telex và VNI | Đạt | `test_stage1.py`, `test_ime.py` | |
| T1.5 | String Interning Pool | Đạt | `test_stage1.py` | |
| T1.6 | Golden rasterizer + TTF | Đạt | `test_stage1.py`, `test_gfx.py` | Tiếng Việt, ellipse, Bézier bậc 2/3, góc bo, alpha, clip: giống từng byte trên hai OS |
| T1.7 | Ribbon hai theme, hover | Đạt | `test_stage1.py` | So pixel thay vì hash command buffer |

Văn bản được chuẩn hoá NFC khi gõ, dán và mở file (`test_nfc.py` đối chiếu với `unicodedata`).

Word: `Ctrl+D` trong thanh tìm để bỏ qua dấu.

Chức năng còn thiếu: so hash dirty-rect, `kern`, quét font hệ thống, split button / combo / gallery / textbox widget.

## Giai đoạn 2: Word

| ID | Test | Trạng thái | File | Ghi chú |
|---|---|---|---|---|
| T2.1 | Stress B-Tree piece table 50.000 thao tác | Đạt | `test_word.py` | Kiểm tổng byte/dòng/piece ở mọi node và độ sâu đều; các snapshot cũ giữ nguyên. Dùng `random` (3 seed) thay cho `hypothesis` |
| T2.2 | CoW và epoch reclamation | Đạt | `test_word.py` | 4 thread đọc trong khi 1 thread sửa; node bị loại chỉ được giải phóng khi không còn reader. Các ứng dụng chưa đọc trên thread nền |
| T2.3 | Undo/redo, xoá theo cụm ký tự | Đạt | `test_word.py` | |
| T2.4 | 100 trang `.adoc` dưới 100 ms, đọc ra Markdown | Đạt | `test_word.py` | `word read FILE --markdown`: tiêu đề (theo cỡ chữ), danh sách, đậm, nghiêng |
| T2.5 | Xuất PDF, subset font | Đạt | `test_word.py` | Chỉ giữ glyph được dùng; kiểm checksum và đường nét bằng `fontTools` |

Đã có chế độ xem theo trang A4 (tab View), ngắt trang khớp PDF với chữ cỡ thường.

Chọn được Noto Sans hoặc Noto Serif (nút Serif), nhúng subset vào PDF.

Chọn được khổ A4 / Letter và lề hẹp / thường / rộng, lưu trong `.adoc`.

Đọc font TrueType và OpenType/CFF (`.otf`) của hệ thống (chưa hỗ trợ CFF kiểu CID-keyed và CFF2; font CFF được nhúng nguyên file vào PDF): chọn font cho cả tài liệu (View → Font), `word fonts` liệt kê.

Chức năng còn thiếu: font riêng cho từng đoạn chữ.

CLI có `--json`: `word read`, `excel query`, `slides outline`.

Hiệu năng: dòng của từng đoạn được cache theo băm nội dung + style, mỗi phím chỉ dàn lại đoạn vừa đổi (300 lần dàn trang tài liệu 3.000 đoạn: từ ~6 s xuống ~0,2 s, bản debug). Mở lần đầu vẫn dàn toàn bộ.

## Giai đoạn 3: Slides

| ID | Test | Trạng thái | File | Ghi chú |
|---|---|---|---|---|
| T3.1 | Thao tác slide và đối tượng | Đạt | `test_slides.py` | Textbox, chữ nhật, ellipse, đường thẳng, mũi tên (kéo hai đầu), ảnh BMP 24/32-bit không nén, 8 handle, thứ tự lớp, đổi chỗ slide. Kiểm qua script thay vì `ctypes` |
| T3.2 | `.asld`, golden, PDF | Đạt | `test_slides.py` | Lưu/mở, `outline`, `render` + golden, `slides export` / `Ctrl+P` (một trang 960×540 cho mỗi slide, chữ chọn được, font subset) |

## Giai đoạn 4: Excel

| ID | Test | Trạng thái |
|---|---|---|
| T4.1 | Chunk 64×64 và nâng cấp | Đạt |
| T4.2 | Toạ độ 32-bit, cột quá `XFD` | Đạt |
| T4.3 | `SUM` / `AVERAGE` AVX2 | Đạt (đúng `math.fsum` tới 1e-12; một `SUM` 1 triệu ô ~2 ms; test cho phép 25 ms cho cả hai hàm trên máy CI) |
| T4.4 | Đồ thị phụ thuộc, tham chiếu vòng | Đạt (tính lại toàn bộ công thức sau mỗi thay đổi) |
| T4.5 | Dán công thức tương đối | Đạt |
| T4.6 | `excel eval` và CSV | Đạt (100.000 dòng; không mở cửa sổ) |

Đã có thêm: kéo đổi độ rộng cột (lưu trong `.asht`), xuất PDF A4 ngang (`excel export`, `Ctrl+P`), chèn / xoá hàng cột (công thức tự dịch tham chiếu, undo được), định dạng ô (đậm, nghiêng, căn lề, màu chữ, màu nền, `0.00` / `#,##0` / `0%`).

Đã có nhiều sheet (tối đa 32; thêm/xoá undo được) và công thức tham chiếu sheet khác (`Sheet2!A1`).

Đặt tên sheet bằng double-click vào tab; công thức đổi theo.

Chức năng còn thiếu: mở file theo kiểu lazy mmap.

Đính chính cho T4.2: cột thứ 50.000 có tên **`BUYB`** (`BWRP` là cột 51.184).

## Cập nhật ảnh golden

Chỉ khi cố ý đổi giao diện: chạy `SEMFICE_UPDATE_GOLDEN=1 python -m pytest`, **mở ảnh ra xem**, rồi mới commit `tests/golden/`.
