#include <trv20.h>
#include <stdlib.h>

int putchar(int ch) { __trv20_outw(TRV20_UART_TX, ch); return ch; }
int puts(const char *s) { while (*s != 0) { putchar(*s); s++; } putchar('\n'); return 0; }
int getchar(void) { while ((__trv20_inw(TRV20_UART_STAT) - 1) != 0) {} return (int)__trv20_inw(TRV20_UART_RX); }
char *gets(char *buf) {
    int n = 0;
    while (1) {
        int ch = getchar();
        if (ch == '\n') break;
        if (ch == '\r') break;
        putchar(ch); buf[n] = (char)ch; n++;
    }
    buf[n] = 0; return buf;
}

static int _fmt_trits(int val, char *out) {
    char tmp[20]; int i = 0, v = val, pos = 0;
    if (v == 0) { out[0] = '0'; return 1; }
    while (v != 0) {
        int q = 0, sign = (v < 0) ? -1 : 1, av = (v < 0) ? -v : v;
        while (av >= 3) { av -= 3; q++; }
        if (av == 2) { av = -1; q++; }
        int t = av * sign;
        tmp[i] = (t < 0) ? '-' : ((t > 0) ? '+' : '0');
        i++; v = q * sign;
    }
    while (i > 0) { i--; out[pos] = tmp[i]; pos++; }
    return pos;
}

static void _emit(char *dst, int idx, int ch) { if (dst) dst[idx] = (char)ch; else putchar(ch); }

static int _vformat(char *dst, const char *fmt, int *args) {
    int ai = 0, i = 0, out_n = 0;
    char num[28];
    while (fmt[i] != 0) {
        if (fmt[i] != '%') { _emit(dst, out_n, fmt[i]); out_n++; i++; continue; }
        i++; char sp = fmt[i]; if (sp == 0) break; i++;
        if (sp == '%') { _emit(dst, out_n, '%'); out_n++; continue; }
        int val = (ai < 4) ? args[ai] : 0; ai++;
        if (sp == 'c') { _emit(dst, out_n, val); out_n++; }
        else if (sp == 's') {
            const char *s = (val != 0) ? (const char *)val : "(null)";
            int k = 0; while (s[k] != 0) { _emit(dst, out_n, s[k]); out_n++; k++; }
        } else {
            int len = 0;
            if (sp == 't') len = _fmt_trits(val, num);
            else if (sp == 'x') { itoa(val, num, 16); while (num[len] != 0) len++; }
            else { itoa(val, num, 10); while (num[len] != 0) len++; }
            int k = 0; while (k < len) { _emit(dst, out_n, num[k]); out_n++; k++; }
        }
    }
    if (dst) dst[out_n] = 0;
    return out_n;
}

int printf(const char *fmt, int a1, int a2, int a3, int a4) {
    int a[4]; a[0] = a1; a[1] = a2; a[2] = a3; a[3] = a4;
    return _vformat(0, fmt, a);
}
int sprintf(char *dst, const char *fmt, int a1, int a2, int a3, int a4) {
    int a[4]; a[0] = a1; a[1] = a2; a[2] = a3; a[3] = a4;
    return _vformat(dst, fmt, a);
}
