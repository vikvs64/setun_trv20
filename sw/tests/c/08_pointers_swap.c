/* Тест 08: Указатели и перестановка значений через функцию swap(int *a, int *b) */
int x = 123;
int y = 456;
int res = 0;

void swap(int *a, int *b) {
    int tmp = *a;
    *a = *b;
    *b = tmp;
}

int main(void) {
    int u = -15;
    int v = 85;

    swap(&x, &y); /* теперь x = 456, y = 123 */
    swap(&u, &v); /* теперь u = 85,  v = -15 */

    res = (x - y) + (u - v); /* (456 - 123) + (85 - (-15)) = 333 + 100 = 433 */
    return res;
}
