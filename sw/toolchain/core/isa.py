SETUN_OPS = {
    "LD": -13, "LDF": -12, "LDR": -11, "STF": -10, "ST": -9, "STR": -8,
    "MIN": -7, "MAX": -6, "MUL3": -5, "ADD": -4, "SUB": -3, "MUL": -2,
    "ADDF": -1, "NOP": 0, "SHL": 1, "SHR": 2, "NORM": 3, "IN": 4,
    "OUT": 5, "CALL": 6, "RET": 7, "SBASE": 8, "INV": 9,
    "JMP": 10, "JLT": 11, "JEQ": 12, "JGT": 13, "HALT": 13
}

REV_SETUN_OPS = {v: k for k, v in SETUN_OPS.items() if k != "HALT"}
SETUN_NO_OPERAND = {0, 3, 7, 8, 9}

# ABI соглашение о вызовах для 27 регистров TRV20 (t0..t26)
REG_ABI = [
    ("t0", "0 (zero)"), ("t1", "S (acc)"), ("t2", "R (mul)"), ("t3", "F (idx)"),
    ("t4", "S_BASE"), ("t5", "S_LINK"), ("t6", "ra"), ("t7", "sp"),
    ("t8", "gp"), ("t9", "B-"), ("t10", "I-"), ("t11", "B0"),
    ("t12", "I0"), ("t13", "B+"), ("t14", "I+"), ("t15", "a3"),
    ("t16", "a4"), ("t17", "a5"), ("t18", "a6"), ("t19", "a7"),
    ("t20", "s0"), ("t21", "s1"), ("t22", "s2"), ("t23", "s3"),
    ("t24", "s4"), ("t25", "s5"), ("t26", "s6")
]
