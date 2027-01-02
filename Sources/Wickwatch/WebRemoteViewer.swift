import Foundation

enum WebRemoteViewer {
    static func html(theme: WickwatchTheme) -> String {
        #"""
<!DOCTYPE html>
<html lang="zh-CN" data-theme="\#(theme.rawValue)">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1,maximum-scale=1,user-scalable=no,viewport-fit=cover">
<meta name="apple-mobile-web-app-capable" content="yes">
<meta name="apple-mobile-web-app-status-bar-style" content="black-translucent">
<title>Wickwatch Remote</title>
<style>
:root {
  color-scheme:dark;
  --bg:#0b1417; --stage:#05090b; --card:#132024; --field:#0c171a; --chrome:#101c20;
  --text:#f2f6f6; --muted:#a0b3b5; --accent:#73cfbf; --on-accent:#081718;
  --line:#405054; --key:#223136; --gold:#ffc461; --danger:#ffa8a8; --danger-bg:#48282c;
  --warn:#d3ddff; --warn-bg:#343f64; --cursor:#438a81;
  --backdrop:radial-gradient(circle at 75% 15%,#393229,transparent 42%),linear-gradient(155deg,#0b1519,#142529);
  --radius:18px; --key-radius:9px; --pill:999px;
  --title-font:-apple-system,BlinkMacSystemFont,system-ui,sans-serif;
}
:root[data-theme="spongeBob"] {
  color-scheme:light;
  --bg:#0a4249; --stage:#082d32; --card:#f1fbf6; --field:#fcfffd; --chrome:#e3f5ef;
  --text:#163e40; --muted:#426566; --accent:#09676c; --on-accent:#f5fffc;
  --line:#73938c; --key:#cde7df; --gold:#f9cc4d; --danger:#812e2b; --danger-bg:#f7dcce;
  --warn:#54390b; --warn-bg:#ffe193; --cursor:#12757a;
  --backdrop:radial-gradient(ellipse at 78% 12%,#368a8b,transparent 56%),linear-gradient(155deg,#187079,#0a4249 75%);
  --masthead:linear-gradient(110deg,#0a4249,#187079);
  --radius:16px; --key-radius:10px; --pill:16px;
}
:root[data-theme="titan"] {
  --bg:#192821; --stage:#101b16; --card:#26372e; --field:#192a23; --chrome:#21332b;
  --text:#f3f2e5; --muted:#c2cbbc; --accent:#c5d6a6; --on-accent:#1c3122;
  --line:#647567; --key:#344a3e; --gold:#d2b878; --danger:#ffc3ad; --danger-bg:#563931;
  --warn:#f9eed7; --warn-bg:#584a34; --cursor:#92aa78;
  --backdrop:linear-gradient(143deg,#193126,#3b5242 52%,#17241f);
  --radius:8px; --key-radius:5px; --pill:8px;
  --title-font:Georgia,"Songti SC","Songti TC",serif;
}
:root[data-theme="onePiece"] {
  --bg:#12374a; --stage:#081923; --card:#14394b; --field:#0d2839; --chrome:#102e40;
  --text:#f1ebdc; --muted:#b8cece; --accent:#e2b568; --on-accent:#292111;
  --line:#547079; --key:#214659; --gold:#edc77c; --danger:#ffb4a0; --danger-bg:#533538;
  --warn:#132f40; --warn-bg:#b1d8d3; --cursor:#a1814d;
  --backdrop:radial-gradient(ellipse at 72% 10%,#20576a,transparent 62%),linear-gradient(145deg,#183f4e,#0c2537 75%);
  --radius:16px; --key-radius:6px; --pill:12px;
  --title-font:Georgia,"Songti SC","Songti TC",serif;
}
:root[data-theme="naruto"] {
  color-scheme:light;
  --bg:#242629; --stage:#151516; --card:#eee7db; --field:#faf6ec; --chrome:#ece4d5;
  --text:#2e2926; --muted:#65594d; --accent:#9d3e28; --on-accent:#fffaf2;
  --line:#b5a799; --key:#e0d5c5; --gold:#d66b46; --danger:#8c2933; --danger-bg:#efd4cc;
  --warn:#fff9e7; --warn-bg:#6e4d29; --cursor:#ae593e;
  --backdrop:radial-gradient(ellipse at 74% 20%,#50312c,transparent 63%),linear-gradient(145deg,#313131,#202125 75%);
  --radius:6px; --key-radius:4px; --pill:6px;
  --title-font:"Hiragino Mincho ProN","Songti SC",Georgia,serif;
}
:root[data-theme="bleach"] {
  color-scheme:light;
  --bg:#161720; --stage:#0d0e13; --card:#f7f7f9; --field:#fff; --chrome:#eeedf1;
  --text:#20212a; --muted:#5d5c67; --accent:#a32d22; --on-accent:#fffaf7;
  --line:#85828c; --key:#dedde4; --gold:#df5945; --danger:#852b29; --danger-bg:#f7dcda;
  --warn:#633815; --warn-bg:#ffe0ad; --cursor:#ae392c;
  --backdrop:linear-gradient(148deg,#161720 22%,#37303a 65%,#20212a);
  --masthead:linear-gradient(110deg,#161720,#37303a);
  --radius:5px; --key-radius:3px; --pill:5px;
  --title-font:"Hiragino Mincho ProN","Songti SC",Georgia,serif;
}
@media (prefers-color-scheme:dark) {
  :root[data-theme="spongeBob"] {
    color-scheme:dark;
    --card:#173e41; --field:#103034; --chrome:#163a3e; --text:#ebfbf3; --muted:#b5d4cd;
    --accent:#8fdfce; --on-accent:#103b3b; --line:#628880; --key:#285257;
    --danger:#ffc4b2; --danger-bg:#59332f; --warn:#ffe193; --warn-bg:#55421d;
  }
  :root[data-theme="bleach"] {
    color-scheme:dark;
    --card:#24242d; --field:#191a22; --chrome:#202129; --text:#f3f2f6; --muted:#c3bfc9;
    --accent:#ff9984; --on-accent:#311a18; --line:#777581; --key:#363640;
    --danger:#ffc2b8; --danger-bg:#552c30; --warn:#ffdda6; --warn-bg:#503b29;
  }
}
* { box-sizing:border-box; -webkit-tap-highlight-color:transparent; user-select:none; -webkit-user-select:none }
html,body { margin:0; width:100%; height:100%; background:var(--bg); color:var(--text);
  font-family:-apple-system,BlinkMacSystemFont,"SF Pro Text",system-ui,sans-serif; overflow:hidden }
button,select,input { font:inherit }
button,select { cursor:pointer }
input { user-select:text; -webkit-user-select:text }
button:focus-visible,select:focus-visible,input:focus-visible { outline:2px solid var(--accent); outline-offset:2px }
button:active:not(:disabled) { opacity:.8 }
#auth { position:fixed; inset:0; display:flex; padding:20px; overflow:auto; background:var(--backdrop); z-index:30 }
.card { position:relative; width:100%; max-width:354px; margin:auto; background:var(--card); border:1px solid var(--line);
  border-radius:var(--radius); padding:24px; box-shadow:0 12px 34px #0004 }
.brand { display:flex; align-items:center; gap:8px; color:var(--accent); font-size:11px; font-weight:700;
  letter-spacing:2px; text-transform:uppercase; margin-bottom:8px }
.dot { width:7px; height:7px; border-radius:50%; background:var(--gold) }
.emblem,.chart { display:none; pointer-events:none }
[data-theme="spongeBob"] .sponge,[data-theme="titan"] .scout,[data-theme="onePiece"] .ocean,
[data-theme="naruto"] .leaf,[data-theme="bleach"] .hollow { display:inline-block }
:root:not([data-theme="classic"]) .dot { display:none }
.emblem { width:48px; height:48px; flex:none }
.chart { position:absolute; width:118px; height:74px; right:20px; top:12px; color:var(--gold); opacity:.45 }
@media (max-width:360px) { .chart { width:76px; right:14px } }
[data-theme="naruto"] .chart { color:#955a44; opacity:.30 }
[data-theme="onePiece"] .card { border-top:2px solid var(--gold); box-shadow:inset 0 0 0 4px var(--card),inset 0 0 0 5px #74938b50,0 12px 34px #0004 }
[data-theme="naruto"] .card { border-top:6px solid #633329; border-bottom:3px solid #633329; box-shadow:inset 4px 0 #d8cabb,0 12px 34px #0004 }
[data-theme="titan"] .card { border-top:2px solid var(--gold); outline:1px dashed #acb59a70; outline-offset:-6px }
:root:not([data-theme="classic"]) .brand { margin-bottom:15px; gap:10px }
:root:is([data-theme="spongeBob"],[data-theme="bleach"]) .brand { margin:-24px -24px 16px; padding:12px 18px;
  border-radius:calc(var(--radius) - 1px) calc(var(--radius) - 1px) 0 0; border-bottom:2px solid var(--gold);
  color:#fff; background:var(--masthead) }
.brand .chart { position:static; width:72px; min-width:0; height:42px; margin-left:auto; flex:0 1 72px; opacity:1 }
h1 { position:relative; margin:0 0 6px; font:650 22px/1.3 var(--title-font) }
.sub { margin:0 0 18px; font-size:13px; color:var(--muted); line-height:1.5 }
input.pin { width:100%; padding:13px 14px; border-radius:var(--key-radius); border:1px solid var(--line);
  background:var(--field); color:var(--text); font:22px ui-monospace,SFMono-Regular,Menlo,monospace; letter-spacing:6px; text-align:center }
input::placeholder { color:var(--muted); opacity:1 }
button.primary { width:100%; margin-top:12px; padding:12px; border:0; border-radius:var(--key-radius);
  background:var(--accent); color:var(--on-accent); font-size:15px; font-weight:650 }
button.primary:disabled { opacity:.55 }
#authErr { margin-top:10px; font-size:12.5px; color:var(--danger); min-height:18px; text-align:center }
#stage { position:fixed; inset:0; display:none; background:var(--stage); overflow:hidden }
#canvasWrap { position:absolute; inset:0; display:flex; align-items:center; justify-content:center; overflow:hidden }
#screen { display:block; background:#000; touch-action:none; max-width:100%; max-height:100%; object-fit:contain }
#cursor { position:fixed; width:16px; height:16px; border-radius:50%; border:2px solid #fff; background:var(--cursor);
  box-shadow:0 0 4px #000b; pointer-events:none; transform:translate(-50%,-50%); display:none; z-index:12 }
#banner,#bar,#kbDrawer,#statusPill { border:1px solid var(--line); background:var(--chrome); color:var(--text) }
#banner,#bar { border-radius:var(--pill) }
#banner { position:fixed; top:max(10px,env(safe-area-inset-top)); left:50%; transform:translateX(-50%); padding:7px 12px; max-width:calc(100% - 20px); width:max-content;
  font-size:12px; z-index:18; pointer-events:none }
#banner:empty { padding:0; border:0 }
.remoteControls { position:fixed; bottom:max(10px,env(safe-area-inset-bottom),calc(var(--keyboard-inset,0px) + 6px)); left:max(8px,env(safe-area-inset-left)); right:max(8px,env(safe-area-inset-right));
  display:flex; flex-direction:column; align-items:center; gap:6px; z-index:20; pointer-events:none }
#bar { display:flex; align-items:center; gap:6px; padding:6px 8px; max-width:100%; overflow-x:auto; pointer-events:auto }
.btn,.kbtn { background:var(--key); color:var(--text); white-space:nowrap; flex-shrink:0; font-size:12px; font-weight:600 }
.btn { border:0; border-radius:var(--pill); padding:8px 11px }
.btn.on,.kbtn.on { background:var(--accent); color:var(--on-accent) }
.btn.warn { background:var(--warn-bg); color:var(--warn) }
.btn.danger { background:var(--danger-bg); color:var(--danger) }
select.btn { appearance:none; -webkit-appearance:none }
#kbDrawer { width:min(100%,740px); border-radius:var(--radius); padding:10px; display:none; flex-direction:column; gap:8px; pointer-events:auto }
.kbRow { display:flex; gap:6px; overflow-x:auto; align-items:center }
#textIn { flex:1; min-width:120px; padding:8px 10px; border-radius:var(--key-radius); border:1px solid var(--line);
  background:var(--field); color:var(--text); font-size:16px }
.kbtn { border:1px solid var(--line); border-radius:var(--key-radius); padding:7px 10px }
.kbtn.on { border-color:var(--accent) }
#statusPill { position:fixed; display:flex; align-items:center; gap:5px; top:max(10px,env(safe-area-inset-top)); right:max(10px,env(safe-area-inset-right));
  font:11px ui-monospace,SFMono-Regular,Menlo,monospace; padding:4px 9px; border-radius:var(--pill);
  color:var(--muted); z-index:16; pointer-events:none }
#statusPill .emblem { width:18px; height:18px }
[data-theme="onePiece"] #bar,[data-theme="onePiece"] #kbDrawer { border-bottom:2px solid var(--gold) }
[data-theme="naruto"] #bar,[data-theme="naruto"] #kbDrawer { border-left:4px solid #9d3e28 }
[data-theme="titan"] #bar,[data-theme="titan"] #kbDrawer { border-top:2px solid var(--gold) }
:is([data-theme="spongeBob"],[data-theme="bleach"]) :is(#bar,#kbDrawer) { border-top:2px solid var(--gold) }
:is([data-theme="spongeBob"],[data-theme="bleach"]) #banner.warn { color:var(--warn); background:var(--warn-bg); border-color:currentColor }
:is([data-theme="spongeBob"],[data-theme="bleach"]) #banner.danger { color:var(--danger); background:var(--danger-bg); border-color:currentColor }
:is([data-theme="spongeBob"],[data-theme="bleach"]) button.primary:disabled { background:var(--key); color:var(--muted); opacity:1 }
</style>
</head>
<body>
<svg xmlns="http://www.w3.org/2000/svg" aria-hidden="true" width="0" height="0" style="position:absolute">
  <defs>
    <symbol id="sponge-face" viewBox="0 0 52 52">
      <g stroke="#483d2b" stroke-width="1.6" stroke-linejoin="round">
        <path d="M5 8q-1-4 4-4 4 2 8 0 4-2 8 0 4 2 8 0 4-2 8 0 7-2 6 4-2 4 0 8 2 4 0 8-1 3 0 7 1 5-4 6H9q-6 0-4-6 1-4-1-8-1-3 1-7 1-4 0-8Z" fill="#ffdc47"/>
        <path d="M7 35h38v7H7Z" fill="#fff9e5"/>
        <path d="M7 41h38v6q-8 2-18 0-11 2-20 0Z" fill="#9b5e34"/>
        <path d="m16 35 7 5 3-4 4 4 6-5" fill="#fff9e5"/>
        <path d="m23 36 6 0-2 4 2 4-3 3-3-3 2-4Z" fill="#cc382f" stroke-width="1"/>
      </g>
      <g fill="#c89c26"><circle cx="9" cy="11" r="2.6"/><circle cx="42" cy="9" r="1.8"/>
        <ellipse cx="9" cy="29" rx="2.8" ry="1.9"/><circle cx="42" cy="26" r="2.2"/></g>
      <g fill="#fffdf1" stroke="#413a2f" stroke-width="1.4">
        <path d="m14 10-2-3m6 2V5m4 5 2-3m5 3-2-3m6 2V5m4 5 2-3" fill="none" stroke-width="2" stroke-linecap="round"/>
        <ellipse cx="18.7" cy="16.7" rx="7.7" ry="8"/><ellipse cx="33.3" cy="16.7" rx="7.7" ry="8"/>
        <path d="M13 26q11 10 25-1" fill="none" stroke-linecap="round"/>
        <path d="m21 29 4 1v4h-4Zm6 1 4-1v5h-4Z"/>
      </g>
      <g fill="#42a8da" stroke="#24536d" stroke-width=".9"><circle cx="20" cy="17" r="4.5"/><circle cx="32" cy="17" r="4.5"/></g>
      <g fill="#262c31"><circle cx="20.5" cy="17" r="2.3"/><circle cx="31.5" cy="17" r="2.3"/></g>
      <path d="M24 24q2-5 6-2 2 3-3 4" fill="#ffdc47" stroke="#715321" stroke-width="1.2" stroke-linecap="round"/>
    </symbol>
    <symbol id="hollow-mask" viewBox="0 0 52 52">
      <path d="M12 5c15-6 32-1 35 12 3 8-1 14-6 19l-5 9-12 5-7-4 3-8-7 1 4-10-6 1 3-10-5-2 5-8Z"
        fill="#f4f1e7" stroke="#202029" stroke-width="2.3" stroke-linejoin="round"/>
      <g fill="#b73429"><path d="M16 5c8-2 18-1 24 4l-6 4C29 9 22 8 16 7Z"/>
        <path d="M15 11c6 0 11 2 15 5l-6 3-10-6Z"/>
        <path d="M45 24c-2 7-5 12-11 15l-4 1 7-10Z"/></g>
      <path d="M16 24c10-1 19-5 27-10-1 9-8 17-19 17Z" fill="#202029"/>
      <path d="m23 25 13-5q-5 8-11 7Z" fill="#ffb337"/>
      <path d="m21 35 4-5 2 5-6 2Z" fill="#29272b"/>
      <path d="m18 42 7 2 11-5m-13 4-1 4m5-4-1 4m5-6-1 4" fill="none" stroke="#38353b" stroke-width="1.5" stroke-linecap="round"/>
    </symbol>
    <symbol id="hat" viewBox="0 0 52 52">
      <g transform="rotate(-13 26 26)" stroke-linecap="round" stroke-linejoin="round">
        <path d="M11 30c1-11 5-18 15-18s15 8 16 18" fill="#e2b568" stroke="#77542b" stroke-width="1.6"/>
        <path d="M13 23c3 3 9 4 13 4 6 0 11-1 14-3l1 5c-8 5-20 5-29 0Z" fill="#ac4d3a"/>
        <path d="M4 29c4-2 7-2 9-1 8 5 19 6 28 0 3-1 6-1 8 1-2 6-13 11-23 11S5 35 4 29Z" fill="#ecc87c" stroke="#77542b" stroke-width="1.6"/>
        <path d="M9 32c9 7 24 8 34 0M18 17l2 3m4-5 1 3m4-3 1 3" fill="none" stroke="#bd8c4d" stroke-width="1.3"/>
      </g>
    </symbol>
    <symbol id="village" viewBox="0 0 52 52">
      <path d="M23 3 47 6 49 27 45 47 24 49 4 46 3 23 6 5Z" fill="#9d3e28"/>
      <path d="M9 9 43 8l1 34-34 2Z" fill="none" stroke="#e49b75"/>
      <path d="m11 36 8-19c2-5 7-8 13-9l-2 5 9-2c-2 4-5 6-9 7 6 2 8 7 6 12-2 6-10 9-15 5-4-3-4-8-1-11 3-4 9-4 11 0 1 3-1 6-4 6-2 0-3-2-2-4m-14 10 10-1" fill="none" stroke="#faedcc" stroke-width="2.5" stroke-linejoin="round" stroke-linecap="round"/>
    </symbol>
    <path id="scout-wing" d="\#(ScoutInsignia.webWingPath)"/>
    <symbol id="wings-of-freedom" viewBox="-20 -5 140 140">
      <path d="M2 10H98V104L50 129 2 104Z" fill="#c4c8be" stroke="#273431" stroke-width="4"/>
      <path d="M50 11v115" fill="none" stroke="#707e73" stroke-width="1.5"/>
      <g stroke="#243132" stroke-width="1.2" stroke-linejoin="round">
        <use href="#scout-wing" fill="#294965" transform="translate(100 0) scale(-1 1)"/>
        <use href="#scout-wing" fill="#edeedc"/>
      </g>
    </symbol>
  </defs>
</svg>
<div id="auth">
  <div class="card">
    <div class="brand"><span class="dot"></span>
      <svg class="emblem sponge" aria-hidden="true"><use href="#sponge-face"/></svg>
      <svg class="emblem scout" aria-hidden="true"><use href="#wings-of-freedom"/></svg>
      <svg class="emblem ocean" aria-hidden="true"><use href="#hat"/></svg>
      <svg class="emblem leaf" aria-hidden="true"><use href="#village"/></svg>
      <svg class="emblem hollow" aria-hidden="true"><use href="#hollow-mask"/></svg>Wickwatch
      <svg class="chart sponge" viewBox="0 0 80 42" fill="none" stroke-width="1.6" aria-hidden="true">
        <g stroke="#edadbc"><path d="M24 14C17 0 35-2 33 12c12-9 19 6 6 10 15 6 3 19-6 8 0 15-16 12-13-1-12 6-18-9-4-11-8-6-2-13 8-4Z"/>
          <circle cx="28" cy="21" r="3.4"/></g>
        <g stroke="#a5ded5"><circle cx="58" cy="22" r="7"/><circle cx="69" cy="8" r="3"/><circle cx="73" cy="32" r="2"/></g>
      </svg>
      <svg class="chart hollow" viewBox="0 0 80 42" aria-hidden="true">
        <path d="M8 38C30 30 53 16 72 2 56 19 36 35 8 38Z" fill="#e1dfe0"/>
        <path d="m34 36 32-19-14 12Zm23-4 13-10-6 7Z" fill="#e56854"/>
      </svg>
    </div>
    <svg class="chart ocean" viewBox="0 0 118 74" fill="none" stroke="currentColor" aria-hidden="true">
      <g stroke-width=".7"><circle cx="82" cy="34" r="24"/><circle cx="82" cy="34" r="19"/>
        <path d="m82 3 3 25 20 6-20 4-3 27-4-27-23-4 23-5Z"/>
        <path d="m62 14 40 40m-40 0 40-40M1 56c20 0 23-20 42-16s25 17 48 13" stroke-dasharray="3 3"/></g>
    </svg>
    <svg class="chart leaf" viewBox="0 0 118 74" fill="none" stroke="currentColor" aria-hidden="true">
      <path d="M6 63c20-7 18-22 42-30S82 39 114 8M9 67c25-9 24-22 41-27s36 2 65-26M21 69c17-4 23-21 39-23s32-2 56-23M38 70c19-17 25-15 38-18s25-8 39-18" stroke-width="1.1"/>
      <path d="m78 17 4-9 4 7 4-3 3 3" stroke-width=".9"/>
    </svg>
    <svg class="chart scout" viewBox="0 0 118 74" fill="none" stroke="currentColor" aria-hidden="true">
      <g stroke-width="1.5"><circle cx="90" cy="93" r="84"/><circle cx="90" cy="93" r="63"/>
        <circle cx="90" cy="93" r="44"/></g>
      <path d="m18 50-4-2 1-5 5 1m12 22-4-2 1-5 5 1m14-36-2-5 5-2 2 5m35-5 1-5h5l-1 5m-2 21 2-5h4v4" stroke-width="1"/>
    </svg>
    <h1>连接到 Mac 桌面</h1>
    <p class="sub">输入 Mac 上 Wickwatch「连接」页显示的 6 位访问码，或直接扫描二维码免输连接。</p>
    <input id="pinInput" class="pin" type="tel" inputmode="numeric" maxlength="6" placeholder="000000" autocomplete="one-time-code" aria-label="6 位访问码">
    <button id="connectBtn" class="primary">立即连接</button>
    <div id="authErr" role="alert"></div>
  </div>
</div>

<div id="banner" role="status"></div>
<div id="stage">
  <div id="canvasWrap"><canvas id="screen"></canvas></div>
  <div id="cursor"></div>
  <div id="statusPill">
    <svg class="emblem sponge" aria-hidden="true"><use href="#sponge-face"/></svg>
    <svg class="emblem scout" aria-hidden="true"><use href="#wings-of-freedom"/></svg>
    <svg class="emblem ocean" aria-hidden="true"><use href="#hat"/></svg>
    <svg class="emblem leaf" aria-hidden="true"><use href="#village"/></svg>
    <svg class="emblem hollow" aria-hidden="true"><use href="#hollow-mask"/></svg>
    <span id="statusText">连接中…</span>
  </div>

  <div class="remoteControls">
    <div id="kbDrawer">
      <div class="kbRow">
        <input id="textIn" type="text" placeholder="输入中英文后点发送…" autocomplete="off" autocorrect="off" autocapitalize="off" aria-label="发送到 Mac 的文本">
        <button class="kbtn on" id="sendTextBtn">发送</button>
        <button class="kbtn" data-key="Return" aria-label="回车">↵</button>
        <button class="kbtn" data-key="Delete" aria-label="退格">⌫</button>
      </div>
      <div class="kbRow">
        <button class="kbtn" data-mod="command" aria-label="Command" aria-pressed="false">⌘</button>
        <button class="kbtn" data-mod="option" aria-label="Option" aria-pressed="false">⌥</button>
        <button class="kbtn" data-mod="control" aria-label="Control" aria-pressed="false">⌃</button>
        <button class="kbtn" data-mod="shift" aria-label="Shift" aria-pressed="false">⇧</button>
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
      <button class="btn" id="kbBtn" aria-controls="kbDrawer" aria-expanded="false">⌨️ 键盘</button>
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
</div>

<script>
(() => {
  const $ = id => document.getElementById(id);
  const authEl = $('auth'), stageEl = $('stage'), pinEl = $('pinInput'), errEl = $('authErr');
  const canvas = $('screen'), ctx = canvas.getContext('2d');
  const cursorEl = $('cursor'), bannerEl = $('banner'), statusEl = $('statusText');
  const kbDrawer = $('kbDrawer'), textIn = $('textIn'), dispSel = $('dispSel'), qualSel = $('qualSel');
  const modeBtn = $('modeBtn'), privBtn = $('privBtn');

  const isTouch = 'ontouchstart' in window || navigator.maxTouchPoints > 0;
  let touchMode = isTouch ? 'trackpad' : 'direct';
  let ws = null, authed = false, frameW = 1, frameH = 1;
  let curX = 0.5, curY = 0.5, privacyActive = false, disconnectSeconds = 0;
  let activeMods = { command: false, option: false, control: false, shift: false };
  let rendering = false, fpsCount = 0, lastFpsTs = performance.now();

  function applyTheme(theme) {
    if (['classic', 'spongeBob', 'titan', 'onePiece', 'naruto', 'bleach'].includes(theme)) {
      document.documentElement.dataset.theme = theme;
    }
  }

  function updateModeLabel() {
    modeBtn.textContent = touchMode === 'trackpad' ? '触控板' : '直点';
    modeBtn.classList.toggle('on', touchMode === 'trackpad');
    cursorEl.style.display = (authed && touchMode === 'trackpad' && isTouch) ? 'block' : 'none';
    positionCursor();
  }

  function showBanner(msg, tone = '') {
    bannerEl.className = tone;
    bannerEl.textContent = msg;
    clearTimeout(showBanner._t);
    showBanner._t = setTimeout(() => { bannerEl.textContent = ''; }, 2600);
  }

  function fitKeyboardDrawer() {
    const viewport = window.visualViewport;
    if (!viewport) return;
    const inset = kbDrawer.style.display === 'flex' && document.activeElement === textIn
      ? Math.max(0, window.innerHeight - viewport.height - viewport.offsetTop) : 0;
    kbDrawer.parentElement.style.setProperty('--keyboard-inset', inset + 'px');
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
        applyTheme(msg.theme);
        authed = true;
        authEl.style.display = 'none';
        stageEl.style.display = 'block';
        $('connectBtn').disabled = false;
        updateDisplays(msg.displays || [], msg.selectedDisplay);
        updatePrivacy(!!msg.privacyActive, msg.disconnectSeconds || 0);
        updateModeLabel();
        if (msg.warning) showBanner(msg.warning, 'warn');
      } else if (msg.type === 'auth_err') {
        errEl.textContent = msg.message || '访问码不正确';
        $('connectBtn').disabled = false;
        ws.close();
      } else if (msg.type === 'theme' && authed) {
        applyTheme(msg.theme);
      } else if (msg.type === 'disconnectCountdown' && authed) {
        updatePrivacy(privacyActive, msg.seconds);
      } else if (msg.type === 'state') {
        updateDisplays(msg.displays || [], msg.selectedDisplay);
        updatePrivacy(!!msg.privacyActive, msg.disconnectSeconds || 0);
        if (msg.message) showBanner(msg.message);
      } else if (msg.type === 'error') {
        showBanner(msg.message || '发生错误', 'danger');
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

  function updatePrivacy(on, seconds) {
    privacyActive = on;
    disconnectSeconds = seconds;
    privBtn.textContent = seconds > 0 ? `取消断屏 · ${seconds}` : (on ? '恢复物理屏' : '断开物理屏');
    privBtn.classList.toggle('warn', on || seconds > 0);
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
    $('kbBtn').setAttribute('aria-expanded', String(!open));
    if (!open) textIn.focus();
    fitKeyboardDrawer();
  };
  window.visualViewport?.addEventListener('resize', fitKeyboardDrawer);
  window.visualViewport?.addEventListener('scroll', fitKeyboardDrawer);
  $('rclickBtn').onclick = () => send({ type: 'rightclick', x: curX, y: curY });
  dispSel.onchange = () => send({ type: 'selectDisplay', id: Number(dispSel.value) });
  qualSel.onchange = () => send({ type: 'quality', value: qualSel.value });
  privBtn.onclick = () => send({ type: disconnectSeconds > 0 ? 'cancelDisconnect' : 'togglePrivacy' });
  window.addEventListener('keydown', e => {
    if (!authed || disconnectSeconds <= 0) return;
    e.preventDefault();
    e.stopImmediatePropagation();
    send({ type: 'cancelDisconnect' });
  }, true);
  $('exitBtn').onclick = () => { if (ws) ws.close(); };

  function currentMods() {
    return Object.keys(activeMods).filter(k => activeMods[k]);
  }
  function setModifier(button, pressed) {
    activeMods[button.dataset.mod] = pressed;
    button.classList.toggle('on', pressed);
    button.setAttribute('aria-pressed', String(pressed));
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
    b.onclick = () => setModifier(b, !activeMods[b.dataset.mod]);
  });
  document.querySelectorAll('[data-key]').forEach(b => {
    b.onclick = () => {
      send({ type: 'key', key: b.dataset.key, modifiers: currentMods() });
      document.querySelectorAll('[data-mod]').forEach(mod => setModifier(mod, false));
    };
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
}
