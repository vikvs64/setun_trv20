#include <stdio.h>
#include <stdlib.h>
#include <string.h>

int main(void) {
    char msg[64];
    int *arr = (int *)malloc(4);
    arr[0] = atoi("-42");
    arr[1] = abs(arr[0]) + 19; /* 61 */
    arr[2] = 121;              /* +++++ в троичной */

    strcpy(msg, "Setun");
    strcat(msg, "-TRV20");

    printf("=== Standard C Library Test ===\n");
    printf("Arch: %s (len=%d)\n", msg, strlen(msg));
    int a0_abs = abs(arr[0]);
    printf("arr[0]=%d, abs=%d\n", arr[0], a0_abs);
    printf("tryte(61)=%t, tryte(121)=%t\n", arr[1], arr[2]);
    printf("Hex: 0x%x, Char: '%c'\n", 255, 'T');

    char sbuf[48];
    sprintf(sbuf, "fmt:%d/%t", -13, -13);
    puts(sbuf);
    return arr[1];
}
