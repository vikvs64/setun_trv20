#include <string.h>

int strlen(const char *s) { int n = 0; while (s[n] != 0) n++; return n; }
int strcmp(const char *a, const char *b) {
    int i = 0;
    while (a[i] != 0) { if (a[i] != b[i]) break; i++; }
    return a[i] - b[i];
}
int strncmp(const char *a, const char *b, int n) {
    int i = 0;
    while (i < n) { if (a[i] != b[i]) return a[i] - b[i]; if (a[i] == 0) return 0; i++; }
    return 0;
}
char *strcpy(char *dst, const char *src) { int i = 0; while (src[i] != 0) { dst[i] = src[i]; i++; } dst[i] = 0; return dst; }
char *strncpy(char *dst, const char *src, int n) { int i = 0; while (i < n && src[i] != 0) { dst[i] = src[i]; i++; } while (i < n) { dst[i] = 0; i++; } return dst; }
char *strcat(char *dst, const char *src) { int d = strlen(dst), i = 0; while (src[i] != 0) { dst[d + i] = src[i]; i++; } dst[d + i] = 0; return dst; }
void *memset(void *dst, int val, int words) { int *p = (int *)dst; int i = 0; while (i < words) { p[i] = val; i++; } return dst; }
void *memcpy(void *dst, const void *src, int words) { int *d = (int *)dst; const int *s = (const int *)src; int i = 0; while (i < words) { d[i] = s[i]; i++; } return dst; }
