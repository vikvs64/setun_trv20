/* Тест 10: Рекурсия (глубина > 8, проверка программного стека в BRAM) */
int fact(int n) {
    if (n <= 1) return 1;
    return n * fact(n - 1);
}

int fib(int n) {
    if (n <= 1) return n;
    return fib(n - 1) + fib(n - 2);
}

int sum_rec(int n) {
    if (n <= 0) return 0;
    return n + sum_rec(n - 1);
}

int main(void) {
    int f = fact(6);      /* 720 */
    int b = fib(7);       /* 13 */
    int s = sum_rec(12);  /* глубина 13 > 8, сумма = 78 */
    return f + b + s;     /* 720 + 13 + 78 = 811 */
}
