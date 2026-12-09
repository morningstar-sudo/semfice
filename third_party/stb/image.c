/* PNG and JPEG decoding: stb_image (third_party/stb/stb_image.h), with only
   those two formats, no stdio, no libc, and a ceiling on the picture size.
   Memory comes from the program's own heap. The pictures it is given come
   from anywhere, so the limits below are checked before anything is decoded. */
#include <stddef.h>
#include <stdint.h>

#ifdef _WIN32
#define SYSV __attribute__((sysv_abi))
#else
#define SYSV
#endif

SYSV void *heap_alloc(size_t);
SYSV void *heap_realloc(void *, size_t);
SYSV void heap_free(void *);

/* The compiler may call these for struct copies and loops. They are written
   with string instructions so that no loop can turn back into a call to
   itself. */
void *memcpy(void *d, const void *s, size_t n)
{
    void *r = d;
    __asm__ volatile("rep movsb" : "+D"(d), "+S"(s), "+c"(n) : : "memory");
    return r;
}

void *memmove(void *d, const void *s, size_t n)
{
    void *r = d;
    if ((uintptr_t)d - (uintptr_t)s >= n) {
        __asm__ volatile("rep movsb" : "+D"(d), "+S"(s), "+c"(n) : : "memory");
    } else {
        d = (char *)d + n - 1;
        s = (const char *)s + n - 1;
        __asm__ volatile("std\n\trep movsb\n\tcld" : "+D"(d), "+S"(s), "+c"(n) : : "memory");
    }
    return r;
}

void *memset(void *d, int c, size_t n)
{
    void *r = d;
    __asm__ volatile("rep stosb" : "+D"(d), "+c"(n) : "a"(c) : "memory");
    return r;
}

int memcmp(const void *a, const void *b, size_t n)
{
    const unsigned char *p = a, *q = b;
    for (size_t i = 0; i < n; i++)
        if (p[i] != q[i])
            return p[i] < q[i] ? -1 : 1;
    return 0;
}

#define PICTURE_SIDE   8192
#define PICTURE_PIXELS (16 * 1024 * 1024)

#define STBI_ONLY_PNG
#define STBI_ONLY_JPEG
#define STBI_NO_STDIO
#define STBI_NO_LINEAR
#define STBI_NO_HDR
#define STBI_NO_SIMD
#define STBI_NO_FAILURE_STRINGS
#define STBI_NO_THREAD_LOCALS
#define STBI_MAX_DIMENSIONS PICTURE_SIDE
#define STBI_ASSERT(x) ((void)0)
#define STBI_MALLOC(n) heap_alloc(n)
#define STBI_REALLOC(p, n) heap_realloc(p, n)
#define STBI_FREE(p) heap_free(p)
#define STB_IMAGE_IMPLEMENTATION
#include "stb_image.h"

/* picture_info(data, length, &width, &height) -> 1 if a PNG or JPEG of an
   acceptable size */
SYSV int picture_info(const unsigned char *data, size_t length, int *w, int *h)
{
    int comp;
    if (length > 0x7FFFFFFF)
        return 0;
    if (!stbi_info_from_memory(data, (int)length, w, h, &comp))
        return 0;
    if (*w < 1 || *h < 1 || *w > PICTURE_SIDE || *h > PICTURE_SIDE)
        return 0;
    return (int64_t)*w * *h <= PICTURE_PIXELS;
}

/* picture_decode_stb(data, length, &width, &height) -> one 0x00RRGGBB dword
   per pixel, top row first (transparency laid over white), or 0. Free it
   with heap_free. */
SYSV uint32_t *picture_decode_stb(const unsigned char *data, size_t length, int *w, int *h)
{
    if (!picture_info(data, length, w, h))
        return 0;
    int comp;
    unsigned char *rgba = stbi_load_from_memory(data, (int)length, w, h, &comp, 4);
    if (!rgba)
        return 0;
    uint32_t *out = (uint32_t *)rgba;           /* converted where it lies */
    size_t n = (size_t)*w * *h;
    for (size_t i = 0; i < n; i++) {
        unsigned r = rgba[i * 4], g = rgba[i * 4 + 1], b = rgba[i * 4 + 2], a = rgba[i * 4 + 3];
        if (a != 255) {
            r = (r * a + 255 * (255 - a) + 127) / 255;
            g = (g * a + 255 * (255 - a) + 127) / 255;
            b = (b * a + 255 * (255 - a) + 127) / 255;
        }
        out[i] = r << 16 | g << 8 | b;
    }
    return out;
}
