#include <trv20.h>

void uart_putc(uint8_t ch) { __trv20_outw(TRV20_UART_TX, ch); }
void uart_puts(char *s) { while (*s != 0) { uart_putc(*s); s++; } }

uint8_t uart_getc(void) {
    while ((__trv20_inw(TRV20_UART_STAT) - 1) != 0) {}
    return (uint8_t)__trv20_inw(TRV20_UART_RX);
}

void print_tryte(int val) {
    int w[5];
    int i = 0;
    int v = val;
    while (i < 5) {
        int q = 0;
        int sign = 1;
        int av = v;
        if (av < 0) { sign = -1; av = -av; }
        while (av >= 3) { av -= 3; q++; }
        if (av == 2) { av = -1; q++; }
        w[i] = av * sign;
        v = q * sign;
        i++;
    }
    uart_puts("Tryte [LED1..LED5]: [");
    i = 0;
    while (i < 5) {
        if (w[i] < 0) uart_putc('-');
        else if (w[i] > 0) uart_putc('+');
        else uart_putc('0');
        i++;
    }
    uart_puts("]\n");
}

int main(void) {
    char buf[16];
    int tryte = 0;

    __trv20_outw(TRV20_GPIO_LED, tryte);
    uart_puts("=== TRV20 Ternary LEDs (- Blue, 0 Off, + Red) ===\n");
    uart_puts("  +-0-+ : set 5 trits directly (e.g. +-0-+, +++++, -----)\n");
    uart_puts("  + / - : cyclic ternary shift Left / Right\n");
    uart_puts("  ~     : invert colors (Blue <-> Red)\n");
    uart_puts("  c     : clear all (00000)\n");
    uart_puts("  q     : quit\n");

    while (1) {
        int len = 0;
        uart_puts("tryte> ");
        while (len < 15) {
            uint8_t ch = uart_getc();
            if (ch == '\n') break;
            if (ch == '\r') break;
            uart_putc(ch);
            buf[len] = (char)ch;
            len++;
        }
        buf[len] = 0;
        uart_putc('\n');

        if (len == 0) continue;
        if (buf[0] == 'q') break;
        if (buf[0] == 'c') {
            tryte = 0;
        } else if (buf[0] == '~') {
            tryte = -tryte;
        } else if (len == 1) {
            if (buf[0] == '+') {
                if (tryte == 0) tryte = 1;
                else {
                    int s = tryte * 3;
                    if (s > 121) s -= 243;
                    if (s < -121) s += 243;
                    tryte = s;
                }
            } else if (buf[0] == '-') {
                if (tryte == 0) tryte = 81;
                else {
                    int sign = (tryte < 0) ? -1 : 1;
                    int av = (tryte < 0) ? -tryte : tryte;
                    int q = 0;
                    while (av >= 3) { av -= 3; q++; }
                    if (av == 2) { av = -1; q++; }
                    tryte = q * sign + (av * sign) * 81;
                }
            } else if (buf[0] == '0') {
                tryte = 0;
            }
        } else {
            int val = 0;
            int weight = 1;
            int i = 0;
            while (i < len) {
                if (i >= 5) break;
                if (buf[i] == '+') val += weight;
                else if (buf[i] == '-') val -= weight;
                weight = weight * 3;
                i++;
            }
            tryte = val;
        }
        __trv20_outw(TRV20_GPIO_LED, tryte);
        print_tryte(tryte);
    }

    uart_puts("Bye!\n");
    return tryte;
}
