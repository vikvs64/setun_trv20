#!/usr/bin/env python3
## @file tcl_filter.py
## @brief Препроцессор-фильтр Doxygen для Tcl-скриптов (.tcl).

import re
import sys

def parse_tcl(filename):
    with open(filename, "r", encoding="utf-8", errors="ignore") as f:
        lines = f.readlines()

    out = []
    for line in lines:
        s = line.strip()
        if s.startswith("##"):
            out.append("///" + s[2:])
            continue
        m_proc = re.match(r'^proc\s+([a-zA-Z0-9_:]+)\s*\{([^}]*)\}', s)
        if m_proc:
            name = m_proc.group(1).replace("::", "_")
            args = ", ".join(f"tcl_arg {a}" for a in m_proc.group(2).split())
            out.append(f"void {name}({args});")
            continue

    print("\n".join(out))

if __name__ == "__main__":
    if len(sys.argv) > 1:
        parse_tcl(sys.argv[1])
