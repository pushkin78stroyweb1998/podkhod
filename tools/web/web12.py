# -*- coding: utf-8 -*-
"""Веб/Android 1.2: вкладка «Упражнения», карта мышц, карточка упражнения, пульс и калории (браслет, Health Connect, вручную)."""

CSS12 = r"""
.tabbar div i{font-style:normal}
.pill.rest{background:color-mix(in srgb,var(--rest) 18%,transparent);color:var(--rest)}
.seg{display:flex;background:var(--s2);border-radius:11px;padding:3px;margin:6px 0 10px}
.seg button{flex:1;border:0;background:none;color:var(--fg);font:600 14px inherit;font-family:inherit;height:32px;border-radius:9px}
.seg button.on{background:var(--s1);box-shadow:0 1px 3px #0003}
.bodybox{background:var(--s1);border:1px solid var(--line);border-radius:24px;position:relative;padding:10px 0;display:flex;justify-content:center}
.bodybox svg{height:380px;width:190px}
.flipb{position:absolute;right:10px;top:10px;border:0;background:var(--s2);color:var(--fg);font:600 13px inherit;font-family:inherit;height:34px;padding:0 12px;border-radius:17px}
svg.bmap polygon{stroke:var(--bg);stroke-width:.6;transition:fill .2s}
svg.bmap polygon.k{cursor:pointer}
.mcard{background:var(--s1);border:1px solid var(--line);border-radius:20px;padding:14px;margin-top:12px;cursor:pointer}
.mcard .t{display:flex;align-items:center;gap:8px}.mcard .t b{font-size:19px;flex:1}
.mcard p{font-size:14px;line-height:1.4;margin-top:6px}
.mlist .li{cursor:pointer}.mlist .dot{width:10px;height:10px;border-radius:50%;background:color-mix(in srgb,var(--mut) 35%,transparent);margin-right:10px;flex:none}.mlist .dot.on{background:var(--acc)}
.pair{display:flex;justify-content:center;gap:18px;background:color-mix(in srgb,var(--s2) 50%,transparent);border-radius:14px;padding:10px 0}
.pair div{text-align:center;font-size:11px;color:var(--mut)}.pair svg{height:170px;width:85px;display:block;margin-bottom:4px}
.legend{display:flex;gap:14px;font-size:12px;color:var(--mut);margin:8px 4px}.legend i{display:inline-block;width:12px;height:12px;border-radius:3px;margin-right:5px;vertical-align:-2px}
.mchips{display:flex;flex-wrap:wrap;gap:6px}.mchip{border:0;font:600 13px inherit;font-family:inherit;padding:5px 10px;border-radius:14px;background:color-mix(in srgb,var(--acc) 16%,transparent);color:var(--acc);cursor:pointer}
.mline{display:flex;gap:8px;align-items:baseline;margin:8px 4px}.mline>span{font-size:13px;font-weight:700;color:var(--mut);width:82px;flex:none}
.info{background:var(--s1);border:1px solid var(--line);border-radius:16px;padding:14px;margin-top:10px}.info b{display:block;font-size:13px;color:var(--mut);margin-bottom:4px}.info div{font-size:15px;line-height:1.4}
.xrow{display:flex;gap:12px;align-items:center;background:var(--s1);border:1px solid var(--line);border-radius:16px;padding:10px;margin-bottom:8px;cursor:pointer}
.xrow .ok{color:var(--acc);font-size:15px}
.exname{font-size:24px;font-weight:800;letter-spacing:-.5px;line-height:1.15;margin:8px 0}
.pills{display:flex;gap:6px;margin-bottom:10px}
.hcard{background:var(--s1);border:1px solid var(--line);border-radius:20px;padding:14px;margin-top:12px;text-align:left}
.hcard .hh{display:flex;align-items:center;gap:8px;font-weight:700;font-size:15px;margin-bottom:10px}.hcard .hh span:first-child{color:var(--stop)}
.hcard .src{font-size:12px;color:var(--mut);margin-top:8px;line-height:1.35}
.hcard .err{font-size:13px;color:var(--stop);margin-top:8px;line-height:1.35}
.hcard .row2{display:flex;gap:8px;margin-top:10px}.hcard .row2 .btn{flex:1;height:44px;font-size:15px;margin:0}
.stats.g3{grid-template-columns:repeat(3,1fr)}
.hrlive{color:var(--stop);font-weight:700;font-variant-numeric:tabular-nums;margin-right:6px}
.hin{display:flex;align-items:center;gap:8px;padding:11px 0;border-bottom:1px solid var(--line);font-size:15px}.hin:last-child{border:0}
.hin input{width:80px;background:var(--s2);border:0;border-radius:9px;height:34px;color:var(--fg);font:700 16px inherit;font-family:inherit;text-align:right;padding:0 8px;outline:0}
.hin small{width:52px;color:var(--mut);font-size:13px}
.devs .li{cursor:pointer}
.prof{display:flex;gap:8px;margin-top:8px}.prof .fld{flex:1;height:40px}
.sexsel{display:flex;gap:6px}.sexsel button{flex:1;height:40px;border-radius:10px;border:1px solid var(--line);background:var(--s1);color:var(--fg);font:600 14px inherit;font-family:inherit}.sexsel button.on{background:var(--acc);color:var(--onacc);border-color:transparent}
"""

JS12 = r"""
// ---------- 1.2: атлас мышц, вкладка «Упражнения», пульс
const ATLAS = __ATLAS__;
const MUS = Object.fromEntries(ATLAS.muscles.map(m => [m.key, m]));
const NATIVE = window.PodkhodNative || null;
const IS_ANDROID = !!NATIVE;
Object.assign(ui, {xmode:'atlas', front:true, msel:null, xstack:[], catQ:'', catG:null, catE:null, manual:null, hr:null, hrState:'off', hrText:'', hrDevices:null, hcOk:null, healthErr:null, healthBusy:null});
const DEF_PROFILE = {weight:'', age:'', sex:'m'};
settings.profile = Object.assign({}, DEF_PROFILE, settings.profile || {});

function bodySvg(shapes, o){ o = o || {};
  const fill = k => { if (!k) return 'color-mix(in srgb,var(--s2) 90%,transparent)'; if (k === o.sel) return 'var(--acc)';
    if (o.pri && o.pri.includes(k)) return 'color-mix(in srgb,var(--acc) 85%,transparent)'; if (o.sec && o.sec.includes(k)) return 'color-mix(in srgb,var(--acc) 38%,transparent)';
    return 'color-mix(in srgb,var(--mut) 30%,transparent)'; };
  return `<svg class="bmap" viewBox="0 0 100 200">${shapes.map(s => s.polys.map(p => { const pts = []; for (let i = 0; i + 1 < p.length; i += 2) pts.push(p[i] + ',' + p[i + 1]);
    return `<polygon points="${pts.join(' ')}" fill="${fill(s.key)}"${s.key && o.tap ? ` class="k" data-a="muscle" data-v="${s.key}"` : ''}/>`; }).join('')).join('')}</svg>`; }
const onFront = k => ATLAS.front.some(s => s.key === k);
const works = (e, k) => (e.primary || []).includes(k) || (e.secondary || []).includes(k);
const inPlan = id => days().filter(d => d.exercises.some(e => e.id === id));
function exStats(id){ const st = {sessions:0, best:null, bestReps:null, last:null, lastSets:[], ton:0};
  for (const r of state.history) { const done = (r.logs[id] || []).filter(l => l.done); if (!done.length) continue; st.sessions++; st.last = r.date; st.lastSets = done; st.ton += done.reduce((a, l) => a + vol(l), 0);
    for (const l of done) { const w = wVal(l); if (w != null && w > (st.best ?? -1)) { st.best = w; st.bestReps = rVal(l); } } } return st; }

const xrow = e => `<div class="xrow" data-a="exOpen" data-v="${e.id}"><span class="thumbw"><img class="art thumb" src="${IMG[e.image + '_1']}"></span><div class="grow"><div class="h4">${esc(e.name)}</div><div class="mut sm">${esc(e.group)} · ${esc(e.equip)}</div></div>${inPlan(e.id).length ? '<span class="ok">✓</span>' : ''}<span class="chev">›</span></div>`;

function sExercises(){
  const seg = `<div class="seg"><button class="${ui.xmode === 'atlas' ? 'on' : ''}" data-a="xmode" data-v="atlas">Карта мышц</button><button class="${ui.xmode === 'cat' ? 'on' : ''}" data-a="xmode" data-v="cat">Все упражнения</button></div>`;
  let body;
  if (ui.xmode === 'atlas') { const m = ui.msel && MUS[ui.msel];
    body = `<div class="bodybox">${bodySvg(ui.front ? ATLAS.front : ATLAS.back, {sel:ui.msel, tap:true})}<button class="flipb" data-a="flip">⟲ ${ui.front ? 'Сзади' : 'Спереди'}</button></div>
    ${m ? `<div class="mcard" data-a="muscleOpen" data-v="${m.key}"><div class="t"><b>${esc(m.name)}</b><span class="pill acc">${m.exerciseCount} упр.</span><span class="chev">›</span></div><p class="mut">${esc(m.location)}</p><p>${esc(m.function)}</p></div>`
      : `<div class="mut c" style="padding:14px 20px;font-size:14px">Нажми на мышцу на схеме, чтобы узнать, где она и какие упражнения её тренируют.</div>`}
    <div class="sec">Все группы мышц</div><div class="list mlist">${ATLAS.muscles.map(x => `<div class="li" data-a="msel" data-v="${x.key}"><span class="dot ${ui.msel === x.key ? 'on' : ''}"></span><span class="grow">${esc(x.name)}</span><span class="mut">${x.exerciseCount}</span></div>`).join('')}</div>
    <div class="foot">Схема тела: react-body-highlighter (MIT)</div>`; }
  else { const q = ui.catQ.trim().toLowerCase();
    const items = LIB.exercises.filter(e => (!ui.catG || e.group === ui.catG) && (!ui.catE || e.equip === ui.catE) && (!q || e.name.toLowerCase().includes(q) || e.muscles.toLowerCase().includes(q)))
      .sort((a, b) => (LIB.groups.indexOf(a.group) - LIB.groups.indexOf(b.group)) || a.name.localeCompare(b.name, 'ru'));
    const chips = (vals, sel, act) => `<div class="chiprow">${vals.map(v => `<button class="fchip ${v === sel ? 'on' : ''}" data-a="${act}" data-v="${esc(v)}">${esc(v)}</button>`).join('')}</div>`;
    body = `<div class="search"><span>⌕</span><input id="catq" data-catq="1" placeholder="Поиск: жим, бицепс, присед…" value="${esc(ui.catQ)}" autocomplete="off"></div>
    ${chips(['Все', ...LIB.groups], ui.catG || 'Все', 'catG')}${chips(['Любой снаряд', ...LIB.equip], ui.catE || 'Любой снаряд', 'catE')}
    <div class="mut sm" style="margin:6px 4px">${items.length} ${plural(items.length, 'упражнение', 'упражнения', 'упражнений')} · ✓ — уже в твоей программе</div>
    ${items.map(xrow).join('') || '<div class="empty">Ничего не найдено</div>'}`; }
  return `<div class="body"><div class="pad"><h1 class="lt" style="margin-top:14px">Упражнения</h1>${seg}${body}</div></div>${tabbar('exercises')}`; }

function sMuscle(){ const k = ui.muscleKey, m = MUS[k]; if (!m) return sExercises();
  const main = LIB.exercises.filter(e => (e.primary || []).includes(k)), helps = LIB.exercises.filter(e => (e.secondary || []).includes(k) && !(e.primary || []).includes(k));
  const info = (t, x) => `<div class="info"><b>${t}</b><div>${esc(x)}</div></div>`;
  return `${navbar(m.name, 'xback')}<div class="body"><div class="pad tight">
  <div class="pair" style="background:var(--s1);border:1px solid var(--line);border-radius:20px;padding:12px 0"><div>${bodySvg(ATLAS.front, {sel:k})}Спереди</div><div>${bodySvg(ATLAS.back, {sel:k})}Сзади</div></div>
  <div class="mut sm" style="font-style:italic;margin:10px 4px 0">${esc(m.latin)}</div>${info('Где находится', m.location)}${info('За что отвечает', m.function)}${info('Совет', m.tip)}
  ${main.length ? `<div class="sec">Основная нагрузка · ${main.length}</div>${main.map(xrow).join('')}` : ''}
  ${helps.length ? `<div class="sec">Помогает · ${helps.length}</div>${helps.map(xrow).join('')}` : ''}</div></div>`; }

function sExDetail(){ const e = LIBIDX[ui.exID]; if (!e) return sExercises();
  const st = exStats(e.id), ds = inPlan(e.id), free = days().filter(d => !d.exercises.some(x => x.id === e.id));
  const steps = e.technique.filter(s => !s.startsWith('Частые ошибки')), errs = e.technique.filter(s => s.startsWith('Частые ошибки'));
  const mline = (t, ks) => ks.length ? `<div class="mline"><span>${t}</span><div class="mchips">${ks.map(k => `<button class="mchip" data-a="muscleOpen" data-v="${k}">${esc(MUS[k] ? MUS[k].name : k)}</button>`).join('')}</div></div>` : '';
  return `${navbar(e.group, 'xback')}<div class="body"><div class="pad tight">
  <div class="exname">${esc(e.name)}</div><div class="pills"><span class="pill acc">${esc(e.group)}</span><span class="pill rest">${esc(e.equip)}</span></div>
  ${arts(e.image, true)}
  <div class="sec">Какие мышцы работают</div><div class="pair"><div>${bodySvg(ATLAS.front, {pri:e.primary, sec:e.secondary})}Спереди</div><div>${bodySvg(ATLAS.back, {pri:e.primary, sec:e.secondary})}Сзади</div></div>
  <div class="legend"><span><i style="background:color-mix(in srgb,var(--acc) 85%,transparent)"></i>основные</span><span><i style="background:color-mix(in srgb,var(--acc) 38%,transparent)"></i>помогают</span></div>
  ${mline('Основные', e.primary || [])}${mline('Помогают', e.secondary || [])}
  <div class="list" style="margin-top:10px"><div class="kv" style="padding:11px 14px"><span class="mut">Тренажёр</span><span style="text-align:right;max-width:62%">${esc(e.equipment)}</span></div><div class="kv" style="padding:11px 14px"><span class="mut">Рекомендация</span><span>${e.sets} × ${esc(e.reps)} · отдых ${clock(e.rest)}</span></div></div>
  <div class="sec">Техника</div><ol class="steps">${steps.map(s => `<li><span>${esc(s)}</span></li>`).join('')}</ol>
  ${errs.map(s => `<div class="warn"><b>Частые ошибки:</b>${esc(s.replace(/^Частые ошибки:?/, ''))}</div>`).join('')}${e.note ? `<div class="note">${esc(e.note)}</div>` : ''}
  <div class="sec">Мои результаты</div>
  ${st.sessions ? `<div class="stats"><div class="stat"><b>${st.best != null ? fmtW(st.best) + ' кг' : '—'}</b><span>лучший вес</span></div><div class="stat"><b>${st.sessions}</b><span>${plural(st.sessions, 'тренировка', 'тренировки', 'тренировок')}</span></div><div class="stat"><b>${tonShort(st.ton)}</b><span>тоннаж</span></div></div>
    <div class="mut sm" style="margin:8px 4px">Последний раз ${esc(fdate(st.last, {day:'numeric', month:'long'}))}: ${st.lastSets.map(l => esc((l.weight || '—') + '×' + (l.reps || '—'))).join(' · ')}</div>`
    : `<div class="info"><div class="mut" style="font-size:14px">Ещё не выполнялось. Результаты появятся после первой тренировки с этим упражнением.</div></div>`}
  <div class="sec">В моей программе</div>
  ${ds.length ? `<div style="margin:0 4px 8px;font-size:14px">Есть в: ${ds.map(d => esc(d.title)).join(', ')}</div>` : ''}
  ${free.map(d => `<button class="btn ghost full sm2" data-a="exAdd" data-v="${e.id}" data-day="${d.id}">+&nbsp; Добавить в «${esc(d.title)}»</button>`).join('')}
  <div class="lic">Иллюстрации: Everkinetic, CC BY-SA 3.0 (Wikimedia Commons)</div></div></div>`; }

// ---------- пульс и калории
const hrN = v => v == null ? '—' : String(Math.round(v));
function keytel(hr, min){ const p = settings.profile, w = parseFloat(String(p.weight).replace(',', '.')), a = parseFloat(p.age); if (!(w > 0 && a > 0)) return null;
  const k = p.sex === 'f' ? (-20.4022 + 0.4472 * hr - 0.1263 * w + 0.074 * a) : (-55.0969 + 0.6309 * hr + 0.1988 * w + 0.2017 * a); return Math.max(0, k / 4.184) * min; }
function hrSummary(samples){ if (!samples || samples.length < 2) return null; let sum = 0, t = 0, mx = 0, kcal = 0, kOk = true;
  for (let i = 1; i < samples.length; i++) { const dt = Math.min(30, (samples[i][0] - samples[i - 1][0]) / 1000), hr = samples[i - 1][1]; if (dt <= 0) continue; sum += hr * dt; t += dt; mx = Math.max(mx, hr);
    const k = keytel(hr, dt / 60); if (k == null) kOk = false; else kcal += k; }
  mx = Math.max(mx, samples[samples.length - 1][1]); if (t < 30) return null;
  return {avgHeartRate:sum / t, maxHeartRate:mx, activeCalories:kOk ? kcal : null, fromWatchWorkout:false, source:'band'}; }
function setHealth(id, h){ const r = state.history.find(x => x.id === id); if (!r) return; r.health = h; r.healthCheckedAt = now(); save(); if (ui.summary && ui.summary.id === id) ui.summary = r; }
function healthCard(r){ const h = r.health; const hasAny = h && (h.avgHeartRate != null || h.activeCalories != null);
  const src = !h ? '' : h.source === 'band' ? 'С браслета во время тренировки' + (h.activeCalories == null ? '. Чтобы считать калории, укажи вес и возраст в настройках.' : '; калории — оценка по пульсу, весу и возрасту.')
    : h.source === 'hc' ? 'Из Health Connect' + (h.watchActivity ? ': ' + esc(h.watchActivity) : '') + '.' : h.source === 'manual' ? 'Введено вручную.' : '';
  const empty = IS_ANDROID ? 'Подключи браслет в настройках — пульс будет записываться прямо во время тренировки. Или забери данные из Health Connect после синхронизации браслета.' : 'Пульс с браслета доступен в Android-приложении. Здесь можно ввести данные вручную с итогов тренировки на браслете.';
  return `<div class="hcard"><div class="hh"><span>♥</span><span>Пульс и калории</span></div>
  ${hasAny ? `<div class="stats g3"><div class="stat"><b>${hrN(h.avgHeartRate)}</b><span>средний пульс</span></div><div class="stat"><b>${hrN(h.maxHeartRate)}</b><span>макс. пульс</span></div><div class="stat"><b>${h.activeCalories != null ? Math.round(h.activeCalories) : '—'}</b><span>ккал</span></div></div><div class="src">${src}</div>`
    : `<div class="mut" style="font-size:13px;line-height:1.4">${empty}</div>`}
  ${ui.healthErr && ui.healthErr.id === r.id ? `<div class="err">${esc(ui.healthErr.text)}</div>` : ''}
  <div class="row2">${IS_ANDROID ? `<button class="btn acc" data-a="hcPull" data-v="${r.id}">${ui.healthBusy === r.id ? 'Ищем…' : 'Health Connect'}</button>` : ''}<button class="btn ghost" data-a="manualOpen" data-v="${r.id}">Ввести вручную</button></div></div>`; }
function sManual(){ const r = state.history.find(x => x.id === ui.manual); if (!r) { ui.manual = null; return ''; } const h = r.health || {};
  const f = (k, t, u, v) => `<div class="hin"><span class="grow">${t}</span><input id="mh-${k}" inputmode="numeric" value="${v != null ? Math.round(v) : ''}" placeholder="—"><small>${u}</small></div>`;
  return `<div class="overlay" data-a="manualClose"><div class="sheet" data-stop="1"><div class="grab"></div><div class="exh"><div class="grow h2s">Пульс и калории</div><button class="x" data-a="manualClose">✕</button></div>
  <div class="mut" style="font-size:14px;line-height:1.4;margin:6px 0 10px">Возьми цифры из итогов тренировки на браслете или в приложении Mi Fitness / Zepp Life.</div>
  <div class="list" style="padding:0 14px">${f('avg', 'Средний пульс', 'уд/мин', h.avgHeartRate)}${f('max', 'Максимальный пульс', 'уд/мин', h.maxHeartRate)}${f('kcal', 'Активные калории', 'ккал', h.activeCalories)}</div>
  <button class="btn acc full h62" style="margin-top:12px" data-a="manualSave">Сохранить</button></div></div>`; }

function hrSection(){ const p = settings.profile;
  const prof = `<div class="li" style="display:block"><div style="font-size:15px">Профиль для расчёта калорий</div>
   <div class="prof"><label class="fld"><input id="pf-weight" data-prof="weight" inputmode="decimal" value="${esc(p.weight)}" placeholder="вес"><small>кг</small></label><label class="fld"><input id="pf-age" data-prof="age" inputmode="numeric" value="${esc(p.age)}" placeholder="возраст"><small>лет</small></label></div>
   <div class="sexsel" style="margin-top:8px"><button class="${p.sex !== 'f' ? 'on' : ''}" data-a="sex" data-v="m">Мужчина</button><button class="${p.sex === 'f' ? 'on' : ''}" data-a="sex" data-v="f">Женщина</button></div></div>`;
  if (!IS_ANDROID) return `<div class="sec">Пульс и браслет</div><div class="list">${prof}<div class="li" style="display:block;color:var(--mut);font-size:13px;line-height:1.45">Браслет Mi Band и Health Connect работают в Android-приложении. В веб-версии пульс и калории можно ввести вручную после тренировки.</div></div>`;
  const st = {off:'не подключён', scanning:'поиск…', connecting:'подключение…', on:'подключён', error:'ошибка'}[ui.hrState] || ui.hrState;
  const devs = ui.hrDevices ? `<div class="list devs" style="margin-top:8px">${ui.hrDevices.length ? ui.hrDevices.map(d => `<div class="li" data-a="hrPick" data-v="${esc(d.address)}"><span class="grow">${esc(d.name || 'Без имени')}<br><span class="mut sm">${esc(d.address)}${d.hrs ? ' · пульс' : ''}</span></span><span class="chev">›</span></div>`).join('')
    : `<div class="li" style="color:var(--mut);font-size:13px">Устройства не найдены. Включи на браслете трансляцию пульса и нажми «Найти» ещё раз.</div>`}</div>` : '';
  return `<div class="sec">Пульс и браслет</div><div class="list">
  <div class="li"><span class="grow">Браслет<br><span class="mut sm">${esc(st)}${ui.hrText ? ' · ' + esc(ui.hrText) : ''}${ui.hr && ui.hrState === 'on' ? ' · ♥ ' + ui.hr : ''}</span></span>
   ${ui.hrState === 'on' || ui.hrState === 'connecting' ? `<button class="btn ghost" style="height:36px;padding:0 12px;font-size:14px" data-a="hrOff">Отключить</button>` : `<button class="btn acc" style="height:36px;padding:0 12px;font-size:14px" data-a="hrScan">Найти</button>`}</div>
  <div class="li click" data-a="hcAsk"><span class="grow">Health Connect<br><span class="mut sm">${ui.hcOk == null ? 'проверяем…' : ui.hcOk === 'unavailable' ? 'не установлен на телефоне' : ui.hcOk ? 'доступ разрешён' : 'нажми, чтобы разрешить чтение пульса и калорий'}</span></span><span class="chev">›</span></div>
  ${prof}
  <div class="li" style="display:block;color:var(--mut);font-size:13px;line-height:1.45"><b style="color:var(--fg)">Пульс во время тренировки.</b> Включи на браслете трансляцию пульса: Smart Band 7–10 — на браслете «Настройки» → «Поделиться пульсом»; Mi Band 4–6 — в Zepp Life → браслет → «Обнаружение» и «Трансляция пульса» (на части прошивок пульс передаётся, только пока на браслете запущена тренировка). Затем нажми «Найти» и выбери браслет. Названия пунктов зависят от модели и прошивки.<br><br><b style="color:var(--fg)">После тренировки.</b> Если браслет синхронизирует данные в Health Connect (Mi Fitness: «Профиль» → «Health Connect»), кнопка «Health Connect» в итогах заберёт пульс и калории за время тренировки.</div></div>${devs}`; }

// мост к Android: события из нативного кода
window.podkhodNative = {
  onHrState(s, text){ ui.hrState = s; ui.hrText = text || ''; if (s !== 'on') ui.hr = null; if (s === 'on' || s === 'connecting') ui.hrDevices = null; render(); },
  onHrDevices(list){ ui.hrDevices = list; render(); },
  onHr(bpm){ ui.hr = bpm; const a = state.active; if (a && a.startedAt) { a.hr = a.hr || []; const last = a.hr[a.hr.length - 1]; if (!last || now() - last[0] >= 4000) { a.hr.push([now(), bpm]); if (a.hr.length % 5 === 0) save(); } }
    const el = document.getElementById('hrlive'); if (el) el.textContent = '♥ ' + bpm; },
  onHcPermission(ok){ ui.hcOk = ok; render(); },
  onHealth(id, json, err){ ui.healthBusy = null; if (err) ui.healthErr = {id, text:err}; else { const h = JSON.parse(json); const r = state.history.find(x => x.id === id);
      if (!h || h.avgHeartRate == null && h.activeCalories == null) ui.healthErr = {id, text:'В Health Connect нет пульса и калорий за время тренировки. Синхронизируй браслет в его приложении и попробуй ещё раз.'};
      else { ui.healthErr = null; if (r && r.health && r.health.source === 'band') { h.avgHeartRate = r.health.avgHeartRate ?? h.avgHeartRate; h.maxHeartRate = r.health.maxHeartRate ?? h.maxHeartRate; } setHealth(id, Object.assign({fromWatchWorkout:false}, h, {source:'hc'})); } }
    render(); },
};
function nativeCall(fn, ...a){ try { if (NATIVE && NATIVE[fn]) return NATIVE[fn](...a); } catch (e) { console.log('native', fn, e); } return null; }
// Аппаратная кнопка «Назад» на Android
window.podkhodBack = function(){ if (ui.dialog) ui.dialog = null; else if (ui.manual) ui.manual = null; else if (ui.tech) ui.tech = null; else if (ui.menu) ui.menu = false;
  else if (ui.screen === 'muscle' || ui.screen === 'exDetail') xback(); else if (ui.screen === 'library') ui.screen = ui.pickFor ? 'dayEdit' : 'tabs';
  else if (ui.screen === 'dayEdit') ui.screen = 'plan'; else if (ui.screen === 'plan') { ui.screen = 'tabs'; ui.tab = 'settings'; }
  else if (ui.screen === 'summary') { ui.summary = null; ui.screen = 'tabs'; ui.tab = 'history'; } else if (ui.screen === 'workout') { ui.screen = 'tabs'; ui.tab = 'home'; }
  else if (ui.tab !== 'home') ui.tab = 'home'; else return false; render(); return true; };
function xopen(screen, extra){ ui.xstack.push({screen:ui.screen, tab:ui.tab, muscleKey:ui.muscleKey, exID:ui.exID}); Object.assign(ui, extra); ui.screen = screen; }
function xback(){ const p = ui.xstack.pop(); if (!p) { ui.screen = 'tabs'; ui.tab = 'exercises'; return; } ui.screen = p.screen; ui.tab = p.tab; ui.muscleKey = p.muscleKey; ui.exID = p.exID; }
// Состояние тренировки для уведомления Android (таймер отдыха на экране блокировки)
let lastNative = '';
function pushNative(){ if (!IS_ANDROID) return; const a = state.active, p = phase(); let o = {k:'none'};
  if (a && a.startedAt) { const e = curEx(), c = cur(); o = {k:p.k, since:p.since || 0, until:p.until || 0, startedAt:a.startedAt, title:day(a.dayID).title, next:nextSetText(),
    cur:e && c ? 'Подход ' + (c.i + 1) + ' из ' + e.sets + ': ' + e.name : '', keep:!!settings.keepAwake, sound:!!settings.soundOn, vib:!!settings.hapticsOn}; }
  const s = JSON.stringify(o); if (s !== lastNative) { lastNative = s; nativeCall('workoutState', s); } }
"""


def apply(src: str) -> str:
    """Встраивает 1.2 в build_web.py (идемпотентно не нужно: вызывается на свежем исходнике)."""
    def rep(old, new, count=1):
        nonlocal src
        assert old in src, old[:80]
        src = src.replace(old, new, count)

    rep('library = json.load(open(f"{R}/library.json", encoding="utf-8"))',
        'library = json.load(open(f"{R}/library.json", encoding="utf-8"))\natlas = json.load(open(f"{R}/atlas.json", encoding="utf-8"))\nimport web12')
    # таб-бар на 4 вкладки
    rep('''<div class="${a==='history'?'on':''}" data-a="tab" data-v="history">''',
        '''<div class="${a==='exercises'?'on':''}" data-a="tab" data-v="exercises"><i>☰</i>Упражнения</div><div class="${a==='history'?'on':''}" data-a="tab" data-v="history">''')
    # 1.2 JS перед рендером
    rep('// ---------- render\nconst root', '__JS12__\n// ---------- render\nconst root')
    rep('''  else if (ui.screen === 'library') h = sLibrary();''',
        '''  else if (ui.screen === 'library') h = sLibrary();
  else if (ui.screen === 'muscle') h = sMuscle();
  else if (ui.screen === 'exDetail') h = sExDetail();''')
    rep('''h = ui.tab === 'history' ? sHistory() : ui.tab === 'settings' ? sSettings() : sHome(); }''',
        '''h = ui.tab === 'history' ? sHistory() : ui.tab === 'settings' ? sSettings() : ui.tab === 'exercises' ? sExercises() : sHome(); }''')
    rep('''  if (ui.tech) h += sTech(exercise(ui.tech)); if (ui.dialog) h += sDialog(ui.dialog);''',
        '''  if (ui.tech) h += sTech(exercise(ui.tech) || LIBIDX[ui.tech]); if (ui.manual) h += sManual(); if (ui.dialog) h += sDialog(ui.dialog);''')
    # цвет системных панелей Android под тему
    rep('''function render(){ phoneEl.className = 'phone t-' + settings.themeID;''',
        '''function render(){ pushNative(); phoneEl.className = 'phone t-' + settings.themeID; { const th = THEMES.find(t => t.id === settings.themeID); if (th.id !== render.th) { render.th = th.id; nativeCall('setBars', th.bg, !!th.dark); } }''')
    # итог и история: карточка пульса
    rep('''  ${r.prs.length ? `<div class="sec l">Рекорды</div>`''', '''  ${healthCard(r)}
  ${r.prs.length ? `<div class="sec l">Рекорды</div>`''')
    rep('''      <button class="del" data-a="delRec" data-v="${r.id}">Удалить запись</button></div>` : ''}</div>`; }).join('');''',
        '''      <div data-stop="1">${healthCard(r)}</div><button class="del" data-a="delRec" data-v="${r.id}">Удалить запись</button></div>` : ''}</div>`; }).join('');''')
    rep('''<div class="mut sm">${long(r.duration)} · ${recDone(r)}/${r.plannedSets} подходов · ${tonShort(recTon(r))}</div>''',
        '''<div class="mut sm">${long(r.duration)} · ${recDone(r)}/${r.plannedSets} подходов · ${tonShort(recTon(r))}${r.health && r.health.avgHeartRate != null ? ' · <span style="color:var(--stop)">♥ ' + hrN(r.health.avgHeartRate) + '</span>' : ''}${r.health && r.health.activeCalories != null ? ' · ' + Math.round(r.health.activeCalories) + ' ккал' : ''}</div>''')
    # настройки: блок браслета вместо Apple Watch; подпись версии
    rep('''  <div class="sec">Apple Watch</div><div class="list"><div class="li" style="display:block;color:var(--mut);font-size:13px;line-height:1.45">Пульс и калории с часов доступны только в приложении для iPhone: оно читает их из «Здоровья». В веб-версии их нет.</div></div>''',
        '''  ${hrSection()}''')
    rep('''<div class="foot">Подход · веб-версия для теста · данные хранятся в этом браузере<br>''',
        '''<div class="foot">Подход 1.2.0 · ${IS_ANDROID ? 'Android' : 'веб-версия · данные хранятся в этом браузере'}<br>''')
    rep('''  ${np === 'denied' ?''', '''  ${!IS_ANDROID && np === 'denied' ?''')
    rep('''   ${np === 'default' ?''', '''   ${!IS_ANDROID && np === 'default' ?''')
    # тренировка: живой пульс в шапке
    rep('''<button class="menu" data-a="menu"><span id="elapsed">''',
        '''<button class="menu" data-a="menu">${IS_ANDROID && ui.hrState === 'on' ? `<span class="hrlive" id="hrlive">♥ ${ui.hr || '—'}</span>` : ''}<span id="elapsed">''')
    # пульс за тренировку → запись истории
    rep('''  const any = recDone(rec) > 0; if (any) state.history.push(rec);''',
        '''  let hrs = s.hr || []; if (IS_ANDROID) { try { const nat = JSON.parse(nativeCall('hrSamples', String(start)) || '[]'); if (nat.length > hrs.length) hrs = nat; } catch (e) {} }
  const hs = hrSummary(hrs); if (hs) { rec.health = hs; rec.healthCheckedAt = now(); }
  const any = recDone(rec) > 0; if (any) state.history.push(rec);''')
    # эффекты: на Android вибрация нативная
    rep('''function fx(kind){ unlockAudio(); const vib = p => settings.hapticsOn && navigator.vibrate && navigator.vibrate(p);''',
        '''function fx(kind){ unlockAudio(); const vib = p => settings.hapticsOn && (IS_ANDROID ? nativeCall('vibrate', JSON.stringify([].concat(p))) : navigator.vibrate && navigator.vibrate(p));''')
    rep('''function requestNotify(){ try {''', '''function requestNotify(){ if (IS_ANDROID) { nativeCall('requestNotifications'); return; } try {''')
    rep('''async function wake(){ if (!settings.keepAwake''', '''async function wake(){ if (IS_ANDROID) return; if (!settings.keepAwake''')
    # действия
    rep('''   case 'clearAsk':''', '''   case 'xmode': ui.xmode = v; break;
   case 'flip': ui.front = !ui.front; break;
   case 'muscle': ui.msel = v; break;
   case 'msel': ui.msel = v; ui.front = onFront(v); break;
   case 'muscleOpen': xopen('muscle', {muscleKey:v}); break;
   case 'exOpen': xopen('exDetail', {exID:v}); break;
   case 'xback': xback(); break;
   case 'catG': ui.catG = v === 'Все' ? null : v; break;
   case 'catE': ui.catE = v === 'Любой снаряд' ? null : v; break;
   case 'exAdd': { const did = el.dataset.day, L = LIBIDX[v]; editPlan(p => { const dd = p.days.find(x => x.id === did); if (dd && !dd.items.some(i => i.exerciseID === v)) dd.items.push({exerciseID:v, sets:L.sets, reps:L.reps, rest:L.rest}); }); ui.toast = {title:'Добавлено', body:'«' + L.name + '» в «' + day(did).title + '»'}; clearTimeout(ui.toastT); ui.toastT = setTimeout(() => { ui.toast = null; render(); }, 2500); break; }
   case 'manualOpen': ui.manual = v; break; case 'manualClose': ui.manual = null; break;
   case 'manualSave': { const g = k => { const x = parseFloat((document.getElementById('mh-' + k).value || '').replace(',', '.')); return x > 0 ? x : null; };
     const h = {avgHeartRate:g('avg'), maxHeartRate:g('max'), activeCalories:g('kcal'), fromWatchWorkout:false, source:'manual'}; const id = ui.manual; ui.manual = null;
     if (h.avgHeartRate == null && h.maxHeartRate == null && h.activeCalories == null) { const r = state.history.find(x => x.id === id); if (r) { delete r.health; save(); if (ui.summary && ui.summary.id === id) ui.summary = r; } } else setHealth(id, h); break; }
   case 'hcPull': { const r = state.history.find(x => x.id === v); if (!r) break; ui.healthErr = null; ui.healthBusy = v; nativeCall('readHealth', v, r.date, r.date + r.duration * 1000); break; }
   case 'hcAsk': nativeCall('requestHealthConnect'); break;
   case 'hrScan': ui.hrDevices = null; nativeCall('hrScan'); break;
   case 'hrPick': nativeCall('hrConnect', v); break;
   case 'hrOff': nativeCall('hrDisconnect'); break;
   case 'sex': settings.profile.sex = v; saveSettings(); break;
   case 'clearAsk':''')
    # ввод: поиск каталога и профиль
    rep('''  if (t.dataset.libq) { ui.libQ = t.value; render(); } });''',
        '''  if (t.dataset.libq) { ui.libQ = t.value; render(); }
  if (t.dataset.catq) { ui.catQ = t.value; render(); }
  if (t.dataset.prof) { settings.profile[t.dataset.prof] = t.value.replace(/[^0-9.,]/g, ''); saveSettings(); } });''')
    # старт: состояние нативной части
    rep('''migrate();\nif (state.active && state.active.startedAt) ui.screen = 'workout';''',
        '''migrate();\nif (state.active && state.active.startedAt) ui.screen = 'workout';
if (IS_ANDROID) { ui.hcOk = nativeCall('healthConnectStatus'); const hs = nativeCall('hrStatus'); if (hs) { const o = JSON.parse(hs); ui.hrState = o.state; ui.hrText = o.text || ''; } }''')
    # сборка: подставить атлас и 1.2
    rep('''    js = (JS.replace("__LIB__",''', '''    js = (JS.replace("__JS12__", web12.JS12.replace("__ATLAS__", json.dumps(atlas, ensure_ascii=False))).replace("__LIB__",''')
    rep('''{APP_CSS}</style>''', '''{APP_CSS}{web12.CSS12}</style>''')
    return src
