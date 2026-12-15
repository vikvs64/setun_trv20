/* Тест 06: Функции, передача аргументов, указатели и вложенные вызовы (без рекурсии) */
int res = 0;

void add_to_ptr(int *p, int delta) {
    *p = *p + delta;
}

int mul_and_add(int a, int b, int c) {
    int tmp = a * b;
    add_to_ptr(&tmp, c);
    return tmp;
}

int main(void) {
    int x = 5;
    add_to_ptr(&x, 15);           /* x = 20 */
    int y = mul_and_add(x, 3, 7); /* 20 * 3 + 7 = 67 */
    res = x + y;                  /* 20 + 67 = 87 */
    return res;
}
