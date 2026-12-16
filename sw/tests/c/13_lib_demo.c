#include <trv20_uart.h>
#include <trv20_gpio.h>
#include <trv20_string.h>

int main(void) {
    char cmd[32];
    led_set_trits(1, -1, 0, 1, -1);
    uart_puts("=== TRV20 Linked Library Demo (libtrv20.a) ===\n");
    uart_puts("Type 'red', 'blue', 'mix' or 'quit': ");
    int n = uart_gets(cmd, 32);
    uart_puts("\nReceived (len=");
    uart_print_int(n);
    uart_puts("): ");
    uart_puts(cmd);
    uart_putc('\n');
    if (trv_strcmp(cmd, "red") == 0) led_set_trits(1, 1, 1, 1, 1);
    else if (trv_strcmp(cmd, "blue") == 0) led_set_trits(-1, -1, -1, -1, -1);
    else led_set_trits(1, 0, -1, 0, 1);
    return n;
}
