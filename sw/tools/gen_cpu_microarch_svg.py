#!/usr/bin/env python3
import os

SVG = """<?xml version="1.0" encoding="UTF-8"?>
<svg xmlns="http://w3.org" viewBox="0 0 1120 740" width="1120" height="740" font-family="DejaVu Sans, Arial, sans-serif">
  <defs>
    <marker id="arr" viewBox="0 0 10 10" refX="8" refY="5" markerWidth="6" markerHeight="6" orient="auto-start-reverse">
      <path d="M 0 1 L 10 5 L 0 9 z" fill="#334155"/>
    </marker>
    <marker id="arr-amber" viewBox="0 0 10 10" refX="8" refY="5" markerWidth="6" markerHeight="6" orient="auto-start-reverse">
      <path d="M 0 1 L 10 5 L 0 9 z" fill="#d97706"/>
    </marker>
  </defs>
  <rect x="0" y="0" width="1120" height="740" fill="#f8fafc" rx="12"/>
  <text x="560" y="34" font-size="20" font-weight="bold" fill="#0f172a" text-anchor="middle">Микроархитектура ЦПУ TRV20 и программная модель регистров (Rev 0.3)</text>
  <text x="560" y="55" font-size="13" fill="#475569" text-anchor="middle">Потоки данных (Datapath) • 27 регистров общего назначения (t0–t26) • Служебные регистры ядра</text>

  <!-- Блок 1: Управление выборкой -->
  <rect x="30" y="75" width="280" height="390" rx="10" fill="#faf5ff" stroke="#7c3aed" stroke-width="2"/>
  <text x="170" y="102" font-size="15" font-weight="bold" fill="#4c1d95" text-anchor="middle">Управление и выборка</text>
  <text x="170" y="135" font-size="12" font-weight="bold" fill="#5b21b6" text-anchor="middle">PC (Счётчик) + Slot (0/1)</text>
  <text x="170" y="153" font-size="10" fill="#334155" text-anchor="middle">PC + 1 | PC + offset | A* | S_LINK</text>
  <line x1="50" y1="168" x2="290" y2="168" stroke="#c4b5fd"/>
  <text x="170" y="192" font-size="12" font-weight="bold" fill="#5b21b6" text-anchor="middle">IR [19:0] (Регистр команды)</text>
  <text x="170" y="210" font-size="10" fill="#334155" text-anchor="middle">[19]: '0' Setun | '-' TRV20-C | '+' Full</text>
  <text x="170" y="226" font-size="10" fill="#b45309" text-anchor="middle">[9]: '0' посл. | '+' VLIW || | '-' усл.</text>
  <line x1="50" y1="242" x2="290" y2="242" stroke="#c4b5fd"/>
  <text x="170" y="268" font-size="12" font-weight="bold" fill="#92400e" text-anchor="middle">Стек S_LINK (8 уровней)</text>
  <text x="170" y="286" font-size="10" fill="#78350f" text-anchor="middle">Аппаратный LIFO (отображён на t5)</text>
  <line x1="50" y1="305" x2="290" y2="305" stroke="#c4b5fd"/>
  <text x="170" y="332" font-size="12" font-weight="bold" fill="#9f1239" text-anchor="middle">Флаг знака ω (1 трит)</text>
  <text x="170" y="350" font-size="11" fill="#334155" text-anchor="middle">'-' (&lt; 0) • '0' (== 0) • '+' (&gt; 0)</text>
  <text x="170" y="368" font-size="10" fill="#be123c" text-anchor="middle">Управляет JLT / JEQ / JGT / BR3</text>

  <!-- Блок 2: 27 регистров -->
  <rect x="345" y="75" width="430" height="535" rx="10" fill="#eff6ff" stroke="#2563eb" stroke-width="2"/>
  <text x="560" y="102" font-size="15" font-weight="bold" fill="#1e3a8a" text-anchor="middle">Регистровый файл: 27 × 20 тритов (t0–t26)</text>
  <text x="560" y="121" font-size="11" fill="#1e40af" text-anchor="middle">4 порта чтения (2 канала VLIW) + 2 порта записи + порт CDU</text>
  <text x="365" y="152" font-size="11" font-weight="bold" fill="#0f172a">• t0 (zero) [---]: Аппаратный ноль (запись игнорируется)</text>
  <text x="365" y="182" font-size="11" font-weight="bold" fill="#92400e">• t1 (S / a0) [--0]: Главный сумматор [17:0] / Возврат 0</text>
  <text x="365" y="206" font-size="11" font-weight="bold" fill="#92400e">• t2 (R / a1) [--+]: Регистр множителя [17:0] / Возврат 1</text>
  <text x="365" y="230" font-size="11" font-weight="bold" fill="#92400e">• t3 (F / a2) [-0-]: Индексный регистр [4:0] / Аргумент 2</text>
  <text x="365" y="254" font-size="11" font-weight="bold" fill="#92400e">• t4 (S_BASE) [-00]: Базовый адрес сегмента ОЗУ Сетуни</text>
  <text x="365" y="278" font-size="11" font-weight="bold" fill="#92400e">• t5 (S_LINK) [-0+]: Вершина аппаратного стека вызовов</text>
  <text x="365" y="310" font-size="11" font-weight="bold" fill="#1e3a8a">• t6 (ra) [-+-]: Адрес возврата RISC (JAL / JALR)</text>
  <text x="365" y="334" font-size="11" font-weight="bold" fill="#1e3a8a">• t7 (sp) [-+0]: Указатель стека | t8 (gp) [-++]: Global Ptr</text>
  <text x="365" y="368" font-size="11" font-weight="bold" fill="#5b21b6">• t9 / t10 (B- / I-) [0--..000]: 2D-индексация (пара '-')</text>
  <text x="365" y="392" font-size="11" font-weight="bold" fill="#5b21b6">• t11 / t12 (B0 / I0) [00+..0+-]: 2D-индексация (пара '0')</text>
  <text x="365" y="416" font-size="11" font-weight="bold" fill="#5b21b6">• t13 / t14 (B+ / I+) [0+0..0++]: 2D-индексация (пара '+')</text>
  <text x="365" y="450" font-size="11" font-weight="bold" fill="#047857">• t15..t19 (a3..a7) [+--..+0+]: Аргументы (caller-saved)</text>
  <text x="365" y="476" font-size="11" font-weight="bold" fill="#065f46">• t20..t26 (s0..s6) [++-..+++]: Сохраняемые (callee-saved)</text>
  <line x1="365" y1="505" x2="755" y2="505" stroke="#93c5fd"/>
  <text x="560" y="532" font-size="12" font-weight="bold" fill="#1e3a8a" text-anchor="middle">Прямой порт отладчика CDU (чтение/запись всех 27 регистров)</text>

  <!-- Блок 3: Исполнительные устройства -->
  <rect x="810" y="75" width="280" height="390" rx="10" fill="#fff1f2" stroke="#f43f5e" stroke-width="2"/>
  <text x="950" y="102" font-size="15" font-weight="bold" fill="#881337" text-anchor="middle">Исполнительные блоки</text>
  <text x="950" y="135" font-size="12" font-weight="bold" fill="#be123c" text-anchor="middle">АЛУ Канал 0 (Основной, 20т)</text>
  <text x="950" y="155" font-size="10" fill="#334155" text-anchor="middle">ADD • SUB • MUL (18×18→36т) • INV</text>
  <text x="950" y="173" font-size="10" fill="#334155" text-anchor="middle">MIN • MAX • MUL3 • SHL/SHR • NORM</text>
  <text x="950" y="191" font-size="10" fill="#e11d48" font-weight="bold" text-anchor="middle">Компаратор → ω / BEQ / BLT / BR3</text>
  <line x1="830" y1="210" x2="1070" y2="210" stroke="#fda4af"/>
  <text x="950" y="236" font-size="12" font-weight="bold" fill="#be123c" text-anchor="middle">АЛУ Канал 1 (VLIW-ускоритель)</text>
  <text x="950" y="255" font-size="10" fill="#059669" text-anchor="middle">Слот 1 за 1 такт при Трит[9] = '+' ('||')</text>
  <line x1="830" y1="274" x2="1070" y2="274" stroke="#fda4af"/>
  <text x="950" y="302" font-size="12" font-weight="bold" fill="#be123c" text-anchor="middle">AGU (Вычислитель адреса)</text>
  <text x="950" y="322" font-size="10" fill="#334155" text-anchor="middle">Сетунь: A* = S_BASE + (A ± F) × 4</text>
  <text x="950" y="340" font-size="10" fill="#334155" text-anchor="middle">RISC: rs1 + imm10 | AUIPC: PC + imm</text>
  <text x="950" y="358" font-size="10" fill="#334155" text-anchor="middle">2D: MEM[B + I]; I += off</text>
  <text x="950" y="382" font-size="10" fill="#059669" font-weight="bold" text-anchor="middle">Выход: 20 тритов адреса в MCU</text>

  <!-- Внешние порты снизу -->
  <rect x="30" y="510" width="280" height="100" rx="10" fill="#fef3c7" stroke="#d97706" stroke-width="2"/>
  <text x="170" y="538" font-size="14" font-weight="bold" fill="#92400e" text-anchor="middle">Интерфейс отладки ← [2] CDU</text>
  <text x="170" y="558" font-size="11" fill="#78350f" text-anchor="middle">HALT / STEP / RUN / BP0..BP3</text>
  <text x="170" y="576" font-size="11" fill="#78350f" text-anchor="middle">Прямое чтение/запись t0..t26 и PC</text>

  <rect x="810" y="510" width="280" height="100" rx="10" fill="#dbeafe" stroke="#2563eb" stroke-width="2"/>
  <text x="950" y="538" font-size="14" font-weight="bold" fill="#1e3a8a" text-anchor="middle">Интерфейс памяти → [3] MCU</text>
  <text x="950" y="558" font-size="11" fill="#1e40af" text-anchor="middle">Шина команд + Шина данных/MMIO</text>
  <text x="950" y="576" font-size="11" fill="#1e40af" text-anchor="middle">20 тритов данных + 20 тритов адреса</text>

  <line x1="310" y1="235" x2="343" y2="235" stroke="#334155" stroke-width="2" marker-end="url(#arr)"/>
  <line x1="775" y1="235" x2="808" y2="235" stroke="#334155" stroke-width="2.5" marker-end="url(#arr)" marker-start="url(#arr)"/>
  <line x1="775" y1="385" x2="808" y2="385" stroke="#334155" stroke-width="2" marker-end="url(#arr)"/>
  <line x1="170" y1="465" x2="170" y2="508" stroke="#d97706" stroke-width="2" marker-end="url(#arr-amber)" marker-start="url(#arr-amber)"/>
  <line x1="310" y1="560" x2="343" y2="560" stroke="#d97706" stroke-width="2" marker-end="url(#arr-amber)" marker-start="url(#arr-amber)"/>
  <line x1="950" y1="465" x2="950" y2="508" stroke="#2563eb" stroke-width="2.5" marker-end="url(#arr)" marker-start="url(#arr)"/>

  <text x="560" y="655" font-size="12" fill="#475569" text-anchor="middle">Все тракты внутри ЦПУ (регистры, АЛУ, AGU, стек S_LINK) работают в чистом уравновешенном троичном коде (-, 0, +).</text>
  <text x="560" y="675" font-size="12" fill="#475569" text-anchor="middle">Преобразование в двоичные форматы (32b AXI, DDR3, UART) выполняется исключительно в мосту MCU и супервизоре CDU.</text>
</svg>
"""
os.makedirs("docs", exist_ok=True)
open("docs/setun_trv20_cpu_microarch_v3.svg", "w", encoding="utf-8").write(SVG)
print("✅ Создано: docs/setun_trv20_cpu_microarch_v3.svg")
