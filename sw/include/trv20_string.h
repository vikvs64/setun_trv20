#ifndef TRV20_STRING_H
#define TRV20_STRING_H
#include <trv20.h>

int trv_strlen(const char *s);
int trv_strcmp(const char *a, const char *b);
void trv_memset(int *dst, int val, int words);
void trv_memcpy(int *dst, const int *src, int words);
#endif
