/* Тест 04: Тернарный оператор cond ? a : b */
int a = 10;
int b = 20;
int m1 = 0;
int m2 = 0;
int res = 0;

int main(void) {
    m1 = (a > b) ? a : b; /* 10 > 20 ложь -> 20 */
    a = 35;
    m2 = (a > b) ? a : b; /* 35 > 20 истина -> 35 */
    res = m1 + m2;        /* 20 + 35 = 55 */
    return res;
}
