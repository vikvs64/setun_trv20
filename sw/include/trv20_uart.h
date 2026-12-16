#ifndef TRV20_UART_H
#define TRV20_UART_H
#include <trv20.h>

void uart_putc(uint8_t ch);
void uart_puts(const char *s);
uint8_t uart_getc(void);
int uart_gets(char *buf, int max_len);
void uart_print_int(int v);
#endif
