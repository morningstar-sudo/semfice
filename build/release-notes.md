Early development build of semfice, an office suite written in x86-64 assembly.

**Included:** `word`, a first slice of the word processor — plain UTF-8 text,
built-in Telex/VNI (`Ctrl+E`), selection, undo/redo, mouse, clipboard
(`Ctrl+C` `Ctrl+X` `Ctrl+V`), `Ctrl+S` to save. The cursor and Backspace
move by whole characters (UAX #29), including decomposed accents and emoji.
Find and replace: `Ctrl+F` / `Ctrl+H`, `Enter` for the next match, `Tab` to
switch field, `Ctrl+A` to replace all, `Esc` to close. A file that cannot be
opened now says so instead of closing.

**Ribbon** with Home and View tabs, light and dark theme (`Ctrl+T`).

**Formatting:** bold, italic, underline and six sizes (`Ctrl+B` `Ctrl+I`
`Ctrl+U` `Ctrl+G` `Ctrl+K`). It is saved in `.adoc` files; other files are
saved as plain text. PDF export does not include formatting yet.

**PDF export:** `Ctrl+P` writes `<name>.pdf` (A4). The whole font is
embedded, so files are about 600 KB.

**Command line** (no window, for scripts and agents):
`word read FILE`, `word edit FILE FIND REPLACE`, `word export FILE OUT.pdf`.

**Not yet:** paragraph alignment, page view, slides, spreadsheet.

On Linux, copied text is lost when `word` closes unless a clipboard manager
is running (normal X11 behaviour).

Unzip and run `semfice/word <file>`. Keep the `assets` and `plugins` folders
next to it.
Linux needs an X server (XWayland works); no other libraries are required.
Verify downloads with `SHA256SUMS`.
