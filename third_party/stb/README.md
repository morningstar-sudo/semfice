# stb_image

`stb_image.h` is Sean Barrett's single-file image decoder, version 2.34, from
https://github.com/nothings/stb (file last changed in commit
`1da9ade1e66195252114f5da497f244704a6c58d`, 2026-11-19). Licence: MIT or public
domain, at the user's choice (the end of the file). We use PNG and JPEG only.

## One change to the upstream file

Upstream commit `3f9200aa` ("Early-out in progressive JPEG decode") skips the
blocks that remain once the bit reader has met a marker, but valid bits can
still sit in its buffer, so progressive JPEGs come out wrong (a flat grey
32x32 progressive file decoded 28 levels off; versions up to the commit before
it, and libjpeg, give the exact value). That hunk is reverted, marked with a
`SEMFICE` comment. Check this again when updating. `tests/test_pictures.py`
compares progressive JPEGs with libjpeg.

## Rules for third-party code (PLAN.md, 3.9)

* Source is copied in, with its version, origin and licence recorded here.
* No libc: `shim/` has the few headers it names, `image.c` supplies `mem*` and
  takes memory from our heap. The C is compiled freestanding by `clang`
  (`zig cc` from the ziglang wheel is used when there is no `clang`).
* Everything it is given comes from files of unknown origin: sizes are checked
  before decoding (`image.c`), and `tests/test_pictures.py` feeds it damaged
  and truncated files.
