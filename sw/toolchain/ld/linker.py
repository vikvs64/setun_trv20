from ..core.ternary import int_to_trits, pack_word_from_trits, unpack_word_to_trits
from .objfmt import load_archive, load_object

def link_objects(input_paths: list[str], entry_symbol: str = "_start") -> dict:
    objs, archives = [], []
    for p in input_paths:
        if p.endswith(".a"):
            archives.extend(load_archive(p).values())
        else:
            objs.append(load_object(p))
    defined = {s for o in objs for s in o.get("exports", {})}
    needed = {r["symbol"] for o in objs for r in o.get("relocs", [])} | {entry_symbol}
    while True:
        unresolved = needed - defined
        if not unresolved: break
        picked = [m for m in archives if set(m.get("exports", {})) & unresolved]
        if not picked: break
        for m in picked:
            objs.append(m); defined |= set(m.get("exports", {}))
            needed |= {r["symbol"] for r in m.get("relocs", [])}
        archives = [m for m in archives if m not in picked]
    text_out, data_out, t_base, d_base = [], [], [], []
    for o in objs: t_base.append(len(text_out)); text_out.extend(o.get("text", []))
    t_len = len(text_out)
    for o in objs: d_base.append(t_len + len(data_out)); data_out.extend(o.get("data", []))
    syms = {}
    for i, o in enumerate(objs):
        for s, info in o.get("exports", {}).items():
            if s in syms: raise ValueError(f"Duplicate symbol: {s}")
            syms[s] = (t_base[i] if info["section"] == ".text" else d_base[i]) + info["offset"]
    for i, o in enumerate(objs):
        for r in o.get("relocs", []):
            if r["symbol"] not in syms: raise ValueError(f"Undefined symbol: {r['symbol']}")
            tgt, off, rt = syms[r["symbol"]], r["offset"], r["type"]
            if r["section"] == ".text":
                pc = t_base[i] + off
                tr = unpack_word_to_trits(text_out[pc])
                if rt == "JAL_REL10": tr[0:10] = int_to_trits(tgt - pc, 10)
                elif rt == "IMM10_ABS": tr[0:10] = int_to_trits(tgt, 10)
                elif rt == "BRANCH_REL7": tr[3:10] = int_to_trits(tgt - pc, 7)
                elif rt == "BR3_NEGN5": tr[5:10] = int_to_trits(tgt - pc, 5)
                elif rt == "BR3_POSP5": tr[0:5] = int_to_trits(tgt - pc, 5)
                elif rt == "SETUN_ADDR5_S0": tr[14:19] = int_to_trits(tgt, 5)
                elif rt == "SETUN_ADDR5_S1": tr[4:9] = int_to_trits(tgt, 5)
                elif rt == "WORD_ABS": tr = int_to_trits(tgt, 20)
                text_out[pc] = pack_word_from_trits(tr)
            else:
                data_out[(d_base[i] - t_len) + off] = pack_word_from_trits(int_to_trits(tgt, 20))
    return {"text": text_out, "data": data_out, "entry_pc": syms.get(entry_symbol, syms.get("main", 0)), "symbols": syms}
