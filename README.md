# semfice

An office suite (word processor, slides, spreadsheet) written in x86-64
assembly, with a self-drawn UI. Windows and Linux. See [PLAN.md](PLAN.md) and
the MVP test matrix in [docs/MVP_TESTS.md](docs/MVP_TESTS.md).

## Build and test

Needs NASM, LLVM lld and clang (for the PNG/JPEG decoder in `third_party/`), plus
Python 3 with `build/requirements.txt`. That file includes `ziglang`, which brings
lld and, as `zig cc`, a clang when none is installed. The tests use pytest,
fonttools, pypdf and Pillow.

    python build/build.py linux win64   # either OS can build both
    python -m pytest -q                 # builds, then tests the host OS

Damaged files and random input are fuzzed by `tests/test_fuzz.py`; run more
with `SEMFICE_FUZZ_ROUNDS=5000 SEMFICE_FUZZ_SEED=7`.

## Try it

    python build/build.py
    out/win64/word.exe notes.txt      # Linux: out/linux/word notes.txt

First slice of the word processor. `Ctrl+N` `Ctrl+O` `Ctrl+S` `Ctrl+Shift+S`
for new, open, save, save as;
`Ctrl+E` switches the input method (off, Telex, VNI). Leave it off if you use
an input method of the OS such as Unikey.

`Ctrl+F` / `Ctrl+H` find and replace; `Ctrl+D` in that bar ignores accents
(`tieng` finds `Tiếng`).

A ribbon offers the same commands; `Ctrl+T` switches light/dark.
`Ctrl+P` exports a PDF. Headless commands: `word read FILE`,
`word read FILE --markdown`, `word edit FILE FIND REPLACE`,
`word export FILE OUT.pdf`.

Bold, italic, underline and sizes (`Ctrl+B/I/U/G/K`) are kept in `.adoc`
files.

Paragraphs can be indented (Layout tab) and the View tab shows pages and sets the
paper (A4, Letter) and margins.
The Serif button switches between Noto Sans and Noto Serif. View, Font picks
an installed TrueType or OpenType (`.otf`) family for the whole document (`word fonts` lists them);
it is embedded in the PDF only if the font allows it. A file that is not
valid UTF-8 is not opened and is never overwritten.

The bundled fonts are Noto Sans and Noto Serif, under the SIL Open Font License
(`assets/fonts/OFL.txt`).

## Spreadsheet

    out/win64/excel.exe budget.asht      # Linux: out/linux/excel budget.asht

Type to replace a cell, `Ctrl+U` or double click to edit it, `Enter` / `Tab`
to commit, `Ctrl+C` `Ctrl+X` `Ctrl+V` (copied formulas follow their new
position), `Ctrl+D` fill down; drag a border between column
letters (or row numbers) to resize; `Ctrl+P` exports a PDF. Rows and columns are inserted
and deleted from the ribbon; formulas follow. The Format tab sets bold,
italic, alignment, colours and number formats (CSV keeps plain values).
Sheet tabs are at the bottom (`+` adds, `-` removes). `=Sheet2!A1` and
`=SUM(Sheet2!A1:A9)` refer to other sheets; a sheet keeps its number for life. Double click a tab to rename it; formulas
follow (`='Doanh thu'!A1`). CSV holds one sheet. `excel eval FILE --sheet 2 ...`
picks a sheet. Formulas: `+ - * / ^ & % = <> < > <= >=`,
`SUM AVERAGE MIN MAX COUNT IF ROUND ABS`, relative and `$` absolute
references. Files: `.asht`, `.csv`, `.tsv` (CSV keeps only shown values).

Headless:

    excel eval FILE --set B2=500 --get C10    # recalculates, does not save
    excel query FILE A1:C10                   # CSV on standard output
    excel convert in.csv out.asht
    excel render FILE OUT.bmp
    excel export FILE OUT.pdf                 # A4 landscape

## Slides

    out/win64/slides.exe talk.asld       # Linux: out/linux/slides talk.asld

`Ctrl+M` new slide, `Ctrl+B` text box, `Ctrl+Q` rectangle, `Ctrl+L` ellipse,
`Ctrl+R` present (`Esc` ends). Lines, arrows and BMP
pictures are on the ribbon; drag either end of a line. Headless: `slides outline FILE`,
`slides render FILE OUT.bmp [N]`, `slides export FILE OUT.pdf` (also `Ctrl+P`).

## JSON for scripts and agents

    word read FILE --json                # paragraphs and runs
    excel query FILE [A1:C10] --json     # typed values, row by row
    slides outline FILE --json           # slides and their objects

## Add-ins

`word plugin list`, `word plugin disable pdf`, `word plugin enable pdf` (the
setting is shared by the three programs). In `word`, View, Add-ins lists the commands plugins offer (the bundled
`tools` plugin adds two). The interface is described in `inc/addin.inc`. Only plugins shipped with a release are loaded.

## Releases

Every push to `main` builds and tests `windows_x86_64_<version>.zip` and
`linux_x86_64_<version>.zip`. When the number in `VERSION` has no release yet,
both are published on the GitHub Releases page.
