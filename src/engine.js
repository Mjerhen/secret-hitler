/* Spelreglerna. Ren logik utan skärm eller nätverk. L = liberal, F = fascistisk, H = Hitler. */
const FASCISTS = {5: 1, 6: 1, 7: 2, 8: 2, 9: 3, 10: 3};
const POWERS = n => n < 7 ? ['', '', 'peek', 'kill', 'kill', ''] : n < 9 ? ['', 'inv', 'special', 'kill', 'kill', ''] : ['inv', 'inv', 'special', 'kill', 'kill', ''];
const rnd = n => { const lim = Math.floor(2 ** 32 / n) * n; let x; do x = crypto.getRandomValues(new Uint32Array(1))[0]; while (x >= lim); return x % n; };
const shuffle = a => { a = [...a]; for (let i = a.length - 1; i > 0; i--) { const j = rnd(i + 1); [a[i], a[j]] = [a[j], a[i]]; } return a; };
const range = n => Array.from({length: n}, (_, i) => i);

function newGame(names) {
  const n = names.length, f = FASCISTS[n];
  const roles = shuffle(['H', ...Array(f).fill('F'), ...Array(n - 1 - f).fill('L')]);
  return {names: [...names], roles, alive: names.map(() => true), phase: 'roles', step: 1, seen: names.map(() => false),
    pres: rnd(n), chan: null, lastP: null, lastC: null, resume: null, deck: shuffle([...Array(6).fill('L'), ...Array(11).fill('F')]), disc: [],
    lib: 0, fas: 0, tracker: 0, votes: names.map(() => null), hand: [], vetoRefused: false, investigated: [], notHitler: [], result: null,
    lastVote: null, log: [], winner: null, why: ''};
}
const living = S => range(S.names.length).filter(i => S.alive[i]);
function eligible(S) {
  const few = living(S).length <= 5;
  return living(S).filter(i => i !== S.pres && i !== S.lastC && (few || i !== S.lastP));
}
function targets(S) {
  return living(S).filter(i => i !== S.pres && !(S.phase === 'inv' && S.investigated.includes(i)));
}
const say = (S, t) => { S.log.push(t); };
const go = (S, phase) => { S.phase = phase; S.step++; };
const win = (S, side, why) => { S.winner = side; S.why = why; go(S, 'over'); };
function nextPresident(S) {
  let i = S.resume ?? S.pres; S.resume = null;
  do i = (i + 1) % S.names.length; while (!S.alive[i]);
  startRound(S, i);
}
function startRound(S, i) {
  S.pres = i; S.chan = null; S.hand = []; S.vetoRefused = false; S.result = null; go(S, 'nominate');
}
function reshuffle(S) {
  if (S.deck.length < 3) { S.deck = shuffle([...S.deck, ...S.disc]); S.disc = []; say(S, 'Lagkorten blandades om.'); }
}
/* Lägger en lag på spelplanen. Ger true om partiet tog slut. */
function enact(S, card) {
  S.tracker = 0;
  if (card === 'L') S.lib++; else S.fas++;
  if (S.lib === 5) { win(S, 'L', 'Fem liberala lagar har antagits.'); return true; }
  if (S.fas === 6) { win(S, 'F', 'Sex fascistiska lagar har antagits.'); return true; }
  return false;
}
function failRound(S) {
  S.tracker++;
  if (S.tracker === 3) {
    const card = S.deck.shift();
    say(S, `Tre regeringar föll i rad. Folket antog en ${card === 'L' ? 'liberal' : 'fascistisk'} lag från högen.`);
    S.lastP = S.lastC = null;
    if (enact(S, card)) return;
    reshuffle(S);
  }
  nextPresident(S);
}
/* Spelare i gör handlingen a. Ger true om den var tillåten. */
function act(S, i, a) {
  const N = S.names, x = a.x;
  if (a.s !== S.step || !S.alive[i]) return false;
  switch (S.phase) {
    case 'roles':
      if (a.k !== 'seen' || S.seen[i]) return false;
      S.seen[i] = true;
      if (S.seen.every(Boolean)) { say(S, `${N[S.pres]} lottades till första president.`); go(S, 'nominate'); }
      return true;
    case 'nominate':
      if (a.k !== 'pick' || i !== S.pres || !eligible(S).includes(x)) return false;
      S.chan = x; S.votes = N.map(() => null); go(S, 'vote');
      return true;
    case 'vote': {
      if (a.k !== 'vote' || S.votes[i] !== null || typeof x !== 'boolean') return false;
      S.votes[i] = x;
      const v = living(S);
      if (v.some(j => S.votes[j] === null)) return true;
      const yes = v.filter(j => S.votes[j]).length, passed = yes * 2 > v.length;
      S.lastVote = {p: S.pres, c: S.chan, votes: [...S.votes], yes, no: v.length - yes, passed};
      say(S, `${N[S.pres]} och ${N[S.chan]}: ${yes} ja, ${v.length - yes} nej. ${passed ? 'Regeringen valdes.' : 'Regeringen föll.'}`);
      if (!passed) { failRound(S); return true; }
      S.lastP = S.pres; S.lastC = S.chan;
      if (S.fas >= 3) {
        if (S.roles[S.chan] === 'H') { win(S, 'F', `${N[S.chan]} är Hitler och valdes till kansler.`); return true; }
        if (!S.notHitler.includes(S.chan)) { S.notHitler.push(S.chan); say(S, `${N[S.chan]} är inte Hitler.`); }
      }
      S.hand = S.deck.splice(0, 3); go(S, 'pcards');
      return true;
    }
    case 'pcards':
      if (a.k !== 'card' || i !== S.pres || ![0, 1, 2].includes(x)) return false;
      S.disc.push(...S.hand.splice(x, 1)); go(S, 'ccards');
      return true;
    case 'ccards': {
      if (i !== S.chan) return false;
      if (a.k === 'veto' && S.fas === 5 && !S.vetoRefused) { go(S, 'veto'); return true; }
      if (a.k !== 'card' || ![0, 1].includes(x)) return false;
      const card = S.hand[x];
      S.disc.push(S.hand[1 - x]); S.hand = [];
      say(S, `${N[S.pres]} och ${N[S.chan]} antog en ${card === 'L' ? 'liberal' : 'fascistisk'} lag.`);
      if (enact(S, card)) return true;
      reshuffle(S);
      const power = card === 'F' ? POWERS(N.length)[S.fas - 1] : '';
      if (!power) nextPresident(S);
      else { if (power === 'peek') S.result = {cards: S.deck.slice(0, 3)}; go(S, power); }
      return true;
    }
    case 'veto':
      if (a.k !== 'answer' || i !== S.pres || typeof x !== 'boolean') return false;
      if (x) {
        S.disc.push(...S.hand); S.hand = []; say(S, `${N[S.pres]} och ${N[S.chan]} lade in veto. Ingen lag antogs.`);
        reshuffle(S); failRound(S);
      } else { S.vetoRefused = true; say(S, `${N[S.pres]} sa nej till kanslerns veto.`); go(S, 'ccards'); }
      return true;
    case 'peek':
      if (a.k !== 'done' || i !== S.pres) return false;
      say(S, `${N[S.pres]} tittade på de tre översta lagkorten.`); nextPresident(S);
      return true;
    case 'inv':
      if (i !== S.pres) return false;
      if (a.k !== 'pick' || !targets(S).includes(x)) return false;
      S.investigated.push(x); S.result = {who: x, party: S.roles[x] === 'L' ? 'L' : 'F'};
      say(S, `${N[S.pres]} granskade ${N[x]}.`); go(S, 'invview');
      return true;
    case 'invview':
      if (a.k !== 'done' || i !== S.pres) return false;
      nextPresident(S);
      return true;
    case 'special':
      if (a.k !== 'pick' || i !== S.pres || !targets(S).includes(x)) return false;
      say(S, `${N[S.pres]} utlyste extraval med ${N[x]} som president.`);
      S.resume = S.pres; startRound(S, x);
      return true;
    case 'kill':
      if (a.k !== 'pick' || i !== S.pres || !targets(S).includes(x)) return false;
      S.alive[x] = false; say(S, `${N[S.pres]} avrättade ${N[x]}.`);
      if (S.roles[x] === 'H') win(S, 'L', `${N[x]} var Hitler och har avrättats.`);
      else nextPresident(S);
      return true;
  }
  return false;
}
/* Det alla vid bordet får se. */
function publicView(S) {
  const {names, alive, phase, step, seen, pres, chan, lastP, lastC, lib, fas, tracker, lastVote, notHitler, investigated, vetoRefused, winner, why} = S;
  return {names, alive, phase, step, seen, pres, chan, lastP, lastC, lib, fas, tracker, lastVote, notHitler, investigated, vetoRefused, winner, why,
    voted: S.votes.map(v => v !== null), deck: S.deck.length, disc: S.disc.length, log: S.log.slice(-60),
    can: phase === 'nominate' ? eligible(S) : ['inv', 'special', 'kill'].includes(phase) ? targets(S) : [],
    roles: phase === 'over' ? S.roles : null};
}
/* Det bara spelare i får se. */
function privateView(S, i) {
  const role = S.roles[i], knows = role === 'F' || (role === 'H' && S.names.length < 7);
  const v = {role, mates: knows ? range(S.names.length).filter(j => j !== i && S.roles[j] !== 'L').map(j => [j, S.roles[j]]) : []};
  if ((S.phase === 'pcards' && i === S.pres) || (S.phase === 'ccards' && i === S.chan)) v.hand = S.hand;
  if (['peek', 'invview'].includes(S.phase) && i === S.pres) v.result = S.result;
  return v;
}
