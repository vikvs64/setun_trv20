function escHtml(s) { return s.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;"); }

function openAsmFile(ev) {
  const file = ev.target.files[0];
  if (!file) return;
  document.getElementById('cur-file').textContent = file.name;
  const reader = new FileReader();
  reader.onload = (e) => {
    document.getElementById('editor').value = e.target.result;
    localStorage.setItem('trv20_last_file', file.name);
    localStorage.setItem('trv20_last_src', e.target.result);
    switchTab('asm');
    document.getElementById('status').textContent = '📄 Файл загружен и запомнен';
    document.getElementById('status').style.color = '#38bdf8';
  };
  reader.readAsText(file, 'UTF-8');
  ev.target.value = '';
}

function switchTab(t) {
  ['asm', 'lst', 'dis'].forEach(x => document.getElementById('tab-' + x).classList.toggle('active', t === x));
  document.getElementById('editor').style.display = (t === 'asm') ? 'block' : 'none';
  document.getElementById('listing').style.display = (t === 'lst') ? 'block' : 'none';
  document.getElementById('disasm').style.display = (t === 'dis') ? 'block' : 'none';
}

function switchRightTab(t) {
  document.getElementById('rtab-cpu').classList.toggle('active', t === 'cpu');
  document.getElementById('rtab-mem').classList.toggle('active', t === 'mem');
  document.getElementById('view-cpu').style.display = (t === 'cpu') ? 'flex' : 'none';
  document.getElementById('view-mem').style.display = (t === 'mem') ? 'flex' : 'none';
}

function fmtSlots(text, isCur, activeSlot) {
  if (!isCur || !text.includes('|')) return text;
  const parts = text.split('|');
  const s0 = activeSlot === 0 ? `<span class="slot-active">${parts[0].trim()}</span>` : parts[0].trim();
  const s1 = activeSlot === 1 ? `<span class="slot-active">${parts[1].trim()}</span>` : parts[1].trim();
  return `${s0} | ${s1}`;
}

async function toggleBp(addr, slot) {
  if (addr === null || slot === null) return;
  const res = await fetch('/api/toggle_bp', { method: 'POST', body: JSON.stringify({ addr, slot }) });
  render(await res.json());
}

function renderListing(rows, curPc, curSlot, isHalted, bps) {
  const bpSet = new Set(bps || []);
  const lst = document.getElementById('listing');
  lst.innerHTML = rows.map(r => {
    const isCur = (r.addr === curPc && r.slot === curSlot);
    const hasBp = (r.addr !== null && r.slot !== null && bpSet.has(`${r.addr}:${r.slot}`));
    const canBp = (r.addr !== null && r.slot !== null);
    const curBg = isHalted ? 'background:#991b1b;color:#fef08a;font-weight:bold;border-left:4px solid #f59e0b;' : 'background:#1d4ed8;color:#ffffff;font-weight:bold;';
    const bpBg = hasBp && !isCur ? 'background:#450a0a;border-left:3px solid #ef4444;' : '';
    const style = r.error ? 'background:#7f1d1d;color:#fecaca;' : (isCur ? curBg : bpBg);
    const marker = hasBp ? '🔴 ' : (canBp ? '   ' : '   ');
    const clickAttr = canBp ? `onclick="toggleBp(${r.addr}, ${r.slot})" style="cursor:pointer;white-space:pre;${style}"` : `style="white-space:pre;${style}"`;
    return `<div id="${isCur ? 'cur-lst-row' : ''}" ${clickAttr}>${marker}<span style="color:${isCur ? '#fde047' : '#64748b'}">${escHtml(r.prefix)}</span> | ${escHtml(r.text)}</div>`;
  }).join('');
}

function render(st) {
  if (!st || st.status !== 'ok') return;
  document.getElementById('r-pc').textContent = `${st.pc}.${st.slot}`;
  document.getElementById('r-omega').textContent = st.omega;
  document.getElementById('r-sdec').textContent = st.s;
  document.getElementById('r-sfp').textContent = `(${(st.s / 14348907).toFixed(6)})`;
  document.getElementById('r-strits').textContent = st.s_trits;
  document.getElementById('r-stack').textContent = JSON.stringify(st.call_stack);
  document.getElementById('term').textContent = st.uart_tx;
  document.getElementById('term').scrollTop = document.getElementById('term').scrollHeight;

  ['mem', 'mmio', 'decoder', 'alu'].forEach(b => document.getElementById('blk-' + b).classList.toggle('active', (st.active_blocks || []).includes(b)));
  for (let i = 0; i < 5; i++) document.getElementById('led-' + i).classList.toggle('on', Boolean((st.leds >> i) & 1));

  window._prevRegs = window._prevRegs || {};
  if (st.regs) {
    document.getElementById('reg-grid').innerHTML = st.regs.map(r => {
      const cls = (r.idx >= 1 && r.idx <= 5) ? 'setun' : ((r.idx >= 9 && r.idx <= 14) ? 'arr' : '');
      const changed = (window._prevRegs[r.idx] !== undefined && window._prevRegs[r.idx] !== r.hex) ? 'reg-changed' : '';
      window._prevRegs[r.idx] = r.hex;
      const disp = (r.idx === 4) ? r.hex : `${r.val} (${r.hex.slice(2)})`;
      return `<div class="reg-item ${cls} ${changed}" title="${r.hex}"><span><b>${r.name}</b> <small style="color:#94a3b8">${r.alias}</small></span><span>${disp}</span></div>`;
    }).join('');
  }

  window._prevMem = window._prevMem || {};
  if (st.mem_words) {
    document.getElementById('mem-view').innerHTML = st.mem_words.map(m => {
      const changed = (window._prevMem[m.addr] !== undefined && window._prevMem[m.addr] !== m.hex);
      window._prevMem[m.addr] = m.hex;
      const isPc = (m.addr === st.pc);
      const bg = changed ? 'background:#065f46;color:#ecfdf5;font-weight:bold;' : (isPc ? 'background:#1e3a8a;color:#93c5fd;' : (m.used ? 'color:#e2e8f0;' : 'color:#475569;'));
      return `<div title="Setun FP пара [${m.addr},${m.addr+1}] = ${m.fp_pair}" style="white-space:pre;${bg}">[${String(m.addr).padStart(4, '0')}] ${m.hex} | <span style="color:#a78bfa">${m.trits}</span> | ${m.val} | <span style="color:#38bdf8">${m.flt}</span></div>`;
    }).join('');
  }

  renderListing(st.listing || [], st.pc, st.slot, st.halted, st.breakpoints);
  if (st.hit_bp) { document.getElementById('status').textContent = `🔴 Breakpoint на [${st.pc}.${st.slot}]`; document.getElementById('status').style.color = '#f87171'; }
  if (st.halted) {
    document.getElementById('status').textContent = '🛑 HALT — программа остановлена';
    document.getElementById('status').style.color = '#fbbf24';
  }
  document.getElementById('disasm').innerHTML = (st.mem_dump || []).map(r => {
    const isCur = (r.addr === st.pc);
    return `<div class="${isCur ? 'cur' : ''}" style="${isCur && st.halted ? 'background:#991b1b;color:#fef08a;' : ''}">[${String(r.addr).padStart(3, '0')}] ${r.hex} -> ${fmtSlots(r.disasm || '', isCur, st.slot)}</div>`;
  }).join('');
}

async function loadCode() {
  const src = document.getElementById('editor').value;
  localStorage.setItem('trv20_last_src', src);
  const res = await fetch('/api/load', { method: 'POST', body: JSON.stringify({ src }) });
  const data = await res.json();
  if (data.status === 'error') {
    document.getElementById('status').textContent = '❌ ' + data.error;
    document.getElementById('status').style.color = '#f87171';
    if (data.listing) { renderListing(data.listing, -1, -1, false, []); switchTab('lst'); }
  } else {
    window._prevRegs = {}; window._prevMem = {};
    document.getElementById('status').textContent = '✅ Скомпилировано и загружено в ОЗУ';
    document.getElementById('status').style.color = '#4ade80';
    render(data); switchTab('lst');
  }
}

async function refreshPorts() {
  const res = await fetch('/api/ports');
  const data = await res.json();
  const sel = document.getElementById('port-sel');
  if (!sel || !data.ports.length) return;
  const saved = localStorage.getItem('trv20_tty_port') || data.active_port;
  sel.innerHTML = data.ports.map(p => `<option value="${p}" ${p === saved ? "selected" : ""}>${p}</option>`).join('');
}
async function switchPort(port) {
  localStorage.setItem('trv20_tty_port', port);
  const tgt = document.getElementById('target-sel').value;
  const res = await fetch('/api/target', { method: 'POST', body: JSON.stringify({ target: tgt, port }) });
  const data = await res.json();
  document.getElementById('status').textContent = `🔌 Порт: ${port}`;
  render(data);
}
async function refreshPorts() {
  const res = await fetch('/api/ports');
  const data = await res.json();
  const sel = document.getElementById('port-sel');
  if (!sel || !data.ports.length) return;
  const saved = localStorage.getItem('trv20_tty_port') || data.active_port;
  sel.innerHTML = data.ports.map(p => `<option value="${p}" ${p === saved ? "selected" : ""}>${p}</option>`).join('');
}
async function switchPort(port) {
  localStorage.setItem('trv20_tty_port', port);
  const tgt = document.getElementById('target-sel').value;
  const res = await fetch('/api/target', { method: 'POST', body: JSON.stringify({ target: tgt, port }) });
  const data = await res.json();
  document.getElementById('status').textContent = `🔌 Порт: ${port}`;
  render(data);
}
async function switchTarget(key) {
  const port = document.getElementById('port-sel').value;
  const res = await fetch('/api/target', { method: 'POST', body: JSON.stringify({ target: key, port }) });
  const data = await res.json();
  document.getElementById('status').textContent = `🎯 Цель: ${data.target}`;
  render(data);
}
async function resetCpu() {
  window._prevRegs = {}; window._prevMem = {};
  const res = await fetch('/api/reset', { method: 'POST' });
  const data = await res.json();
  document.getElementById('status').textContent = '🔄 CPU сброшен (PC = 0.0)';
  document.getElementById('status').style.color = '#38bdf8';
  render(data);
}

async function step(n) {
  let res = await fetch('/api/step', { method: 'POST', body: JSON.stringify({ steps: n }) });
  let data = await res.json();
  if (data.status === 'unloaded') {
    await loadCode();
    res = await fetch('/api/step', { method: 'POST', body: JSON.stringify({ steps: n }) });
    data = await res.json();
  }
  render(data);
  const curEl = document.getElementById('cur-lst-row');
  if (curEl) curEl.scrollIntoView({ block: 'nearest' });
}

async function sendUart() {
  const inp = document.getElementById('rx-input');
  const lines = inp.value.split(/\r?\n/);
  inp.value = '';
  for (const ln of lines) {
    if (!ln.trim()) continue;
    await fetch('/api/uart_rx', { method: 'POST', body: JSON.stringify({ text: ln + '\r' }) });
    await step(500);
  }
}

function makeResizer(resId, topId, botId) {
  const res = document.getElementById(resId), topEl = document.getElementById(topId), botEl = document.getElementById(botId);
  let dragging = false;
  res.addEventListener("mousedown", (e) => { e.preventDefault(); dragging = true; res.classList.add("dragging"); });
  document.addEventListener("mousemove", (e) => {
    if (!dragging) return;
    const tRect = topEl.getBoundingClientRect(), bRect = botEl.getBoundingClientRect(), total = tRect.height + bRect.height;
    const newTop = Math.max(80, Math.min(total - 80, e.clientY - tRect.top));
    const ratio = newTop / total;
    topEl.style.flex = ratio.toFixed(4); botEl.style.flex = (1 - ratio).toFixed(4);
  });
  document.addEventListener("mouseup", () => { if (dragging) { dragging = false; res.classList.remove("dragging"); } });
}

async function init() {
  makeResizer("resizer-left", "left-top", "left-bot");
  makeResizer("resizer-right", "right-top", "right-bot");
  await refreshPorts();
  await refreshPorts();
  const savedSrc = localStorage.getItem('trv20_last_src');
  const savedName = localStorage.getItem('trv20_last_file');
  if (savedSrc) {
    document.getElementById('editor').value = savedSrc;
    if (savedName) document.getElementById('cur-file').textContent = savedName;
  } else {
    const res = await fetch('/api/default_src');
    const data = await res.json();
    document.getElementById('editor').value = data.src;
  }
  const names = ["0", "S", "R", "F", "S_BASE", "S_LINK", "ra", "sp", "gp", "B-", "I-", "B0", "I0", "B+", "I+", "a3", "a4", "a5", "a6", "a7", "s0", "s1", "s2", "s3", "s4", "s5", "s6"];
  document.getElementById('reg-grid').innerHTML = names.map((al, i) => {
    const cls = (i >= 1 && i <= 5) ? 'setun' : ((i >= 9 && i <= 14) ? 'arr' : '');
    return `<div class="reg-item ${cls}"><span><b>t${i}</b> <small style="color:#94a3b8">${al}</small></span><span>0</span></div>`;
  }).join('');
}
init();
