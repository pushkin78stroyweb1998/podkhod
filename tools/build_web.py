"""Веб-версия приложения «Подход»: один HTML-файл, та же логика и дизайн, что в iOS (брендбук v0.1)."""
import base64, json, os, re, sys

R = "/root/gym/ios/App/Resources"
OUT = "/root/gym/web"
sys.path.insert(0, "/root/gym/design")
# Берём CSS и палитры прямо из брендбука, чтобы дизайн совпадал 1:1.
src = open("/root/gym/design/brandbook.py", encoding="utf-8").read()
src = src.replace('R = "/root/gym/ios/GymTimer/Resources"', f'R = "{R}"')
ns = {"__file__": "/root/gym/design/brandbook.py"}
exec(compile(src.split("# ---------- screens")[0], "bb", "exec"), ns)
THEMES = ns["THEMES"]; theme_css = ns["theme_css"]; icon = ns["icon"]
BB_CSS = re.search(r'CSS = """(.*?)"""', src, re.S).group(1)
# только стили экранов телефона
BB_CSS = BB_CSS[BB_CSS.index("/* ---------- phone */"):]

library = json.load(open(f"{R}/library.json", encoding="utf-8"))
plan = json.load(open(f"{R}/plan.json", encoding="utf-8"))
imgs = {}
for f in sorted(os.listdir(R)):
    if f.endswith(".jpg"):
        imgs[f[:-4]] = "data:image/jpeg;base64," + base64.b64encode(open(f"{R}/{f}", "rb").read()).decode()

APP_CSS = r"""
*{box-sizing:border-box;margin:0;padding:0}
html,body{height:100%}
body{margin:0;background:#0b0d12;font-family:-apple-system,"SF Pro Text","Inter","Segoe UI",Roboto,Arial,sans-serif;-webkit-font-smoothing:antialiased;-webkit-tap-highlight-color:transparent;overscroll-behavior:none}
#app{position:fixed;inset:0;display:flex;justify-content:center;align-items:center}
.phone{height:min(844px,100dvh);width:min(390px,100vw)}
@media (max-width:500px){ .phone{width:100vw;height:100dvh;border-radius:0;padding:0;box-shadow:none;background:none} .phone .scr{border-radius:0} }
@media (min-width:501px){ body{background:radial-gradient(80% 60% at 50% 0%,#1a2030,#0b0d12)} }
.scr{display:flex;flex-direction:column;padding-top:env(safe-area-inset-top)}
.body{flex:1;overflow-y:auto;-webkit-overflow-scrolling:touch;padding-bottom:110px}
.body.withdock{padding-bottom:200px}
.tabbar{padding-bottom:max(14px,env(safe-area-inset-bottom))}
.tabbar div{cursor:pointer;flex:1}
.dock{padding-bottom:max(18px,env(safe-area-inset-bottom));z-index:5;transition:background .3s}
.dock.ended{background:color-mix(in srgb,var(--rest) 24%,var(--s1))}
button{cursor:pointer;-webkit-appearance:none;appearance:none}
.btn{display:flex;align-items:center;justify-content:center;gap:8px;transition:transform .08s,filter .15s}
.btn:active{transform:scale(.97);filter:brightness(.92)}
.btn.h62{height:62px;font-size:19px}
.btn.sm2{height:46px;font-size:15px;font-weight:600;margin-top:8px}
.link{background:none;border:0;color:var(--mut);font:600 14px inherit;font-family:inherit;padding:6px;margin:0 auto;display:block}
.status .t1{font-size:13px;color:var(--mut)} .status .t1.hl{color:var(--rest);font-weight:700}
.status .t2{font-size:15px;font-weight:650;white-space:nowrap;overflow:hidden;text-overflow:ellipsis;max-width:220px}
.clock.dim{color:color-mix(in srgb,var(--mut) 45%,transparent)}
.clock.restc{color:var(--rest)}
.nav{padding-top:10px}
.nav .back{background:none;border:0;font-family:inherit;cursor:pointer}
.nav .menu{background:none;border:0;color:var(--mut);font:500 15px inherit;font-family:inherit;display:flex;gap:6px;align-items:center;cursor:pointer;font-variant-numeric:tabular-nums}
.excard.mini{cursor:pointer}
.exh .mut.sm{white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
.hero .btn.h62{height:52px;font-size:17px}
.excard .info{cursor:pointer;background:none;font-family:Georgia,serif}
.collapse{background:none;border:0;color:var(--mut);font-size:16px;padding:0 2px}
.set{grid-template-columns:30px 1fr 1fr 40px}
.fld{display:flex;align-items:center;gap:3px;background:var(--s2);border-radius:10px;padding:0 8px;height:34px}
.fld input{width:100%;min-width:0;background:none;border:0;outline:0;color:var(--fg);font:700 16px inherit;font-family:inherit;text-align:right;padding:0}
.fld input::placeholder{color:color-mix(in srgb,var(--mut) 60%,transparent)}
.fld small{font-size:12px;color:var(--mut)}
.set.done .fld{background:color-mix(in srgb,var(--s2) 55%,transparent)}
.set .sn.pulse::after{content:"";width:8px;height:8px;border-radius:50%;background:var(--acc)}
.reststep{display:flex;align-items:center;gap:8px;margin:8px 4px 0;font-size:13px;color:var(--mut)}
.reststep b{color:var(--fg);font-size:15px;min-width:44px;text-align:center;font-variant-numeric:tabular-nums}
.stepb{width:34px;height:30px;border-radius:9px;border:0;background:var(--s2);color:var(--fg);font-weight:800;font-size:16px}
.donecnt{font-size:13px;font-weight:650;color:var(--acc)}
.okc{width:22px;height:22px;border-radius:50%;background:var(--acc);color:var(--onacc);display:grid;place-items:center;font-size:12px;font-weight:900}
.restwrap{padding-top:22px}
.ringbox{width:250px;height:250px}
.ring circle:last-child{transition:stroke-dashoffset .25s linear}
.d{cursor:default}.d.cur{border:2px dashed var(--rest);color:var(--rest)}.d.no{background:var(--s2);color:var(--mut)}
.next .nexr{cursor:pointer}
.overlay{position:absolute;inset:0;background:#0007;z-index:20;display:flex;flex-direction:column;justify-content:flex-end;animation:fade .2s}
.sheet{position:relative;inset:auto;max-height:92%;overflow-y:auto;padding:8px 18px 34px;animation:up .28s cubic-bezier(.2,.9,.3,1)}
@keyframes up{from{transform:translateY(100%)}to{transform:none}}
@keyframes fade{from{opacity:0}to{opacity:1}}
.x{border:0;cursor:pointer}
.steps li{font-size:15px}
.note{font-size:13px;background:color-mix(in srgb,var(--rest) 15%,transparent);border-radius:14px;padding:12px;line-height:1.4;margin-top:10px}
.lic{font-size:11px;color:var(--mut);margin-top:14px}
.dialog{background:var(--s1);margin:auto 16px;border-radius:22px;padding:18px;border:1px solid var(--line);animation:fade .2s}
.overlay.center{justify-content:center}
.dialog h3{font-size:18px;margin-bottom:6px}.dialog p{color:var(--mut);font-size:14px;line-height:1.4;margin-bottom:14px}
.dialog .btn{width:100%;margin-top:8px}
.menu-pop{position:absolute;right:14px;top:calc(env(safe-area-inset-top) + 52px);background:var(--s1);border:1px solid var(--line);border-radius:16px;overflow:hidden;z-index:21;min-width:240px;box-shadow:0 20px 40px #0006;animation:fade .15s}
.menu-pop button{display:block;width:100%;text-align:left;background:none;border:0;border-bottom:1px solid var(--line);padding:14px 16px;font:500 16px inherit;font-family:inherit;color:var(--fg)}
.menu-pop button:last-child{border:0}.menu-pop .red{color:var(--stop)}
.hero .btn{margin-top:0}
.card.row{cursor:pointer}
.empty{text-align:center;padding:60px 20px;color:var(--mut)}.empty b{display:block;color:var(--fg);font-size:17px;margin-bottom:6px}
.hrec{background:var(--s1);border:1px solid var(--line);border-radius:20px;padding:14px;margin-bottom:10px;cursor:pointer}
.hrec .top{display:flex;gap:12px;align-items:center}
.hrec .det{margin-top:12px;border-top:1px solid var(--line);padding-top:10px}
.hrec .ex{margin-bottom:10px}.hrec .ex .h4{margin-bottom:4px}
.hrec .sl{display:flex;gap:8px;font-size:14px;color:var(--fg);padding:1px 0}.hrec .sl i{font-style:normal;color:var(--mut);width:22px}
.hrec .del{background:none;border:0;color:var(--stop);font:600 14px inherit;font-family:inherit;margin-top:4px;padding:6px 0}
.sw{cursor:pointer}.swc{cursor:pointer}
.tog{cursor:pointer;flex:none;transition:background .2s}.tog i{transition:left .2s}
.li.click{cursor:pointer}
.li select{background:var(--s2);color:var(--fg);border:0;border-radius:8px;padding:6px 8px;font:inherit}
.progrow{padding:12px 14px;border-bottom:1px solid var(--line)}
.progrow:last-child{border:0}
.progrow .pr1{display:flex;gap:10px;align-items:center;margin-bottom:8px}
.progrow .ctl{display:flex;gap:8px;align-items:center;flex-wrap:wrap;font-size:13px;color:var(--mut)}
.progrow .ctl b{color:var(--fg);font-size:14px;min-width:34px;text-align:center;font-variant-numeric:tabular-nums}
.progrow input{width:64px;background:var(--s2);border:0;border-radius:8px;color:var(--fg);padding:6px 8px;font:600 14px inherit;font-family:inherit;text-align:center}
.navr{min-width:60px}
.thumbw{flex:none;width:64px;height:48px;background:var(--s2);border-radius:10px;display:grid;place-items:center;padding:4px;isolation:isolate}
.thumbw{overflow:hidden}.thumbw .thumb{width:56px;height:40px;object-fit:contain;background:none;border-radius:0;display:block}
.planrow{gap:12px}.planrow .letter{flex:none}.ord{display:flex;gap:6px}.stepb[disabled],.btn[disabled]{opacity:.35}
.ctlgrid{display:flex;flex-direction:column;gap:6px;margin-top:8px}
.repsin,.titlein{background:var(--s2);border:0;border-radius:10px;color:var(--fg);padding:8px 10px;font:600 15px inherit;font-family:inherit;outline:0}
.repsin{width:110px;text-align:center}.titlein{width:100%;font-size:17px;padding:12px 14px;background:var(--s1);border:1px solid var(--line);border-radius:14px}
.row3{display:grid;grid-template-columns:1fr 1fr;gap:6px}.row3 .btn{margin-top:0}
.search{display:flex;align-items:center;gap:8px;background:var(--s2);border-radius:12px;padding:0 12px;height:44px;color:var(--mut);margin-top:6px}
.search input{flex:1;background:none;border:0;outline:0;color:var(--fg);font:500 16px inherit;font-family:inherit;min-width:0}
.chiprow{display:flex;gap:6px;overflow-x:auto;padding:8px 0 0;scrollbar-width:none}.chiprow::-webkit-scrollbar{display:none}
.fchip{flex:none;height:32px;padding:0 12px;border-radius:16px;border:1px solid var(--line);background:var(--s1);color:var(--fg);font:500 13px inherit;font-family:inherit}
.fchip.on{background:var(--acc);color:var(--onacc);border-color:transparent;font-weight:700}
.librow{display:flex;align-items:center;gap:10px;background:var(--s1);border:1px solid var(--line);border-radius:16px;padding:10px;margin-top:8px}
.librow-main{display:flex;align-items:center;gap:12px;cursor:pointer;min-width:0}.librow .thumb{flex:none}
.addb{flex:none;width:38px;height:38px;border-radius:50%;border:0;background:var(--s2);color:var(--acc);font:900 20px inherit;font-family:inherit}
.addb.on{background:var(--acc);color:var(--onacc);font-size:16px}
.foot{font-size:11px;color:var(--mut);text-align:center;margin:18px 10px}
.banner{background:color-mix(in srgb,var(--rest) 16%,transparent);border-radius:16px;padding:12px 14px;font-size:13px;line-height:1.4;margin-bottom:10px}
.banner b{display:block;font-size:15px;margin-bottom:2px}
.toast{position:absolute;left:12px;right:12px;top:calc(env(safe-area-inset-top) + 8px);z-index:30;display:flex;gap:10px;align-items:center;background:#ffffffe8;color:#111;border-radius:20px;padding:12px;box-shadow:0 10px 30px #0005;backdrop-filter:blur(20px);animation:drop .3s}
@keyframes drop{from{transform:translateY(-120%)}to{transform:none}}
.toast .sm{color:#333}
.pad.center{padding-bottom:30px}
.medal{animation:pop .45s cubic-bezier(.2,1.6,.4,1)}
@keyframes pop{from{transform:scale(.4);opacity:0}to{transform:none;opacity:1}}
"""

THEMES_JS = json.dumps([{k: t[k] for k in ("id", "name", "dark", "bg", "line", "acc", "rest")} for t in THEMES], ensure_ascii=False)
ICONS = {t["id"]: icon(t, 30) for t in THEMES}

JS = r"""
const LIB = __LIB__;
const DEFAULT_PLAN = __PLAN__;
const LIBIDX = Object.fromEntries(LIB.exercises.map(e => [e.id, e]));
const LETTERS = 'АБВГДЕЖЗИКЛМНОПРСТУФ';
const IMG = __IMG__;
// data:URI → blob:URL один раз, чтобы перерисовка экрана не пересобирала картинки.
for (const k in IMG) { try { const b = atob(IMG[k].split(',')[1]); const u = new Uint8Array(b.length); for (let i = 0; i < b.length; i++) u[i] = b.charCodeAt(i); IMG[k] = URL.createObjectURL(new Blob([u], {type:'image/jpeg'})); } catch (e) {} }
const THEMES = __THEMES__;
const ICONS = __ICONS__;
const KEY = 'podkhod.state.v1', SKEY = 'podkhod.settings.v1';

// ---------- state
const DEF_SETTINGS = {themeID:'graphite', soundOn:true, hapticsOn:true, ticksOn:true, keepAwake:true, autoRest:false};
let settings = Object.assign({}, DEF_SETTINGS, JSON.parse(localStorage.getItem(SKEY) || '{}'));
let state = Object.assign({active:null, history:[], overrides:{}, plan:null}, JSON.parse(localStorage.getItem(KEY) || '{}'));
const ui = {tab:'home', screen:'tabs', expanded:new Set(), tech:null, menu:false, dialog:null, summary:null, openRec:null, restEndedAt:null, toast:null, editDay:null, pickFor:null, libQ:'', libG:null, libE:null, openItem:null};
let lastTick = null;

function save(){ localStorage.setItem(KEY, JSON.stringify(state)); }
function saveSettings(){ localStorage.setItem(SKEY, JSON.stringify(settings)); }
const now = () => Date.now();

// ---------- program (библиотека + программа пользователя)
const plan = () => state.plan || DEFAULT_PLAN;
const cap0 = s => s ? s[0].toUpperCase() + s.slice(1) : s;
function buildDay(d, di){ const letter = LETTERS[di] || String(di + 1); let n = 0;
  const exs = d.items.map(it => { const L = LIBIDX[it.exerciseID]; if (!L) return null; n++; return Object.assign({}, L, {sets:it.sets, reps:it.reps, rest:it.rest, code:letter + n}); }).filter(Boolean);
  const groups = [...new Set(exs.map(e => e.group))];
  return {id:d.id, letter, title:d.title, subtitle:groups.length ? cap0(groups.join(', ').toLowerCase()) : 'Пока нет упражнений', exercises:exs}; }
const days = () => plan().days.map(buildDay);
const hasDay = id => plan().days.some(d => d.id === id);
function day(id){ const ds = days(); return ds.find(d => d.id === id) || ds[0]; }
function exercise(id){ const a = state.active; if (a && hasDay(a.dayID)) { const e = day(a.dayID).exercises.find(e => e.id === id); if (e) return e; }
  for (const d of days()) { const e = d.exercises.find(e => e.id === id); if (e) return e; }
  const L = LIBIDX[id]; return L ? Object.assign({}, L, {code:''}) : null; }
const badge = e => e.code || e.group[0];
const totalSets = d => d.exercises.reduce((a, e) => a + e.sets, 0);
const estMin = d => Math.floor(d.exercises.reduce((a, e) => a + e.sets * (40 + e.rest), 0) / 60) + 5;
const shortEq = e => e.equipment.split(/[,(]/)[0].trim();
const muscles = e => e.muscles.split(',').map(s => s.trim()).filter(Boolean);
const repsUpper = e => { const t = e.reps.split(/[–-]/).pop().trim(); const m = t.match(/^\d+/); return m ? m[0] : t; };
function editPlan(fn){ const p = JSON.parse(JSON.stringify(plan())); fn(p); state.plan = p; const a = state.active;
  if (a) { const d = p.days.find(d => d.id === a.dayID); if (d) for (const it of d.items) { const arr = a.logs[it.exerciseID] = a.logs[it.exerciseID] || []; while (arr.length < it.sets) arr.push(newLog()); } }
  save(); }
function setOverride(id, ch, dayID){ const a = state.active;
  const target = dayID || (a && (plan().days.find(d => d.id === a.dayID) || {items:[]}).items.some(i => i.exerciseID === id) ? a.dayID : null);
  editPlan(p => { for (const d of p.days) if (!target || d.id === target) for (const it of d.items) if (it.exerciseID === id) {
    if (ch.sets != null) it.sets = Math.min(10, Math.max(1, ch.sets)); if (ch.reps != null) it.reps = ch.reps; if (ch.rest != null) it.rest = Math.min(600, Math.max(15, ch.rest)); } }); }
function addDay(){ const id = 'd' + Math.random().toString(36).slice(2, 10); editPlan(p => p.days.push({id, title:'День ' + (LETTERS[p.days.length] || p.days.length + 1), items:[]})); return id; }
function moveIn(arr, i, d){ const j = i + d; if (j < 0 || j >= arr.length) return; [arr[i], arr[j]] = [arr[j], arr[i]]; }
const inDay = (eid, did) => ((plan().days.find(d => d.id === did) || {items:[]}).items).some(i => i.exerciseID === eid);
// Версия 1.0 хранила упражнения под кодами «А1»…«Б7» и правки отдельно (overrides).
function migrate(){ const map = LIB.legacyIDs, fix = id => map[id] || id; let changed = false;
  const fixLogs = logs => { const o = {}; for (const k in logs) { if (map[k]) changed = true; o[fix(k)] = logs[k]; } return o; };
  state.history = state.history.map(r => Object.assign(r, {logs:fixLogs(r.logs), prs:(r.prs || []).map(p => Object.assign(p, {exerciseID:fix(p.exerciseID)}))}));
  if (state.active) { state.active.logs = fixLogs(state.active.logs); if (state.active.current) state.active.current.e = fix(state.active.current.e); }
  if (state.overrides && Object.keys(state.overrides).length) { const ov = state.overrides; state.overrides = {}; changed = true;
    editPlan(p => { for (const k in ov) for (const d of p.days) for (const it of d.items) if (it.exerciseID === fix(k)) { const o = ov[k]; if (o.sets != null) it.sets = o.sets; if (o.reps) it.reps = o.reps; if (o.rest != null) it.rest = o.rest; } }); }
  if (changed) save(); }

// ---------- format
const pad = n => String(n).padStart(2, '0');
function clock(s){ s = Math.max(0, Math.floor(s)); return Math.floor(s / 60) + ':' + pad(s % 60); }
function long(s){ s = Math.max(0, Math.floor(s)); const h = Math.floor(s / 3600); return h ? h + ':' + pad(Math.floor(s % 3600 / 60)) + ':' + pad(s % 60) : clock(s); }
function num(v, d = 0){ return v.toLocaleString('ru-RU', {maximumFractionDigits:d, minimumFractionDigits:0}); }
function tonShort(kg){ return kg >= 1000 ? num(kg / 1000, 1) + ' т' : num(kg) + ' кг'; }
const fmtW = w => num(w, 2);
function fdate(ts, opt){ return new Intl.DateTimeFormat('ru-RU', opt).format(new Date(ts)); }
function lowerFirst(s){ return s ? s[0].toLowerCase() + s.slice(1) : s; }
const esc = s => String(s ?? '').replace(/[&<>"']/g, c => ({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]));

// ---------- logs
const newLog = () => ({weight:'', reps:'', duration:null, done:false});
const wVal = l => { const v = parseFloat(String(l.weight).replace(',', '.')); return isNaN(v) ? null : v; };
const rVal = l => { const v = parseInt(l.reps); return isNaN(v) ? null : v; };
const vol = l => (wVal(l) || 0) * (rVal(l) || 0);
const recDone = r => Object.values(r.logs).reduce((a, s) => a + s.filter(l => l.done).length, 0);
const recTon = r => Object.values(r.logs).reduce((a, s) => a + s.filter(l => l.done).reduce((b, l) => b + vol(l), 0), 0);
function log(eid, i){ const a = state.active; return (a && a.logs[eid] && a.logs[eid][i]) || newLog(); }
function updateLog(eid, i, ch){ const a = state.active; if (!a) return; const arr = a.logs[eid] = a.logs[eid] || []; while (arr.length <= i) arr.push(newLog()); Object.assign(arr[i], ch); save(); }
const doneCount = eid => ((state.active && state.active.logs[eid]) || []).filter(l => l.done).length;
function firstUndone(eid){ const e = exercise(eid); if (!e) return null; for (let i = 0; i < e.sets; i++) if (!log(eid, i).done) return i; return null; }
function nextUndone(pref){ const a = state.active; if (!a) return null;
  if (pref != null) { const i = firstUndone(pref); if (i != null) return {e:pref, i}; }
  for (const e of day(a.dayID).exercises) { const i = firstUndone(e.id); if (i != null) return {e:e.id, i}; } return null; }
function lastLog(eid, i){ const rec = [...state.history].reverse().find(r => (r.logs[eid] || []).some(l => l.done)); if (!rec) return null;
  const arr = rec.logs[eid]; if (i < arr.length && arr[i].done) return arr[i]; return [...arr].reverse().find(l => l.done); }
function lastHint(eid){ const rec = [...state.history].reverse().find(r => (r.logs[eid] || []).some(l => l.done)); if (!rec) return null;
  const arr = rec.logs[eid].filter(l => l.done); const ws = new Set(arr.map(l => l.weight));
  if (ws.size === 1 && arr[0].weight) return arr[0].weight + ' кг × ' + arr.map(l => l.reps || '—').join(' · ');
  return arr.map(l => (l.weight || '—') + '×' + (l.reps || '—')).join(' · '); }
const phase = () => (state.active && state.active.phase) || {k:'ready'};
const cur = () => state.active && state.active.current;
const curEx = () => cur() && exercise(cur().e);
function progress(){ const a = state.active; if (!a) return 0; const d = day(a.dayID); const t = totalSets(d); return t ? d.exercises.reduce((s, e) => s + doneCount(e.id), 0) / t : 0; }
const doneSets = () => { const a = state.active; return a ? day(a.dayID).exercises.reduce((s, e) => s + doneCount(e.id), 0) : 0; };
const elapsed = () => state.active && state.active.startedAt ? (now() - state.active.startedAt) / 1000 : 0;
function suggestedDay(){ const ds = plan().days; if (state.active && hasDay(state.active.dayID)) return state.active.dayID; const last = state.history[state.history.length - 1]; if (!last) return ds[0].id;
  const idx = ds.findIndex(d => d.id === last.dayID); return idx < 0 ? ds[0].id : ds[(idx + 1) % ds.length].id; }
function weekRecs(){ const d = new Date(); const wd = (d.getDay() + 6) % 7; const start = new Date(d.getFullYear(), d.getMonth(), d.getDate() - wd).getTime(); return state.history.filter(r => r.date >= start && r.date < start + 7 * 864e5); }

// ---------- flow (как WorkoutStore)
function begin(dayID){ if (state.active && state.active.dayID === dayID) return; const d = day(dayID);
  const s = {dayID, startedAt:null, logs:{}, current:null, phase:{k:'ready'}, restTotal:0};
  d.exercises.forEach(e => s.logs[e.id] = Array.from({length:e.sets}, newLog)); if (d.exercises[0]) s.current = {e:d.exercises[0].id, i:0};
  ui.restEndedAt = null; ui.expanded = new Set(); state.active = s; save(); }
function startSet(ref){ const s = state.active; if (!s) return; const p = s.phase; if (p.k === 'working') return;
  if (p.k === 'resting') { s.restTotal += Math.max(0, (now() - p.since) / 1000); }
  const t = ref || s.current || nextUndone(null); if (!t) return;
  if (!s.startedAt) { s.startedAt = now(); requestNotify(); unlockAudio(); }
  s.current = t; s.phase = {k:'working', since:now()}; ui.restEndedAt = null; save(); prefill(t); fx('start'); wake(); }
function prevWeight(eid, i){ for (let j = i - 1; j >= 0; j--) if (log(eid, j).weight) return log(eid, j).weight; const l = lastLog(eid, i); return l && l.weight ? l.weight : null; }
function prefill(t){ if (log(t.e, t.i).weight) return; const v = prevWeight(t.e, t.i); if (v) updateLog(t.e, t.i, {weight:v}); }
function stopSet(){ const s = state.active; if (!s || s.phase.k !== 'working' || !s.current) return; const c = s.current;
  const ch = {duration:Math.max(0, (now() - s.phase.since) / 1000), done:true};
  if (!log(c.e, c.i).reps) { const l = lastLog(c.e, c.i); ch.reps = l && l.reps ? l.reps : repsUpper(exercise(c.e)); }
  updateLog(c.e, c.i, ch); s.phase = {k:'stopped', target:exercise(c.e).rest}; s.current = nextUndone(c.e); save(); fx('stop');
  if (s.current && settings.autoRest) startRest(); }
function startRest(){ const s = state.active; if (!s || s.phase.k !== 'stopped' || !s.current) return; const st = now();
  s.phase = {k:'resting', since:st, until:st + s.phase.target * 1000}; save(); lastTick = null; fx('restStart'); }
function adjustRest(d){ const s = state.active; if (!s || s.phase.k !== 'resting') return; s.phase.until = Math.max(now() + 1000, s.phase.until + d * 1000); lastTick = null; save(); render(); }
function skipRest(){ const s = state.active; if (!s || s.phase.k !== 'resting') return; s.restTotal += Math.max(0, (now() - s.phase.since) / 1000); s.phase = {k:'ready'}; ui.restEndedAt = null; save(); }
function adjustRestTarget(eid, d){ const e = exercise(eid); setOverride(eid, {rest:Math.min(600, Math.max(15, e.rest + d))});
  const s = state.active; if (s && s.phase.k === 'stopped' && s.current && s.current.e === eid) s.phase.target = exercise(eid).rest; save(); }
function tick(){ const s = state.active; if (!s || s.phase.k !== 'resting') return false; const left = (s.phase.until - now()) / 1000;
  if (left <= 0) { s.restTotal += Math.max(0, (s.phase.until - s.phase.since) / 1000); s.phase = {k:'ready'}; ui.restEndedAt = now(); lastTick = null; save();
    if (left > -2) { fx('restEnd'); } notifyRestEnd(); return true; }
  const sec = Math.ceil(left); if (sec >= 1 && sec <= 3 && sec !== lastTick) { lastTick = sec; fx('tick'); } return false; }
function nextSetText(){ const c = cur(); const e = c && exercise(c.e); if (!e) return 'Все подходы выполнены';
  let t = 'Подход ' + (c.i + 1) + ' из ' + e.sets + ': ' + lowerFirst(e.name); const w = log(c.e, c.i).weight || prevWeight(c.e, c.i); if (w) t += ', ' + w + ' кг'; return t; }
function finish(){ const s = state.active; if (!s) return null; if (s.phase.k === 'resting') s.restTotal += Math.max(0, (now() - s.phase.since) / 1000);
  if (s.phase.k === 'working') return null; const start = s.startedAt || now(); const d = day(s.dayID); const prs = [];
  for (const e of d.exercises) { const mine = (s.logs[e.id] || []).filter(l => l.done && wVal(l) > 0).map(l => [wVal(l), rVal(l) || 0]); if (!mine.length) continue;
    const best = mine.reduce((a, b) => b[0] > a[0] ? b : a); const prevs = state.history.flatMap(r => (r.logs[e.id] || []).filter(l => l.done).map(wVal).filter(v => v != null));
    if (prevs.length) { const prev = Math.max(...prevs); if (best[0] > prev) prs.push({exerciseID:e.id, name:e.name, weight:best[0], reps:best[1], previous:prev}); } }
  const rec = {id:String(now()) + Math.random().toString(36).slice(2, 6), dayID:s.dayID, date:start, duration:Math.max(0, (now() - start) / 1000), restTotal:s.restTotal, plannedSets:totalSets(d), logs:s.logs, prs, dayTitle:d.title, dayLetter:d.letter};
  const any = recDone(rec) > 0; if (any) state.history.push(rec); state.active = null; ui.restEndedAt = null; save(); releaseWake(); return any ? rec : null; }
function discard(){ state.active = null; ui.restEndedAt = null; save(); releaseWake(); }

// ---------- effects: звук, вибрация, уведомления, экран
let actx = null;
function unlockAudio(){ try { actx = actx || new (window.AudioContext || window.webkitAudioContext)(); if (actx.state === 'suspended') actx.resume(); } catch (e) {} }
function beep(freq, dur, when = 0, vol = .25){ if (!actx) return; const t = actx.currentTime + when; const o = actx.createOscillator(), g = actx.createGain();
  o.type = 'sine'; o.frequency.value = freq; g.gain.setValueAtTime(0, t); g.gain.linearRampToValueAtTime(vol, t + .01); g.gain.exponentialRampToValueAtTime(.0001, t + dur);
  o.connect(g).connect(actx.destination); o.start(t); o.stop(t + dur + .02); }
function fx(kind){ unlockAudio(); const vib = p => settings.hapticsOn && navigator.vibrate && navigator.vibrate(p);
  if (kind === 'tick') { if (settings.ticksOn) { if (settings.soundOn) beep(880, .12); vib(40); } }
  else if (kind === 'restEnd') { if (settings.soundOn) { beep(988, .18); beep(1319, .35, .2); } vib([200, 100, 200]); }
  else if (kind === 'start') { if (settings.soundOn) beep(660, .08, 0, .15); vib(20); }
  else if (kind === 'stop') { if (settings.soundOn) beep(440, .1, 0, .15); vib(30); }
  else if (kind === 'restStart') vib(20); }
function requestNotify(){ try { if ('Notification' in window && Notification.permission === 'default') Notification.requestPermission(); } catch (e) {} }
function notifyRestEnd(){ const body = nextSetText();
  if (document.hidden && 'Notification' in window && Notification.permission === 'granted') { try { new Notification('Отдых окончен', {body, tag:'rest', renotify:true}); } catch (e) {} }
  ui.toast = {title:'Отдых окончен', body}; clearTimeout(ui.toastT); ui.toastT = setTimeout(() => { ui.toast = null; render(); }, 4500); }
let wakeLock = null;
async function wake(){ if (!settings.keepAwake || !('wakeLock' in navigator) || wakeLock) return; try { wakeLock = await navigator.wakeLock.request('screen'); wakeLock.addEventListener('release', () => wakeLock = null); } catch (e) {} }
function releaseWake(){ if (wakeLock) { wakeLock.release(); wakeLock = null; } }
document.addEventListener('visibilitychange', () => { if (!document.hidden && state.active && state.active.startedAt) wake(); render(); });

// ---------- render helpers
const IC = {play:'▶', stop:'■', timer:'⏱', check:'✓'};
function ring(pct, size = 250, w = 14){ const r = (size - w) / 2, c = 2 * Math.PI * r;
  return `<svg width="${size}" height="${size}" class="ring"><circle cx="${size/2}" cy="${size/2}" r="${r}" stroke="var(--s2)" stroke-width="${w}" fill="none"/>
  <circle cx="${size/2}" cy="${size/2}" r="${r}" stroke="var(--rest)" stroke-width="${w}" fill="none" stroke-linecap="round" stroke-dasharray="${c.toFixed(1)}" stroke-dashoffset="${(c * (1 - pct)).toFixed(1)}" transform="rotate(-90 ${size/2} ${size/2})"/></svg>`; }
const tabbar = a => `<div class="tabbar"><div class="${a==='home'?'on':''}" data-a="tab" data-v="home"><i>◉</i>Тренировки</div><div class="${a==='history'?'on':''}" data-a="tab" data-v="history"><i>▤</i>История</div><div class="${a==='settings'?'on':''}" data-a="tab" data-v="settings"><i>⚙</i>Настройки</div></div>`;
const arts = (img, big) => `<div class="arts${big ? ' big' : ''}"><img class="art" src="${IMG[img + '_1']}"><img class="art" src="${IMG[img + '_2']}"></div>`;
const plural = (n, a, b, c) => { const m10 = n % 10, m100 = n % 100; return m10 === 1 && m100 !== 11 ? a : m10 >= 2 && m10 <= 4 && (m100 < 10 || m100 >= 20) ? b : c; };
const cap = s => s ? s[0].toUpperCase() + s.slice(1) : s;

function sHome(){ const sid = suggestedDay(); const d = day(sid); const last = [...state.history].reverse().find(r => r.dayID === sid); const act = state.active;
  const others = days().filter(x => x.id !== sid);
  const w = weekRecs(); const wDur = w.reduce((a, r) => a + r.duration, 0), wTon = w.reduce((a, r) => a + recTon(r), 0);
  return `<div class="body"><div class="pad">
  <div class="date">${esc(fdate(now(), {weekday:'long', day:'numeric', month:'long'}))}</div><h1 class="lt">Тренировки</h1>
  <div class="hero"><div class="hero-top"><span class="pill acc">${act ? 'Идёт тренировка' : 'Сегодня'}</span><span class="mut sm">${last ? 'прошлая — ' + esc(fdate(last.date, {weekday:'short', day:'numeric', month:'short'})) : 'ещё не было'}</span></div>
   <div class="hero-day"><span class="letter big">${d.letter}</span><div><div class="h2">${esc(d.title)}</div><div class="mut">${esc(d.subtitle.split(', ').join(' · '))}</div></div></div>
   <div class="hero-meta"><span>${d.exercises.length} ${plural(d.exercises.length, 'упражнение', 'упражнения', 'упражнений')}</span><span>${act ? doneSets() + ' / ' : ''}${totalSets(d)} ${plural(totalSets(d), 'подход', 'подхода', 'подходов')}</span><span>≈ ${estMin(d)} мин</span></div>
   ${d.exercises.length ? `<button class="btn acc full h62" data-a="open" data-v="${sid}">${IC.play}&nbsp; ${act ? 'Продолжить тренировку' : 'Начать тренировку'}</button>` : `<button class="btn ghost full h62" data-a="editDay" data-v="${sid}">+&nbsp; Добавить упражнения</button>`}</div>
  ${others.map(o => `<div class="card row" data-a="open" data-v="${o.id}"><span class="letter">${o.letter}</span><div class="grow"><div class="h3">${esc(o.title)}</div><div class="mut sm">${esc(o.subtitle.split(', ').join(' · '))}</div></div><span class="chev">›</span></div>`).join('')}
  <div class="sec">Эта неделя</div>
  <div class="stats"><div class="stat"><b>${w.length} / ${plan().days.length}</b><span>${plural(w.length,'тренировка','тренировки','тренировки')}</span></div><div class="stat"><b>${long(wDur)}</b><span>в зале</span></div><div class="stat"><b>${tonShort(wTon)}</b><span>тоннаж</span></div></div>
  </div></div>${tabbar('home')}`; }

function setRow(e, i){ const l = log(e.id, i), c = cur(), isCur = c && c.e === e.id && c.i === i, last = lastLog(e.id, i), working = phase().k === 'working';
  const cls = l.done ? 'done' : isCur ? 'cur' : ''; const mark = l.done ? '✓' : isCur ? '' : (i + 1);
  return `<div class="set ${cls}"><span class="sn ${isCur && working && !l.done ? 'pulse' : ''}">${mark}</span>
   <label class="fld"><input inputmode="decimal" data-f="weight" data-e="${e.id}" data-i="${i}" value="${esc(l.weight)}" placeholder="${esc((last && last.weight) || '—')}"><small>кг</small></label>
   <label class="fld"><input inputmode="numeric" data-f="reps" data-e="${e.id}" data-i="${i}" value="${esc(l.reps)}" placeholder="${esc((last && last.reps) || repsUpper(e))}"><small>повт.</small></label>
   <span class="st">${l.duration != null ? clock(l.duration) : ''}</span></div>`; }

function exCard(e){ const isCur = cur() && cur().e === e.id; const hint = lastHint(e.id); const fu = firstUndone(e.id); const can = state.active && phase().k !== 'working';
  return `<div class="excard ${isCur ? 'active' : ''}" id="ex-${e.id}"><div class="exh"><span class="num ${isCur ? '' : 'ghost'}">${badge(e)}</span><div class="grow"><div class="h3">${esc(e.name)}</div><div class="mut sm">${esc(shortEq(e))} · ${e.sets} × ${e.reps}</div></div>
   <span class="info" data-a="tech" data-v="${e.id}">i</span>${isCur ? '' : `<button class="collapse" data-a="collapse" data-v="${e.id}">⌃</button>`}</div>
   ${arts(e.image)}${Array.from({length:e.sets}, (_, i) => setRow(e, i)).join('')}
   ${hint ? `<div class="hint">Прошлый раз: ${esc(hint)}</div>` : ''}
   <div class="reststep"><span class="grow">Отдых между подходами</span><button class="stepb" data-a="rt" data-v="${e.id}" data-d="-15">−</button><b>${clock(e.rest)}</b><button class="stepb" data-a="rt" data-v="${e.id}" data-d="15">+</button></div>
   ${!isCur && can && fu != null ? `<button class="btn ghost full sm2" data-a="startEx" data-v="${e.id}" data-i="${fu}">${IC.play}&nbsp; Начать это упражнение · подход ${fu + 1}</button>` : ''}</div>`; }

function exRow(e){ const dn = doneCount(e.id), comp = dn >= e.sets;
  return `<div class="excard mini" data-a="expand" data-v="${e.id}" id="ex-${e.id}"><span class="num ghost">${badge(e)}</span><div class="grow"><div class="h4" style="${comp ? 'color:var(--mut)' : ''};white-space:nowrap;overflow:hidden;text-overflow:ellipsis">${esc(e.name)}</div><div class="mut sm">${e.sets} × ${e.reps} · отдых ${clock(e.rest)}</div></div>
   ${comp ? '<span class="okc">✓</span>' : dn ? `<span class="donecnt">${dn}/${e.sets}</span>` : ''}<span class="chev" style="font-size:18px">⌄</span></div>`; }

function restPanel(){ const p = phase(); const left = Math.max(0, (p.until - now()) / 1000), total = (p.until - p.since) / 1000; const c = cur(), e = c && exercise(c.e);
  const l = e && log(e.id, c.i), last = e && lastLog(e.id, c.i); const goalW = (l && l.weight) || (e && prevWeight(e.id, c.i)) || '—', goalR = (last && last.reps) || (e && repsUpper(e));
  return `<div class="body withdock"><div class="restwrap">
   <div class="ringbox">${ring(total ? left / total : 0)}<div class="ringin"><div class="mut sm up">отдых</div><div class="rclock" id="rclock">${clock(Math.ceil(left))}</div><div class="mut sm">из ${clock(total)}</div></div></div>
   <div class="adj"><button class="btn ghost" data-a="adj" data-d="-15">−15 с</button><button class="btn ghost" data-a="adj" data-d="15">+15 с</button></div>
   ${e ? `<div class="next"><div class="mut sm up">далее</div><div class="nexr" data-a="tech" data-v="${e.id}"><span class="thumbw"><img class="art thumb" src="${IMG[e.image + '_1']}"></span><div class="grow"><div class="h4">${esc(e.name)}</div><div class="mut sm">Подход ${c.i + 1} из ${e.sets} · цель ${goalW} кг × ${goalR}</div></div></div></div>
   <div class="next" style="margin-top:10px"><div class="mut sm up">подходы упражнения</div><div class="dots">${Array.from({length:e.sets}, (_, i) => { const x = log(e.id, i);
     return x.done ? `<span class="d ok">${esc(x.weight || '—')}×${esc(x.reps || '—')}</span>` : i === c.i ? `<span class="d cur">${i + 1}</span>` : `<span class="d no">${i + 1}</span>`; }).join('')}</div></div>` : ''}
  </div></div>`; }

function dock(){ const p = phase(), c = cur(), e = curEx(); const n = c ? c.i + 1 : 1, cnt = e ? e.sets : 0, name = e ? e.name : 'Тренировка';
  const st = (t1, t2, hl) => `<div class="status"><div class="t1 ${hl ? 'hl' : ''}">${esc(t1)}</div><div class="t2">${esc(t2)}</div></div>`;
  let h = '';
  if (p.k === 'working') h = `<div class="dock-top">${st(`Подход ${n} из ${cnt} · работа`, name)}<div class="clock acc-t" id="wclock">${clock((now() - p.since) / 1000)}</div></div><button class="btn stop full h62" data-a="stop">${IC.stop}&nbsp; Стоп</button>`;
  else if (p.k === 'stopped') h = !c ? `<div class="dock-top">${st('Все подходы выполнены', 'Проверь повторы и заверши')}</div><button class="btn acc full h62" data-a="finishAsk">${IC.check}&nbsp; Завершить тренировку</button>`
    : `<div class="dock-top">${st('Подход записан · далее', name + ' · подход ' + n)}</div><button class="btn restb full h62" data-a="rest">${IC.timer}&nbsp; Старт отдыха ${clock(p.target)}</button><button class="link" data-a="start">Без отдыха — сразу следующий подход</button>`;
  else if (p.k === 'resting') h = `<div class="row2"><button class="btn ghost h62" style="flex:1;max-width:140px" data-a="skip">Пропустить</button><button class="btn acc h62 grow2" data-a="start">${IC.play}&nbsp; Старт подхода</button></div>`;
  else if (!c) h = `<div class="dock-top">${st('Все подходы выполнены', 'Проверь повторы и заверши')}</div><button class="btn acc full h62" data-a="finishAsk">${IC.check}&nbsp; Завершить тренировку</button>`;
  else { const ended = ui.restEndedAt && now() - ui.restEndedAt < 60000; h = `<div class="dock-top">${st(ended ? 'Отдых окончен!' : `Далее · подход ${n} из ${cnt}`, name, ended)}<div class="clock dim">0:00</div></div><button class="btn acc full h62" data-a="start">${IC.play}&nbsp; Старт подхода</button>`; }
  const ended = p.k === 'ready' && ui.restEndedAt && now() - ui.restEndedAt < 60000;
  return `<div class="dock ${ended ? 'ended' : ''}">${h}</div>`; }

function sWorkout(){ const a = state.active; const d = day(a.dayID); const p = phase();
  const list = d.exercises.map(e => (cur() && cur().e === e.id) || ui.expanded.has(e.id) ? exCard(e) : exRow(e)).join('');
  return `<div class="nav"><button class="back" data-a="back">‹ Назад</button><span class="navt">${p.k === 'resting' ? 'Отдых' : esc(d.title)}</span><button class="menu" data-a="menu"><span id="elapsed">${long(elapsed())}</span> ⋯</button></div>
  <div class="prog"><i style="width:${(progress() * 100).toFixed(1)}%"></i></div>
  ${p.k === 'resting' ? restPanel() : `<div class="body withdock" id="wlist"><div class="pad tight">${list}</div></div>`}${dock()}
  ${ui.menu ? `<div class="overlay" style="background:transparent" data-a="menuClose"></div><div class="menu-pop"><button data-a="finishAsk">✓&nbsp; Завершить тренировку</button><button class="red" data-a="discardAsk">🗑&nbsp; Сбросить тренировку</button></div>` : ''}`; }

function sSummary(){ const r = ui.summary; const d = {title:recTitle(r)};
  return `<div class="body"><div class="pad center"><div class="medal">✓</div><h1 class="lt c">Готово!</h1><div class="mut c">${esc(d.title)} · ${esc(fdate(r.date, {day:'numeric', month:'long'}))}</div>
  <div class="stats g2"><div class="stat"><b>${long(r.duration)}</b><span>длительность</span></div><div class="stat"><b>${recDone(r)} / ${r.plannedSets}</b><span>подходов</span></div>
  <div class="stat"><b>${num(Math.round(recTon(r)))} кг</b><span>тоннаж</span></div><div class="stat"><b>${long(r.restTotal)}</b><span>отдых</span></div></div>
  ${r.prs.length ? `<div class="sec l">Рекорды</div>` + r.prs.map(p => `<div class="card row"><span class="pr">↑</span><div class="grow"><div class="h4">${esc(p.name)}</div><div class="mut sm">${fmtW(p.weight)} кг × ${p.reps}${p.previous != null ? ' · было ' + fmtW(p.previous) + ' кг' : ''}</div></div></div>`).join('') : ''}
  <button class="btn acc full h62" data-a="summaryClose">Сохранить в историю</button></div></div>`; }

const recTitle = r => hasDay(r.dayID) ? day(r.dayID).title : (r.dayTitle || 'Тренировка');
const recLetter = r => hasDay(r.dayID) ? day(r.dayID).letter : (r.dayLetter || '•');
function recExercises(r){ const done = Object.keys(r.logs).filter(k => r.logs[k].some(l => l.done)); const order = hasDay(r.dayID) ? day(r.dayID).exercises.map(e => e.id) : [];
  return [...order.filter(id => done.includes(id)), ...done.filter(id => !order.includes(id))].map(exercise).filter(Boolean); }
function sHistory(){ const recs = [...state.history].reverse();
  const body = !recs.length ? `<div class="empty"><b>Пока нет тренировок</b>Завершённые тренировки появятся здесь — с весами, повторами и временем.</div>`
   : recs.map(r => { const d = {letter:recLetter(r), title:recTitle(r), exercises:recExercises(r)}; const open = ui.openRec === r.id;
     return `<div class="hrec" data-a="rec" data-v="${r.id}"><div class="top"><span class="letter">${d.letter}</span><div class="grow"><div class="h4">${esc(d.title)} · ${esc(fdate(r.date, {weekday:'short', day:'numeric', month:'long'}))}</div>
      <div class="mut sm">${long(r.duration)} · ${recDone(r)}/${r.plannedSets} подходов · ${tonShort(recTon(r))}</div></div>${r.prs.length ? `<span class="pr" style="width:28px;height:28px">↑</span>` : ''}<span class="chev" style="font-size:18px">${open ? '⌃' : '⌄'}</span></div>
      ${open ? `<div class="det">${d.exercises.filter(e => (r.logs[e.id] || []).some(l => l.done)).map(e => `<div class="ex"><div class="h4">${esc(e.name)}</div>${r.logs[e.id].map((s, i) => s.done ? `<div class="sl"><i>${i + 1}.</i>${esc(s.weight || '—')} кг × ${esc(s.reps || '—')}${s.duration != null ? `<span class="mut" style="margin-left:auto">${clock(s.duration)}</span>` : ''}</div>` : '').join('')}</div>`).join('')}
      <button class="del" data-a="delRec" data-v="${r.id}">Удалить запись</button></div>` : ''}</div>`; }).join('');
  return `<div class="body"><div class="pad"><h1 class="lt" style="margin-top:14px">История</h1>${body}</div></div>${tabbar('history')}`; }

const tog = (k, label) => `<div class="li click" data-a="tog" data-v="${k}"><span>${label}</span><span class="tog ${settings[k] ? 'on' : ''}"><i></i></span></div>`;
function sSettings(){ const sw = THEMES.map(t => `<div class="sw ${t.id === settings.themeID ? 'on' : ''}" data-a="theme" data-v="${t.id}"><div class="swc" style="background:${t.bg};border-color:${t.line}"><i style="background:${t.acc}"></i><i style="background:${t.rest}"></i></div><span>${t.name}</span></div>`).join('');
  const np = 'Notification' in window ? Notification.permission : 'unsupported';
  return `<div class="body"><div class="pad"><h1 class="lt" style="margin-top:14px">Настройки</h1>
  ${np === 'denied' ? `<div class="banner"><b>Уведомления выключены</b>Без них не будет сигнала об окончании отдыха, когда вкладка свёрнута. Разреши уведомления для сайта в настройках браузера.</div>` : ''}
  <div class="sec">Тема оформления</div><div class="swgrid">${sw}</div>
  <div class="sec">Таймер</div><div class="list">${tog('soundOn', 'Звук в конце отдыха')}${tog('hapticsOn', 'Вибрация')}${tog('ticksOn', 'Сигналы 3-2-1')}${tog('keepAwake', 'Не гасить экран')}${tog('autoRest', 'Отдых сразу после «Стоп»')}
   ${np === 'default' ? `<div class="li click" data-a="notif"><span>Включить уведомления</span><span class="mut">›</span></div>` : ''}</div>
  <div class="sec">Программа</div><div class="list"><div class="li click" data-a="planOpen"><span>Мои тренировки</span><span class="mut">${plan().days.length} ${plural(plan().days.length, 'день', 'дня', 'дней')} ›</span></div><div class="li click" data-a="libOpen"><span>Библиотека упражнений</span><span class="mut">${LIB.exercises.length} ›</span></div></div>
  <div class="sec">Apple Watch</div><div class="list"><div class="li" style="display:block;color:var(--mut);font-size:13px;line-height:1.45">Пульс и калории с часов доступны только в приложении для iPhone: оно читает их из «Здоровья». В веб-версии их нет.</div></div>
  <div class="sec">Данные</div><div class="list"><div class="li click" data-a="clearAsk"><span style="color:var(--stop)">Очистить историю</span><span class="mut">${state.history.length}</span></div></div>
  <div class="foot">Подход · веб-версия для теста · данные хранятся в этом браузере<br>Иллюстрации упражнений: Everkinetic, CC BY-SA 3.0 (Wikimedia Commons)</div>
  </div></div>${tabbar('settings')}`; }

// ---------- конструктор: мои тренировки, день, библиотека
const navbar = (title, back, right = '') => `<div class="nav"><button class="back" data-a="${back}">‹ Назад</button><span class="navt">${esc(title)}</span><span class="navr">${right}</span></div>`;
function sPlan(){ const ds = days();
  return `${navbar('Мои тренировки', 'navSettings')}<div class="body"><div class="pad">
  <div class="list">${ds.map((d, i) => `<div class="li click planrow" data-a="editDay" data-v="${d.id}"><span class="letter">${d.letter}</span><div class="grow"><div class="h4">${esc(d.title)}</div><div class="mut sm">${d.exercises.length} упр. · ${totalSets(d)} подх. · ${esc(d.subtitle)}</div></div>
    <span class="ord"><button class="stepb" data-a="dayMove" data-v="${d.id}" data-d="-1" ${i ? '' : 'disabled'}>↑</button><button class="stepb" data-a="dayMove" data-v="${d.id}" data-d="1" ${i < ds.length - 1 ? '' : 'disabled'}>↓</button></span></div>`).join('')}</div>
  <button class="btn ghost full sm2" data-a="addDay">+&nbsp; Добавить тренировочный день</button>
  <div class="foot" style="text-align:left">Дни идут по кругу: после последнего снова первый. Нажми на день, чтобы изменить упражнения.</div>
  ${state.plan ? `<button class="btn ghost full sm2" style="color:var(--stop)" data-a="resetProgAsk">Вернуть программу по умолчанию</button>` : ''}
  </div></div>`; }
function sDayEdit(){ const id = ui.editDay; const d = day(id); const pd = plan().days.find(x => x.id === id);
  if (!pd) { ui.screen = 'plan'; return sPlan(); }
  const rows = d.exercises.map((e, i) => { const open = ui.openItem === e.id;
    return `<div class="excard ${open ? 'active' : ''}"><div class="exh" data-a="itemOpen" data-v="${e.id}" style="cursor:pointer"><span class="num ghost">${e.code}</span><div class="grow"><div class="h4">${esc(e.name)}</div><div class="mut sm">${e.sets} × ${esc(e.reps)} · отдых ${clock(e.rest)}</div></div><span class="chev" style="font-size:18px">${open ? '⌃' : '⌄'}</span></div>
    ${open ? `<div class="ctlgrid">
      <div class="reststep"><span class="grow">Подходы</span><button class="stepb" data-a="ps" data-v="${e.id}" data-d="-1">−</button><b>${e.sets}</b><button class="stepb" data-a="ps" data-v="${e.id}" data-d="1">+</button></div>
      <div class="reststep"><span class="grow">Отдых</span><button class="stepb" data-a="rt" data-v="${e.id}" data-d="-15">−</button><b>${clock(e.rest)}</b><button class="stepb" data-a="rt" data-v="${e.id}" data-d="15">+</button></div>
      <div class="reststep"><span class="grow">Повторы</span><input class="repsin" id="reps-${e.id}" data-reps="${e.id}" value="${esc(e.reps)}"></div>
      <div class="row3"><button class="btn ghost sm2" data-a="itemMove" data-v="${e.id}" data-d="-1" ${i ? '' : 'disabled'}>↑ Выше</button><button class="btn ghost sm2" data-a="itemMove" data-v="${e.id}" data-d="1" ${i < d.exercises.length - 1 ? '' : 'disabled'}>↓ Ниже</button><button class="btn ghost sm2" data-a="tech" data-v="${e.id}">Техника</button><button class="btn ghost sm2" style="color:var(--stop)" data-a="itemDel" data-v="${e.id}">Убрать</button></div>
    </div>` : ''}</div>`; }).join('');
  return `${navbar(d.title, 'planOpen')}<div class="body"><div class="pad tight">
  <div class="sec">Название дня</div><input class="titlein" id="daytitle" data-title="${id}" value="${esc(pd.title)}">
  <div class="sec">Упражнения · ${d.exercises.length}</div>${rows || '<div class="empty" style="padding:24px 10px">Пока пусто — добавь упражнения из библиотеки.</div>'}
  <button class="btn acc full h62" style="margin-top:10px" data-a="libOpen" data-v="${id}">+&nbsp; Добавить упражнения</button>
  ${plan().days.length > 1 ? `<button class="btn ghost full sm2" style="color:var(--stop);margin-top:10px" data-a="delDayAsk" data-v="${id}">Удалить день</button>` : ''}
  </div></div>`; }
function libItems(){ const q = ui.libQ.trim().toLowerCase();
  return LIB.exercises.filter(e => (!ui.libG || e.group === ui.libG) && (!ui.libE || e.equip === ui.libE) && (!q || e.name.toLowerCase().includes(q) || e.muscles.toLowerCase().includes(q)))
    .sort((a, b) => (LIB.groups.indexOf(a.group) - LIB.groups.indexOf(b.group)) || a.name.localeCompare(b.name, 'ru')); }
function sLibrary(){ const pick = ui.pickFor; const items = libItems();
  const chips = (vals, sel, act) => `<div class="chiprow">${vals.map(v => `<button class="fchip ${v === sel ? 'on' : ''}" data-a="${act}" data-v="${esc(v)}">${esc(v)}</button>`).join('')}</div>`;
  return `${navbar(pick ? 'Добавить упражнения' : 'Библиотека', pick ? 'libBack' : 'navSettings')}<div class="body"><div class="pad tight">
  <div class="search"><span>⌕</span><input id="libq" data-libq="1" placeholder="Поиск: жим, бицепс, присед…" value="${esc(ui.libQ)}" autocomplete="off"></div>
  ${chips(['Все', ...LIB.groups], ui.libG || 'Все', 'libG')}${chips(['Любой снаряд', ...LIB.equip], ui.libE || 'Любой снаряд', 'libE')}
  ${pick ? `<div class="mut sm" style="margin:6px 4px">Добавляем в «${esc(day(pick).title)}» · ${day(pick).exercises.length} упр.</div>` : ''}
  ${items.length ? items.map(e => { const added = pick && inDay(e.id, pick);
    return `<div class="librow"><div class="grow librow-main" data-a="tech" data-v="${e.id}"><span class="thumbw"><img class="art thumb" src="${IMG[e.image + '_1']}"></span><div class="grow"><div class="h4">${esc(e.name)}</div><div class="mut sm">${esc(e.group)} · ${esc(e.equip)} · ${e.sets} × ${esc(e.reps)}</div></div></div>
    ${pick ? `<button class="addb ${added ? 'on' : ''}" data-a="libAdd" data-v="${e.id}">${added ? '✓' : '+'}</button>` : `<span class="mut">i</span>`}</div>`; }).join('') : '<div class="empty">Ничего не найдено</div>'}
  <div class="foot">Иллюстрации: Everkinetic, CC BY-SA 3.0 (Wikimedia Commons)</div></div></div>`; }

function sTech(e){ const steps = e.technique.filter(s => !s.startsWith('Частые ошибки')); const errs = e.technique.filter(s => s.startsWith('Частые ошибки'));
  return `<div class="overlay" data-a="techClose"><div class="sheet" data-stop="1"><div class="grab"></div>
  <div class="exh" style="align-items:flex-start"><span class="num">${badge(e)}</span><div class="grow"><div class="h2s">${esc(e.name)}</div></div><button class="x" data-a="techClose">✕</button></div>
  ${arts(e.image, true)}<div class="chips">${muscles(e).map(m => `<span class="chip">${esc(cap(m))}</span>`).join('')}</div>
  <div class="kv"><span class="mut">Тренажёр</span><span style="text-align:right;max-width:62%">${esc(e.equipment)}</span></div><div class="kv"><span class="mut">Подходы</span><span>${e.sets} × ${e.reps} · отдых ${clock(e.rest)}</span></div>
  <div class="sec">Техника</div><ol class="steps">${steps.map(s => `<li><span>${esc(s)}</span></li>`).join('')}</ol>
  ${errs.map(s => `<div class="warn"><b>Частые ошибки:</b>${esc(s.replace(/^Частые ошибки:?/, ''))}</div>`).join('')}
  ${e.note ? `<div class="note">${esc(e.note)}</div>` : ''}<div class="lic">Иллюстрации: Everkinetic, CC BY-SA 3.0 (Wikimedia Commons)</div></div></div>`; }

function sDialog(dl){ return `<div class="overlay center" data-a="dlgClose"><div class="dialog" data-stop="1"><h3>${esc(dl.title)}</h3><p>${esc(dl.text)}</p>
  <button class="btn ${dl.danger ? 'stop' : 'acc'}" data-a="dlgOk">${esc(dl.ok)}</button><button class="btn ghost" data-a="dlgClose">Отмена</button></div></div>`; }

// ---------- render
const root = document.getElementById('scr'), phoneEl = document.getElementById('phone');
function render(){ phoneEl.className = 'phone t-' + settings.themeID; document.querySelector('meta[name=theme-color]').content = THEMES.find(t => t.id === settings.themeID).bg;
  const keepScroll = root.querySelector('.body'); const st = keepScroll ? keepScroll.scrollTop : 0; const prevKey = root.dataset.key;
  let h = '', key = ui.screen === 'tabs' ? ui.tab : ui.screen;
  if (ui.screen === 'summary') h = sSummary();
  else if (ui.screen === 'workout' && state.active) h = sWorkout();
  else if (ui.screen === 'plan') h = sPlan();
  else if (ui.screen === 'dayEdit') h = sDayEdit();
  else if (ui.screen === 'library') h = sLibrary();
  else { ui.screen = 'tabs'; key = ui.tab; h = ui.tab === 'history' ? sHistory() : ui.tab === 'settings' ? sSettings() : sHome(); }
  if (ui.tech) h += sTech(exercise(ui.tech)); if (ui.dialog) h += sDialog(ui.dialog);
  if (ui.toast) h += `<div class="toast">${ICONS[settings.themeID]}<div class="grow"><div style="display:flex;justify-content:space-between"><b>Подход</b><span class="sm" style="color:#666">сейчас</span></div><div class="sm"><b>${esc(ui.toast.title)}</b> — ${esc(lowerFirst(ui.toast.body))}</div></div></div>`;
  const ae = document.activeElement; const focus = ae && ae.dataset && ae.dataset.f ? [ae.dataset.f, ae.dataset.e, ae.dataset.i, ae.selectionStart] : null;
  const focusId = ae && ae.id && ae.tagName === 'INPUT' ? [ae.id, ae.selectionStart] : null;
  root.innerHTML = h; root.dataset.key = key; const b = root.querySelector('.body'); if (b && prevKey === key) b.scrollTop = st;
  if (focus) { const el = root.querySelector(`input[data-f="${focus[0]}"][data-e="${focus[1]}"][data-i="${focus[2]}"]`); if (el) { el.focus(); try { el.setSelectionRange(focus[3], focus[3]); } catch (e) {} } }
  else if (focusId) { const el = document.getElementById(focusId[0]); if (el) { el.focus(); try { el.setSelectionRange(focusId[1], focusId[1]); } catch (e) {} } } }
function scrollToCurrent(){ const c = cur(); if (!c) return; requestAnimationFrame(() => { const el = document.getElementById('ex-' + c.e), l = document.getElementById('wlist'); if (el && l) l.scrollTo({top:el.offsetTop - l.offsetTop - 6, behavior:'smooth'}); }); }

function act(a, el){ const v = el.dataset.v, d = +el.dataset.d; const before = cur() && cur().e;
  switch (a) {
   case 'tab': ui.tab = v; ui.screen = 'tabs'; break;
   case 'open': unlockAudio(); if (state.active && state.active.dayID !== v) { ui.dialog = {title:'Начать ' + day(v).title + '?', text:'Текущая тренировка (' + day(state.active.dayID).title + ') будет сброшена.', ok:'Начать', danger:true, run:() => { discard(); begin(v); ui.screen = 'workout'; }}; break; }
     begin(v); ui.screen = 'workout'; render(); scrollToCurrent(); return;
   case 'back': ui.screen = 'tabs'; ui.tab = 'home'; ui.menu = false; break;
   case 'menu': ui.menu = !ui.menu; break; case 'menuClose': ui.menu = false; break;
   case 'start': startSet(); break; case 'stop': stopSet(); break; case 'rest': startRest(); break; case 'skip': skipRest(); break;
   case 'adj': adjustRest(d); return;
   case 'startEx': startSet({e:v, i:+el.dataset.i}); ui.expanded.delete(v); break;
   case 'expand': ui.expanded.add(v); break; case 'collapse': ui.expanded.delete(v); break;
   case 'rt': if (ui.screen === 'dayEdit') { const e = day(ui.editDay).exercises.find(x => x.id === v); setOverride(v, {rest:e.rest + d}, ui.editDay); } else adjustRestTarget(v, d); break;
   case 'navSettings': ui.screen = 'tabs'; ui.tab = 'settings'; break;
   case 'planOpen': ui.screen = 'plan'; ui.openItem = null; break;
   case 'editDay': ui.editDay = v; ui.openItem = null; ui.screen = 'dayEdit'; break;
   case 'addDay': { const id = addDay(); ui.editDay = id; ui.screen = 'dayEdit'; break; }
   case 'dayMove': editPlan(p => moveIn(p.days, p.days.findIndex(x => x.id === v), d)); break;
   case 'delDayAsk': ui.dialog = {title:'Удалить «' + day(v).title + '»?', text:'История прошлых тренировок этого дня сохранится.', ok:'Удалить', danger:true, run:() => { if (state.active && state.active.dayID === v) discard(); editPlan(p => { p.days = p.days.filter(x => x.id !== v); }); ui.screen = 'plan'; }}; break;
   case 'itemOpen': ui.openItem = ui.openItem === v ? null : v; break;
   case 'itemMove': editPlan(p => { const dd = p.days.find(x => x.id === ui.editDay); moveIn(dd.items, dd.items.findIndex(i => i.exerciseID === v), d); }); break;
   case 'itemDel': editPlan(p => { const dd = p.days.find(x => x.id === ui.editDay); dd.items = dd.items.filter(i => i.exerciseID !== v); }); ui.openItem = null; break;
   case 'libOpen': ui.pickFor = v || null; ui.screen = 'library'; break;
   case 'libBack': ui.screen = 'dayEdit'; break;
   case 'libG': ui.libG = v === 'Все' ? null : v; break;
   case 'libE': ui.libE = v === 'Любой снаряд' ? null : v; break;
   case 'libAdd': { const did = ui.pickFor, L = LIBIDX[v]; editPlan(p => { const dd = p.days.find(x => x.id === did); if (dd.items.some(i => i.exerciseID === v)) dd.items = dd.items.filter(i => i.exerciseID !== v); else dd.items.push({exerciseID:v, sets:L.sets, reps:L.reps, rest:L.rest}); }); break; }
   case 'ps': { const did = ui.screen === 'dayEdit' ? ui.editDay : null; const e = did ? day(did).exercises.find(x => x.id === v) : exercise(v); setOverride(v, {sets:e.sets + d}, did); break; }
   case 'tech': ui.tech = v; break; case 'techClose': ui.tech = null; break;
   case 'finishAsk': ui.menu = false; if (phase().k === 'working') stopSet(); ui.dialog = {title:'Завершить тренировку?', text:`Выполнено подходов: ${doneSets()} из ${totalSets(day(state.active.dayID))}. Результат сохранится в историю.`, ok:'Завершить', run:() => { const r = finish(); if (r) { ui.summary = r; ui.screen = 'summary'; } else { ui.screen = 'tabs'; ui.tab = 'home'; } }}; break;
   case 'discardAsk': ui.menu = false; ui.dialog = {title:'Сбросить тренировку?', text:'Все отмеченные подходы этой тренировки будут удалены.', ok:'Сбросить', danger:true, run:() => { discard(); ui.screen = 'tabs'; ui.tab = 'home'; }}; break;
   case 'dlgOk': { const r = ui.dialog.run; ui.dialog = null; r(); break; } case 'dlgClose': ui.dialog = null; break;
   case 'summaryClose': ui.summary = null; ui.screen = 'tabs'; ui.tab = 'history'; break;
   case 'rec': ui.openRec = ui.openRec === v ? null : v; break;
   case 'delRec': ui.dialog = {title:'Удалить запись?', text:'Тренировка будет удалена из истории.', ok:'Удалить', danger:true, run:() => { state.history = state.history.filter(r => r.id !== v); save(); }}; break;
   case 'theme': settings.themeID = v; saveSettings(); break;
   case 'tog': settings[v] = !settings[v]; saveSettings(); if (v === 'keepAwake' && !settings[v]) releaseWake(); if (v === 'soundOn' && settings[v]) { unlockAudio(); beep(880, .12); } break;
   case 'notif': if ('Notification' in window) Notification.requestPermission().then(render); break;
   case 'resetProgAsk': ui.dialog = {title:'Вернуть исходную программу?', text:'Дни А и Б вернутся к исходным упражнениям, подходам и отдыху. История сохранится.', ok:'Вернуть', danger:true, run:() => { if (state.active && !DEFAULT_PLAN.days.some(x => x.id === state.active.dayID)) discard(); state.plan = null; state.overrides = {}; save(); }}; break;
   case 'clearAsk': ui.dialog = {title:'Очистить историю?', text:'Все сохранённые тренировки будут удалены без возможности восстановления.', ok:'Очистить', danger:true, run:() => { state.history = []; save(); }}; break;
  }
  render(); if (cur() && cur().e !== before) scrollToCurrent(); }

root.addEventListener('click', ev => { const el = ev.target.closest('[data-a]'); if (!el) return;
  const stopper = ev.target.closest('[data-stop]'); if (stopper && !stopper.contains(el) === false && el.contains(stopper)) return; // клик внутри шторки не закрывает её
  ev.preventDefault(); act(el.dataset.a, el); });
root.addEventListener('input', ev => { const t = ev.target; if (t.dataset.f) { updateLog(t.dataset.e, +t.dataset.i, {[t.dataset.f]:t.value.replace(/[^0-9.,]/g, '')}); }
  if (t.dataset.libq) { ui.libQ = t.value; render(); } });
root.addEventListener('change', ev => { const t = ev.target; if (t.dataset.reps) { const v = t.value.trim(); if (v) setOverride(t.dataset.reps, {reps:v}, ui.screen === 'dayEdit' ? ui.editDay : null); render(); }
  if (t.dataset.title) { const v = t.value.trim(); if (v) editPlan(p => { const dd = p.days.find(x => x.id === t.dataset.title); if (dd) dd.title = v; }); render(); } });

// ---------- loop
setInterval(() => { const ended = tick(); const p = phase();
  if (ended) { render(); return; }
  if (ui.screen !== 'workout' || !state.active) { if (ui.screen === 'tabs' && ui.tab === 'home') {} return; }
  const el = document.getElementById('elapsed'); if (el) el.textContent = long(elapsed());
  if (p.k === 'working') { const w = document.getElementById('wclock'); if (w) w.textContent = clock((now() - p.since) / 1000); }
  if (p.k === 'resting') { const left = Math.max(0, (p.until - now()) / 1000), total = (p.until - p.since) / 1000; const r = document.getElementById('rclock'); if (r) r.textContent = clock(Math.ceil(left));
    const c = root.querySelector('.ring circle:last-child'); if (c) { const len = parseFloat(c.getAttribute('stroke-dasharray')); c.setAttribute('stroke-dashoffset', (len * (1 - (total ? left / total : 0))).toFixed(1)); } }
  if (p.k === 'ready' && ui.restEndedAt && now() - ui.restEndedAt > 60000) { ui.restEndedAt = null; render(); }
}, 250);
document.title = 'Подход';
migrate();
if (state.active && state.active.startedAt) ui.screen = 'workout';
render(); scrollToCurrent();
"""

def build():
    js = (JS.replace("__LIB__", json.dumps(library, ensure_ascii=False)).replace("__PLAN__", json.dumps(plan, ensure_ascii=False))
            .replace("__IMG__", json.dumps(imgs))
            .replace("__THEMES__", THEMES_JS)
            .replace("__ICONS__", json.dumps(ICONS, ensure_ascii=False)))
    # Клик по фону оверлея закрывает, по содержимому шторки — нет.
    js = js.replace("""  const stopper = ev.target.closest('[data-stop]'); if (stopper && !stopper.contains(el) === false && el.contains(stopper)) return; // клик внутри шторки не закрывает её\n""",
                    """  const stopper = ev.target.closest('[data-stop]'); if (stopper && el.contains(stopper)) return; // клик внутри шторки не закрывает её\n""")
    apple_icon = "data:image/svg+xml;base64," + base64.b64encode(icon(THEMES[0], 180).encode()).decode()
    html = f"""<!doctype html><html lang="ru"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1,viewport-fit=cover,maximum-scale=1,user-scalable=no">
<meta name="apple-mobile-web-app-capable" content="yes"><meta name="mobile-web-app-capable" content="yes">
<meta name="apple-mobile-web-app-status-bar-style" content="black-translucent"><meta name="apple-mobile-web-app-title" content="Подход">
<meta name="theme-color" content="#0E1116"><link rel="icon" href="{apple_icon}"><link rel="apple-touch-icon" href="{apple_icon}">
<title>Подход</title><style>{BB_CSS}{"".join(theme_css(t) for t in THEMES)}{APP_CSS}</style></head>
<body><div id="app"><div id="phone" class="phone t-graphite"><div class="scr" id="scr"></div></div></div>
<script>{js}</script></body></html>"""
    os.makedirs(OUT, exist_ok=True)
    p = f"{OUT}/Подход.html"
    open(p, "w", encoding="utf-8").write(html)
    print(p, len(html))

if __name__ == "__main__":
    build()
