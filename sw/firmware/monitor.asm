; ============================================================================
; TRV20 / Сетунь — Интерактивный отладочный монитор (UART 115200 8N1)
; Команды: R <addr>, W <addr> <val>, + <val> (массив), G <addr>, L <mask>
; ============================================================================
.org 0

boot:
    SBASE ram_base

main_loop:
    CALL print_prompt       ; Вывод "\r\nTRV20> "
    CALL uart_getc          ; Чтение первого символа команды в S
    ST   cmd_char

    ; Проверка на пустой Enter (CR = 13 или LF = 10)
    SUB  c_cr
    JEQ  main_loop
    LD   cmd_char
    SUB  c_ten
    JEQ  main_loop

    ; Проверка команды 'W' (87) — запись слова и вход в режим массива
    LD   cmd_char
    SUB  c_W
    JEQ  cmd_write

    ; Проверка команды '+' (43) — продолжение ввода массива по текущему адресу
    LD   cmd_char
    SUB  c_plus
    JEQ  cmd_array_next

    ; Проверка команды 'R' (82) — чтение слова по адресу
    LD   cmd_char
    SUB  c_R
    JEQ  cmd_read

    ; Проверка команды 'G' (71) — запуск программы по адресу
    LD   cmd_char
    SUB  c_G
    JEQ  cmd_go

    ; Проверка команды 'L' (76) — управление светодиодами LED1..LED5
    LD   cmd_char
    SUB  c_L
    JEQ  cmd_led

    ; Неизвестная команда -> вывод '?'
    LD   c_qmark
    CALL uart_putc
    JMP  main_loop

; --- Команда W <addr> <val>: установка CUR_ADDR и запись ---
cmd_write:
    CALL read_hex           ; Считываем адрес в S
    ST   cur_addr
cmd_array_next:
    CALL read_hex           ; Считываем 32-битное слово данных в S
    ST   tmp_val
    LDF  cur_addr           ; Загружаем текущий адрес в индексный регистр F
    LD   tmp_val
    ST   0, +F              ; mem[0 + F] = tmp_val
    LD   cur_addr
    ADD  c_one              ; Автоинкремент: cur_addr = cur_addr + 1
    ST   cur_addr
    CALL print_ok           ; Вывод " OK"
    JMP  main_loop

; --- Команда R <addr>: чтение слова и вывод в HEX ---
cmd_read:
    CALL read_hex           ; Считываем адрес в S
    ST   cur_addr
    LDF  cur_addr
    LD   0, +F              ; S = mem[cur_addr]
    CALL print_hex          ; Вывод 8 hex-цифр из S
    LD   cur_addr
    ADD  c_one
    ST   cur_addr
    JMP  main_loop

; --- Команда G <addr>: вызов программы ---
cmd_go:
    CALL read_hex           ; Считываем адрес перехода в S
    ST   cur_addr
    LDF  cur_addr
    CALL 0, +F              ; Вызов подпрограммы по адресу cur_addr
    JMP  main_loop

; --- Команда L <mask>: запись в GPIO LED (0x0001_0000) ---
cmd_led:
    CALL read_hex           ; Считываем битовую маску в S
    ST   tmp_val
    SBASE gpio_base
    LD   tmp_val
    OUT  0                  ; Прямая запись 32 бит в GPIO_DATA
    SBASE ram_base
    JMP  main_loop
    
; ============================================================================
; Подпрограммы ввода-вывода UARTLite (0x0406_0000)
; Смещения регистров в словах: +0 = RX_FIFO, +1 = TX_FIFO, +2 = STAT_REG
; ============================================================================
uart_getc:
    SBASE uart_base                   ; Переключаем сегмент на UART (0x0406_0000)
getc_wait:
    IN   2                  ; Читаем STAT_REG (бит 0 = RX_FIFO_VALID_DATA)
    MIN  c_one
    JEQ  getc_wait          ; Если 0 — ждём прихода байта
    IN   0                  ; Читаем байт из RX_FIFO
    ST   io_buf
    SBASE ram_base
    LD   io_buf
    RET

uart_putc:
    ST   io_buf
    SBASE uart_base
putc_wait:
    IN   2                  ; Читаем STAT_REG (бит 3 = TX_FIFO_FULL)
    SHR  c_three
    MIN  c_one
    JGT  putc_wait          ; Если 1 (FIFO полон) — ждём
    LD   io_buf
    OUT  1                  ; Запись символа в TX_FIFO (+4 байта)
    SBASE ram_base
    RET

; --- Чтение HEX-числа (до пробела или Enter) -> результат в S ---
read_hex:
    LD   ram_base
    ST   hex_acc
rhex_skip:
    CALL uart_getc
    ST   io_char
    SUB  c_space
    JEQ  rhex_skip
rhex_loop:
    LD   io_char
    SUB  c_space
    JEQ  rhex_done
    LD   io_char
    SUB  c_cr
    JEQ  rhex_done
    LD   io_char
    SUB  c_ten
    JEQ  rhex_done

    LD   io_char
    SUB  c_0
    ST   nibble
    SUB  c_ten
    JLT  rhex_shift
    LD   io_char
    SUB  c_A
    ADD  c_ten
    ST   nibble
    SUB  c_sixteen
    JLT  rhex_shift

rhex_shift:
    LD   hex_acc
    SHL  c_four             ; hex_acc << 4
    ADD  nibble
    ST   hex_acc
    CALL uart_getc
    ST   io_char
    JMP  rhex_loop

rhex_done:
    LD   hex_acc
    RET

; --- Вывод 8 HEX-цифр числа из S ---
print_hex:
    ST   hex_acc
    LD   c_space
    CALL uart_putc
    LD   c_eight
    ST   loop_cnt
phex_loop:
    LD   hex_acc
    SHR  c_28               ; Старший ниббл [31:28]
    MIN  c_f_mask
    ST   nibble
    SUB  c_ten
    JLT  phex_digit
    LD   nibble
    SUB  c_ten
    ADD  c_A
    JMP  phex_emit
phex_digit:
    LD   nibble
    ADD  c_0
phex_emit:
    CALL uart_putc
    LD   hex_acc
    SHL  c_four             ; Сдвигаем следующий ниббл наверх
    ST   hex_acc
    LD   loop_cnt
    SUB  c_one
    ST   loop_cnt
    JGT  phex_loop
    RET

; --- Вывод приглашения "TRV20> " ---
print_prompt:
    LD   c_cr
    CALL uart_putc
    LD   c_ten
    CALL uart_putc
    LD   c_T
    CALL uart_putc
    LD   c_R
    CALL uart_putc
    LD   c_V
    CALL uart_putc
    LD   c_2
    CALL uart_putc
    LD   c_0
    CALL uart_putc
    LD   c_gt
    CALL uart_putc
    LD   c_space
    CALL uart_putc
    RET

print_ok:
    LD   c_O
    CALL uart_putc
    LD   c_K
    CALL uart_putc
    RET

; ============================================================================
; Переменные и константы монитора (с адреса .org)
; ============================================================================
.org 85
cur_addr:   .word 0
tmp_val:    .word 0
cmd_char:   .word 0
io_buf:     .word 0
io_char:    .word 0
hex_acc:    .word 0
nibble:     .word 0
loop_cnt:   .word 0

; Базовые адреса периферии (прямая склейка 4 трайтов = адрес AXI)
ram_base:   .word 0txu00_00_00_00
uart_base:  .word 0txu04_06_00_00   ; 0x0406_0000 (AXI UARTLite)
gpio_base:  .word 0txu00_01_00_00   ; 0x0001_0000 (AXI GPIO LED)

; Числовые и ASCII константы
c_zero:     .word 0
c_one:      .word 1
c_three:    .word 3
c_four:     .word 4
c_eight:    .word 8
c_ten:      .word 10
c_f_mask:   .word 15
c_sixteen:  .word 16
c_28:       .word 28
c_cr:       .word 13
c_space:    .word 32
c_plus:     .word 43
c_0:        .word 48
c_2:        .word 50
c_gt:       .word 62
c_qmark:    .word 63
c_A:        .word 65
c_G:        .word 71
c_K:        .word 75
c_L:        .word 76
c_O:        .word 79
c_R:        .word 82
c_T:        .word 84
c_V:        .word 86
c_W:        .word 87
