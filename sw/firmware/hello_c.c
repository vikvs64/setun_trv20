#include <trv20.h>
void uart_putc(uint8_t ch) { __trv20_outw(TRV20_UART_TX, ch); }
void uart_puts(char *s) { while (*s != 0) { uart_putc(*s); s++; } }
trit_t classify_trit(int x) { if (x < 0) return TRIT_NEG; else if (x > 0) return TRIT_POS; else return TRIT_ZERO; }
int fib(int n) { if (n <= 1) return n; return fib(n - 1) + fib(n - 2); }
int main(void) {
    int arr[6], i, sum = 0;
    for (i = 0; i < 6; i++) { arr[i] = fib(i + 2); sum += arr[i]; }
    trit_t t = classify_trit(-42);
    utrit_t ut = (utrit_t)(__trit_inv(t) + 1);
    tryte_t tr = __trit_mul3(10);
    __trv20_outw(TRV20_GPIO_LED, 21);
    uart_puts("Hello from C99 on Ternary TRV20!\n");
    return sum + tr + ut;
}
