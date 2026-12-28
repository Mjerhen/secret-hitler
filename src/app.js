const $app = document.getElementById('app'), $dlg = document.getElementById('dlg');
const esc = s => String(s).replace(/[&<>"']/g, c => ({'&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;'}[c]));
const store = {get(k) { try { return JSON.parse(localStorage.getItem('sh-' + k)); } catch { return null; } }, set(k, v) { try { v === null ? localStorage.removeItem('sh-' + k) : localStorage.setItem('sh-' + k, JSON.stringify(v)); } catch {} }};
const framed = (() => { try { return self !== top; } catch { return true; } })();
const ABC = 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';
const cleanCode = s => s.toUpperCase().replace(/[^A-Z0-9]/g, '').slice(0, 6);

const ART = {
  L: '<svg viewBox="0 0 64 64" aria-hidden="true"><path d="M4 30c10 1 15-2 19-9C26 12 34 6 46 4c-4 5-5 9-4 14 2-5 8-8 13-6l6 5-7 2c0 14-9 24-22 25l-9 12-4-11C11 43 6 38 4 30z"/></svg>',
  F: '<svg viewBox="0 0 64 64" aria-hidden="true"><path d="M32 4C17 4 8 14 8 27c0 8 4 14 10 17v10h7v-6h4v6h6v-6h4v6h7V44c6-3 10-9 10-17C56 14 47 4 32 4zM22 35a7 7 0 1 1 0-14 7 7 0 0 1 0 14zm20 0a7 7 0 1 1 0-14 7 7 0 0 1 0 14zM32 34l4 8h-8z"/></svg>',
  H: '<svg viewBox="0 0 64 64" aria-hidden="true"><path fill-rule="evenodd" d="M6 10c16 6 36 6 52 0 2 26-8 46-26 50C14 56 4 36 6 10zm9 14c2 6 11 7 14 2-4-3-9-4-14-2zm34 0c-5-2-10-1-14 2 3 5 12 4 14-2zM26 38v7h12v-7zm-3 13c6 3 12 3 18 0-6-1-12-1-18 0z"/></svg>'
};
/* Egna porträtt till rollkorten. Alla är lika stora och ligger i sidan, så att laddningen inte avslöjar något. */
const FACE = {
  L: `<svg viewBox="0 0 240 200" aria-hidden="true"><rect width="240" height="200" fill="#8fc3d3"/><circle cx="176" cy="112" r="62" fill="#f6ead2" opacity=".55"/><path fill="#173f50" d="M28 200c2-46 26-62 58-66h24c32 4 56 20 58 66z"/><path fill="#e9bf94" d="M84 112h28v28l-14 14-14-14z"/><path fill="#f3d0a8" d="M66 74c0-40 64-40 64 0 0 32-14 50-32 50s-32-18-32-50z"/><path fill="#7a3b22" d="M54 68c-2-40 86-48 92-6l12 8c-32 4-70 2-104-2z"/><path fill="#231b1d" d="M80 84h10v5H80zm26 0h10v5h-10zM86 106q12 8 24 0v4q-12 7-24 0z"/><path fill="#c43f2c" d="M84 136l14 16 14-16 6 10-20 16-20-16z"/><path fill="#173f50" d="M140 176l30-30 12 10-26 40z"/><g stroke="#231b1d" stroke-width="5" fill="none"><path d="M162 84q14-26 28 0"/></g><path fill="#231b1d" d="M156 84h40v8h-40zm0 56h40v10h-40z"/><path fill="#f0b93a" d="M160 92h32v48h-32z"/><path fill="#fff4d0" d="M176 100q14 20 0 34-14-14 0-34z"/></svg>`,
  F: `<svg viewBox="0 0 240 200" aria-hidden="true"><rect width="240" height="200" fill="#e0664f"/><path fill="#7d1f16" d="M0 200V60l34-22 30 22v140zm176 0V48l34-26 30 26v152z"/><path fill="#f0b93a" d="M14 84h12v18H14zm22 0h12v18H36zm162-8h12v18h-12z"/><path fill="#171214" d="M40 200c4-54 32-70 62-74h36c30 4 58 20 62 74z"/><path fill="#171214" d="M96 76h48v66H96z"/><path fill="#e9bf94" d="M88 74h64c0 38-12 58-32 58s-32-20-32-58z"/><path fill="#171214" d="M50 70q70-20 140 0v10q-70-14-140 0zM80 66l8-46q32-12 64 0l8 46q-40-10-80 0z"/><path fill="#f6ead2" d="M84 82q36-10 72 0l-6 22q-14 6-24-6h-12q-10 12-24 6z"/><path fill="#171214" d="M94 90q10-4 16 4-10 4-16-4zm52 0q-10-4-16 4 10 4 16-4zM108 116q14 4 26-4-8 12-26 4z"/><path fill="#33191b" d="M70 200l26-62 24 30 24-30 26 62z"/></svg>`,
  H: `<svg viewBox="0 0 240 200" aria-hidden="true"><rect width="240" height="200" fill="#5b1d1a"/><circle cx="120" cy="104" r="84" fill="#f0b93a"/><path fill="#171214" d="M20 200c6-40 40-54 74-58h52c34 4 68 18 74 58z"/><path fill="#171214" d="M80 62l6-50q34-10 68 0l6 50z"/><path fill="#171214" d="M48 62q72-12 144 0v12q-72-10-144 0z"/><path fill="#d23f2c" d="M81 50q39-7 78 0l2 12q-41-6-82 0z"/><path fill="#f6ead2" d="M74 78q46-8 92 0c4 46-12 84-46 94-34-10-50-48-46-94z"/><path fill="#171214" d="M85 100c5 15 24 17 30 5-9-7-20-9-30-5zm70 0c-10-4-21-2-30 5 6 12 25 10 30-5zM98 140q22 16 44 0-22 8-44 0z"/></svg>`
};
const PW = {
  peek: '<path d="M4 20s10-13 20-13 20 13 20 13-10 13-20 13S4 20 4 20z"/><circle cx="24" cy="20" r="5"/>',
  inv: '<circle cx="20" cy="18" r="12"/><path d="M29 27l13 13"/>',
  special: '<path d="M8 22h32v18H8zM18 22V6h12v16M16 28h16"/>',
  kill: '<circle cx="24" cy="24" r="14"/><path d="M24 4v12M24 32v12M4 24h12M32 24h12"/>', '': ''
};
const PWNAME = {peek: 'Titta på korten', inv: 'Granska spelare', special: 'Extraval', kill: 'Avrättning'};
const PWSHORT = {peek: 'Titta', inv: 'Granska', special: 'Extraval', kill: 'Avrätta'};
const law = c => c === 'L' ? 'Liberal lag' : 'Fascistisk lag';
const HERO = `<svg viewBox="0 0 400 300" preserveAspectRatio="xMidYMax slice" role="img" aria-label="Fem skuggfigurer runt ett bord, en av dem håller en mask"><rect width="400" height="300" fill="#d23f2c"/><circle cx="200" cy="150" r="118" fill="#f0b93a"/>
<g fill="#5b1d1a"><path d="M20 300c0-62 18-84 50-88-14-8-18-36-12-52h-14v-8h12v-26h40v26h12v8H94c6 18 2 44-12 52 32 4 50 26 50 88z"/><path d="M268 300c0-62 18-84 50-88-14-8-20-26-18-48-4-34 44-34 40 0 2 22-4 40-18 48 32 4 50 26 50 88z"/></g>
<g fill="#33191b"><path d="M82 300c0-58 16-80 48-86-14-8-20-28-14-46h-16c4-8 8-10 14-10 0-24 36-24 36 0 6 0 10 2 14 10h-16c6 18 0 38-14 46 32 6 48 28 48 86z"/><path d="M222 300c0-58 16-80 48-86-12-8-18-22-16-40-12-34 52-38 46-4 4 20-2 36-14 44 32 6 48 28 48 86z"/></g>
<path fill="#171214" d="M132 300c0-70 20-92 54-98-16-10-22-32-18-54h-22v-9h20l4-40h60l4 40h20v9h-22c4 22-2 44-18 54 34 6 54 28 54 98z"/>
<path fill="#d23f2c" d="M167 134h66v7h-66z"/><g transform="translate(236 176) rotate(14)"><path fill="#f6ead2" d="M0 0c16 6 34 6 50 0 2 26-8 46-25 50C8 46-2 26 0 0z"/><path fill="#171214" d="M9 15c3 6 11 7 14 2-4-3-9-4-14-2zm32 0c-5-2-10-1-14 2 3 5 11 4 14-2zM16 36c6 4 12 4 18 0-6-1-12-1-18 0z"/></g>
<path fill="#171214" d="M218 262c10-30 24-34 44-40l8 12c-10 6-16 16-20 34z"/><path fill="#211a1c" d="M0 300v-22c120-22 280-22 400 0v22z"/></svg>`;

/* ---------- Tillstånd ---------- */
let screen = 'home', H = null, C = null, room = null, view = null, lastHeard = 0, me = null, notice = '';
let setup = store.get('setup') || {names: ['', '', '', '', '']};
let sel = null, open = '', drawn = '', peerKeys = {}, seenAt = {}, lastQ = 0, acts = 0, lockScreen = null;

const localSeats = () => !view ? [] : view.seats.map((d, i) => d === me.id ? i : -1).filter(i => i >= 0);

/* ---------- Värden ---------- */
const saveHost = () => store.set('host', H);
const online = d => d === me.id || (seenAt[d] && Date.now() - seenAt[d] < 16000);
function hostPublic() {
  return {names: H.names, seats: H.seats, on: H.seats.map(d => !!d && online(d)), game: H.S ? publicView(H.S) : null, solo: H.solo};
}
function hostPrivate(d) {
  const p = {}; if (H.S) H.seats.forEach((s, i) => { if (s === d) p[i] = privateView(H.S, i); });
  return p;
}
function applyMsg(d, m) {
  if (m.t === 'claim' && !H.seats[m.i] && H.names[m.i] !== undefined) H.seats[m.i] = d;
  else if (m.t === 'free' && H.seats[m.i] === d && !H.S) H.seats[m.i] = null;
  else if (m.t === 'act' && H.S && H.seats[m.i] === d) act(H.S, m.i, m.a);
}
let sending = false, again = false;
async function broadcast() {
  if (!H || H.solo || !room) return;
  if (sending) { again = true; return; }
  sending = true;
  try {
    const h = H, priv = {};
    for (const d of Object.keys(h.pk)) { if (h.S && h.seats.includes(d)) priv[d] = await seal(await keyFor(d), hostPrivate(d)); }
    if (h === H) { h.q = Math.max(h.q + 1, Date.now()); await room.send({q: h.q, hostPub: me.pub, pub: hostPublic(), acks: h.acks, priv}); }
  } catch (e) { console.warn(e); }
  sending = false; if (again) { again = false; broadcast(); }
}
async function keyFor(d) { return peerKeys[d] ||= await pairKey(me, H.pk[d]); }
function hostChanged() { saveHost(); view = {...hostPublic(), priv: hostPrivate(me.id)}; draw(); broadcast(); }
async function hostHears(m) {
  if (!H || typeof m.d !== 'string' || m.d === me.id) return;
  let fresh = !online(m.d); seenAt[m.d] = Date.now();
  if (!H.pk[m.d]) { if (typeof m.pk !== 'string' || Object.keys(H.pk).length > 40) return; H.pk[m.d] = m.pk; fresh = true; saveHost(); }
  if (m.box) {
    let x; try { x = await unseal(await keyFor(m.d), m.box); } catch { return; }
    if (x.n > (H.acks[m.d] || 0)) { H.acks[m.d] = x.n; applyMsg(m.d, x.m); hostChanged(); } else broadcast();
  } else if (fresh) hostChanged(); else if ((m.q || 0) < H.q) broadcast();
}

/* ---------- Övriga mobiler ---------- */
async function clientHears(m) {
  if (!C || !m.pub || !(m.q > lastQ)) return;
  lastQ = m.q; lastHeard = Date.now();
  if (C.hostPub !== m.hostPub) { C.hostPub = m.hostPub; C.key = null; }
  C.key ||= await pairKey(me, m.hostPub);
  let priv = {}; if (m.priv[me.id]) try { priv = await unseal(C.key, m.priv[me.id]); } catch {}
  if (!C || m.q < lastQ) return;
  if (C.out && (m.acks[me.id] || 0) >= C.out.n) C.out = null;
  view = {...m.pub, priv}; draw();
}
async function clientTell() {
  if (!C || !room) return;
  const m = {d: me.id, pk: me.pub, q: lastQ}, out = C.out;
  if (out && C.key) m.box = await seal(C.key, out);
  room?.send(m);
}
function send(m) {
  if (H) { applyMsg(me.id, m); hostChanged(); return; }
  if (C.out) return;
  C.out = {n: Date.now(), m}; clientTell(); draw();
}
let beat = 0;
setInterval(() => {
  beat++;
  if (H && !H.solo && beat % 4 === 0) { view = {...hostPublic(), priv: hostPrivate(me.id)}; draw(); broadcast(); }
  if (C && (C.out || !view || beat % 5 === 0)) clientTell();
  if (C) draw();
}, 1100);

/* ---------- Starta, gå med, lämna ---------- */
async function connect(code, isHost) {
  room?.close(); room = null;
  const r = await openRoom(code, isHost, isHost ? hostHears : clientHears, () => { if (room === r) { isHost ? broadcast() : clientTell(); draw(); } });
  if ((isHost ? H?.code : C?.code) !== code) { r.close(); return; }
  room = r; draw();
}
function host(names, solo) {
  const code = Array.from({length: 6}, () => ABC[rnd(ABC.length)]).join('');
  H = {code, solo, names, seats: names.map(() => solo ? me.id : null), S: solo ? newGame(names) : null, acks: {}, pk: {}, q: 0};
  peerKeys = {}; seenAt = {}; screen = 'game'; if (!solo) { setHash(code); connect(code, true); } hostChanged(); scrollTo(0, 0);
}
function resumeHost(h) { H = h; peerKeys = {}; screen = 'game'; view = {...hostPublic(), priv: hostPrivate(me.id)}; if (!H.solo) { setHash(H.code); connect(H.code, true); } draw(); }
function join(code) {
  C = {code, out: null, key: null, hostPub: ''}; H = null; view = null; lastQ = 0; lastHeard = 0; screen = 'game';
  store.set('join', code); setHash(code); connect(code, false); draw();
}
function setHash(c) { if (!framed) try { history.replaceState(null, '', c ? '#' + c : location.pathname + location.search); } catch {} }
function leave() {
  room?.close(); room = null; if (H) store.set('host', null); store.set('join', null);
  H = C = view = null; screen = 'home'; setHash(''); draw();
}
async function stayAwake() { try { if (screen === 'game' && document.visibilityState === 'visible' && (!lockScreen || lockScreen.released)) lockScreen = await navigator.wakeLock?.request('screen'); } catch {} }
document.addEventListener('visibilitychange', () => { if (document.visibilityState === 'visible') { room?.wake(); clientTell(); broadcast(); stayAwake(); } else { open = ''; drawn = ''; if ($dlg.open) $dlg.close(); draw(); } });
addEventListener('online', () => room?.wake());

/* ---------- Skärmar ---------- */
const btn = (a, label, cls = '', x = '', dis = false) => `<button type="button" data-a="${a}" data-x="${esc(x)}" class="${cls}" ${dis ? 'disabled' : ''}>${label}</button>`;
const N = i => esc(view.names[i]);

function homeView() {
  return `<div class="hero">${HERO}</div><div class="stack"><h1>Secret Hitler</h1>
  <p>Bluffspelet för 5–10 spelare runt samma bord. Appen delar ut hemliga roller, räknar röster och sköter lagkorten.</p>
  ${btn('setup', 'Skapa ett spel', 'go')}
  ${framed ? '' : `<form id="joinf" class="stack"><label for="code">Har någon redan skapat spelet? Skriv in koden.</label><input id="code" class="codein" maxlength="7" autocomplete="off" autocapitalize="characters" spellcheck="false">${btn('join', 'Gå med', 'wide')}</form>`}
  <p id="note" role="status">${esc(notice)}</p>${rules()}
  <p class="small dim">Inofficiell, ideell version. Secret Hitler är skapat av Max Temkin, Mike Boxleiter och Tommy Maranges, illustrerat av Mackenzie Schubert och licensierat under <a href="https://creativecommons.org/licenses/by-nc-sa/4.0/deed.sv">CC BY-NC-SA 4.0</a>. Den här versionen har samma licens. Text, bild och gränssnitt är omgjorda.</p></div>`;
}
function setupView() {
  const k = setup.names.length;
  return `<div class="top"><b>Vilka är med?</b>${btn('home', 'Tillbaka', 'plain')}</div><div class="stack">
  <p>Skriv namnen i den ordning ni sitter, medurs runt bordet. Presidentposten vandrar i samma ordning.</p>
  <ol class="names">${setup.names.map((n, i) => `<li><span class="num">${i + 1}</span><input id="n${i}" data-n="${i}" aria-label="Spelare ${i + 1}" maxlength="14" autocomplete="off" placeholder="Namn" value="${esc(n)}">
  <button type="button" data-a="up" data-x="${i}" aria-label="Flytta upp" ${i ? '' : 'disabled'}>↑</button><button type="button" data-a="down" data-x="${i}" aria-label="Flytta ner" ${i < k - 1 ? '' : 'disabled'}>↓</button><button type="button" data-a="del" data-x="${i}" aria-label="Ta bort" ${k > 5 ? '' : 'disabled'}>×</button></li>`).join('')}</ol>
  ${btn('add', 'Lägg till spelare', 'wide', '', k >= 10)}
  <p id="note" role="status">${esc(notice)}</p>
  ${framed ? `<p class="small dim">Här kan ni spela med en gemensam mobil. För att spela på var sin mobil behöver sidan ligga på en egen webbadress.</p>` : btn('multi', 'Spela på var sin mobil', 'go')}
  ${btn('solo', 'Skicka runt en mobil', framed ? 'go' : 'wide')}</div>`;
}
function lobbyView() {
  const mine = localSeats(), free = view.seats.filter(d => !d).length, url = location.href.split('#')[0] + '#' + H?.code;
  return `<div class="stack">${H ? `<h2>Bjud in de andra</h2><p>Låt dem skanna rutan med kameran, eller öppna sidan och skriva koden.</p><div class="qr">${qrSvg(url)}</div><p class="code" style="text-align:center">${H.code}</p>${LOCAL ? `<p class="link" style="text-align:center">Adress: <b>${esc(location.host)}</b><br>Mobilerna måste vara på samma wifi som datorn.</p>` : ''}${btn('copy', 'Kopiera länken', 'wide', url)}` : ''}
  <h2>${mine.length ? 'Runt bordet' : 'Vem är du?'}</h2><p class="dim">${mine.length ? 'Delar ni mobil? Tryck även på den andras namn. Tryck på ditt eget namn för att ångra.' : 'Tryck på ditt namn.'}</p>
  <div class="free">${view.names.map((n, i) => { const d = view.seats[i], m = mine.includes(i); return btn(m ? 'free' : 'claim', `<span>${i + 1}. ${esc(n)}</span><span>${m ? 'Du' : d ? (view.on[i] ? 'Med' : 'Frånkopplad') : 'Ledig'}</span>`, m ? 'mine' : '', i, !!d && !m || !!C?.out); }).join('')}</div>
  ${H ? btn('start', free ? `Väntar på ${free} till` : 'Dela ut rollerna', 'go', '', free > 0) + lossa() : `<p>${free ? `${free} ${free === 1 ? 'plats' : 'platser'} kvar.` : 'Alla är med. Den som skapade spelet startar.'}</p>`}</div>`;
}
const lossa = () => { const o = H.seats.map((d, i) => d && d !== me.id ? i : -1).filter(i => i >= 0); return o.length ? `<details><summary>Byta mobil för någon</summary><p class="small dim">Lossa platsen, så kan spelaren gå med igen från en annan mobil.</p><div class="pick">${o.map(i => btn('kick', 'Lossa ' + N(i), '', i)).join('')}</div></details>` : ''; };

/* Vad behöver spelare i göra just nu? */
function need(g, i) {
  if (!g.alive[i]) return '';
  if (g.phase === 'roles') return g.seen[i] ? '' : 'role';
  if (g.phase === 'vote') return g.voted[i] ? '' : 'vote';
  if (g.phase === 'ccards') return i === g.chan ? 'ccards' : '';
  if (g.phase === 'over') return '';
  return i === g.pres ? g.phase : '';
}
const BACK = `<div class="back" aria-hidden="true"><svg viewBox="0 0 64 64"><path fill-rule="evenodd" d="M6 14c16 6 36 6 52 0 2 24-8 42-26 46C14 56 4 38 6 14zm9 14c2 6 11 7 14 2-4-3-9-4-14-2zm34 0c-5-2-10-1-14 2 3 5 12 4 14-2zM22 46c6 5 14 5 20 0-6 2-14 2-20 0z"/></svg></div>`;
const SECRET = ['role', 'vote', 'pcards', 'ccards', 'peek', 'invview'];
const COVER = {role: ['Din hemliga roll', 'Se till att ingen annan ser skärmen.', 'Visa min roll'], vote: ['Dags att rösta', '', 'Rösta'], pcards: ['Du är president', 'Du får tre lagkort. Kasta ett, så går de andra två till kanslern.', 'Visa korten'],
  ccards: ['Du är kansler', 'Du får två lagkort. Ett av dem blir lag.', 'Visa korten'], peek: ['Titta på korten', 'Du får se de tre översta lagkorten i högen.', 'Visa korten'], invview: ['Granskningen är klar', 'Bara du får se svaret. Berätta sanningen eller ljug.', 'Visa svaret']};
const PICK = {nominate: ['Välj din kansler', 'Prata gärna med bordet först.', 'Föreslå'], inv: ['Granska en spelare', 'Du får se om spelaren är liberal eller fascist.', 'Granska'], special: ['Utlys extraval', 'Välj vem som blir nästa president.', 'Utse'], kill: ['Avrätta en spelare', 'Spelaren åker ut. Var det Hitler vinner liberalerna.', 'Avrätta']};
function roleCard(p) {
  const t = {L: ['Liberal', 'Du vet inte vilka fascisterna är. Hitta dem.'], F: ['Fascist', 'Skydda Hitler och få igenom fascistiska lagar.'], H: ['Hitler', p.mates.length ? 'Verka liberal och bli vald till kansler.' : 'Fascisterna vet vem du är, men du vet inte vilka de är.']}[p.role];
  return `<div class="role ${p.role}">${FACE[p.role]}<h2>${t[0]}</h2><p>${t[1]}</p>${p.mates.map(([j, r]) => `<p><b>${N(j)}</b> är ${r === 'H' ? 'Hitler' : 'fascist'}.</p>`).join('')}</div>`;
}
const lawBtn = (c, i) => `<button type="button" data-a="sel" data-x="${i}" aria-pressed="${sel === i}" class="law ${c} ${sel === i ? 'on' : ''}">${ART[c]}<span>${law(c)}</span></button>`;
const lawCard = c => `<div class="law ${c}">${ART[c]}<span>${law(c)}</span></div>`;
function taskView(g, mine) {
  const i = mine.find(j => need(g, j)), many = mine.length > 1;
  if (C?.out) return `<section class="task wait"><p>Skickar …</p></section>`;
  if (i === undefined) return `<section class="task wait" role="status"><h3>${waiting(g)}</h3></section>`;
  const k = need(g, i), p = view.priv[i], key = g.step + ':' + i, wrap = h => `<section class="task stack">${h}</section>`;
  if (SECRET.includes(k) && open !== key && (many || k !== 'vote')) {
    const c = COVER[k]; return wrap(`${k === 'vote' ? '' : BACK}<h2>${many ? `Ge mobilen till ${N(i)}` : c[0]}</h2><p>${many ? `${c[0]}. ` : ''}${c[1]}</p>${btn('open', many ? `Jag är ${N(i)}` : c[2], 'go', key)}`);
  }
  if (!p) return wrap('<p>Hämtar dina kort …</p>');
  const ok = (label, a) => btn('do', label, 'go', JSON.stringify({i, a}), sel === null);
  if (k === 'role') return wrap(roleCard(p) + btn('do', 'Jag har sett min roll', 'go', JSON.stringify({i, a: {k: 'seen'}})));
  if (PICK[k]) { const c = PICK[k]; return wrap(`<h2>${many ? N(i) + ': ' : ''}${c[0]}</h2><p>${c[1]}</p><div class="pick">${g.can.map(j => `<button type="button" data-a="sel" data-x="${j}" aria-pressed="${sel === j}" class="${sel === j ? 'on' : ''}">${N(j)}</button>`).join('')}</div>${ok(sel === null ? 'Välj ett namn' : `${c[2]} ${N(sel)}`, {k: 'pick', x: sel})}`); }
  if (k === 'vote') return wrap(`<h2>${N(g.pres)} som president och ${N(g.chan)} som kansler?</h2>${g.fas >= 3 ? `<p>Är ${N(g.chan)} Hitler vinner fascisterna direkt.</p>` : ''}<div class="vote">${[['Ja', 1], ['Nej', 0]].map(([t, v]) => `<button type="button" data-a="sel" data-x="${v}" aria-pressed="${sel === v}" class="${sel === v ? 'on' : ''}"><small>Valsedel</small>${t}</button>`).join('')}</div>${ok('Lägg rösten', {k: 'vote', x: sel === 1})}`);
  if (k === 'pcards') return wrap(`<h2>Välj kortet du kastar</h2><p>De andra två går till ${N(g.chan)}.</p><div class="hand">${(p.hand || []).map(lawBtn).join('')}</div>${ok('Kasta kortet', {k: 'card', x: sel})}`);
  if (k === 'ccards') return wrap(`<h2>Välj kortet som blir lag</h2><div class="hand">${(p.hand || []).map(lawBtn).join('')}</div>${ok('Anta lagen', {k: 'card', x: sel})}${g.fas === 5 ? (g.vetoRefused ? `<p>${N(g.pres)} sa nej till veto. Du måste anta en lag.</p>` : btn('do', 'Föreslå veto', 'wide', JSON.stringify({i, a: {k: 'veto'}}))) : ''}`);
  if (k === 'veto') return wrap(`<h2>${N(g.chan)} vill lägga in veto</h2><p>Säger du ja kastas båda korten och räknaren för fallna regeringar går upp ett steg.</p><div class="pick">${btn('do', 'Ja, veto', '', JSON.stringify({i, a: {k: 'answer', x: true}}))}${btn('do', 'Nej, anta en lag', '', JSON.stringify({i, a: {k: 'answer', x: false}}))}</div>`);
  const r = p.result, done = btn('do', 'Klar', 'go', JSON.stringify({i, a: {k: 'done'}}));
  if (!r) return wrap('<p>Hämtar dina kort …</p>');
  if (k === 'peek') return wrap(`<h2>De tre översta korten</h2><p>Kortet till vänster ligger överst.</p><div class="hand">${r.cards.map(lawCard).join('')}</div>${done}`);
  return wrap(`<div class="role ${r.party}">${ART[r.party]}<h2>${N(r.who)} är ${r.party === 'L' ? 'liberal' : 'fascist'}</h2>${r.party === 'F' ? '<p>Det kan också vara Hitler.</p>' : ''}</div>${done}`);
}
function waiting(g) {
  const list = a => { const n = a.map(N); return n.length > 3 ? `${n.length} spelare` : n.length > 1 ? n.slice(0, -1).join(', ') + ' och ' + n.at(-1) : n[0]; };
  const P = N(g.pres), K = g.chan === null ? '' : N(g.chan);
  return {roles: `Väntar på att ${list(range(g.names.length).filter(i => !g.seen[i]))} ska se sin roll`, nominate: `${P} är president och väljer kansler`, vote: `Väntar på röst från ${list(range(g.names.length).filter(i => g.alive[i] && !g.voted[i]))}`,
    pcards: `${P} kastar ett av tre lagkort`, ccards: `${K} väljer vilken lag som antas`, veto: `${K} vill lägga in veto. ${P} bestämmer`, peek: `${P} tittar på de tre översta korten`, inv: `${P} väljer någon att granska`, invview: `${P} läser svaret på granskningen`, special: `${P} utser nästa president`, kill: `${P} väljer någon att avrätta`}[g.phase];
}
function tableView(g, mine) {
  const n = g.names.length;
  return `<div class="table ${n > 8 ? 'many' : ''}"><div class="top-t">${g.phase === 'vote' ? 'Omröstning' : `Lagkort i högen: ${g.deck}<br>Kastade: ${g.disc}`}</div>${g.names.map((x, i) => {
    const a = 2 * Math.PI * i / n - Math.PI / 2, dead = !g.alive[i], lim = !dead && g.phase === 'nominate' && i !== g.pres && !g.can.includes(i);
    const tag = dead ? 'Avrättad' : i === g.pres ? 'President' : i === g.chan ? 'Kansler' : lim ? 'Satt nyss' : !view.on[i] ? 'Frånkopplad' : g.phase === 'vote' && g.voted[i] ? 'Har röstat' : g.notHitler.includes(i) ? 'Ej Hitler' : '';
    return `<div class="seat ${dead ? 'dead' : i === g.pres ? 'pres' : i === g.chan ? 'chan' : ''} ${mine.length === 1 && mine[0] === i ? 'me' : ''}" style="left:${50 + 37 * Math.cos(a)}%;top:${50 + 42 * Math.sin(a)}%"><span class="pill"><b>${esc(x)}</b>${tag ? `<small>${tag}</small>` : ''}</span></div>`; }).join('')}</div>`;
}
function boardView(g) {
  const pw = POWERS(g.names.length);
  const slots = (side, k, n) => range(n).map(i => `<div class="slot ${i < k ? 'full' : ''}">${i < k ? ART[side] : side === 'F' ? (i === 5 ? 'Vinst' : pw[i] ? `<span><svg class="pw" viewBox="0 0 48 48" aria-hidden="true">${PW[pw[i]]}</svg>${PWSHORT[pw[i]]}</span>` : '') : i === 4 ? 'Vinst' : ''}</div>`).join('');
  const next = g.fas < 5 && pw[g.fas];
  return `<div class="board"><div class="track L"><header><h3>Liberala lagar</h3><span>${g.lib} av 5</span></header><div class="slots" style="--n:5">${slots('L', g.lib, 5)}</div></div>
  <div class="track F"><header><h3>Fascistiska lagar</h3><span>${g.fas} av 6</span></header><div class="slots" style="--n:6">${slots('F', g.fas, 6)}</div>${next ? `<p class="small" style="margin-bottom:0">Nästa fascistiska lag ger: ${PWNAME[next].toLowerCase()}</p>` : ''}</div>
  <div class="meta"><span>Fallna regeringar i rad <span class="dots" role="img" aria-label="${g.tracker} av 3">${[1, 2, 3].map(i => `<i class="${i <= g.tracker ? 'on' : ''}"></i>`).join('')}</span></span></div>
  ${g.fas >= 3 && g.phase !== 'over' ? `<div class="meta"><span>Väljs Hitler till kansler nu vinner fascisterna.${g.fas === 5 ? ' Vetorätten gäller.' : ''}</span></div>` : ''}</div>`;
}
function voteView(g) {
  const v = g.lastVote; if (!v) return '';
  return `<div class="dead-n"><h3>${v.passed ? 'Regeringen valdes' : 'Regeringen föll'}: ${v.yes} ja, ${v.no} nej</h3><p class="small dim">${N(v.p)} som president, ${N(v.c)} som kansler</p><div class="who">${v.votes.map((x, i) => x === null ? '' : `<div><span>${N(i)}</span><b class="${x ? 'ja' : 'nej'}">${x ? 'Ja' : 'Nej'}</b></div>`).join('')}</div></div>`;
}
/* Det som hänt sedan den senaste omröstningen. */
function newsView(g) {
  const at = g.log.findLastIndex(t => / ja, \d+ nej\./.test(t)), news = g.log.slice(at + 1);
  return news.length ? `<div class="dead-n" role="status">${news.map(t => `<p>${esc(t)}</p>`).join('')}</div>` : '';
}
function gameView() {
  const g = view.game, mine = localSeats(), stale = C && Date.now() - lastHeard > 14000;
  let h = `<div class="top"><b>Secret Hitler</b><span>${mine.length && g.phase !== 'over' && g.phase !== 'roles' ? btn('role', 'Min roll') : ''} ${btn('menu', 'Meny')}</span></div>`;
  if (room && !room.up) h += `<p class="bad" role="status">Ingen kontakt med nätet. Försöker igen …</p>`;
  else if (stale) h += `<p class="bad" role="status">Får inget svar från den som skapade spelet. Be personen öppna sidan igen.</p>`;
  if (g.phase === 'over') {
    h += `<div class="end ${g.winner}"><h1>${g.winner === 'L' ? 'Liberalerna' : 'Fascisterna'} vann</h1><p>${esc(g.why)}</p></div><div class="who" style="font-size:18px">${g.names.map((n, i) => `<div><span>${esc(n)}</span><b class="${g.roles[i] === 'L' ? 'ja' : 'nej'}">${{L: 'Liberal', F: 'Fascist', H: 'Hitler'}[g.roles[i]]}</b></div>`).join('')}</div>${H ? btn('again', 'Spela igen', 'go') : '<p class="dim">Den som skapade spelet kan starta ett nytt parti.</p>'}<div style="height:18px"></div>`;
  } else {
    if (!mine.length) { const free = view.seats.map((d, i) => d ? -1 : i).filter(i => i >= 0); h += free.length ? `<section class="task stack"><h2>Vem är du?</h2><div class="pick">${free.map(i => btn('claim', N(i), '', i)).join('')}</div></section>` : H ? '' : `<p class="dead-n">Du tittar på. Alla platser är tagna.</p>`; }
    if (mine.length === 1 && !g.alive[mine[0]]) h += `<p class="dead-n">Du är avrättad. Du får titta på, men inte prata om spelet eller avslöja din roll.</p>`;
    h += taskView(g, mine);
  }
  h += newsView(g) + voteView(g) + boardView(g) + tableView(g, mine);
  h += `<details id="d-log"><summary>Vad har hänt?</summary><ol class="small">${g.log.map(t => `<li>${esc(t)}</li>`).join('')}</ol></details>${rules()}`;
  return h;
}
function rules() {
  return `<details id="d-rules"><summary>Så spelar ni</summary><div class="small stack"><p><b>Liberalerna vinner</b> med fem liberala lagar eller om Hitler avrättas. <b>Fascisterna vinner</b> med sex fascistiska lagar, eller om Hitler väljs till kansler när minst tre fascistiska lagar är antagna.</p>
  <p><b>Val.</b> Presidenten föreslår en kansler och alla röstar. Det krävs fler ja än nej. Den senast valda presidenten och kanslern kan inte bli kansler direkt igen. När högst fem spelare lever gäller spärren bara kanslern.</p>
  <p><b>Lagar.</b> Presidenten kastar ett av tre kort och kanslern antar ett av de två andra. Prata inte om korten förrän lagen är antagen. Sedan får båda ljuga om vad de fick.</p>
  <p><b>Fallna regeringar.</b> Efter tre i rad antas det översta kortet i högen, utan specialkraft.</p>
  <p><b>Specialkrafter.</b> Vissa fascistiska lagar ger presidenten en kraft: titta på korten, granska en spelare, utlysa extraval eller avrätta någon.</p>
  <p><b>Veto.</b> Efter fem fascistiska lagar kan kanslern föreslå veto. Går presidenten med på det kastas båda korten.</p>
  <p>Högen har 6 liberala och 11 fascistiska lagar.</p></div></details>`;
}
function qrSvg(t) { const q = qrcode(0, 'M'); q.addData(t); q.make(); return q.createSvgTag({cellSize: 4, margin: 0, scalable: true}); }

function draw() {
  let h;
  if (screen === 'home') h = homeView();
  else if (screen === 'setup') h = setupView();
  else if (!view) h = `<div class="top"><b>${esc(C?.code || '')}</b>${btn('leave', 'Avbryt', 'plain')}</div><section class="task wait"><h2>Letar efter spelet</h2><p>${room?.up ? 'Den som skapade spelet behöver ha sidan öppen. Kontrollera annars koden.' : 'Ansluter till nätet …'}</p></section>`;
  else if (!view.game) h = `<div class="top"><b>Secret Hitler</b>${btn('menu', 'Meny')}</div>${room && !room.up ? '<p class="bad" role="status">Ansluter till nätet …</p>' : C && Date.now() - lastHeard > 14000 ? '<p class="bad" role="status">Får inget svar från den som skapade spelet.</p>' : ''}${lobbyView()}`;
  else {
    const g = view.game, tag = g.step + ':' + localSeats().find(j => need(g, j));
    if (tag !== acts) { acts = tag; sel = null; if ($dlg.open && $dlg.dataset.k === 'role') $dlg.close(); scrollTo(0, 0); }
    h = gameView();
  }
  if (h === drawn) return;
  const openD = [...$app.querySelectorAll('details[open]')].map(d => d.id), f = document.activeElement, fk = f?.dataset?.a && $app.contains(f) ? [f.dataset.a, f.dataset.x] : null;
  drawn = h; $app.innerHTML = h;
  openD.forEach(id => id && document.getElementById(id)?.setAttribute('open', ''));
  if (fk) [...$app.querySelectorAll('button')].find(b => b.dataset.a === fk[0] && b.dataset.x === fk[1])?.focus({preventScroll: true});
}
function dialog(kind, html) { $dlg.dataset.k = kind; $dlg.innerHTML = html; if (!$dlg.open) $dlg.showModal(); }
function readNames() {
  const names = setup.names.map(n => n.trim()).filter(Boolean);
  if (names.length < 5) notice = `Skriv in minst fem namn. Nu är det ${names.length}.`;
  else if (new Set(names.map(n => n.toLowerCase())).size < names.length) notice = 'Två spelare har samma namn. Ändra det ena.';
  else { notice = ''; return names; }
  draw(); document.getElementById('note')?.scrollIntoView({block: 'center'}); return null;
}
const saveSetup = () => { store.set('setup', setup); draw(); };
const DO = {
  setup() { notice = ''; screen = 'setup'; draw(); scrollTo(0, 0); }, home() { notice = ''; screen = 'home'; draw(); },
  join() { const c = cleanCode(document.getElementById('code').value); if (c.length < 6) { document.getElementById('note').textContent = 'Koden har sex tecken.'; return; } notice = ''; join(c); },
  add() { setup.names.push(''); saveSetup(); document.getElementById('n' + (setup.names.length - 1)).focus(); },
  del(x) { setup.names.splice(x, 1); saveSetup(); },
  up(x) { const a = setup.names; [a[x - 1], a[x]] = [a[x], a[x - 1]]; saveSetup(); }, down(x) { DO.up(+x + 1); },
  multi() { const n = readNames(); if (n) host(n, false); }, solo() { const n = readNames(); if (n) host(n, true); },
  claim(x) { send({t: 'claim', i: +x}); }, free(x) { send({t: 'free', i: +x}); },
  start() { if (H && !H.S && H.seats.every(Boolean)) { H.S = newGame(H.names); hostChanged(); scrollTo(0, 0); } },
  again() { if (H?.S?.phase !== 'over') return; const step = H.S.step; H.S = newGame(H.names); H.S.step = step + 1; hostChanged(); scrollTo(0, 0); },
  kick(x) { H.seats[x] = null; if ($dlg.open) $dlg.close(); hostChanged(); },
  copy(x, b) { const show = () => { b.outerHTML = `<p class="link">${esc(x)}</p>`; }; navigator.clipboard ? navigator.clipboard.writeText(x).then(() => { b.textContent = 'Länken är kopierad'; }, show) : show(); },
  open(x) { open = x; draw(); }, sel(x) { sel = +x; draw(); },
  do(x) { const {i, a} = JSON.parse(x), g = view.game; open = ''; sel = null; send({t: 'act', i, a: {...a, s: g.step}}); },
  role() {
    const mine = localSeats();
    if (mine.length === 1) DO.show(mine[0]);
    else dialog('role', `<div class="stack"><h2>Vems roll?</h2><div class="pick">${mine.map(i => btn('show', N(i), '', i)).join('')}</div>${btn('close', 'Stäng', 'wide')}</div>`);
  },
  show(x) { dialog('role', `<div class="stack"><h2>${N(x)}</h2><p>Se till att ingen annan ser skärmen.</p>${btn('reveal', 'Visa min roll', 'go', x)}${btn('close', 'Stäng', 'wide')}</div>`); },
  reveal(x) { const p = view.priv[x]; if (p) dialog('role', `<div class="stack">${roleCard(p)}${btn('close', 'Dölj', 'go')}</div>`); },
  menu() {
    dialog('menu', `<div class="stack"><h2>Meny</h2>${!H?.solo ? `<p>Spelkod: <b>${esc(H?.code || C.code)}</b></p>` : ''}${H && !H.solo && H.S ? lossa() : ''}${H ? '<p class="small dim">Partiet sparas på den här mobilen. Ha sidan öppen så länge ni spelar.</p>' : ''}${btn('ask', H ? 'Avsluta spelet' : 'Lämna spelet', 'wide')}${btn('close', 'Fortsätt spela', 'go')}</div>`);
  },
  ask() { dialog('menu', `<div class="stack"><h2>${H ? 'Avsluta för alla?' : 'Lämna spelet?'}</h2><p>${H ? 'Partiet går inte att få tillbaka.' : 'Du kan gå med igen med samma kod och från samma mobil.'}</p>${btn('leave', H ? 'Avsluta spelet' : 'Lämna spelet', 'wide')}${btn('close', 'Fortsätt spela', 'go')}</div>`); },
  close() { $dlg.close(); $dlg.innerHTML = ''; }, leave() { if ($dlg.open) $dlg.close(); $dlg.innerHTML = ''; leave(); }
};
document.addEventListener('click', e => { const b = e.target.closest('button[data-a]'); if (!b || b.disabled) return; stayAwake(); DO[b.dataset.a]?.(b.dataset.x, b); });
document.addEventListener('input', e => { if (e.target.dataset.n !== undefined) { setup.names[e.target.dataset.n] = e.target.value; store.set('setup', setup); drawn = ''; notice = ''; document.getElementById('note').textContent = ''; } });
document.addEventListener('keydown', e => { if (e.key !== 'Enter' || e.target.dataset?.n === undefined) return; const i = +e.target.dataset.n + 1; if (i < setup.names.length) document.getElementById('n' + i).focus(); else e.target.blur(); });
document.addEventListener('submit', e => { e.preventDefault(); DO.join(); });
addEventListener('hashchange', () => { const c = cleanCode(location.hash); if (!framed && c.length === 6 && c !== (H?.code || C?.code)) { if (H && !H.solo && H.S) setHash(H.code); else join(c); } });

(async () => {
  me = store.get('me'); if (!me) { me = await newIdentity(); store.set('me', me); }
  const c = framed ? '' : cleanCode(location.hash), h = store.get('host');
  if (h && (c.length !== 6 || c === h.code)) resumeHost(h);
  else if (c.length === 6) join(c);
  else if (!framed && store.get('join')) join(store.get('join'));
  else draw();
})();
