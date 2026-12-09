#!/usr/bin/env python3
import glob
import re
import xml.etree.ElementTree as ET

def main():
    for path in sorted(glob.glob("docs/*.svg")):
        with open(path, encoding="utf-8") as f:
            raw = f.read()

        fixed = re.sub(r"&(?!amp;|lt;|gt;|quot;|apos;|#)", "&amp;", raw)
        if fixed != raw:
            with open(path, "w", encoding="utf-8") as f:
                f.write(fixed)

        try:
            ET.fromstring(fixed)
            print(f"✅ Валидный XML: {path}")
        except ET.ParseError as e:
            print(f"❌ Ошибка парсинга в {path}: {e}")

if __name__ == "__main__":
    main()
