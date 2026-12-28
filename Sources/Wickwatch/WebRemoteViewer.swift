import Foundation

enum WebRemoteViewer {
    static let html: String = #"""
<!DOCTYPE html>
<html lang="zh-CN">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1,maximum-scale=1,user-scalable=no,viewport-fit=cover">
<meta name="apple-mobile-web-app-capable" content="yes">
<meta name="apple-mobile-web-app-status-bar-style" content="black-translucent">
<title>Wickwatch Remote</title>
<style>
:root{--bg:#0b1417;--card:#132024;--border:rgba(255,255,255,.12);--accent:#73cfbf;--amber:#ffc461;--text:#f2f6f6;--muted:#90a6a8;--danger:#ff6b6b}
*{box-sizing:border-box;-webkit-tap-highlight-color:transparent;user-select:none;-webkit-user-select:none}
html,body{margin:0;padding:0;width:100%;height:100%;background:var(--bg);color:var(--text);font-family:-apple-system,BlinkMacSystemFont,"SF Pro Text",system-ui,sans-serif;overflow:hidden;touch-action:none}
#auth{position:fixed;inset:0;display:flex;align-items:center;justify-content:center;padding:24px;background:radial-gradient(circle at 75% 15%,rgba(255,196,97,.15),transparent 42%),linear-gradient(155deg,#0b1519,#142529);z-index:30}
.card{width:100%;max-width:340px;background:rgba(19,32,36,.92);border:1px solid var(--border);border-radius:18px;padding:24px;box-shadow:0 20px 60px rgba(0,0,0,.45);backdrop-filter:blur(16px)}
.brand{display:flex;align-items:center;gap:8px;font-size:11px;letter-spacing:2px;font-weight:700;color:var(--accent);text-transform:uppercase;margin-bottom:8px}
.dot{width:7px;height:7px;border-radius:50%;background:var(--amber);display:inline-block}
h1{margin:0 0 6px;font-size:22px;font-weight:650}
.sub{margin:0 0 18px;font-size:13px;color:var(--muted);line-height:1.45}
input.pin{width:100%;padding:13px 14px;border-radius:11px;border:1px solid var(--border);background:#0c171a;color:var(--text);font-size:22px;letter-spacing:6px;text-align:center;font-family:ui-monospace,SFMono-Regular,Menlo,monospace;outline:none;user-select:text;-webkit-user-select:text}
input.pin:focus{border-color:var(--accent)}
button.primary{width:100%;margin-top:12px;padding:12px;border:0;border-radius:11px;background:var(--accent);color:#081718;font-size:15px;font-weight:650;cursor:pointer}
button.primary:disabled{opacity:.5}
#authErr{margin-top:10px;font-size:12.5px;color:var(--danger);min-height:18px;text-align:center}
#stage{position:fixed;inset:0;display:none;background:#05090b;overflow:hidden}
#canvasWrap{position:absolute;inset:0;display:flex;align-items:center;justify-content:center;overflow:hidden}
#screen{display:block;background:#000;touch-action:none;max-width:100%;max-height:100%;object-fit:contain}
#cursor{position:fixed;width:16px;height:16px;border-radius:50%;border:2px solid #fff;background:rgba(115,207,191,.55);box-shadow:0 0 8px rgba(0,0,0,.7);pointer-events:none;transform:translate(-50%,-50%);display:none;z-index:12}
#banner{position:fixed;top:max(10px,env(safe-area-inset-top));left:50%;transform:translateX(-50%);background:rgba(15,25,29,.86);border:1px solid var(--border);border-radius:999px;padding:6px 12px;font-size:12px;color:var(--text);backdrop-filter:blur(12px);z-index:18;display:none;white-space:nowrap}
#bar{position:fixed;bottom:max(10px,env(safe-area-inset-bottom));left:50%;transform:translateX(-50%);display:flex;align-items:center;gap:6px;padding:6px 8px;background:rgba(16,28,32,.9);border:1px solid var(--border);border-radius:999px;backdrop-filter:blur(14px);z-index:20;max-width:calc(100vw - 16px);overflow-x:auto}
.btn{border:0;background:rgba(255,255,255,.08);color:var(--text);border-radius:999px;padding:7px 11px;font-size:12px;font-weight:550;cursor:pointer;white-space:nowrap;flex-shrink:0}
.btn.on{background:var(--accent);color:#061617}
.btn.warn{background:rgba(114,137,255,.28);color:#c7d4ff;border:1px solid rgba(130,152,255,.45)}
.btn.danger{background:rgba(255,107,107,.18);color:#ff9b9b}
select.btn{appearance:none;-webkit-appearance:none;padding-right:12px}
#kbDrawer{position:fixed;left:8px;right:8px;bottom:calc(max(10px,env(safe-area-inset-bottom)) + 52px);background:rgba(16,28,32,.95);border:1px solid var(--border);border-radius:14px;padding:10px;display:none;flex-direction:column;gap:8px;z-index:22;backdrop-filter:blur(14px)}
.kbRow{display:flex;gap:6px;overflow-x:auto;align-items:center}
#textIn{flex:1;min-width:120px;padding:8px 10px;border-radius:9px;border:1px solid var(--border);background:#0a1316;color:var(--text);font-size:14px;outline:none;user-select:text;-webkit-user-select:text}
.kbtn{border:1px solid var(--border);background:rgba(255,255,255,.07);color:var(--text);border-radius:8px;padding:6px 10px;font-size:12px;font-weight:600;cursor:pointer;white-space:nowrap;flex-shrink:0}
.kbtn.on{background:var(--accent);color:#061617;border-color:var(--accent)}
#statusPill{position:fixed;top:max(10px,env(safe-area-inset-top));right:10px;font-size:11px;padding:4px 9px;border-radius:999px;background:rgba(15,25,29,.72);border:1px solid var(--border);color:var(--muted);z-index:16;pointer-events:none}
</style>
</head>
<body>
<div id="auth">
  <div class="card">
    <div class="brand"><span class="dot"></span>Wickwatch</div>
    <h1>连接到 Mac 桌面</h1>
    <p class="sub">输入 Mac 上 Wickwatch「连接」页显示的 6 位访问码，或直接扫描二维码免输连接。</p>
    <input id="pinInput" class="pin" type="tel" inputmode="numeric" maxlength="6" placeholder="000000" autocomplete="one-time-code">
    <button id="connectBtn" class="primary">立即连接</button>
    <div id="authErr"></div>
  </div>
</div>

<div id="stage">
  <div id="canvasWrap"><canvas id="screen"></canvas></div>
  <div id="cursor"></div>
  <div id="banner"></div>
  <div id="statusPill">连接中…</div>

  <div id="kbDrawer">
    <div class="kbRow">
      <input id="textIn" type="text" placeholder="输入中英文后点发送…" autocomplete="off" autocorrect="off" autocapitalize="off">
      <button class="kbtn on" id="sendTextBtn">发送</button>
      <button class="kbtn" data-key="Return">↵</button>
      <button class="kbtn" data-key="Delete">⌫</button>
    </div>
    <div class="kbRow">
      <button class="kbtn" data-mod="command">⌘</button>
      <button class="kbtn" data-mod="option">⌥</button>
      <button class="kbtn" data-mod="control">⌃</button>
      <button class="kbtn" data-mod="shift">⇧</button>
      <button class="kbtn" data-key="Escape">Esc</button>
      <button class="kbtn" data-key="Tab">Tab</button>
      <button class="kbtn" data-combo="command:c">⌘C</button>
      <button class="kbtn" data-combo="command:v">⌘V</button>
      <button class="kbtn" data-combo="command:Space">⌘␣</button>
      <button class="kbtn" data-key="ArrowLeft">←</button>
      <button class="kbtn" data-key="ArrowUp">↑</button>
      <button class="kbtn" data-key="ArrowDown">↓</button>
      <button class="kbtn" data-key="ArrowRight">→</button>
    </div>
  </div>

  <div id="bar">
    <button class="btn on" id="modeBtn">触控板</button>
    <button class="btn" id="kbBtn">⌨️ 键盘</button>
    <button class="btn" id="rclickBtn">右键</button>
    <select class="btn" id="dispSel" title="切换显示器"></select>
    <select class="btn" id="qualSel" title="画质">
      <option value="fast">流畅</option>
      <option value="balanced" selected>清晰</option>
      <option value="sharp">高清</option>
    </select>
    <button class="btn" id="privBtn">断开物理屏</button>
    <button class="btn danger" id="exitBtn">断开</button>
  </div>
</div>

<script>
(() => {
  const $ = id => document.getElementById(id);
  const authEl = $('auth'), stageEl = $('stage'), pinEl = $('pinInput'), errEl = $('authErr');
  const canvas = $('screen'), ctx = canvas.getContext('2d');
  const cursorEl = $('cursor'), bannerEl = $('banner'), statusEl = $('statusPill');
  const kbDrawer = $('kbDrawer'), textIn = $('textIn'), dispSel = $('dispSel'), qualSel = $('qualSel');
  const modeBtn = $('modeBtn'), privBtn = $('privBtn');

  const isTouch = 'ontouchstart' in window || navigator.maxTouchPoints > 0;
  let touchMode = isTouch ? 'trackpad' : 'direct';
  let ws = null, authed = false, frameW = 1, frameH = 1;
  let curX = 0.5, curY = 0.5, privacyActive = false;
  let activeMods = { command: false, option: false, control: false, shift: false };
  let rendering = false, fpsCount = 0, lastFpsTs = performance.now();

  function updateModeLabel() {
    modeBtn.textContent = touchMode === 'trackpad' ? '触控板' : '直点';
    modeBtn.classList.toggle('on', touchMode === 'trackpad');
    cursorEl.style.display = (authed && touchMode === 'trackpad' && isTouch) ? 'block' : 'none';
    positionCursor();
  }

  function showBanner(msg) {
    bannerEl.textContent = msg;
    bannerEl.style.display = 'block';
    clearTimeout(showBanner._t);
    showBanner._t = setTimeout(() => bannerEl.style.display = 'none', 2600);
  }

  function send(obj) {
    if (ws && ws.readyState === 1) ws.send(JSON.stringify(obj));
  }

  function positionCursor() {
    const r = canvas.getBoundingClientRect();
    if (!r.width || !r.height) return;
    cursorEl.style.left = (r.left + curX * r.width) + 'px';
    cursorEl.style.top = (r.top + curY * r.height) + 'px';
  }

  function clientToNorm(cx, cy) {
    const r = canvas.getBoundingClientRect();
    if (!r.width || !r.height) return { x: curX, y: curY };
    return {
      x: Math.max(0, Math.min(1, (cx - r.left) / r.width)),
      y: Math.max(0, Math.min(1, (cy - r.top) / r.height))
    };
  }

  function drawFrame(buf) {
    if (rendering) return;
    const bytes = new Uint8Array(buf);
    if (bytes.length < 6 || bytes[0] !== 1) return;
    const w = (bytes[1] << 8) | bytes[2];
    const h = (bytes[3] << 8) | bytes[4];
    const blob = new Blob([bytes.subarray(5)], { type: 'image/jpeg' });
    rendering = true;
    const finish = (img) => {
      if (canvas.width !== img.width || canvas.height !== img.height) {
        canvas.width = img.width;
        canvas.height = img.height;
      }
      frameW = w || img.width;
      frameH = h || img.height;
      ctx.drawImage(img, 0, 0);
      if (img.close) img.close();
      rendering = false;
      positionCursor();
      fpsCount++;
      const now = performance.now();
      if (now - lastFpsTs >= 1500) {
        const fps = Math.round(fpsCount * 1000 / (now - lastFpsTs));
        statusEl.textContent = `${frameW}×${frameH} · ${fps} fps`;
        fpsCount = 0;
        lastFpsTs = now;
      }
    };
    if (typeof createImageBitmap === 'function') {
      createImageBitmap(blob).then(finish).catch(() => { rendering = false; });
    } else {
      const url = URL.createObjectURL(blob);
      const img = new Image();
      img.onload = () => { URL.revokeObjectURL(url); finish(img); };
      img.onerror = () => { URL.revokeObjectURL(url); rendering = false; };
      img.src = url;
    }
  }

  function connect(payload) {
    errEl.textContent = '';
    $('connectBtn').disabled = true;
    const proto = location.protocol === 'https:' ? 'wss://' : 'ws://';
    ws = new WebSocket(proto + location.host + '/ws');
    ws.binaryType = 'arraybuffer';
    ws.onopen = () => send(Object.assign({ type: 'auth' }, payload));
    ws.onmessage = (ev) => {
      if (ev.data instanceof ArrayBuffer) { drawFrame(ev.data); return; }
      let msg;
      try { msg = JSON.parse(ev.data); } catch { return; }
      if (msg.type === 'auth_ok') {
        authed = true;
        authEl.style.display = 'none';
        stageEl.style.display = 'block';
        $('connectBtn').disabled = false;
        updateDisplays(msg.displays || [], msg.selectedDisplay);
        updatePrivacy(!!msg.privacyActive);
        updateModeLabel();
        if (msg.warning) showBanner(msg.warning);
      } else if (msg.type === 'auth_err') {
        errEl.textContent = msg.message || '访问码不正确';
        $('connectBtn').disabled = false;
        ws.close();
      } else if (msg.type === 'state') {
        updateDisplays(msg.displays || [], msg.selectedDisplay);
        updatePrivacy(!!msg.privacyActive);
        if (msg.message) showBanner(msg.message);
      } else if (msg.type === 'error') {
        showBanner(msg.message || '发生错误');
      }
    };
    ws.onclose = () => {
      $('connectBtn').disabled = false;
      if (authed) {
        authed = false;
        stageEl.style.display = 'none';
        authEl.style.display = 'flex';
        errEl.textContent = '连接已断开，可重新输入访问码连接';
      }
    };
    ws.onerror = () => {
      $('connectBtn').disabled = false;
      if (!authed) errEl.textContent = '无法连接到 Mac，请确认在同一局域网或 VPN';
    };
  }

  function updateDisplays(list, selected) {
    dispSel.innerHTML = '';
    for (const d of list) {
      const opt = document.createElement('option');
      opt.value = String(d.id);
      opt.textContent = d.name + (d.virtual ? ' (虚拟)' : '');
      if (d.id === selected) opt.selected = true;
      dispSel.appendChild(opt);
    }
    dispSel.style.display = list.length > 1 ? 'inline-block' : 'none';
  }

  function updatePrivacy(on) {
    privacyActive = on;
    privBtn.textContent = on ? '恢复物理屏' : '断开物理屏';
    privBtn.classList.toggle('warn', on);
  }

  $('connectBtn').onclick = () => {
    const pin = pinEl.value.trim();
    if (!pin) { errEl.textContent = '请输入 6 位访问码'; return; }
    connect({ pin });
  };
  pinEl.addEventListener('keydown', e => { if (e.key === 'Enter') $('connectBtn').click(); });

  modeBtn.onclick = () => {
    touchMode = touchMode === 'trackpad' ? 'direct' : 'trackpad';
    updateModeLabel();
    showBanner(touchMode === 'trackpad' ? '触控板模式：滑动移光标，轻点左键，双指滚动/右键' : '直点模式：直接点击画面位置');
  };
  $('kbBtn').onclick = () => {
    const open = kbDrawer.style.display === 'flex';
    kbDrawer.style.display = open ? 'none' : 'flex';
    $('kbBtn').classList.toggle('on', !open);
    if (!open) textIn.focus();
  };
  $('rclickBtn').onclick = () => send({ type: 'rightclick', x: curX, y: curY });
  dispSel.onchange = () => send({ type: 'selectDisplay', id: Number(dispSel.value) });
  qualSel.onchange = () => send({ type: 'quality', value: qualSel.value });
  privBtn.onclick = () => send({ type: 'togglePrivacy' });
  $('exitBtn').onclick = () => { if (ws) ws.close(); };

  function currentMods() {
    return Object.keys(activeMods).filter(k => activeMods[k]);
  }
  function clearMods() {
    for (const k of Object.keys(activeMods)) activeMods[k] = false;
    document.querySelectorAll('[data-mod]').forEach(b => b.classList.remove('on'));
  }

  $('sendTextBtn').onclick = () => {
    const v = textIn.value;
    if (v) { send({ type: 'text', text: v }); textIn.value = ''; }
    textIn.focus();
  };
  textIn.addEventListener('keydown', e => {
    if (e.key === 'Enter' && !e.isComposing) {
      e.preventDefault();
      if (textIn.value) { send({ type: 'text', text: textIn.value }); textIn.value = ''; }
      else send({ type: 'key', key: 'Return', modifiers: currentMods() });
    }
  });

  document.querySelectorAll('[data-mod]').forEach(b => {
    b.onclick = () => {
      const m = b.dataset.mod;
      activeMods[m] = !activeMods[m];
      b.classList.toggle('on', activeMods[m]);
    };
  });
  document.querySelectorAll('[data-key]').forEach(b => {
    b.onclick = () => { send({ type: 'key', key: b.dataset.key, modifiers: currentMods() }); clearMods(); };
  });
  document.querySelectorAll('[data-combo]').forEach(b => {
    b.onclick = () => {
      const [m, k] = b.dataset.combo.split(':');
      send({ type: 'key', key: k, modifiers: [m] });
    };
  });

  // Touch handling (iPhone Safari)
  let tStart = 0, tMoved = false, tFingers = 0, lastT = null, lastTap = 0, last2 = null;
  canvas.addEventListener('touchstart', e => {
    if (!authed) return;
    e.preventDefault();
    tStart = performance.now();
    tMoved = false;
    tFingers = e.touches.length;
    if (tFingers === 1) {
      const t = e.touches[0];
      lastT = { x: t.clientX, y: t.clientY };
      if (touchMode === 'direct') {
        const p = clientToNorm(t.clientX, t.clientY);
        curX = p.x; curY = p.y;
        send({ type: 'move', x: curX, y: curY });
      }
    } else if (tFingers === 2) {
      last2 = {
        x: (e.touches[0].clientX + e.touches[1].clientX) / 2,
        y: (e.touches[0].clientY + e.touches[1].clientY) / 2
      };
    }
  }, { passive: false });

  canvas.addEventListener('touchmove', e => {
    if (!authed) return;
    e.preventDefault();
    if (e.touches.length === 1 && lastT) {
      const t = e.touches[0];
      const dx = t.clientX - lastT.x, dy = t.clientY - lastT.y;
      if (Math.hypot(dx, dy) > 3) tMoved = true;
      lastT = { x: t.clientX, y: t.clientY };
      if (touchMode === 'trackpad') {
        const r = canvas.getBoundingClientRect();
        const scale = 1.45;
        curX = Math.max(0, Math.min(1, curX + (dx * scale) / Math.max(200, r.width)));
        curY = Math.max(0, Math.min(1, curY + (dy * scale) / Math.max(200, r.height)));
        positionCursor();
        send({ type: 'move', x: curX, y: curY });
      } else {
        const p = clientToNorm(t.clientX, t.clientY);
        curX = p.x; curY = p.y;
        send({ type: 'move', x: curX, y: curY });
      }
    } else if (e.touches.length === 2 && last2) {
      const cx = (e.touches[0].clientX + e.touches[1].clientX) / 2;
      const cy = (e.touches[0].clientY + e.touches[1].clientY) / 2;
      const dx = cx - last2.x, dy = cy - last2.y;
      if (Math.hypot(dx, dy) > 4) tMoved = true;
      last2 = { x: cx, y: cy };
      send({ type: 'scroll', x: curX, y: curY, dx: Math.round(dx * 2.5), dy: Math.round(dy * 2.5) });
    }
  }, { passive: false });

  canvas.addEventListener('touchend', e => {
    if (!authed) return;
    e.preventDefault();
    const dt = performance.now() - tStart;
    if (!tMoved && dt < 360) {
      if (tFingers === 2) {
        send({ type: 'rightclick', x: curX, y: curY });
      } else if (tFingers === 1) {
        const now = performance.now();
        if (now - lastTap < 300) {
          send({ type: 'dblclick', x: curX, y: curY });
          lastTap = 0;
        } else {
          send({ type: 'click', x: curX, y: curY });
          lastTap = now;
        }
      }
    } else if (!tMoved && tFingers === 1 && dt >= 450) {
      send({ type: 'rightclick', x: curX, y: curY });
    }
    if (e.touches.length === 0) { lastT = null; last2 = null; tFingers = 0; }
  }, { passive: false });

  // Desktop mouse + keyboard handling
  let mouseDown = false;
  canvas.addEventListener('mousemove', e => {
    if (!authed || isTouch) return;
    const p = clientToNorm(e.clientX, e.clientY);
    curX = p.x; curY = p.y;
    send({ type: mouseDown ? 'drag' : 'move', x: curX, y: curY });
  });
  canvas.addEventListener('mousedown', e => {
    if (!authed || isTouch) return;
    e.preventDefault();
    const p = clientToNorm(e.clientX, e.clientY);
    curX = p.x; curY = p.y;
    mouseDown = e.button === 0;
    send({ type: 'mousedown', button: e.button, x: curX, y: curY });
  });
  canvas.addEventListener('mouseup', e => {
    if (!authed || isTouch) return;
    e.preventDefault();
    const p = clientToNorm(e.clientX, e.clientY);
    curX = p.x; curY = p.y;
    mouseDown = false;
    send({ type: 'mouseup', button: e.button, x: curX, y: curY });
  });
  canvas.addEventListener('contextmenu', e => e.preventDefault());
  canvas.addEventListener('wheel', e => {
    if (!authed) return;
    e.preventDefault();
    send({ type: 'scroll', x: curX, y: curY, dx: Math.round(-e.deltaX), dy: Math.round(-e.deltaY) });
  }, { passive: false });

  window.addEventListener('keydown', e => {
    if (!authed || document.activeElement === textIn || document.activeElement === pinEl) return;
    e.preventDefault();
    const mods = [];
    if (e.metaKey) mods.push('command');
    if (e.altKey) mods.push('option');
    if (e.ctrlKey) mods.push('control');
    if (e.shiftKey) mods.push('shift');
    if (e.key.length === 1 && mods.length === 0) {
      send({ type: 'text', text: e.key });
    } else {
      send({ type: 'key', key: e.key, modifiers: mods });
    }
  });
  window.addEventListener('resize', positionCursor);

  // Auto-authenticate when opened from Wickwatch's QR code (?token=...)
  const params = new URLSearchParams(location.search);
  const qrToken = params.get('token');
  if (qrToken) {
    history.replaceState(null, '', '/');
    connect({ token: qrToken });
  } else {
    pinEl.focus();
  }
})();
</script>
</body>
</html>
"""#
}
