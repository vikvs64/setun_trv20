#!/usr/bin/env python3
import glob
import re
import xml.etree.ElementTree as ET

def escape_text_nodes(svg_text: str) -> str:
    svg_text = re.sub(r"&(?!amp;|lt;|gt;|quot;|apos;|#)", "&amp;", svg_text)
    def repl(m):
        return f">{m.group(1).replace('<', '&lt;').replace('>', '&gt;')}<"
    return re.sub(r">([^<>]+)<", repl, svg_text)

def main():
    for path in sorted(glob.glob("docs/*.svg")):
        with open(path, encoding="utf-8") as f:
            raw = f.read()
        fixed = escape_text_nodes(raw)
        if fixed != raw:
            with open(path, "w", encoding="utf-8") as f:
                f.write(fixed)
        ET.fromstring(fixed)
        print(f"✅ Проверен и исправлен для GitHub: {path}")

if __name__ == "__main__":
    main()
