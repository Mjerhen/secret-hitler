/* Kopplar ihop mobilerna via öppna MQTT-servrar. Allt krypteras med en nyckel ur spelkoden,
   och varje spelares hemligheter dessutom med en nyckel som bara den mobilen och värden har. */
const BROKERS = self.SH_BROKERS || ['wss://broker.emqx.io:8084/mqtt', 'wss://broker.hivemq.com:8884/mqtt', 'wss://test.mosquitto.org:8081/mqtt'];
/* LOCAL: sidan kommer från startfilen på en dator hemma. Då går allt genom den datorn, över http.
   Webbläsarens kryptering finns inte där, så varje mobil hämtar i stället sina kort ur en egen hemlig låda. */
const LOCAL = !!self.SH_LOCAL;
const hex = n => [...crypto.getRandomValues(new Uint8Array(n))].map(x => x.toString(16).padStart(2, '0')).join('');
const enc = new TextEncoder(), dec = new TextDecoder();
const b64 = u => { let s = ''; for (const c of u) s += String.fromCharCode(c); return btoa(s); };
const unb64 = s => Uint8Array.from(atob(s), c => c.charCodeAt(0));
async function seal(key, obj) {
  if (LOCAL) return obj;
  const iv = crypto.getRandomValues(new Uint8Array(12));
  const ct = new Uint8Array(await crypto.subtle.encrypt({name: 'AES-GCM', iv}, key, enc.encode(JSON.stringify(obj))));
  const out = new Uint8Array(12 + ct.length); out.set(iv); out.set(ct, 12);
  return b64(out);
}
async function unseal(key, text) {
  if (LOCAL) return text;
  const u = unb64(text);
  return JSON.parse(dec.decode(await crypto.subtle.decrypt({name: 'AES-GCM', iv: u.slice(0, 12)}, key, u.slice(12))));
}
async function roomKeys(code) {
  const base = await crypto.subtle.importKey('raw', enc.encode(code), 'PBKDF2', false, ['deriveBits']);
  const bits = new Uint8Array(await crypto.subtle.deriveBits({name: 'PBKDF2', hash: 'SHA-256', salt: enc.encode('hemliga-rummet-1'), iterations: 150000}, base, 384));
  return {key: await crypto.subtle.importKey('raw', bits.slice(0, 32), 'AES-GCM', false, ['encrypt', 'decrypt']),
    topic: 'shbord/' + [...bits.slice(32)].map(x => x.toString(16).padStart(2, '0')).join('')};
}
const EC = {name: 'ECDH', namedCurve: 'P-256'};
async function newIdentity() {
  if (LOCAL) return {id: hex(9), priv: hex(18), pub: hex(18)};
  const p = await crypto.subtle.generateKey(EC, true, ['deriveKey']);
  return {id: b64(crypto.getRandomValues(new Uint8Array(9))), priv: await crypto.subtle.exportKey('jwk', p.privateKey),
    pub: b64(new Uint8Array(await crypto.subtle.exportKey('raw', p.publicKey)))};
}
async function pairKey(me, theirs) {
  if (LOCAL) return true;
  const priv = await crypto.subtle.importKey('jwk', me.priv, EC, false, ['deriveKey']);
  const pub = await crypto.subtle.importKey('raw', unb64(theirs), EC, false, []);
  return crypto.subtle.deriveKey({name: 'ECDH', public: pub}, priv, {name: 'AES-GCM', length: 256}, false, ['encrypt', 'decrypt']);
}
/* Minimal MQTT 3.1.1-klient. */
function mqtt(url, topic, onText, onState) {
  let ws, buf = new Uint8Array(0), ping, retry, wait = 1000, up = false, closed = false;
  const str = s => { const b = enc.encode(s); return [b.length >> 8, b.length & 255, ...b]; };
  const packet = (head, body) => { let n = body.length; const len = []; do { let d = n % 128; n = Math.floor(n / 128); if (n) d |= 128; len.push(d); } while (n); return new Uint8Array([head, ...len, ...body]); };
  const setUp = v => { if (up !== v) { up = v; onState(); } };
  function handle(type, body) {
    if (type === 2 && body[1] === 0) ws.send(packet(0x82, [0, 1, ...str(topic), 0]));
    if (type === 9) { wait = 1000; setUp(true); }
    if (type === 3) { const n = body[0] << 8 | body[1]; onText(dec.decode(body.slice(2 + n))); }
  }
  function open() {
    clearTimeout(retry); clearInterval(ping); buf = new Uint8Array(0);
    try { ws = new WebSocket(url, 'mqtt'); } catch { return; }
    const mine = ws; ws.binaryType = 'arraybuffer';
    ws.onopen = () => {
      ws.send(packet(0x10, [...str('MQTT'), 4, 2, 0, 40, ...str('sh' + Math.random().toString(36).slice(2, 14))]));
      ping = setInterval(() => mine.readyState === 1 && mine.send(new Uint8Array([0xC0, 0])), 20000);
    };
    ws.onmessage = e => {
      const add = new Uint8Array(e.data), all = new Uint8Array(buf.length + add.length); all.set(buf); all.set(add, buf.length); buf = all;
      for (;;) {
        let n = 0, p = 1, m = 1, b;
        do { if (p >= buf.length) return; b = buf[p++]; n += (b & 127) * m; m *= 128; } while (b & 128);
        if (buf.length < p + n) return;
        const type = buf[0] >> 4, body = buf.slice(p, p + n); buf = buf.slice(p + n); handle(type, body);
      }
    };
    ws.onclose = () => { if (mine !== ws) return; setUp(false); clearInterval(ping); if (!closed) { retry = setTimeout(open, wait); wait = Math.min(wait * 1.7, 15000); } };
  }
  open();
  return {get up() { return up; }, send: (t, s) => up && ws.readyState === 1 && ws.send(packet(0x30, [...str(t), ...enc.encode(s)])),
    wake: () => { if (!up || ws.readyState !== 1) { wait = 1000; const old = ws; ws = null; old?.close(); open(); } }, close: () => { closed = true; clearTimeout(retry); clearInterval(ping); ws?.close(); }};
}
function openLocalRoom(code, isHost, onMsg, onState) {
  let up = false, closed = false, after = 0, ctl;
  const topic = isHost ? `in-${code}&k=${me.priv}` : `m-${code}-${me.pub}`;
  const setUp = v => { if (up !== v) { up = v; onState(); } };
  (async () => {
    while (!closed) {
      ctl = new AbortController(); const stop = setTimeout(() => ctl.abort(), 22000);
      try {
        const lines = (await (await fetch(`/p?t=${topic}&a=${after}`, {signal: ctl.signal, cache: 'no-store'})).text()).split('\n');
        if (closed) return;
        after = +lines[0] || after; setUp(true);
        for (const l of lines.slice(1)) { let m; try { m = JSON.parse(l); } catch { continue; } await onMsg(m); }
      } catch { if (!closed) { setUp(false); await new Promise(r => setTimeout(r, 700)); } }
      clearTimeout(stop);
    }
  })();
  const post = async t => { try { await fetch('/s', {method: 'POST', body: t}); setUp(true); } catch { setUp(false); } };
  return {get up() { return up; }, wake: () => ctl?.abort(), close: () => { closed = true; ctl?.abort(); },
    send: m => post(isHost ? Object.entries(H.pk).map(([d, box]) => `m-${code}-${box}\t${JSON.stringify({...m, priv: {[d]: m.priv[d]}})}`).join('\n') : `in-${code}\t${JSON.stringify(m)}`)};
}
/* Ett rum: värden lyssnar på /in och sänder på /ut, övriga tvärtom. */
async function openRoom(code, isHost, onMsg, onState) {
  if (LOCAL) return openLocalRoom(code, isHost, onMsg, onState);
  const {key, topic} = await roomKeys(code), hear = topic + (isHost ? '/in' : '/ut'), tell = topic + (isHost ? '/ut' : '/in');
  const seen = new Set();
  const lines = BROKERS.map(u => mqtt(u, hear, async t => {
    const tag = t.slice(0, 24); if (seen.has(tag)) return; seen.add(tag); if (seen.size > 400) seen.delete(seen.values().next().value);
    let m; try { m = await unseal(key, t); } catch { return; } onMsg(m);
  }, () => onState()));
  return {get up() { return lines.some(l => l.up); }, send: async m => { const t = await seal(key, m); lines.forEach(l => l.send(tell, t)); },
    wake: () => lines.forEach(l => l.wake()), close: () => lines.forEach(l => l.close())};
}
