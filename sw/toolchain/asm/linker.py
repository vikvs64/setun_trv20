def link_objects(obj_units: list[dict]) -> tuple[dict[int, int], list[str]]:
    """Объединяет несколько объектных модулей в единый образ памяти (база для C-компилятора)."""
    image = {}
    errors = []
    for unit in obj_units:
        if unit.get("error"):
            errors.append(f"[{unit['unit']}] {unit['error']}")
            continue
        for addr, word in unit["mem"].items():
            if addr in image:
                errors.append(f"Конфликт адресов при линковке: ячейка [{addr:04d}] в модуле {unit['unit']}")
            image[addr] = word
    return image, errors
