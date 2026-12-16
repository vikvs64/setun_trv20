#include <trv20_uart.h>

void uart_putc(uint8_t ch) { __trv20_outw(TRV20_UART_TX, ch); }
void uart_puts(const char *s) { while (*s != 0) { uart_putc(*s); s++; } }
uint8_t uart_getc(void) {
    while ((__trv20_inw(TRV20_UART_STAT) - 1) != 0) {}
    return (uint8_t)__trv20_inw(TRV20_UART_RX);
}
int uart_gets(char *buf, int max_len) {
    int n = 0;
    while (n < max_len - 1) {
        uint8_t ch = uart_getc();
        if (ch == '\n') break;
        if (ch == '\r') break;
        uart_putc(ch);
        buf[n] = (char)ch;
        n++;
    }
    buf[n] = 0;
    return n;
}
void uart_print_int(int v) {
    char b[12]; int i = 0;
    if (v == 0) { uart_putc('0'); return; }
    if (v < 0) { uart_putc('-'); v = -v; }
    while (v > 0) { int q = 0; while (v >= 10) { v -= 10; q++; } b[i] = (char)('0' + v); i++; v = q; }
    while (i > 0) { i--; uart_putc(b[i]); }
}
