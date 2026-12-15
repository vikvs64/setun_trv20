/* Тест 05: Циклы for, while и индексация массивов */
int sum_for = 0;
int sum_while = 0;
int res = 0;

int main(void) {
    int arr[5];
    int i;

    for (i = 0; i < 5; i++) {
        int val = i + 1;
        arr[i] = val * val; /* 1, 4, 9, 16, 25 */
        sum_for += arr[i];  /* 55 */
    }

    i = 0;
    while (i < 5) {
        sum_while += arr[i]; /* 55 */
        i++;
    }

    res = sum_for + sum_while; /* 110 */
    return res;
}
