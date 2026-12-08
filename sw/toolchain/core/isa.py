# 1. Подмножество ЭВМ «Сетунь» (трит[19] = '0', слот 9 трит: [8:4] A, [3:1] op, [0] M)
SETUN_OPS = {
    "LD": -13, "LDF": -12, "LDR": -11, "STF": -10, "ST": -9, "STR": -8,
    "MIN": -7, "MAX": -6, "MUL3": -5, "ADD": -4, "SUB": -3, "MUL": -2,
    "ADDF": -1, "NOP": 0, "SHL": 1, "SHR": 2, "NORM": 3, "IN": 4,
    "OUT": 5, "CALL": 6, "RET": 7, "SBASE": 8, "INV": 9,
    "JMP": 10, "JLT": 11, "JEQ": 12, "JGT": 13, "HALT": 13
}
REV_SETUN_OPS = {v: k for k, v in SETUN_OPS.items() if k != "HALT"}
SETUN_NO_OPERAND = {0, 3, 7, 8, 9}

# 2. Сжатый 9-тритный RISC TRV20-C / VLIW (трит[19] = '-', слот 9 трит: [8:6] op, [5:3] rd, [2:0] rs2/imm3)
TRV20_C_OPS = {
    "C.MOV": -13, "C.ADD": -12, "C.SUB": -11, "C.ADDI": -10, "C.LI": -9,
    "C.MIN": -8,  "C.MAX": -7,  "C.MUL3": -6, "C.SHLI": -5,  "C.SHRI": -4,
    "C.INV": -3,  "C.PUSH": -2, "C.POP": -1,  "C.NOP": 0,
    "C.JALR": 6,  "C.JR": 10
}
REV_TRV20_C_OPS = {v: k for k, v in TRV20_C_OPS.items()}
TRV20_C_IMM_OPS = {"C.ADDI", "C.LI", "C.SHLI", "C.SHRI"}
TRV20_C_1OP_OPS = {"C.INV", "C.PUSH", "C.POP", "C.JR", "C.JALR"}

# 3. Полный 20-тритный RISC TRV20-Full (трит[19] = '+', [18:16] op, [15:13] rd, [12:10] rs1, [9:0] tail)
TRV20_FULL_OPS = {
    # R-тип ([9:7] rs2, [6:4] funct3)
    "ADD": (-13, "R", 0),  "SUB": (-13, "R", 1),  "MUL": (-13, "R", -1),
    "MIN": (-12, "R", -1), "MAX": (-12, "R", 0),  "MUL3": (-12, "R", 1),
    "SHL": (-11, "R", 1),  "SHR": (-11, "R", -1),
    # I-тип ([9:0] imm10)
    "ADDI": (-10, "I", 0), "SHLI": (-9, "I", 1),  "SHRI": (-9, "I", -1),
    "LDW":  (-8, "I", 0),  "STW":  (-7, "I", 0),
    "AUIPC": (-6, "U", 0), "LUI":  (-5, "U", 0),
    "JAL":  (-4, "J", 0),  "JALR": (-3, "I", 0),
    "INW":  (-2, "I", 0),  "OUTW": (-1, "I", 0),
    # B-тип и 2D-массивы
    "BEQ":  (1, "B", 0),   "BNE":  (1, "B", 1),
    "BLT":  (2, "B", -1),  "BGE":  (2, "B", 1),
    "BR3":  (3, "BR3", 0),
    "LD2D": (4, "2D", 0),  "ST2D": (5, "2D", 0),
    "ECALL": (13, "SYS", 0)
}

# ABI соглашение о вызовах для 27 регистров TRV20 (t0..t26)
REG_ABI = [
    ("t0", "0 (zero)"), ("t1", "S (a0)"), ("t2", "R (a1)"), ("t3", "F (a2)"),
    ("t4", "S_BASE"),   ("t5", "S_LINK"), ("t6", "ra"),     ("t7", "sp"),
    ("t8", "gp"),       ("t9", "B-"),     ("t10", "I-"),    ("t11", "B0"),
    ("t12", "I0"),      ("t13", "B+"),    ("t14", "I+"),    ("t15", "a3"),
    ("t16", "a4"),      ("t17", "a5"),    ("t18", "a6"),    ("t19", "a7"),
    ("t20", "s0"),      ("t21", "s1"),    ("t22", "s2"),    ("t23", "s3"),
    ("t24", "s4"),      ("t25", "s5"),    ("t26", "s6")
]

REG_MAP = {f"T{i}": i for i in range(27)}
REG_MAP.update({
    "ZERO": 0, "S": 1, "A0": 1, "R": 2, "A1": 2, "F": 3, "A2": 3,
    "S_BASE": 4, "S_LINK": 5, "RA": 6, "SP": 7, "GP": 8,
    "B-": 9, "I-": 10, "B0": 11, "I0": 12, "B+": 13, "I+": 14,
    "A3": 15, "A4": 16, "A5": 17, "A6": 18, "A7": 19,
    "S0": 20, "S1": 21, "S2": 22, "S3": 23, "S4": 24, "S5": 25, "S6": 26
})

def parse_reg(tok: str) -> int:
    key = tok.strip().upper()
    if key not in REG_MAP:
        raise ValueError(f"Неизвестный регистр: '{tok}'")
    return REG_MAP[key]
