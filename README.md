# semfice

An office suite (word processor, slides, spreadsheet) written in x86-64
assembly, with a self-drawn UI. Windows and Linux. See [PLAN.md](PLAN.md) and
the MVP test matrix in [docs/MVP_TESTS.md](docs/MVP_TESTS.md).

## Build and test

Needs NASM and LLVM lld, plus Python 3 with `build/requirements.txt` (which
includes lld via `ziglang`): pytest, fonttools
and pypdf.

    python build/build.py linux win64   # either OS can build both
    python -m pytest -q                 # builds, then tests the host OS

## Try it

    python build/build.py
    out/win64/word.exe notes.txt      # Linux: out/linux/word notes.txt

First slice of the word processor. `Ctrl+N` `Ctrl+O` `Ctrl+S` `Ctrl+Shift+S`
for new, open, save, save as;
`Ctrl+E` switches the input method (off, Telex, VNI). Leave it off if you use
an input method of the OS such as Unikey.

`Ctrl+F` / `Ctrl+H` find and replace.

A ribbon offers the same commands; `Ctrl+T` switches light/dark.
`Ctrl+P` exports a PDF. Headless commands: `word read FILE`,
`word read FILE --markdown`, `word edit FILE FIND REPLACE`,
`word export FILE OUT.pdf`.

Bold, italic, underline and sizes (`Ctrl+B/I/U/G/K`) are kept in `.adoc`
files.

No font choice or page view yet. A file that is not
valid UTF-8 is not opened and is never overwritten.

The bundled fonts are Noto Sans, under the SIL Open Font License
(`assets/fonts/OFL.txt`).

## Slides

    out/win64/slides.exe talk.asld       # Linux: out/linux/slides talk.asld

`Ctrl+M` new slide, `Ctrl+B` text box, `Ctrl+Q` rectangle, `Ctrl+L` ellipse,
`Ctrl+R` present (`Esc` ends). Headless: `slides outline FILE`,
`slides render FILE OUT.bmp [N]`.

## Releases

Every push to `main` builds and tests `windows_x86_64_<version>.zip` and
`linux_x86_64_<version>.zip`. When the number in `VERSION` has no release yet,
both are published on the GitHub Releases page.
