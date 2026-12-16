#include <trv20_gpio.h>
void led_set(int mask) { __trv20_outw(TRV20_GPIO_LED, mask); }
void led_set_trits(int t0, int t1, int t2, int t3, int t4) {
    int v = t0 + t1 * 3 + t2 * 9 + t3 * 27 + t4 * 81;
    __trv20_outw(TRV20_GPIO_LED, v);
}
void led_clear(void) { __trv20_outw(TRV20_GPIO_LED, 0); }
