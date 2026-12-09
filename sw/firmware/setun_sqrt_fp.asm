.org 0
start:
    LD   x_exp
    MIN  c_one
    JEQ  exp_even
    LD   x_mant
    SHR  c_one
    ST   x_mant
    LD   x_exp
    ADD  c_one
    ST   x_exp
exp_even:
    LD   x_exp
    SUB  c_one
    ST   res_exp

    LD   c_one_fp
    ST   z_cur
    LDF  c_iters
iter_loop:
    LD   x_mant
    MUL  z_cur
    MUL  z_cur
    MUL  c_half
    ST   tmp
    LD   c_one_half
    SUB  tmp
    MUL  z_cur
    ST   z_cur
    ADDF -1
    STF  iter_cnt
    LD   iter_cnt
    JGT  iter_loop

    LD   x_mant
    MUL  z_cur
    ST   res_mant
    HALT

.org 45
x_mant:     .word 9565938       ; 2/3 * 3^15
x_exp:      .word 1             ; p = 1
res_mant:   .word 0             ; Ожидается: 6764140
res_exp:    .word 0             ; Ожидается: 1
z_cur:      .word 0
tmp:        .word 0
iter_cnt:   .word 0
c_one:      .word 1
c_iters:    .word 8
c_one_fp:   .word 14348907      ; 1.0 * 3^15
c_half:     .word 7174453       ; 0.5 * 3^15
c_one_half: .word 21523360      ; 1.5 * 3^15
