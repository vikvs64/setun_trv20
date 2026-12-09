#!/usr/bin/env python3
import os

SVG = """<?xml version="1.0" encoding="UTF-8"?>
<svg xmlns="http://w3.org" viewBox="0 0 1120 710" width="1120" height="710" font-family="DejaVu Sans, Arial, sans-serif">
  <defs>
    <marker id="arr" viewBox="0 0 10 10" refX="8" refY="5" markerWidth="6" markerHeight="6" orient="auto-start-reverse">
      <path d="M 0 1 L 10 5 L 0 9 z" fill="#334155"/>
    </marker>
  </defs>
  <rect x="0" y="0" width="1120" height="710" fill="#f8fafc" rx="12"/>
  <text x="560" y="34" font-size="20" font-weight="bold" fill="#0f172a" text-anchor="middle">Внутренняя архитектура CPU TRV20 и трёхуровневая система команд (Rev 0.3)</text>
  <text x="560" y="55" font-size="13" fill="#475569" text-anchor="middle">Однородное декодирование по триту [19] • Параллелизм VLIW (трит) • 27 регистров ABI (t0–t26)</text>

  <rect x="30" y="75" width="335" height="270" rx="10" fill="#faf5ff" stroke="#7c3aed" stroke-width="2"/>
  <text x="197" y="102" font-size="15" font-weight="bold" fill="#4c1d95" text-anchor="middle">1. Выборка и Декодер ISA</text>
  <text x="197" y="132" font-size="12" font-weight="bold" fill="#5b21b6" text-anchor="middle">Буфер команд IR [19:0] • Стек S_LINK (8 ур.)</text>
  <text x="197" y="152" font-size="11" fill="#6d28d9" text-anchor="middle">PC-относительные переходы (PIC без релокаций)</text>
  <line x1="50" y1="168" x2="345" y2="168" stroke="#c4b5fd"/>
  <text x="197" y="192" font-size="12" font-weight="bold" fill="#5b21b6" text-anchor="middle">Однородный декодер по триту [19]:</text>
  <text x="197" y="214" font-size="11" fill="#1e3a8a" text-anchor="middle">• Трит[19] = '0' → Пара команд Сетуни (Setun-10)</text>
  <text x="197" y="234" font-size="11" fill="#065f46" text-anchor="middle">• Трит[19] = '-' → Пара сжатых RISC (TRV20-C)</text>
  <text x="197" y="254" font-size="11" fill="#9f1239" text-anchor="middle">• Трит[19] = '+' → Полный 20-тритный TRV20-Full</text>
  <line x1="50" y1="272" x2="345" y2="272" stroke="#c4b5fd"/>
  <text x="197" y="294" font-size="11" font-weight="bold" fill="#b45309" text-anchor="middle">Трит[9] (управление парой '0' и '-'):</text>
  <text x="197" y="314" font-size="10" fill="#334155" text-anchor="middle">'0' = послед. | '+' = VLIW '||' (1 такт) | '-' = при ω != 0</text>

  <rect x="392" y="75" width="335" height="270" rx="10" fill="#eff6ff" stroke="#2563eb" stroke-width="2"/>
  <text x="559" y="102" font-size="15" font-weight="bold" fill="#1e3a8a" text-anchor="middle">2. Регистровый файл (t0–t26)</text>
  <text x="415" y="135" font-size="11" fill="#334155">• <tspan font-weight="bold">t0 (zero)</tspan>: аппаратный ноль</text>
  <text x="415" y="158" font-size="11" fill="#b45309">• <tspan font-weight="bold">t1..t5</tspan>: S(a0), R(a1), F(a2), S_BASE, S_LINK</text>
  <text x="415" y="181" font-size="11" fill="#334155">• <tspan font-weight="bold">t6..t8</tspan>: ra (возврат), sp (стек), gp (данные)</text>
  <text x="415" y="204" font-size="11" fill="#6d28d9">• <tspan font-weight="bold">t9..t14</tspan>: 3 пары 2D-индексов (B-/I-, B0/I0, B+/I+)</text>
  <text x="415" y="227" font-size="11" fill="#334155">• <tspan font-weight="bold">t15..t19</tspan>: a3..a7 (аргументы / caller-saved)</text>
  <text x="415" y="250" font-size="11" fill="#047857">• <tspan font-weight="bold">t20..t26</tspan>: s0..s6 (сохраняемые C ABI)</text>
  <line x1="415" y1="272" x2="705" y2="272" stroke="#93c5fd"/>
  <text x="559" y="294" font-size="11" font-weight="bold" fill="#1e3a8a" text-anchor="middle">Порт отладчика CDU (прямой R/W доступ)</text>
  <text x="559" y="314" font-size="10" fill="#475569" text-anchor="middle">Флаг ω ∈ {'-', '0', '+'} по старшему ненулевому триту</text>

  <rect x="755" y="75" width="335" height="270" rx="10" fill="#fff1f2" stroke="#f43f5e" stroke-width="2"/>
  <text x="922" y="102" font-size="15" font-weight="bold" fill="#881337" text-anchor="middle">3. Исполнительный тракт (2 канала)</text>
  <text x="922" y="135" font-size="12" font-weight="bold" fill="#be123c" text-anchor="middle">Троичное АЛУ (Канал 0 + Канал 1 VLIW)</text>
  <text x="922" y="158" font-size="11" fill="#334155" text-anchor="middle">ADD • SUB • MUL (18×18→36т) • INV</text>
  <text x="922" y="179" font-size="11" fill="#334155" text-anchor="middle">MIN • MAX • MUL3 • SHL/SHR • NORM</text>
  <text x="922" y="200" font-size="11" fill="#e11d48" font-weight="bold" text-anchor="middle">Ветвления: JLT/JEQ/JGT • BEQ/BLT • BR3</text>
  <line x1="775" y1="220" x2="1070" y2="220" stroke="#fda4af"/>
  <text x="922" y="246" font-size="12" font-weight="bold" fill="#be123c" text-anchor="middle">Вычислитель адреса (AGU) и 2D-движок</text>
  <text x="922" y="268" font-size="11" fill="#334155" text-anchor="middle">Сетунь: A* = S_BASE + (A ± F) × 4</text>
  <text x="922" y="289" font-size="11" fill="#334155" text-anchor="middle">2D-массивы: LD2D / ST2D (MEM[B+I]; I += off)</text>
  <text x="922" y="312" font-size="10" fill="#059669" text-anchor="middle">Передача 20-тритного адреса в мост MCU (0 DSP)</text>

  <line x1="365" y1="210" x2="390" y2="210" stroke="#334155" stroke-width="2" marker-end="url(#arr)"/>
  <line x1="727" y1="210" x2="753" y2="210" stroke="#334155" stroke-width="2" marker-end="url(#arr)"/>

  <rect x="30" y="370" width="1060" height="315" rx="10" fill="#ffffff" stroke="#cbd5e1" stroke-width="2"/>
  <text x="560" y="400" font-size="16" font-weight="bold" fill="#0f172a" text-anchor="middle">Форматы кодирования инструкций в 20-тритном слове [19:0]</text>

  <text x="55" y="432" font-size="13" font-weight="bold" fill="#1e3a8a">1. Setun-10 (Трит[19] = '0' — две 9-тритные команды Сетуни):</text>
  <rect x="55" y="442" width="1005" height="40" rx="5" fill="#eff6ff" stroke="#3b82f6"/>
  <text x="557" y="467" font-size="12" fill="#1e3a8a" text-anchor="middle">[19]='0' | Слот 0 [18:10]: A(5т) op(3т) M(1т) | [9] VLIW (0/+/-) | Слот 1 [8:0]: A(5т) op(3т) M(1т)</text>

  <text x="55" y="514" font-size="13" font-weight="bold" fill="#065f46">2. TRV20-C / VLIW (Трит[19] = '-' — две сжатые 9-тритные RISC-команды):</text>
  <rect x="55" y="524" width="1005" height="40" rx="5" fill="#ecfdf5" stroke="#10b981"/>
  <text x="557" y="549" font-size="12" fill="#065f46" text-anchor="middle">[19]='-' | Слот 0 [18:10]: op(3т) rd(3т) rs2/imm3(3т) | [9] VLIW (0/+/-) | Слот 1 [8:0]: op(3т) rd(3т) rs2/imm3(3т)</text>

  <text x="55" y="596" font-size="13" font-weight="bold" fill="#881337">3. TRV20-Full (Трит[19] = '+' — полноразрядная 20-тритная инструкция RISC):</text>
  <rect x="55" y="606" width="1005" height="48" rx="5" fill="#fff1f2" stroke="#f43f5e"/>
  <text x="557" y="627" font-size="12" font-weight="bold" fill="#881337" text-anchor="middle">[19]='+' | [18:16] op (3т) | [15:13] rd (3т) | [12:10] rs1 (3т) | [9:0] Хвост (10т: imm10 / rs2+funct3 / BR3 / 2D)</text>
  <text x="557" y="645" font-size="11" fill="#be123c" text-anchor="middle">ADD/SUB/MUL, ADDI, LDW/STW, AUIPC, LUI, JAL/JALR, BEQ/BLT, BR3 (3-путевой), LD2D/ST2D, ECALL</text>
</svg>
"""
os.makedirs("docs", exist_ok=True)
open("docs/setun_trv20_cpu_isa_v3.svg", "w", encoding="utf-8").write(SVG)
print("✅ Создано: docs/setun_trv20_cpu_isa_v3.svg")
