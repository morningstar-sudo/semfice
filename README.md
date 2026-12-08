# semfice

An office suite (word processor, slides, spreadsheet) written in x86-64
assembly, with a self-drawn UI. Windows and Linux. See [PLAN.md](PLAN.md).

## Build and test

Needs NASM, LLVM lld (or `pip install ziglang`), Python 3, pytest and fonttools.

    python build/build.py linux win64   # either OS can build both
    python -m pytest -q                 # builds, then tests the host OS
