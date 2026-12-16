#include <stdlib.h>

static int heap_ptr = 2000;

int abs(int x) { return (x < 0) ? -x : x; }

int atoi(const char *s) {
    int res = 0, sign = 1, i = 0;
    while (s[i] == ' ') i++;
    if (s[i] == '-') { sign = -1; i++; }
    else if (s[i] == '+') { i++; }
    while (s[i] >= '0') {
        if (s[i] > '9') break;
        res = res * 10 + (s[i] - '0');
        i++;
    }
    return res * sign;
}

char *itoa(int val, char *buf, int base) {
    char tmp[24];
    int i = 0, neg = 0, pos = 0;
    if (val == 0) { buf[0] = '0'; buf[1] = 0; return buf; }
    if (val < 0 && base == 10) { neg = 1; val = -val; }
    while (val != 0) {
        int q = 0, av = (val < 0) ? -val : val;
        while (av >= base) { av -= base; q++; }
        int rem = (val < 0) ? -av : av;
        if (rem < 0) rem = -rem;
        tmp[i] = (rem < 10) ? (char)('0' + rem) : (char)('A' + rem - 10);
        i++; val = (val < 0) ? -q : q;
    }
    if (neg) { buf[pos] = '-'; pos++; }
    while (i > 0) { i--; buf[pos] = tmp[i]; pos++; }
    buf[pos] = 0;
    return buf;
}

void *malloc(int words) { int p = heap_ptr; heap_ptr += words; return (void *)p; }
void free(void *ptr) { (void)ptr; }
void exit(int code) { __trv20_ecall(); while (1) {} }
