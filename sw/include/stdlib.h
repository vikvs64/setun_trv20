#ifndef STDLIB_H
#define STDLIB_H
#include <trv20.h>

int abs(int x);
int atoi(const char *s);
char *itoa(int val, char *buf, int base);
void *malloc(int words);
void free(void *ptr);
void exit(int code);
#endif
