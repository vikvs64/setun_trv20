from pycparser import c_ast

ARG_REGS = ["a0", "a1", "a2", "a3", "a4", "a5", "a6", "a7"]
TEMP_REGS = ["s1", "s2", "s3", "s4", "s5", "s6"]

class CodeGen(c_ast.NodeVisitor):
    def __init__(self):
        self.asm: list[str] = []
        self.globals: dict[str, tuple[str, list[int]]] = {}
        self.str_literals: list[tuple[str, list[int]]] = []
        self.locals: dict[str, tuple[int, bool]] = {}
        self.frame_size = 0
        self.lbl_cnt = 0
        self.temp_sp = 0
        self.loop_stack: list[tuple[str, str]] = []
        self.cur_ret_lbl = ""

    def new_lbl(self, prefix="L") -> str:
        self.lbl_cnt += 1
        return f".{prefix}_{self.lbl_cnt}"

    def emit(self, line: str): self.asm.append(f"    {line}")
    def emit_lbl(self, lbl: str): self.asm.append(f"{lbl}:")

    def alloc_temp(self) -> str:
        if self.temp_sp >= len(TEMP_REGS): raise RuntimeError("Expr too deep")
        r = TEMP_REGS[self.temp_sp]; self.temp_sp += 1; return r

    def free_temp(self):
        if self.temp_sp > 0: self.temp_sp -= 1

    def load_imm(self, rd: str, val: int):
        if -29524 <= val <= 29524:
            self.emit(f"ADDI {rd}, zero, {val}")
        else:
            lo = ((val + 29524) % 59049) - 29524
            self.emit(f"LUI {rd}, {(val - lo) // 59049}")
            if lo != 0: self.emit(f"ADDI {rd}, {rd}, {lo}")

    def compile_ast(self, ast: c_ast.FileAST, emit_startup: bool = True) -> str:
        self.asm.extend(["; trv20-cc output", ".text"])
        if emit_startup: self.asm.extend(["    ADDI sp, zero, 4000", "    JAL ra, main", "    ECALL", ""])
        for ext in ast.ext:
            if isinstance(ext, c_ast.Decl) and not isinstance(ext.type, c_ast.FuncDecl): self._decl_global(ext)
            elif isinstance(ext, c_ast.FuncDef): self.visit(ext)
        if self.globals or self.str_literals:
            self.asm.append("\n.data")
            for _, (lbl, vals) in self.globals.items():
                self.emit_lbl(lbl); [self.emit(f".word {v}") for v in vals]
            for lbl, chars in self.str_literals:
                self.emit_lbl(lbl); [self.emit(f".word {ch}") for ch in chars]
        return "\n".join(self.asm) + "\n"

    def _decl_global(self, decl: c_ast.Decl):
        lbl = f"G_{decl.name}"
        if isinstance(decl.type, c_ast.ArrayDecl):
            sz = int(decl.type.dim.value, 0) if decl.type.dim else 1
            vals = [0] * sz
            if isinstance(decl.init, c_ast.InitList):
                for i, e in enumerate(decl.init.exprs[:sz]): vals[i] = self._eval_const(e)
            self.globals[decl.name] = (lbl, vals)
        else:
            self.globals[decl.name] = (lbl, [self._eval_const(decl.init) if decl.init else 0])

    def _eval_const(self, node) -> int:
        if isinstance(node, c_ast.Constant):
            if node.value.startswith("'"):
                return ord(node.value[1:-1].encode("utf-8").decode("unicode_escape"))
            return int(node.value, 0)
        if isinstance(node, c_ast.UnaryOp) and node.op == "-": return -self._eval_const(node.expr)
        return 0

    def visit_FuncDef(self, node: c_ast.FuncDef):
        self.locals, self.frame_size, self.temp_sp = {}, 2, 0
        self.cur_ret_lbl = self.new_lbl(f"ret_{node.decl.name}")
        params = node.decl.type.args.params if node.decl.type.args else []
        for p in params:
            if p.name: self.locals[p.name] = (self.frame_size, False); self.frame_size += 1
        self._collect_locals(node.body)
        self.emit_lbl(node.decl.name)
        self.emit(f"ADDI sp, sp, -{self.frame_size}"); self.emit("STW ra, 0(sp)"); self.emit("STW s0, 1(sp)"); self.emit("ADDI s0, sp, 0")
        for i, p in enumerate(params):
            if p.name and i < len(ARG_REGS): self.emit(f"STW {ARG_REGS[i]}, {self.locals[p.name][0]}(s0)")
        self.visit(node.body)
        self.emit_lbl(self.cur_ret_lbl); self.emit("LDW ra, 0(s0)"); self.emit("LDW s0, 1(s0)"); self.emit(f"ADDI sp, sp, {self.frame_size}"); self.emit("JALR zero, 0(ra)\n")

    def _collect_locals(self, node):
        if not node: return
        if isinstance(node, c_ast.Decl) and node.name:
            sz = int(node.type.dim.value, 0) if (isinstance(node.type, c_ast.ArrayDecl) and node.type.dim) else 1
            self.locals[node.name] = (self.frame_size, isinstance(node.type, c_ast.ArrayDecl)); self.frame_size += sz
        for _, c in node.children(): self._collect_locals(c)

    def visit_Compound(self, node):
        for s in (node.block_items or []):
            if getattr(s, "coord", None):
                self.asm.append(f"    ; @cline: {s.coord.line}")
            self.visit(s)

    def visit_Decl(self, node):
        if node.name and node.init is not None and not isinstance(node.type, c_ast.ArrayDecl):
            r = self.eval_expr(node.init); self.emit(f"STW {r}, {self.locals[node.name][0]}(s0)"); self.free_temp()
        elif node.name and isinstance(node.init, c_ast.InitList):
            off = self.locals[node.name][0]
            for i, e in enumerate(node.init.exprs): r = self.eval_expr(e); self.emit(f"STW {r}, {off+i}(s0)"); self.free_temp()

    def visit_Return(self, node):
        if node.expr is not None: r = self.eval_expr(node.expr); self.emit(f"ADDI a0, {r}, 0"); self.free_temp()
        self.emit(f"JAL zero, {self.cur_ret_lbl}")

    def _zero_cmp(self, c):
        if isinstance(c, c_ast.BinaryOp) and c.op in ("<", ">", "==") and isinstance(c.right, c_ast.Constant) and self._eval_const(c.right) == 0 and isinstance(c.left, c_ast.ID):
            return c.left.name, c.op
        return None, None

    def visit_If(self, node):
        v1, op1 = self._zero_cmp(node.cond)
        if v1 and op1 == "<" and isinstance(node.iffalse, c_ast.If):
            v2, op2 = self._zero_cmp(node.iffalse.cond)
            if v2 == v1 and op2 in (">", "==") and node.iffalse.iffalse is not None:
                ln, lp, le = self.new_lbl("b3n"), self.new_lbl("b3p"), self.new_lbl("b3e")
                r = self.eval_expr(node.cond.left); self.emit(f"BR3 {r}, {ln}, {lp}"); self.free_temp()
                self.visit(node.iffalse.iftrue if op2 == "==" else node.iffalse.iffalse); self.emit(f"JAL zero, {le}")
                self.emit_lbl(ln); self.visit(node.iftrue); self.emit(f"JAL zero, {le}")
                self.emit_lbl(lp); self.visit(node.iffalse.iffalse if op2 == "==" else node.iffalse.iftrue); self.emit_lbl(le); return
        le_lbl, end_lbl = self.new_lbl("else"), self.new_lbl("fi")
        r = self.eval_expr(node.cond); self.emit(f"BEQ {r}, zero, {le_lbl if node.iffalse else end_lbl}"); self.free_temp()
        self.visit(node.iftrue)
        if node.iffalse: self.emit(f"JAL zero, {end_lbl}"); self.emit_lbl(le_lbl); self.visit(node.iffalse)
        self.emit_lbl(end_lbl)

    def visit_While(self, node):
        lc, le = self.new_lbl("wc"), self.new_lbl("we"); self.loop_stack.append((lc, le)); self.emit_lbl(lc)
        r = self.eval_expr(node.cond); self.emit(f"BEQ {r}, zero, {le}"); self.free_temp()
        self.visit(node.stmt); self.emit(f"JAL zero, {lc}"); self.emit_lbl(le); self.loop_stack.pop()

    def visit_For(self, node):
        lc, ln, le = self.new_lbl("fc"), self.new_lbl("fn"), self.new_lbl("fe")
        if node.init: self.visit(node.init)
        self.loop_stack.append((ln, le)); self.emit_lbl(lc)
        if node.cond: r = self.eval_expr(node.cond); self.emit(f"BEQ {r}, zero, {le}"); self.free_temp()
        self.visit(node.stmt); self.emit_lbl(ln)
        if node.next: self.eval_expr(node.next); self.free_temp()
        self.emit(f"JAL zero, {lc}"); self.emit_lbl(le); self.loop_stack.pop()

    def visit_Switch(self, node):
        end_lbl = self.new_lbl("sw_end")
        cont_lbl = self.loop_stack[-1][0] if self.loop_stack else end_lbl
        self.loop_stack.append((cont_lbl, end_lbl))
        rv = self.eval_expr(node.cond)
        items = node.stmt.block_items if isinstance(node.stmt, c_ast.Compound) else [node.stmt]
        cases, def_lbl = [], None
        for idx_c, it in enumerate(items or []):
            if isinstance(it, c_ast.Case):
                lbl = self.new_lbl(f"case_{idx_c}")
                cases.append((it, lbl))
                rc = self.eval_expr(it.expr)
                self.emit(f"BEQ {rv}, {rc}, {lbl}")
                self.free_temp()
            elif isinstance(it, c_ast.Default):
                def_lbl = self.new_lbl("sw_def")
                cases.append((it, def_lbl))
        self.free_temp()
        self.emit(f"JAL zero, {def_lbl if def_lbl else end_lbl}")
        for it, lbl in cases:
            self.emit_lbl(lbl)
            for st in (it.stmts or []):
                self.visit(st)
        self.emit_lbl(end_lbl)
        self.loop_stack.pop()

    def visit_Break(self, node):
        self.emit(f"JAL zero, {self.loop_stack[-1][1]}")

    def visit_Continue(self, node):
        self.emit(f"JAL zero, {self.loop_stack[-1][0]}")

    def addr_of(self, node) -> str:
        rd = self.alloc_temp()
        if isinstance(node, c_ast.ID):
            if node.name in self.locals: self.emit(f"ADDI {rd}, s0, {self.locals[node.name][0]}")
            elif node.name in self.globals: self.emit(f"ADDI {rd}, zero, {self.globals[node.name][0]}")
            else: raise RuntimeError(f"Unknown var: {node.name}")
            return rd
        if isinstance(node, c_ast.UnaryOp) and node.op == "*": self.free_temp(); return self.eval_expr(node.expr)
        if isinstance(node, c_ast.ArrayRef):
            self.free_temp()
            is_arr = isinstance(node.name, c_ast.ID) and ((node.name.name in self.locals and self.locals[node.name.name][1]) or node.name.name in self.globals)
            base = self.addr_of(node.name) if is_arr else self.eval_expr(node.name)
            idx = self.eval_expr(node.subscript); self.emit(f"ADD {base}, {base}, {idx}"); self.free_temp(); return base
        raise RuntimeError(f"Cannot take addr of {type(node).__name__}")

    def eval_expr(self, node) -> str:
        if node is None: rd = self.alloc_temp(); self.emit(f"ADDI {rd}, zero, 0"); return rd
        if isinstance(node, c_ast.Constant):
            rd = self.alloc_temp()
            if node.type == "string":
                raw = node.value[1:-1].encode("utf-8").decode("unicode_escape")
                lbl = self.new_lbl("STR"); self.str_literals.append((lbl, [ord(c) for c in raw] + [0])); self.emit(f"ADDI {rd}, zero, {lbl}")
            else: self.load_imm(rd, self._eval_const(node))
            return rd
        if isinstance(node, c_ast.ID):
            if (node.name in self.locals and self.locals[node.name][1]) or (node.name in self.globals and len(self.globals[node.name][1]) > 1): return self.addr_of(node)
            a = self.addr_of(node); self.emit(f"LDW {a}, 0({a})"); return a
        if isinstance(node, c_ast.ArrayRef): a = self.addr_of(node); self.emit(f"LDW {a}, 0({a})"); return a
        if isinstance(node, c_ast.UnaryOp):
            if node.op == "&": return self.addr_of(node.expr)
            if node.op == "*": r = self.eval_expr(node.expr); self.emit(f"LDW {r}, 0({r})"); return r
            if node.op == "-": r = self.eval_expr(node.expr); self.emit(f"SUB {r}, zero, {r}"); return r
            if node.op in ("++", "p++", "--", "p--"):
                d = 1 if "++" in node.op else -1; a = self.addr_of(node.expr); v = self.alloc_temp(); n = self.alloc_temp()
                self.emit(f"LDW {v}, 0({a})"); self.emit(f"ADDI {n}, {v}, {d}"); self.emit(f"STW {n}, 0({a})")
                self.emit(f"ADDI {a}, {n if not node.op.startswith('p') else v}, 0"); self.free_temp(); self.free_temp(); return a
        if isinstance(node, c_ast.Assignment):
            a = self.addr_of(node.lvalue); rhs = self.eval_expr(node.rvalue)
            if node.op != "=":
                cur = self.alloc_temp(); self.emit(f"LDW {cur}, 0({a})")
                self.emit(f"{ {'+=':'ADD','-=':'SUB','*=':'MUL'}[node.op] } {rhs}, {cur}, {rhs}"); self.free_temp()
            self.emit(f"STW {rhs}, 0({a})"); self.emit(f"ADDI {a}, {rhs}, 0"); self.free_temp(); return a
        if isinstance(node, c_ast.BinaryOp):
            r1 = self.eval_expr(node.left); r2 = self.eval_expr(node.right)
            if node.op in ("+", "-", "*"): self.emit(f"{ {'+':'ADD','-':'SUB','*':'MUL'}[node.op] } {r1}, {r1}, {r2}")
            elif node.op in ("<<", ">>"): self.emit(f"{'SHL' if node.op == '<<' else 'SHR'} {r1}, {r1}, {r2}")
            elif node.op in ("==", "!=", "<", "<=", ">", ">="):
                lt, le = self.new_lbl("ct"), self.new_lbl("ce")
                ops = {"==": f"BEQ {r1}, {r2}", "!=": f"BNE {r1}, {r2}", "<": f"BLT {r1}, {r2}", ">=": f"BGE {r1}, {r2}", ">": f"BLT {r2}, {r1}", "<=": f"BGE {r2}, {r1}"}
                self.emit(f"{ops[node.op]}, {lt}"); self.emit(f"ADDI {r1}, zero, 0"); self.emit(f"JAL zero, {le}"); self.emit_lbl(lt); self.emit(f"ADDI {r1}, zero, 1"); self.emit_lbl(le)
            self.free_temp(); return r1
        if isinstance(node, c_ast.FuncCall):
            fn = node.name.name; args = node.args.exprs if node.args else []
            if fn == "__trit_inv": r = self.eval_expr(args[0]); self.emit(f"C.INV {r}"); return r
            if fn in ("__trit_min", "__trit_max"): r1 = self.eval_expr(args[0]); r2 = self.eval_expr(args[1]); self.emit(f"{'MIN' if fn=='__trit_min' else 'MAX'} {r1}, {r1}, {r2}"); self.free_temp(); return r1
            if fn == "__trit_mul3": r = self.eval_expr(args[0]); self.emit(f"MUL3 {r}, {r}, zero"); return r
            if fn in ("__trit_shl", "__trit_shr"):
                r1 = self.eval_expr(args[0])
                if isinstance(args[1], c_ast.Constant): self.emit(f"{'SHLI' if fn=='__trit_shl' else 'SHRI'} {r1}, {r1}, {self._eval_const(args[1])}"); return r1
                r2 = self.eval_expr(args[1]); self.emit(f"{'SHL' if fn=='__trit_shl' else 'SHR'} {r1}, {r1}, {r2}"); self.free_temp(); return r1
            if fn == "__trv20_outw": ra = self.eval_expr(args[0]); rv = self.eval_expr(args[1]); self.emit(f"OUTW {rv}, 0({ra})"); self.free_temp(); return ra
            if fn == "__trv20_ecall": self.emit("ECALL"); return "zero"
            if fn == "__trv20_inw": ra = self.eval_expr(args[0]); self.emit(f"INW {ra}, 0({ra})"); return ra
            if fn == "__trv20_halt": self.emit("ECALL"); return self.alloc_temp()
            saved = TEMP_REGS[:self.temp_sp]
            for sr in saved: self.emit(f"C.PUSH {sr}")
            avs = []
            for a in args:
                has_call = any(isinstance(x, c_ast.FuncCall) for _, x in c_ast.NodeVisitor().visit(a) or []) if False else ("FuncCall" in repr(a))
                if avs and has_call:
                    self.emit(f"ADDI sp, sp, -{len(avs)}")
                    for idx_p, prev in enumerate(avs): self.emit(f"STW {prev}, {idx_p}(sp)")
                v = self.eval_expr(a)
                if avs and has_call:
                    for idx_p, prev in enumerate(avs): self.emit(f"LDW {prev}, {idx_p}(sp)")
                    self.emit(f"ADDI sp, sp, {len(avs)}")
                avs.append(v)
            for i, av in enumerate(avs):
                if i < len(ARG_REGS): self.emit(f"ADDI {ARG_REGS[i]}, {av}, 0")
            for _ in avs: self.free_temp()
            self.emit(f"JAL ra, {fn}")
            for sr in reversed(saved): self.emit(f"C.POP {sr}")
            rd = self.alloc_temp(); self.emit(f"ADDI {rd}, a0, 0"); return rd
        if isinstance(node, c_ast.TernaryOp):
            le, end = self.new_lbl("telse"), self.new_lbl("tend")
            rc = self.eval_expr(node.cond); self.emit(f"BEQ {rc}, zero, {le}"); self.free_temp()
            rt = self.eval_expr(node.iftrue); self.emit(f"JAL zero, {end}"); self.free_temp()
            self.emit_lbl(le)
            rf = self.eval_expr(node.iffalse); self.emit_lbl(end)
            return rf
        if isinstance(node, c_ast.Cast): return self.eval_expr(node.expr)
        raise RuntimeError(f"Unsupported AST: {type(node).__name__}")

    def generic_visit(self, node):
        if isinstance(node, c_ast.Node): self.eval_expr(node); self.free_temp()
