#!/usr/bin/env python3
import os

SVG_PART1 = """<?xml version="1.0" encoding="UTF-8"?>
<svg xmlns="http://w3.org" viewBox="0 0 1120 760" width="1120" height="760" font-family="DejaVu Sans, Arial, sans-serif">
  <defs>
    <marker id="arrow" viewBox="0 0 10 10" refX="8" refY="5" markerWidth="6" markerHeight="6" orient="auto-start-reverse">
      <path d="M 0 1 L 10 5 L 0 9 z" fill="#334155"/>
    </marker>
    <marker id="arrow-green" viewBox="0 0 10 10" refX="8" refY="5" markerWidth="6" markerHeight="6" orient="auto-start-reverse">
      <path d="M 0 1 L 10 5 L 0 9 z" fill="#059669"/>
    </marker>
    <marker id="arrow-amber" viewBox="0 0 10 10" refX="8" refY="5" markerWidth="6" markerHeight="6" orient="auto-start-reverse">
      <path d="M 0 1 L 10 5 L 0 9 z" fill="#d97706"/>
    </marker>
  </defs>

  <rect x="0" y="0" width="1120" height="760" fill="#f8fafc" rx="12"/>

  <text x="560" y="36" font-size="20" font-weight="bold" fill="#0f172a" text-anchor="middle">
    Архитектура чисто троичного RISC-процессора TRV20 (совместимость с ЭВМ «Сетунь»)
  </text>
  <text x="560" y="58" font-size="13" fill="#475569" text-anchor="middle">
    20-тритное слово (4 трайта × 5 тритов) • Смещённая кодировка (-, 0, +) • Троичный MMIO-мост 3×6 тритов
  </text>

  <rect x="30" y="82" width="230" height="265" rx="10" fill="#eff6ff" stroke="#3b82f6" stroke-width="2"/>
  <text x="145" y="108" font-size="15" font-weight="bold" fill="#1e3a8a" text-anchor="middle">Память и шина AXI4</text>
  <rect x="46" y="120" width="198" height="60" rx="6" fill="#ffffff" stroke="#93c5fd"/>
  <text x="145" y="141" font-size="13" font-weight="bold" fill="#1e40af" text-anchor="middle">BRAM 64 КБ / DDR3</text>
  <text x="145" y="159" font-size="11" fill="#475569" text-anchor="middle">32-бит слово = 4 трайта</text>
  <text x="145" y="173" font-size="10" fill="#64748b" text-anchor="middle">Диапазон байта: 0..242 (0x00..0xF2)</text>

  <rect x="46" y="192" width="198" height="65" rx="6" fill="#fef3c7" stroke="#f59e0b"/>
  <text x="145" y="213" font-size="13" font-weight="bold" fill="#92400e" text-anchor="middle">Аппаратные теги (243..255)</text>
  <text x="145" y="231" font-size="11" fill="#78350f" text-anchor="middle">NULL • ±INF • NaN • PTR • END</text>
  <text x="145" y="247" font-size="10" fill="#92400e" text-anchor="middle">Выделяются LUT-кодеком за 0 тактов</text>

  <rect x="46" y="269" width="198" height="62" rx="6" fill="#ecfdf5" stroke="#10b981"/>
  <text x="145" y="290" font-size="13" font-weight="bold" fill="#065f46" text-anchor="middle">Периферия (UART / GPIO)</text>
  <text x="145" y="308" font-size="11" fill="#047857" text-anchor="middle">AXI4-Lite (115200 8N1 / LED)</text>
  <text x="145" y="322" font-size="10" fill="#059669" text-anchor="middle">Доступ через IN / OUT</text>

  <rect x="305" y="82" width="215" height="265" rx="10" fill="#f0fdf4" stroke="#10b981" stroke-width="2"/>
  <text x="412" y="108" font-size="15" font-weight="bold" fill="#065f46" text-anchor="middle">Упаковщик и MMIO-мост</text>
  <rect x="320" y="120" width="185" height="96" rx="6" fill="#ffffff" stroke="#6ee7b7"/>
  <text x="412" y="141" font-size="13" font-weight="bold" fill="#047857" text-anchor="middle">Табличный LUT-кодек</text>
  <text x="412" y="160" font-size="11" fill="#334155" text-anchor="middle">8 бит ↔ 5 тритов (10 бит)</text>
  <text x="412" y="178" font-size="11" fill="#334155" text-anchor="middle">00 = -1 | 01 = 0 | 10 = +1</text>
  <text x="412" y="198" font-size="10" fill="#059669" text-anchor="middle">0 DSP • 1 такт • 40-бит шина</text>

  <rect x="320" y="228" width="185" height="103" rx="6" fill="#ecfdf5" stroke="#10b981" stroke-width="1.5"/>
  <text x="412" y="249" font-size="13" font-weight="bold" fill="#065f46" text-anchor="middle">Троичный MMIO-мост</text>
  <text x="412" y="268" font-size="11" fill="#047857" text-anchor="middle">Контейнер 3×6 тритов + 2 статуса</text>
  <text x="412" y="286" font-size="10" fill="#334155" text-anchor="middle">[5:0] B0 • [11:6] B1 • [17:12] B2</text>
  <text x="412" y="302" font-size="10" fill="#334155" text-anchor="middle">[19:18] Статус / Длина / EOF</text>
  <text x="412" y="319" font-size="10" fill="#059669" text-anchor="middle">Без двоичных команд в ядре</text>
"""
SVG_PART2 = """
  <rect x="565" y="82" width="250" height="265" rx="10" fill="#faf5ff" stroke="#8b5cf6" stroke-width="2"/>
  <text x="690" y="108" font-size="15" font-weight="bold" fill="#4c1d95" text-anchor="middle">Декодер и Регистры</text>
  <rect x="580" y="120" width="220" height="96" rx="6" fill="#ffffff" stroke="#c4b5fd"/>
  <text x="690" y="141" font-size="13" font-weight="bold" fill="#5b21b6" text-anchor="middle">Двухслотовый декодер</text>
  <text x="690" y="160" font-size="11" fill="#334155" text-anchor="middle">Слот 0 [19:10] и Слот 1 [9:0]</text>
  <text x="690" y="178" font-size="11" fill="#6d28d9" text-anchor="middle">Трит[9] = 0 → Режим «Сетунь»</text>
  <text x="690" y="198" font-size="11" fill="#6d28d9" text-anchor="middle">Трит[9] = ± → 20-трит RISC TRV20</text>

  <rect x="580" y="228" width="220" height="103" rx="6" fill="#ffffff" stroke="#c4b5fd"/>
  <text x="690" y="249" font-size="13" font-weight="bold" fill="#5b21b6" text-anchor="middle">27 регистров (t0 – t26)</text>
  <text x="690" y="268" font-size="11" fill="#334155" text-anchor="middle">t0 = 0 | t1=S, t2=R, t3=F</text>
  <text x="690" y="286" font-size="11" fill="#334155" text-anchor="middle">t4=S_BASE, t5=S_LINK (стек 8 ур.)</text>
  <text x="690" y="304" font-size="11" fill="#334155" text-anchor="middle">t9..t14: 3 пары 2D-индексов</text>
  <text x="690" y="321" font-size="10" fill="#6d28d9" text-anchor="middle">Ширина каждого: 20 тритов (40 бит)</text>

  <rect x="860" y="82" width="230" height="265" rx="10" fill="#fff1f2" stroke="#f43f5e" stroke-width="2"/>
  <text x="975" y="108" font-size="15" font-weight="bold" fill="#881337" text-anchor="middle">Исполнительный блок</text>
  <rect x="875" y="120" width="200" height="104" rx="6" fill="#ffffff" stroke="#fda4af"/>
  <text x="975" y="141" font-size="13" font-weight="bold" fill="#be123c" text-anchor="middle">20-тритное АЛУ (1 такт)</text>
  <text x="975" y="160" font-size="11" fill="#334155" text-anchor="middle">ADD • SUB • MUL • INV (перест. бит)</text>
  <text x="975" y="178" font-size="11" fill="#334155" text-anchor="middle">MIN • MAX • MUL3 • SHL/SHR (триты)</text>
  <text x="975" y="196" font-size="11" fill="#e11d48" font-weight="bold" text-anchor="middle">Флаг ω (-, 0, +) → ветвление BR3</text>
  <text x="975" y="214" font-size="10" fill="#64748b" text-anchor="middle">Чистая потритовая логика</text>

  <rect x="875" y="236" width="200" height="95" rx="6" fill="#ffffff" stroke="#fda4af"/>
  <text x="975" y="257" font-size="13" font-weight="bold" fill="#be123c" text-anchor="middle">Вычислитель адреса (AGU)</text>
  <text x="975" y="276" font-size="11" fill="#334155" text-anchor="middle">Прямая склейка 4 трайтов в AXI</text>
  <text x="975" y="294" font-size="11" fill="#334155" text-anchor="middle">A* = S_BASE + (A ± F) × 4</text>
  <text x="975" y="314" font-size="10" fill="#059669" text-anchor="middle">0 DSP • 0 тактов задержки адреса</text>

  <line x1="260" y1="168" x2="303" y2="168" stroke="#334155" stroke-width="2" marker-end="url(#arrow)" marker-start="url(#arrow)"/>
  <line x1="260" y1="295" x2="303" y2="295" stroke="#059669" stroke-width="2" marker-end="url(#arrow-green)" marker-start="url(#arrow-green)"/>
  <line x1="520" y1="205" x2="563" y2="205" stroke="#334155" stroke-width="2" marker-end="url(#arrow)" marker-start="url(#arrow)"/>
  <line x1="815" y1="205" x2="858" y2="205" stroke="#334155" stroke-width="2" marker-end="url(#arrow)" marker-start="url(#arrow)"/>
  <path d="M 975 331 L 975 366 L 145 366 L 145 349" fill="none" stroke="#d97706" stroke-width="2" stroke-dasharray="5,3" marker-end="url(#arrow-amber)"/>
  <text x="560" y="361" font-size="11" font-weight="bold" fill="#b45309" text-anchor="middle">Прямой 32-битный адрес шины AXI (4 трайта без конверсии)</text>

  <rect x="30" y="388" width="1060" height="342" rx="10" fill="#ffffff" stroke="#cbd5e1" stroke-width="2"/>
  <text x="560" y="418" font-size="16" font-weight="bold" fill="#0f172a" text-anchor="middle">
    Форматы представления данных в 20-тритном машинном слове TRV20
  </text>

  <text x="55" y="450" font-size="13" font-weight="bold" fill="#1e3a8a">1. Арифметическое и адресное слово (4 трайта × 5 тритов = 20 тритов):</text>
  <rect x="55" y="460" width="245" height="46" rx="5" fill="#dbeafe" stroke="#2563eb"/>
  <text x="177" y="481" font-size="12" font-weight="bold" fill="#1e3a8a" text-anchor="middle">Трайт 3 [19:15] (Байт 3 AXI)</text>
  <text x="177" y="497" font-size="11" fill="#1e40af" text-anchor="middle">5 тритов (0..242 / Тег)</text>
  <rect x="305" y="460" width="245" height="46" rx="5" fill="#dbeafe" stroke="#2563eb"/>
  <text x="427" y="481" font-size="12" font-weight="bold" fill="#1e3a8a" text-anchor="middle">Трайт 2 [14:10] (Байт 2 AXI)</text>
  <text x="427" y="497" font-size="11" fill="#1e40af" text-anchor="middle">5 тритов (-121..+121)</text>
  <rect x="555" y="460" width="245" height="46" rx="5" fill="#dbeafe" stroke="#2563eb"/>
  <text x="677" y="481" font-size="12" font-weight="bold" fill="#1e3a8a" text-anchor="middle">Трайт 1 [9:5] (Байт 1 AXI)</text>
  <text x="677" y="497" font-size="11" fill="#1e40af" text-anchor="middle">5 тритов (-121..+121)</text>
  <rect x="805" y="460" width="255" height="46" rx="5" fill="#dbeafe" stroke="#2563eb"/>
  <text x="932" y="481" font-size="12" font-weight="bold" fill="#1e3a8a" text-anchor="middle">Трайт 0 [4:0] (Байт 0 AXI)</text>
  <text x="932" y="497" font-size="11" fill="#1e40af" text-anchor="middle">5 тритов (младший)</text>

  <text x="55" y="538" font-size="13" font-weight="bold" fill="#4c1d95">2. Режим совместимости с ЭВМ «Сетунь» (2 команды × 10 тритов в одном слове):</text>
  <rect x="55" y="548" width="495" height="46" rx="5" fill="#f3e8ff" stroke="#7c3aed"/>
  <text x="302" y="569" font-size="11" font-weight="bold" fill="#4c1d95" text-anchor="middle">Слот 0 [19:10]: [0] Тег | [18:14] Адрес A (±121) | [13:11] Опкод | [10] Мод M</text>
  <text x="302" y="585" font-size="11" fill="#5b21b6" text-anchor="middle">Выполняется первым</text>
  <rect x="555" y="548" width="505" height="46" rx="5" fill="#f3e8ff" stroke="#7c3aed"/>
  <text x="807" y="569" font-size="11" font-weight="bold" fill="#4c1d95" text-anchor="middle">Слот 1 [9:0]: [0] Тег | [8:4] Адрес A (±121) | [3:1] Опкод | [0] Мод M</text>
  <text x="807" y="585" font-size="11" fill="#5b21b6" text-anchor="middle">Выполняется вторым (если нет перехода в Слоте 0)</text>

  <text x="55" y="626" font-size="13" font-weight="bold" fill="#065f46">3. Троичный контейнер байтовой периферии IN / OUT (3 байта × 6 тритов + 2 трита статуса):</text>
  <rect x="55" y="636" width="130" height="50" rx="5" fill="#fef3c7" stroke="#d97706"/>
  <text x="120" y="658" font-size="12" font-weight="bold" fill="#92400e" text-anchor="middle">Статус [19:18]</text>
  <text x="120" y="675" font-size="10" fill="#78350f" text-anchor="middle">2 трита (9 флагов)</text>
  <rect x="190" y="636" width="285" height="50" rx="5" fill="#d1fae5" stroke="#059669"/>
  <text x="332" y="658" font-size="12" font-weight="bold" fill="#065f46" text-anchor="middle">Байт 2 [17:12] (6 тритов)</text>
  <text x="332" y="675" font-size="10" fill="#047857" text-anchor="middle">0..255 (данные) + 256..728 (коды)</text>
  <rect x="480" y="636" width="285" height="50" rx="5" fill="#d1fae5" stroke="#059669"/>
  <text x="622" y="658" font-size="12" font-weight="bold" fill="#065f46" text-anchor="middle">Байт 1 [11:6] (6 тритов)</text>
  <text x="622" y="675" font-size="10" fill="#047857" text-anchor="middle">0..255 (данные) + 256..728 (коды)</text>
  <rect x="770" y="636" width="290" height="50" rx="5" fill="#d1fae5" stroke="#059669"/>
  <text x="915" y="658" font-size="12" font-weight="bold" fill="#065f46" text-anchor="middle">Байт 0 [5:0] (6 тритов)</text>
  <text x="915" y="675" font-size="10" fill="#047857" text-anchor="middle">Младший байт (UART RX/TX, GPIO)</text>
</svg>
"""

if __name__ == "__main__":
    out_path = os.path.join("docs", "setun_trv20_arch_v2.svg")
    os.makedirs("docs", exist_ok=True)
    with open(out_path, "w", encoding="utf-8") as f:
        f.write(SVG_PART1 + SVG_PART2)
    print(f"Схема успешно обновлена: {out_path}")



