#include <trv20.h>

/* Тест 09: Управление светодиодами платы через GPIO (MMIO) */
void set_leds(int mask) {
    __trv20_outw(TRV20_GPIO_LED, mask);
}

int main(void) {
    int i;
    int pattern = 1;

    /* Последовательно переключаем 4 светодиода: 0001 -> 0010 -> 0100 -> 1000 */
    for (i = 0; i < 4; i++) {
        set_leds(pattern);
        pattern = pattern * 2;
    }

    /* Финальная маска светодиодов: 0b01010 (10) */
    set_leds(10);
    return 10;
}
