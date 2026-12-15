/* Тест 07: Конструкция switch / case / default / break */
int res = 0;

int eval_case(int k) {
    int out = 0;
    switch (k) {
        case -1:
            out = 10;
            break;
        case 0:
            out = 20;
            break;
        case 1:
            out = 30;
            break;
        default:
            out = 40;
            break;
    }
    return out;
}

int main(void) {
    int a = eval_case(-1); /* 10 */
    int b = eval_case(0);  /* 20 */
    int c = eval_case(1);  /* 30 */
    int d = eval_case(99); /* 40 */
    res = a + b + c + d;   /* 100 */
    return res;
}
