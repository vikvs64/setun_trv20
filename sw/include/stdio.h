#ifndef STDIO_H
#define STDIO_H
#include <trv20.h>

#define EOF (-1)

int putchar(int ch);
int puts(const char *s);
int getchar(void);
char *gets(char *buf);
int printf(const char *fmt, ...);
int sprintf(char *dst, const char *fmt, ...);
#endif
