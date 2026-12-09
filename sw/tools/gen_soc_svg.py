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
  <text x="560" y="34" font-size="20" font-weight="bold" fill="#0f172a" text-anchor="middle">Архитектура вычислительной системы TRV20 SoC (Rev 0.3)</text>
  <text x="560" y="55" font-size="13" fill="#475569" text-anchor="middle">Процессорное ядро (CPU • CDU • MCU • FPU) и мост к двоичной памяти/периферии (PZ-A7100-KFB)</text>

  <rect x="330" y="75" width="755" height="515" rx="18" fill="#f1f5f9" stroke="#3b82f6" stroke-width="2.5"/>
  <text x="707" y="102" font-size="16" font-weight="bold" fill="#1e3a8a" text-anchor="middle">ПРОЦЕССОРНОЕ ЯДРО (TRV20 CORE)</text>

  <rect x="430" y="120" width="440" height="105" rx="10" fill="#fef3c7" stroke="#d97706" stroke-width="2"/>
  <text x="650" y="146" font-size="15" font-weight="bold" fill="#92400e" text-anchor="middle">[2] CDU — Control &amp; Debug Unit</text>
  <text x="650" y="167" font-size="12" fill="#78350f" text-anchor="middle">Двоичный супервизор ядра • Прямой интерфейс с отладчиком sdb</text>
  <text x="650" y="186" font-size="11" fill="#92400e" text-anchor="middle">RUN • HALT • STEP • Аппаратные Breakpoints (BP0..BP3)</text>
  <text x="650" y="204" font-size="11" fill="#92400e" text-anchor="middle">Полный доступ к регистрам t0..t26 и памяти через MCU</text>

  <rect x="920" y="120" width="145" height="105" rx="10" fill="#ecfdf5" stroke="#10b981" stroke-width="2"/>
  <text x="992" y="148" font-size="15" font-weight="bold" fill="#065f46" text-anchor="middle">[4] UART</text>
  <text x="992" y="168" font-size="11" fill="#047857" text-anchor="middle">115200 8N1</text>
  <text x="992" y="188" font-size="11" fill="#047857" text-anchor="middle">Канал sdb / IDE</text>

  <rect x="355" y="285" width="215" height="275" rx="10" fill="#dbeafe" stroke="#2563eb" stroke-width="2"/>
  <text x="462" y="313" font-size="15" font-weight="bold" fill="#1e3a8a" text-anchor="middle">[3] MCU (Мост)</text>
  <text x="462" y="335" font-size="11" fill="#1e40af" text-anchor="middle">Арбитр: CDU + CPU</text>
  <text x="462" y="355" font-size="11" fill="#1e40af" text-anchor="middle">Склейка 4 трайтов (0 DSP)</text>
  <text x="462" y="395" font-size="11" font-weight="bold" fill="#0f172a" text-anchor="middle">Кодек RAM/DDR:</text>
  <text x="462" y="413" font-size="10" fill="#334155" text-anchor="middle">20 трит ↔ 4 трайта (32b)</text>
  <text x="462" y="430" font-size="10" fill="#b45309" text-anchor="middle">Теги 243..255 (NULL, PTR)</text>
  <text x="462" y="475" font-size="11" font-weight="bold" fill="#065f46" text-anchor="middle">Мост периферии:</text>
  <text x="462" y="493" font-size="10" fill="#047857" text-anchor="middle">3×6 трит + 2 трита статуса</text>
  <text x="462" y="510" font-size="10" fill="#059669" text-anchor="middle">Троичный ↔ Двоичный AXI</text>

  <rect x="615" y="285" width="235" height="275" rx="10" fill="#faf5ff" stroke="#7c3aed" stroke-width="2"/>
  <text x="732" y="313" font-size="16" font-weight="bold" fill="#4c1d95" text-anchor="middle">[1] CPU / ЦПУ</text>
  <text x="732" y="335" font-size="11" fill="#5b21b6" text-anchor="middle">Чисто троичное ядро (20 трит)</text>
  <text x="732" y="370" font-size="11" font-weight="bold" fill="#4c1d95" text-anchor="middle">Декодер 3-уровневой ISA</text>
  <text x="732" y="388" font-size="10" fill="#334155" text-anchor="middle">Setun-10 • TRV20-C • TRV20-Full</text>
  <text x="732" y="405" font-size="10" fill="#6d28d9" text-anchor="middle">VLIW || (2 команды за 1 такт)</text>
  <text x="732" y="445" font-size="11" font-weight="bold" fill="#4c1d95" text-anchor="middle">27 регистров (t0–t26) + ω</text>
  <text x="732" y="463" font-size="10" fill="#334155" text-anchor="middle">Стек возвратов S_LINK (8 ур.)</text>
  <text x="732" y="502" font-size="11" font-weight="bold" fill="#4c1d95" text-anchor="middle">Троичное АЛУ и AGU</text>
  <text x="732" y="520" font-size="10" fill="#334155" text-anchor="middle">ADD • SUB • MUL • MIN • MAX • MUL3</text>

  <rect x="890" y="285" width="175" height="275" rx="10" fill="#fff1f2" stroke="#f43f5e" stroke-width="2" stroke-dasharray="7,4"/>
  <text x="977" y="313" font-size="15" font-weight="bold" fill="#881337" text-anchor="middle">[9] FPU (Опция)</text>
  <text x="977" y="335" font-size="11" fill="#be123c" text-anchor="middle">Сопроцессор FP</text>
  <text x="977" y="375" font-size="10" fill="#334155" text-anchor="middle">TRV20-Float (5т + 15т)</text>
  <text x="977" y="395" font-size="10" fill="#334155" text-anchor="middle">и режим ИП-2 Сетуни</text>
  <text x="977" y="430" font-size="10" fill="#e11d48" text-anchor="middle">Этап 3 разработки</text>

  <rect x="30" y="130" width="215" height="95" rx="10" fill="#eff6ff" stroke="#2563eb" stroke-width="2"/>
  <text x="137" y="158" font-size="15" font-weight="bold" fill="#1e3a8a" text-anchor="middle">[5] RAM (BRAM 64 КБ)</text>
  <text x="137" y="180" font-size="11" fill="#334155" text-anchor="middle">Boot ROM • Стек • Код Сетуни</text>
  <text x="137" y="200" font-size="10" fill="#2563eb" text-anchor="middle">0x0000_0000 .. 0x0000_FFFF</text>

  <rect x="30" y="250" width="215" height="95" rx="10" fill="#eff6ff" stroke="#2563eb" stroke-width="2"/>
  <text x="137" y="278" font-size="15" font-weight="bold" fill="#1e3a8a" text-anchor="middle">[6] DDR (DDR3 MIG)</text>
  <text x="137" y="300" font-size="11" fill="#334155" text-anchor="middle">Внешняя SDRAM (Этап 2)</text>
  <text x="137" y="320" font-size="10" fill="#2563eb" text-anchor="middle">0x1000_0000 .. 0x4FFF_FFFF</text>

  <rect x="30" y="370" width="215" height="95" rx="10" fill="#f8fafc" stroke="#64748b" stroke-width="2" stroke-dasharray="7,4"/>
  <text x="137" y="398" font-size="15" font-weight="bold" fill="#334155" text-anchor="middle">[7] Cache (Опция)</text>
  <text x="137" y="420" font-size="11" fill="#475569" text-anchor="middle">Кэш L1 для DDR3 (Этап 3)</text>
  <text x="137" y="440" font-size="10" fill="#64748b" text-anchor="middle">На 1-м этапе — байпас</text>

  <rect x="30" y="490" width="215" height="105" rx="10" fill="#ecfdf5" stroke="#10b981" stroke-width="2"/>
  <text x="137" y="518" font-size="15" font-weight="bold" fill="#065f46" text-anchor="middle">[8] Perif (AXI4-Lite)</text>
  <text x="137" y="540" font-size="11" fill="#047857" text-anchor="middle">GPIO • SPI/SD • Timer • Eth</text>
  <text x="137" y="562" font-size="10" fill="#059669" text-anchor="middle">0x0100_0000 .. 0x01FF_FFFF</text>

  <line x1="870" y1="172" x2="918" y2="172" stroke="#d97706" stroke-width="2.5" marker-end="url(#arr)" marker-start="url(#arr)"/>
  <line x1="530" y1="225" x2="480" y2="283" stroke="#d97706" stroke-width="2" marker-end="url(#arr)"/>
  <line x1="680" y1="225" x2="715" y2="283" stroke="#d97706" stroke-width="2" marker-end="url(#arr)"/>
  <line x1="570" y1="422" x2="613" y2="422" stroke="#2563eb" stroke-width="3" marker-end="url(#arr)" marker-start="url(#arr)"/>
  <line x1="850" y1="422" x2="888" y2="422" stroke="#f43f5e" stroke-width="2" stroke-dasharray="5,3" marker-end="url(#arr)"/>
  <line x1="300" y1="178" x2="300" y2="542" stroke="#2563eb" stroke-width="3"/>
  <line x1="300" y1="422" x2="353" y2="422" stroke="#2563eb" stroke-width="3" marker-end="url(#arr)" marker-start="url(#arr)"/>
  <line x1="247" y1="178" x2="300" y2="178" stroke="#2563eb" stroke-width="2.5" marker-start="url(#arr)"/>
  <line x1="247" y1="298" x2="300" y2="298" stroke="#2563eb" stroke-width="2.5" marker-start="url(#arr)"/>
  <line x1="247" y1="418" x2="300" y2="418" stroke="#64748b" stroke-width="2" stroke-dasharray="5,3" marker-start="url(#arr)"/>
  <line x1="247" y1="542" x2="300" y2="542" stroke="#10b981" stroke-width="2.5" marker-start="url(#arr)"/>

  <text x="50" y="642" font-size="13" font-weight="bold" fill="#0f172a">Этапность реализации аппаратной платформы:</text>
  <text x="50" y="664" font-size="12" fill="#1e3a8a">• Этап 1 (Базовый SoC): [1] CPU + [2] CDU (отладчик sdb) + [3] MCU (мост кодеков) + [4] UART + [5] RAM + [8] Perif.</text>
  <text x="50" y="684" font-size="12" fill="#475569">• Этап 2–3 (Расширение): Подключение внешней памяти [6] DDR3 (MIG), кэша [7] Cache и сопроцессора [9] FPU.</text>
</svg>
"""
os.makedirs("docs", exist_ok=True)
open("docs/setun_trv20_soc_v3.svg", "w", encoding="utf-8").write(SVG)
print("✅ Создано: docs/setun_trv20_soc_v3.svg")
