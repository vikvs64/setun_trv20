/**
 * @file app.js
 * @brief Фронтенд отладчика и эмулятора TRV20 / Сетунь IDE.
 */
window._focusMode = 'c';
window._running = false;
window._termTx = '';
window._termInBuf = '';
function escHtml(s) { return String(s).replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;"); }

function setFocusMode(mode) {
  window._focusMode = mode;
  document.getElementById('left-top').style.borderColor = (mode === 'c') ? '#10b981' : '#334155';
  document.getElementById('left-bot').style.borderColor = (mode === 'asm') ? '#3b82f6' : '#334155';
  document.getElementById('focus-badge-c').style.color = (mode === 'c') ? '#6ee7b7' : '#64748b';
  document.getElementById('focus-badge-c').textContent = (mode === 'c') ? '🎯 Фокус: Шаг по C' : 'Кликните для шага по C';
  document.getElementById('focus-badge-asm').style.color = (mode === 'asm') ? '#93c5fd' : '#64748b';
  document.getElementById('focus-badge-asm').textContent = (mode === 'asm') ? '🎯 Фокус: Шаг по ASM' : 'Кликните для шага по ASM';
  document.getElementById('btn-step1').textContent = (mode === 'c') ? '⏭ Шаг C (1)' : '⏭ Шаг ASM (1)';
}

function openAnyFile(ev, kind) {
  const file = ev.target.files[0]; if (!file) return;
  document.getElementById('cur-file').textContent = file.name;
  const reader = new FileReader();
  reader.onload = (e) => {
    if (kind === 'c') { document.getElementById('c-editor').value = e.target.result; switchCTab('edit'); setFocusMode('c'); }
    else { document.getElementById('editor').value = e.target.result; switchTab('asm'); setFocusMode('asm'); }
    document.getElementById('status').textContent = '📄 Загружен: ' + file.name;
  };
  reader.readAsText(file, 'UTF-8'); ev.target.value = '';
}

function switchCTab(t) {
  ['edit', 'dbg'].forEach(x => document.getElementById('ctab-' + x).classList.toggle('active', t === x));
  document.getElementById('c-editor').style.display = (t === 'edit') ? 'block' : 'none';
  document.getElementById('c-listing').style.display = (t === 'dbg') ? 'block' : 'none';
}

function switchTab(t) {
  ['asm', 'lst', 'dis'].forEach(x => document.getElementById('tab-' + x).classList.toggle('active', t === x));
  document.getElementById('editor').style.display = (t === 'asm') ? 'block' : 'none';
  document.getElementById('listing').style.display = (t === 'lst') ? 'block' : 'none';
  document.getElementById('disasm').style.display = (t === 'dis') ? 'block' : 'none';
}

function switchRightTab(t) {
  ['cpu', 'mem'].forEach(x => {
    document.getElementById('rtab-' + x).classList.toggle('active', t === x);
    document.getElementById('view-' + x).style.display = (t === x) ? 'flex' : 'none';
  });
}

async function toggleBp(addr, slot) {
  if (addr === null || slot === null) return;
  const res = await fetch('/api/toggle_bp', { method: 'POST', body: JSON.stringify({ addr, slot }) });
  render(await res.json());
}

function renderCListing(cLines, curCLine, isHalted, rows, bps) {
  const box = document.getElementById('c-listing');
  if (!cLines || !cLines.length) return;
  const bpSet = new Set(bps || []);
  const clineMap = {};
  (rows || []).forEach(r => {
    if (r.c_line && r.addr !== null && r.slot !== null && !(r.c_line in clineMap)) {
      clineMap[r.c_line] = [r.addr, r.slot];
    }
  });
  box.innerHTML = cLines.map((ln, idx) => {
    const lno = idx + 1;
    const target = clineMap[lno];
    const hasBp = target ? bpSet.has(`${target[0]}:${target[1]}`) : false;
    const isCur = (lno === curCLine);
    const bg = isCur ? (isHalted ? 'background:#991b1b;color:#fef08a;font-weight:bold;' : 'background:#065f46;color:#ecfdf5;font-weight:bold;border-left:4px solid #10b981;') : (hasBp ? 'background:#450a0a;border-left:3px solid #ef4444;' : '');
    const clickAttr = target ? `onclick="toggleBp(${target[0]}, ${target[1]})" title="Клик: точка останова на строке ${lno} (PC=${target[0]}.${target[1]})" style="cursor:pointer;white-space:pre;${bg}"` : `style="white-space:pre;${bg}"`;
    const marker = hasBp ? '🔴 ' : '   ';
    return `<div id="${isCur ? 'cur-c-row' : ''}" ${clickAttr}>${marker}<span style="color:${isCur ? '#6ee7b7' : '#64748b'}">${String(lno).padStart(3, ' ')} |</span> ${escHtml(ln)}</div>`;
  }).join('');
}

function renderListing(rows, curPc, curSlot, isHalted, bps, curCLine) {
  const bpSet = new Set(bps || []);
  document.getElementById('listing').innerHTML = rows.map(r => {
    const isCur = (r.addr === curPc && r.slot === curSlot);
    const inCBlock = (!isCur && curCLine && r.c_line === curCLine);
    const hasBp = (r.addr !== null && r.slot !== null && bpSet.has(`${r.addr}:${r.slot}`));
    const canBp = (r.addr !== null && r.slot !== null);
    const curBg = isHalted ? 'background:#991b1b;color:#fef08a;font-weight:bold;border-left:4px solid #f59e0b;' : 'background:#1d4ed8;color:#ffffff;font-weight:bold;';
    const style = r.error ? 'background:#7f1d1d;color:#fecaca;' : (isCur ? curBg : (hasBp ? 'background:#450a0a;border-left:3px solid #ef4444;' : (inCBlock ? 'background:#1e3a5f;' : '')));
    const clickAttr = canBp ? `onclick="toggleBp(${r.addr}, ${r.slot})" style="cursor:pointer;white-space:pre;${style}"` : `style="white-space:pre;${style}"`;
    return `<div id="${isCur ? 'cur-lst-row' : ''}" ${clickAttr}>${hasBp ? '🔴 ' : '   '}<span style="color:${isCur ? '#fde047' : '#64748b'}">${escHtml(r.prefix)}</span> | ${escHtml(r.text)}</div>`;
  }).join('');
}

function render(st) {
  if (!st || st.status !== 'ok') return;
  document.getElementById('r-pc').textContent = `${st.pc_nonary || String(st.pc).padStart(4, '0')}.${st.slot}`;
  document.getElementById('r-omega').textContent = st.omega;
  document.getElementById('r-sdec').textContent = st.s;
  document.getElementById('r-sfp').textContent = `(${(st.s / 14348907).toFixed(6)})`;
  document.getElementById('r-stack').textContent = JSON.stringify(st.call_stack);
  window._termTx = st.uart_tx || '';
  renderTerminal();

  ['mem', 'mmio', 'decoder', 'alu'].forEach(b => document.getElementById('blk-' + b).classList.toggle('active', (st.active_blocks || []).includes(b)));
  const lt = st.led_trits || new Array(5).fill(1);
  for (let i = 0; i < 5; i++) {
    const el = document.getElementById('led-' + i);
    const t = (lt[i] !== undefined) ? lt[i] : 1;
    el.classList.remove('on', 'neg', 'pos');
    if (t === 0) { el.classList.add('neg'); el.title = 'Трит: - (Синий)'; }
    else if (t === 2) { el.classList.add('pos'); el.title = 'Трит: + (Красный)'; }
    else { el.title = 'Трит: 0 (Выкл)'; }
  }

  window._prevRegs = window._prevRegs || {};
  if (st.regs) {
    document.getElementById('reg-grid').innerHTML = st.regs.map(r => {
      const cls = (r.idx >= 1 && r.idx <= 5) ? 'setun' : ((r.idx >= 9 && r.idx <= 14) ? 'arr' : '');
      const prev = window._prevRegs[r.idx];
      const changed = (prev !== undefined && prev !== r.val);
      window._prevRegs[r.idx] = r.val;
      const non = r.nonary || '4444444444';
      const disp = (r.idx === 4) ? non : (changed ? `${prev} → <b>${r.val}</b> [${non}]` : `${r.val} (${non})`);
      return `<div class="reg-item ${cls} ${changed ? 'reg-changed' : ''}" title="9-ричный: ${non}"><span><b>${r.name}</b> <small style="color:#94a3b8">${r.alias}</small></span><span>${disp}</span></div>`;
    }).join('');
  }

  window._prevMem = window._prevMem || {};
  if (st.mem_words) {
    document.getElementById('mem-view').innerHTML = st.mem_words.map(m => {
      /** @brief Переводит 20 тритов (-,0,+) в 10-значный 9-ричный код (0..8). */
      const tritsToNonary = (t) => {
        const c = (t || '').replace(/[^-+0]/g, '');
        if (c.length < 20) return '4444444444';
        let r = '';
        for (let i = 0; i < 20; i += 2) {
          const h = c[i] === '+' ? 1 : (c[i] === '-' ? -1 : 0);
          const l = c[i + 1] === '+' ? 1 : (c[i + 1] === '-' ? -1 : 0);
          r += String(h * 3 + l + 4);
        }
        return r;
      };
      const curNon = m.nonary || tritsToNonary(m.trits);
      const prevNon = window._prevMem[m.addr];
      const changed = (prevNon !== undefined && prevNon !== curNon);
      window._prevMem[m.addr] = curNon;
      const isPc = (m.addr === st.pc);
      const rowId = changed ? 'cur-mem-changed' : (isPc ? 'cur-mem-pc' : '');
      const bg = changed ? 'background:#1e3a8a;color:#93c5fd;font-weight:bold;' : (isPc ? 'background:#1e3a8a;color:#93c5fd;' : (m.used ? 'color:#e2e8f0;' : 'color:#475569;'));
      const aStr = m.addr_non || String(m.addr).padStart(4, '0');
      const nonDisp = changed ? `${prevNon} → <b>${curNon}</b>` : curNon;
      const fpVal = (m.val / 14348907).toFixed(6);
      return `<div id="${rowId}" style="white-space:pre;${bg}">[${aStr}] ${nonDisp} | <span style="color:#a78bfa">${m.trits}</span> | ${m.val} | <span style="color:#38bdf8">${fpVal}</span></div>`;
    }).join('');
  }

  renderCListing(st.c_lines || [], st.cur_c_line, st.halted, st.listing || [], st.breakpoints);
  renderListing(st.listing || [], st.pc, st.slot, st.halted, st.breakpoints, st.cur_c_line);
  if (st.halted) { document.getElementById('status').textContent = '🛑 HALT — программа завершена'; document.getElementById('status').style.color = '#fbbf24'; }
  else if (st.hit_bp) { document.getElementById('status').textContent = '🔴 Точка останова (BP)'; document.getElementById('status').style.color = '#f87171'; }
  else if (st.waiting_rx) { document.getElementById('status').textContent = '⌨ Ожидание ввода в консоль...'; document.getElementById('status').style.color = '#38bdf8'; const tEl = document.getElementById('term'); if (tEl) tEl.focus(); }
  document.getElementById('disasm').innerHTML = (st.mem_dump || []).map(r => {
    const isCur = (r.addr === st.pc);
    return `<div class="${isCur ? 'cur' : ''}">[${r.addr_non || String(r.addr).padStart(4, '0')}] ${r.nonary || ''} -> ${escHtml(r.disasm || '')}</div>`;
  }).join('');
}

async function compileC() {
  const c_src = document.getElementById('c-editor').value;
  const res = await fetch('/api/load_c', { method: 'POST', body: JSON.stringify({ c_src }) });
  const data = await res.json();
  if (data.asm_src) document.getElementById('editor').value = data.asm_src;
  if (data.status === 'error') {
    document.getElementById('status').textContent = '❌ ' + data.error; document.getElementById('status').style.color = '#f87171';
    if (data.listing) { renderListing(data.listing, -1, -1, false, [], null); switchTab('lst'); }
  } else {
    window._prevRegs = {}; window._prevMem = {};
    document.getElementById('status').textContent = '✅ C99 скомпилирован в TRV20 ASM и загружен'; document.getElementById('status').style.color = '#4ade80';
    render(data); switchCTab('dbg'); switchTab('lst'); setFocusMode('c');
  }
}

async function loadCode() {
  const src = document.getElementById('editor').value;
  const res = await fetch('/api/load', { method: 'POST', body: JSON.stringify({ src }) });
  const data = await res.json();
  if (data.status === 'error') { document.getElementById('status').textContent = '❌ ' + data.error; document.getElementById('status').style.color = '#f87171'; }
  else { window._prevRegs = {}; window._prevMem = {}; document.getElementById('status').textContent = '✅ ASM загружен в ОЗУ'; document.getElementById('status').style.color = '#4ade80'; render(data); switchTab('lst'); setFocusMode('asm'); }
}

async function resetCpu() {
  window._prevRegs = {}; window._prevMem = {};
  const res = await fetch('/api/reset', { method: 'POST' });
  document.getElementById('status').textContent = '🔄 CPU сброшен (PC = 0.0)'; render(await res.json());
}

async function smartStep(n) {
  let res = await fetch('/api/step', { method: 'POST', body: JSON.stringify({ steps: n, mode: window._focusMode }) });
  let data = await res.json();
  if (data.status === 'unloaded') { await compileC(); res = await fetch('/api/step', { method: 'POST', body: JSON.stringify({ steps: n, mode: window._focusMode }) }); data = await res.json(); }
  render(data);
  const cEl = document.getElementById('cur-c-row'); if (cEl) cEl.scrollIntoView({ block: 'center' });
  const aEl = document.getElementById('cur-lst-row'); if (aEl) aEl.scrollIntoView({ block: 'center' }); const mEl = document.getElementById('cur-mem-changed') || document.getElementById('cur-mem-pc'); if (mEl) mEl.scrollIntoView({ block: 'center' });
}

async function refreshPorts() {
  const res = await fetch('/api/ports'); const data = await res.json();
  const sel = document.getElementById('port-sel');
  if (sel && data.ports.length) sel.innerHTML = data.ports.map(p => `<option value="${p}">${p}</option>`).join('');
}
async function switchPort(port) { const r = await fetch('/api/target', { method: 'POST', body: JSON.stringify({ target: document.getElementById('target-sel').value, port }) }); render(await r.json()); }
async function switchTarget(key) { const r = await fetch('/api/target', { method: 'POST', body: JSON.stringify({ target: key, port: document.getElementById('port-sel').value }) }); render(await r.json()); }
function renderTerminal() {
  const el = document.getElementById('term');
  if (!el) return;
  el.innerHTML = escHtml(window._termTx) + '<span style="color:#fef08a">' + escHtml(window._termInBuf) + '</span><span class="term-cursor">&nbsp;</span>';
  el.scrollTop = el.scrollHeight;
}
async function flushUartInput() {
  const payload = window._termInBuf + '\r';
  window._termInBuf = '';
  renderTerminal();
  await fetch('/api/uart_rx', { method: 'POST', body: JSON.stringify({ text: payload }) });
  await runContinuous();
}
function stopRun() { window._running = false; }
async function runContinuous() {
  if (window._running) return;
  window._running = true;
  const btnRun = document.getElementById('btn-run'), btnStop = document.getElementById('btn-stop');
  if (btnRun) btnRun.style.display = 'none';
  if (btnStop) btnStop.style.display = 'inline-block';
  document.getElementById('status').textContent = '▶ Выполнение...';
  document.getElementById('status').style.color = '#4ade80';
  try {
    while (window._running) {
      let res = await fetch('/api/step', { method: 'POST', body: JSON.stringify({ steps: 50000, mode: window._focusMode }) });
      let data = await res.json();
      if (data.status === 'unloaded') { await compileC(); continue; }
      render(data);
      if (data.halted || data.hit_bp || data.waiting_rx) break;
      await new Promise(r => setTimeout(r, 15));
    }
  } finally {
    window._running = false;
    if (btnRun) btnRun.style.display = 'inline-block';
    if (btnStop) btnStop.style.display = 'none';
    const cEl = document.getElementById('cur-c-row'); if (cEl) cEl.scrollIntoView({ block: 'center' });
    const aEl = document.getElementById('cur-lst-row'); if (aEl) aEl.scrollIntoView({ block: 'center' });
  }
}
function initTerminalConsole() {
  const el = document.getElementById('term');
  if (!el) return;
  el.addEventListener('keydown', async (e) => {
    if (e.ctrlKey || e.metaKey || e.altKey) return;
    if (e.key === 'Enter') { e.preventDefault(); await flushUartInput(); }
    else if (e.key === 'Backspace') { e.preventDefault(); window._termInBuf = window._termInBuf.slice(0, -1); renderTerminal(); }
    else if (e.key.length === 1) { e.preventDefault(); window._termInBuf += e.key; renderTerminal(); }
  });
  el.addEventListener('paste', (e) => {
    e.preventDefault();
    const txt = (e.clipboardData || window.clipboardData).getData('text');
    if (txt) { window._termInBuf += txt.replace(/\r?\n/g, ''); renderTerminal(); }
  });
  renderTerminal();
}

function makeResizer(resId, topId, botId) {
  const res = document.getElementById(resId), topEl = document.getElementById(topId), botEl = document.getElementById(botId);
  let dragging = false;
  res.addEventListener("mousedown", (e) => { e.preventDefault(); dragging = true; res.classList.add("dragging"); });
  document.addEventListener("mousemove", (e) => {
    if (!dragging) return;
    const tRect = topEl.getBoundingClientRect(), bRect = botEl.getBoundingClientRect(), total = tRect.height + bRect.height;
    const ratio = Math.max(80, Math.min(total - 80, e.clientY - tRect.top)) / total;
    topEl.style.flex = ratio.toFixed(4); botEl.style.flex = (1 - ratio).toFixed(4);
  });
  document.addEventListener("mouseup", () => { if (dragging) { dragging = false; res.classList.remove("dragging"); } });
}

async function init() {
  makeResizer("resizer-left", "left-top", "left-bot"); makeResizer("resizer-right", "right-top", "right-bot");
  await refreshPorts();
  const res = await fetch('/api/default_src'); const data = await res.json();
  document.getElementById('c-editor').value = data.c_src || '';
  document.getElementById('editor').value = data.src || '';
  initTerminalConsole();
  setFocusMode('c');
}
init();

async function openBinFile(inp) { const f = inp.files[0]; if (!f) return; const buf = await f.arrayBuffer(); const b64 = btoa(String.fromCharCode(...new Uint8Array(buf))); const res = await fetch("/api/load_bin", { method: "POST", body: JSON.stringify({ name: f.name, data_b64: b64 }) }); render(await res.json()); inp.value = ""; }
