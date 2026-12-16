#ifndef TRV20_GPIO_H
#define TRV20_GPIO_H
#include <trv20.h>

void led_set(int mask);
void led_set_trits(int t0, int t1, int t2, int t3, int t4);
void led_clear(void);
#endif
