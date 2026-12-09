Early development build of semfice, an office suite written in x86-64 assembly.

**Recovery of unsaved work** in Word, Excel and Slides: about once a minute, while there are changes, the program writes a copy to the settings folder
(`recovery-<program>.*`); a normal exit, or a minute with everything saved, removes it. If the program is started with no file after a crash or
a power cut, the copy comes back under its own name, marked as not saved.

**`slides` find and replace in the speaker notes**: the notes of each slide come after its objects; a match there takes you to the slide and
puts the cursor in the notes (typing goes on there); replace changes them too, in the same undo step.

**`excel` filter undo**: Filter by cell and Show all rows are undo steps now (Ctrl+Z shows or hides the rows again, Ctrl+Y redoes).

**Right click menus** in Word (Cut, Copy, Paste, Find, Replace), Excel (Cut, Copy, Paste, insert and delete rows and columns, merge, filter) and
Slides (Cut, Copy, Paste, bring to front, send backward, new slide): the object or cell under the pointer is chosen first (a selection is kept
as it is); a click elsewhere, a key or the wheel closes the menu. Windows now delivers the right button to the programs.

**`slides` find and replace** (Ctrl+F, Ctrl+H, or the two buttons on the View tab): the bar over the left of the status bar works as in Excel. Enter goes to the
next object (slide by slide, round to the first) whose text has the words, case ignored for A-Z; with Ctrl+H, Tab switches to the replacement,
Enter replaces in the chosen object and goes on, Ctrl+A replaces in every object as one undo step, Esc closes.

**`word` web addresses**: an address that begins with http:// or https:// is underlined in blue, and Ctrl+click opens it in the browser
(Windows: `ShellExecuteW`; Linux: `xdg-open`). Brackets, quotes and punctuation round an address are not part of it. Only http and https
addresses are ever opened. Nothing is stored: any address typed or pasted in the text is one.

**`word` header and footer** (View tab, Header / Footer): a line of text over every page and under it, typed in a bar at the foot of the
window (Enter keeps it, Esc too; an empty text takes it away). Shown in page view and in the PDF, kept in the file (`.docf` blocks `HEAD` and
`FOOT`). With a footer the page number moves to the right. The PDF plugin gained a slot (`set_marks`). Theme and Input method are
icon-only buttons now, to make room.

**`word` page numbers** (View tab, Page numbers): the number of each page at the foot, centred, in page view and in the PDF; kept in the file
(`.docf` block `PGNO`). Files with page numbers cannot be opened by earlier versions.

**`excel` filter by cell** (Insert tab, Filter by cell / Show all rows): with the cursor on a cell under the first row, the rows whose text in that
column differs are hidden (a second filter narrows the first); the arrow keys pass over hidden rows, the PDF leaves them out, and the file keeps them
(`.excf` record kind 14, runs of rows). Inserting or deleting rows shows every row again. (Undo is in 0.97.) The first
million rows can be hidden.

**Recent files** on the File page of Word, Excel and Slides: the six files opened or saved last, newest first, one click to open (the
program asks about unsaved changes first). Kept in `recent.txt` in the settings folder; only a program with a window writes it.

**PDF font names**: two faces of one document that carry the same PostScript name (a family chosen with the serif switch on top) get a number
after the name, so every embedded font is told apart.

**Keyboard shortcuts on the File page** of Word, Excel and Slides: the page that opens with the File tab lists the shortcuts of that program.

**`excel` portrait or landscape pages** (View tab, Portrait / Landscape): the PDF of a sheet uses A4 either way; the choice is kept in the file
(`.excf` record kind 13). A sheet a little too wide for the page is still scaled to fit across.

**`excel` pie charts and chart size** (Insert tab: Pie chart, and Larger / Smaller for the chosen chart; a click on the ribbon keeps it chosen).

**`excel` charts** (new Insert tab: Column chart, Line chart): select the cells (labels in the first column, a first row of text names the
series), press the button, and a chart hangs beside the data. It scales to round numbers, draws a legend for several series, follows the
zoom, can be dragged to another cell, deleted with Delete, and is in the PDF. Kept in `.excf` as record kind 12; files with charts
cannot be opened by earlier versions. Up to 16 charts, 40 labels and 6 series each; no pie charts, resizing or titles yet.

**`excel` find and replace** (Ctrl+F, Ctrl+H or the two buttons on Home): a bar over the left of the status bar. Enter goes to the next cell
whose text has the words (letters A-Z match in either case; formulas are searched as typed), round to the first; Ctrl+H adds a
replacement field (Tab switches): Enter replaces in the cell and goes on, Ctrl+A replaces in every cell as one undo step, Esc closes.
The row and column buttons of Home are icon-only now, to make room.

**`slides` copy, cut and paste** (Ctrl+C, Ctrl+X, Ctrl+V and the Home tab): an object is copied with its formatting and text, pasted a little lower and to
the right; the text also goes to the system clipboard, so it can be pasted into Word or a text box; while typing, copy takes the box's text
and paste inserts the clipboard at the caret. Paste, Cut, Copy, New slide are icon-only buttons now.

**`excel`**: the letters of the selected columns and the numbers of the selected rows are tinted.

**`slides` background** (View tab, eight swatches): one light colour behind every slide, in the editor, thumbnails, show and PDF; a trailing
`BACK` block in `.pptf` (after `NOTE` and `FONT`). Decks with a coloured background cannot be opened by earlier versions.

**`excel` headers select**: a click on a column letter or a row number selects the whole column or row (the used part, or what the
screen shows if that is more), dragging along the letters or numbers selects several, the corner selects everything.

**Font family for Excel and Slides** (View tab, Choose font): a list of the installed families (the built-in Noto Sans first) opens
under the ribbon; click one, or click elsewhere to close it; the whole document uses it (cells and shapes without the serif switch), the name is kept in the file
(`.excf` record kind 11, a trailing `FONT` block in `.pptf`, as in Word's `.docf`) and the PDF embeds it when its licence allows.
Files that name a font cannot be opened by earlier versions.

**`slides` layouts** (Home tab, Layout): one button adds a centred bold title, the other a title and a bulleted body, as empty
text boxes that say "Click to add text" in the editor (never in the PDF, the show or the thumbnails).

**`excel` serif text** (Home tab): a cell can use the serif family; also in the PDF. Style bit 0x2000000, so such files cannot be
opened by earlier versions.

**`slides` serif** (Format tab, Serif): a shape or text box can use the serif family (the same fonts as Word),
also in the PDF. Decks that use it cannot be opened by earlier versions.

**`word read --markdown`** writes the rows of a table as a Markdown table (the first row is the header).

**`word` tables** (Home tab, Table; Tab and Enter): a paragraph with tabs in it is a row, drawn as cells 120 px wide with
borders; Tab goes to the next cell (the last one adds a row), Enter adds a row, Enter on an empty row leaves the table.
Rows are one line high and are not wrapped; the text stays plain tab-separated text in `.docf`, `.txt` and the PDF.

**`excel` vertical alignment** (Home tab, Align top/middle/bottom): where text sits in a tall or merged cell;
wrapped text always starts at the top. Style bits 0x1800000, so such files cannot be opened by earlier versions.

**`slides` bullets** (Format tab, Bullets): a dot in front of every paragraph of a text box or shape, with the
following lines of a long paragraph hanging under the text; also in the PDF. Decks with bullets cannot be opened by earlier versions.

**`slides` outline colour** (Format tab): a rectangle, rounded rectangle or ellipse can have a 2 px outline in any of the eight
palette colours, or none; it shows in the PDF too. Decks with outlines cannot be opened by earlier versions.

**`excel` PDF fits the width**: a sheet up to about 1.7 times the page width is scaled (down to 60%) so its columns
share one page across; wider sheets still continue on further pages as before.

**`slides` zoom** (status bar, 75% to 200% of the fitted slide): zoomed in, the wheel scrolls the slide
up and down and the view follows the chosen object sideways; at 100% or less the wheel changes slides as before.

**`excel` zoom** (status bar, 75% to 200%): column widths, row heights and cell text scale together;
the file keeps the sheet's own sizes, and printing/PDF ignore the zoom.

**`excel` text size per cell** (Home tab, Larger/Smaller text): four steps (11, 14, 18, 24 px), the row grows to fit;
wrapped text uses the cell's size. Style bits 0x600000, so such files cannot be read by earlier versions.

**`excel` wrap text** (Home tab, Wrap text): long text continues on further lines, breaking at spaces;
the row grows to fit when it is switched on. Style bit 0x100000, so files with wrapping cannot be read by earlier versions.

**`excel` merged cells** (Home tab, Merge): the selection becomes one cell as large as the range;
clicking any part of it picks the first cell; pressing again splits it. Stored as `.excf` record kind 10;
hidden cells keep their text. Known limits: grid lines still cross a merge, keyboard moves can enter hidden cells.
Files with merges cannot be opened by earlier versions.

**`excel` Freeze Panes** (View tab): keeps the rows above and the columns left of the cursor on screen
while the rest scrolls; saved with the sheet. Files with frozen panes cannot be opened by earlier versions.

**`.excf` closer to memory:** a 64 x 64 chunk of numbers that is at least a third full is saved as
the program holds it and loaded with one copy: a million numbers take 9.4 MB instead of 24 MB and open
about 3 times faster. Such files cannot be opened by earlier versions; older files open as before.

**File names:** native files are now `.docf` (word), `.pptf` (slides) and `.excf` (excel). The old
`.adoc`, `.asld` and `.asht` still open, and word saves a `.adoc` with its formatting as before.

**`slides` speaker notes:** an area below the slide (click it and type; up to 1000 bytes a slide;
no Telex in it yet). Saved at the end of the `.asld`, copied when a slide is duplicated, shown by
`slides outline`. Decks with notes cannot be opened by earlier versions.

**`word`:** a Size list on Home (12 to 44 pixels) for the selection or the next typing.

**`excel` cells:** underline and borders (Format tab). Files that use them cannot be opened by
earlier versions.

**Input method button** (`EN`, `VI - Telex`, `VI - VNI`) at the right of the status bar of
`excel` and `slides` too.

**`slides` text:** a Format tab: bold, italic, underline, larger and smaller, and left, centre
or right, for the selected text box or shape (the whole text of it). Decks that use them
cannot be opened by earlier versions.

**`slides`:** rounded rectangle (Home, Insert). A deck that has one cannot be opened by
earlier versions.

**`excel`:** fill handle: drag the small square at the corner of the selection down or to
the right to copy it (relative references move; one undo step).

**`excel`:** double-click the border of a column letter to make it as wide as its text.

**`excel`:** scrollbars, vertical and horizontal: click the track or drag the thumb.

**`excel` formats:** Format tab: currency, date (dd/mm/yyyy), and one digit more or fewer
after the point (also for 0.00, #,##0 and 0%). Files that use them cannot be opened by
earlier versions.

**`excel`:** the formula bar has a name box, cancel, accept and fx buttons.

**`word` pictures:** Home, Insert, Picture (BMP, PNG or JPEG). A picture sits on a line
of its own, is kept inside the `.adoc` file, follows undo, and is in the PDF. A
document with pictures cannot be opened by earlier versions; saving as `.txt` leaves
them out.

**Pictures:** `slides` takes PNG and JPEG (also progressive, greyscale and with
transparency, laid over white) as well as BMP. A deck with such pictures cannot be
opened by earlier versions. Decoding uses stb_image (MIT or public domain), with
limits on size; pictures bigger than 8192 pixels a side are refused.

**`excel`:** Sort A-Z and Z-A by the cursor's column: the selected rows, or the
block around the cursor with its header row left in place.

**`slides`:** numbered thumbnails; drag one to move that slide; duplicate a slide
(button or `Ctrl+J`).

**`word`:** `Ctrl+Enter` starts a new page; a highlight button; while the find
bar is open every match is shaded. A `.adoc` file with highlighting cannot be
opened by earlier versions.

**Faster typing in long documents:** about 1.2 ms a key at 113 pages (it was
over twice that). New: `word words FILE` and `word bench FILE`.

**Keys and statistics:** `F5` starts the slide show; in a `.adoc` document `Tab`
at the start of a paragraph indents it (`Backspace` there goes back); selecting
numbers in `excel` shows Average, Count and Sum.

**`excel` functions:** `COUNTA`, `AND`, `OR`, `CONCAT`, `VLOOKUP` (exact or
sorted) and `XLOOKUP` (exact, with a value for "not found"), and the error
`#N/A`.

**`word`:** opens showing pages (white sheets on a grey desk, at 75%) with a
ruler; drag a margin mark on it to choose narrow, normal or wide margins. The
status bar has the input method button, `Page X of Y`, the word count, a page
view switch and zoom with a slider.

**File tab (all three programs):** now a panel with New, Open, Save, Save As,
Export PDF, a Plugins page that turns plugins on and off, and the light/dark
theme. `Esc` goes back.

**Interface (all three programs):** ribbon buttons have drawn icons, and Save,
Undo and Redo are always at the right end of the tab row. Buttons shown as an
icon only give their name when the pointer is on them.

**Fonts:** installed OpenType fonts with CFF outlines (`.otf`) can now be
chosen; they are embedded whole in exported PDFs. CID-keyed fonts (mostly CJK)
and CFF2 are not supported.

**Under the hood:** text is now held in a copy-on-write B-tree, so editing
and undo stay fast in large documents.

**`slides`:** pictures (ribbon, Picture: uncompressed 24 or 32 bit
BMP; stored inside the `.asld` and in the PDF). PDF export (`Ctrl+P`, File tab or
`slides export FILE OUT.pdf`), one page per slide, as on screen. Lines and arrows (ribbon; drag either end, nearly level
snaps to level). Text in an ellipse now stays inside it.

**New in `excel`:** several sheets in one file (tabs at the bottom, `+` and
`-`), `excel eval --sheet N`. Files with more than one sheet need this version.

**New in `excel`:** drag a border between row numbers to change a row's height.

**New in `word`:** `Ctrl+D` in the find bar ignores accents, so `tieng` finds
`Tiếng` and `duong` finds `Đường`. Off by default; replace follows it.

**Text is now stored in Unicode form C** in all three programs: decomposed
text (from macOS or some web pages) and separately typed tone marks are
combined. A decomposed plain text file is saved back composed.

**New:** `--json` for `word read`, `excel query` and `slides outline`.

**Fixed:** choosing a document font (0.33, 0.34) also changed the font of the
ribbon and status bar. **New:** fonts inside `.ttc` collections are read.

**Add-ins:** plugins can add commands to `word` (View, Add-ins); the bundled
`tools` plugin quotes the selection and inserts a separator line.

**New in `word`:** use an installed TrueType font for the document (View,
Font); `word fonts` lists them. A font that forbids embedding is shown on
screen but the PDF uses Noto Sans. `.otf` (CFF) files are not read.
Documents with their own font need this version.

**New in `excel`:** double click a sheet tab to rename it; formulas that
refer to it are rewritten (`='Doanh thu'!A1`).

**New in `excel`:** formulas can refer to other sheets (`Sheet2!A1`). A
sheet keeps its number when others come and go; inserting rows updates
references from other sheets. As in Excel, `SUM` and friends now skip text in
referenced cells.

**New in `word`:** paper A4 or Letter and three margin settings (View tab),
kept in `.adoc` and used by the page view and the PDF. A document that
changes them needs this version.

**Add-ins:** the PDF plugin now uses the add-in interface (`inc/addin.inc`);
`word plugin list | enable | disable`.

**New in `word`:** a Serif button (Noto Serif, also embedded in the PDF).
Page view (View tab): A4 sheets with margins. PDF line
spacing now matches the screen. Indent and Outdent on the Layout tab, also in the PDF.

**New in `excel`:** a Format tab (bold, italic, alignment, text and fill
colours, `0.00` / `#,##0` / `0%`), kept in `.asht` and shown in the PDF.
Insert and delete rows and columns (ribbon; formulas
follow the cells, undo works). Drag column borders to resize them (kept in `.asht`), and
PDF export (`Ctrl+P` or `excel export FILE OUT.pdf`, A4 landscape).

**`excel`** (a column of a million numbers now sums in about 2 ms), a first slice of the spreadsheet: a grid far larger than
Excel's, formulas (`SUM AVERAGE MIN MAX COUNT IF ROUND ABS` and the usual
operators), cycle detection, copy / paste with relative references, fill down,
undo, `.asht` / `.csv` / `.tsv` files, and `excel eval`, `query`, `convert`,
`render` without a window. 

**`slides`**, a first slice of the presentation program: slides with
thumbnails, text boxes, rectangles and ellipses (move, 8 resize handles,
colour, order), Vietnamese typing, undo, full screen presentation
(`Ctrl+R`, `Esc`), `.asld` files, `slides outline` and `slides render`.
Pictures are BMP only.

**Included:** `word`, a first slice of the word processor — plain UTF-8 text,
built-in Telex/VNI (`Ctrl+E`), selection, undo/redo, mouse, clipboard
(`Ctrl+C` `Ctrl+X` `Ctrl+V`), `Ctrl+S` to save. The cursor and Backspace
move by whole characters (UAX #29), including decomposed accents and emoji.
Find and replace: `Ctrl+F` / `Ctrl+H`, `Enter` for the next match, `Tab` to
switch field, `Ctrl+A` to replace all, `Esc` to close. A file that cannot be
opened now says so instead of closing.

**Ribbon** with Home and View tabs, light and dark theme (`Ctrl+T`).

**Line breaking** follows the Unicode rules (UAX #14), so punctuation no longer
starts a line.

**Smaller PDFs:** fonts are now subset, typically well under 100 KB.
**Markdown:** `word read FILE --markdown`.

**Colour, lists, spacing, zoom:** eight text colours, bullet and numbered
lists and line spacing (Layout tab), zoom 75-200% (View tab), all kept in
`.adoc` and in the PDF. `word render FILE OUT.bmp` draws the window to an image.

**Paragraphs:** left, centre, right and justified (`Ctrl+L` `M` `R` `J`, or the
Layout tab), also in the PDF.

**Moving around:** `Ctrl+arrows` by word, `Ctrl+Home/End`, `PageUp/Down`,
`Ctrl+Backspace/Delete`, double click selects a word, a scrollbar and a word
count.

**Files:** New (`Ctrl+N`), Open (`Ctrl+O`), Save (`Ctrl+S`) and Save as
(`Ctrl+Shift+S`) with a built-in file chooser. It asks before discarding
unsaved changes or replacing a file. In the chooser, click a selected entry
again (or press `Enter`) to open it; to change drive on Windows, type e.g.
`D:\` as the file name.

**Formatting:** bold, italic, underline and six sizes (`Ctrl+B` `Ctrl+I`
`Ctrl+U` `Ctrl+G` `Ctrl+K`). It is saved in `.adoc` files; other files are
saved as plain text.

**PDF export:** `Ctrl+P` writes `<name>.pdf` (A4) with the formatting.

**Command line** (no window, for scripts and agents):
`word read FILE`, `word edit FILE FIND REPLACE`, `word export FILE OUT.pdf`.

**Files** with indents or serif text need this version.

On Linux, copied text is lost when `word` closes unless a clipboard manager
is running (normal X11 behaviour).

Unzip and run `semfice/word <file>`. Keep the `assets` and `plugins` folders
next to it.
Linux needs an X server (XWayland works); no other libraries are required.
Verify downloads with `SHA256SUMS`.
