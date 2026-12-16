#include <trv20.h>

void uart_putc(uint8_t ch) {
    __trv20_outw(TRV20_UART_TX, ch);
}

void uart_puts(char *s) {
    while (*s != 0) {
        uart_putc(*s);
        s++;
    }
}

void uart_print_int(int v) {
    char buf[12];
    int i = 0;
    if (v == 0) {
        uart_putc('0');
        return;
    }
    if (v < 0) {
        uart_putc('-');
        v = -v;
    }
    while (v > 0) {
        int q = 0;
        while (v >= 10) {
            v -= 10;
            q++;
        }
        buf[i] = (char)('0' + v);
        i++;
        v = q;
    }
    while (i > 0) {
        i--;
        uart_putc(buf[i]);
    }
}

uint8_t uart_getc(void) {
    while ((__trv20_inw(TRV20_UART_STAT) - 1) != 0) {
        /* ожидание RX_VALID == 1 */
    }
    return (uint8_t)__trv20_inw(TRV20_UART_RX);
}

int main(void) {
    char line[64];
    int count = 0;
    uint8_t ch = 0;

    __trv20_outw(TRV20_GPIO_LED, 1);
    uart_puts("Setun TRV20> Enter text: ");

    while (count < 63) {
        ch = uart_getc();
        if (ch == '\n') break;
        if (ch == '\r') break;
        uart_putc(ch);
        line[count] = (char)ch;
        count++;
        __trv20_outw(TRV20_GPIO_LED, count);
    }
    line[count] = 0;

    uart_puts("\nEcho: ");
    uart_puts(line);
    uart_puts("\nLength: ");
    uart_print_int(count);
    uart_putc('\n');

    return count;
}
