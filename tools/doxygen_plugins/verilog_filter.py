#!/usr/bin/env python3
## @file verilog_filter.py
## @brief Препроцессор-фильтр Doxygen для исходных кодов Verilog (.v).

import re
import sys

def parse_verilog(filename):
    with open(filename, "r", encoding="utf-8", errors="ignore") as f:
        text = f.read()

    # Сохраняем блочные комментарии Doxygen и преобразуем /// в /** */
    text = re.sub(r'///(.*)', r'/** \1 */', text)

    out = []
    in_module = False
    for line in text.splitlines():
        s = line.strip()
        m_mod = re.match(r'^module\s+([a-zA-Z0-9_]+)', s)
        if m_mod:
            in_module = True
            out.append(f"class {m_mod.group(1)} {{ public:")
            continue
        if s.startswith("endmodule") and in_module:
            in_module = False
            out.append("};")
            continue
        if in_module:
            m_port = re.match(r'^(input|output|inout)\s+(?:wire|reg)?\s*(\[[^\]]+\])?\s*([a-zA-Z0-9_]+)', s)
            if m_port:
                d, w, name = m_port.groups()
                w_str = w if w else ""
                out.append(f"  {d}_port {name}{w_str};")
                continue
            m_param = re.match(r'^parameter\s+(?:integer\s+)?([a-zA-Z0-9_]+)\s*=\s*([^,;]+)', s)
            if m_param:
                out.append(f"  parameter {m_param.group(1)} = {m_param.group(2)};")
                continue
        if s.startswith("/**") or s.startswith("*") or s.startswith("*/") or not in_module:
            out.append(line)

    print("\n".join(out))

if __name__ == "__main__":
    if len(sys.argv) > 1:
        parse_verilog(sys.argv[1])
