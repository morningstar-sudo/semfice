# Third-party software

semfice is MIT licensed (see LICENSE). It includes:

| What | Where | Licence |
|---|---|---|
| stb_image 2.34 (PNG and JPEG decoding) | `third_party/stb/` | MIT, below (also available as public domain) |
| Noto Sans and Noto Serif fonts | `assets/fonts/` | SIL Open Font License, `assets/fonts/OFL.txt` |
| Unicode data tables | `assets/unicode/` | Unicode licence, `assets/unicode/LICENSE.txt` |

## stb_image

stb_image.h is by Sean Barrett and others, https://github.com/nothings/stb.
How we use it, and the one change we made, is in `third_party/stb/README.md`.

```
Copyright (c) 2017 Sean Barrett
Permission is hereby granted, free of charge, to any person obtaining a copy of
this software and associated documentation files (the "Software"), to deal in
the Software without restriction, including without limitation the rights to
use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies
of the Software, and to permit persons to whom the Software is furnished to do
so, subject to the following conditions:
The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.
THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
```
