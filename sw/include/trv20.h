#ifndef _TRV20_H
#define _TRV20_H

typedef signed int    trit_t;    /* [-1 : +1] */
typedef unsigned int  utrit_t;   /* [ 0 :  2] */
typedef signed int    tryte_t;   /* [-121 : +121] */
typedef unsigned int  utryte_t;  /* [   0 :  242] */
typedef signed char   int8_t;    /* [-128 : +127] */
typedef unsigned char uint8_t;   /* [   0 :  255] */
typedef signed int    int16_t;
typedef unsigned int  uint16_t;
typedef signed int    int32_t;
typedef unsigned int  uint32_t;
typedef unsigned int  size_t;
typedef int           bool;

#define true  1
#define false 0
#define NULL  0

#define TRIT_NEG     (-1)
#define TRIT_ZERO    (0)
#define TRIT_POS     (1)
#define TRIT_FALSE   (-1)
#define TRIT_UNKNOWN (0)
#define TRIT_TRUE    (1)

#define TRV20_GPIO_LED   0x00004000
#define TRV20_UART_RX    0x01018000
#define TRV20_UART_TX    0x01018001
#define TRV20_UART_STAT  0x01018002

int  __trit_inv(int x);
int  __trit_min(int a, int b);
int  __trit_max(int a, int b);
int  __trit_mul3(int x);
int  __trit_shl(int x, int n);
int  __trit_shr(int x, int n);
int  __trit_sign(int x);
void __trv20_outw(int word_addr, int val);
int  __trv20_inw(int word_addr);
void __trv20_halt(void);

#endif
