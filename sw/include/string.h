#ifndef STRING_H
#define STRING_H
#include <trv20.h>

int strlen(const char *s);
int strcmp(const char *a, const char *b);
int strncmp(const char *a, const char *b, int n);
char *strcpy(char *dst, const char *src);
char *strncpy(char *dst, const char *src, int n);
char *strcat(char *dst, const char *src);
void *memset(void *dst, int val, int words);
void *memcpy(void *dst, const void *src, int words);
#endif
