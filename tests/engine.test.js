const fs=require('fs'),vm=require('vm');
const c=vm.createContext({crypto:globalThis.crypto,console});
vm.runInContext(fs.readFileSync(__dirname+'/../src/engine.js','utf8')+';this.E={newGame,act,eligible,targets,living,publicView,privateView,POWERS}',c);
const E=c.E,R=n=>Math.floor(Math.random()*n);let stats={};
const die=(m,S)=>{console.log(m,JSON.stringify(S));process.exit(1)};
for(let g=0;g<14000;g++){const n=5+g%6;const S=E.newGame([...'ABCDEFGHIJ'].slice(0,n));let steps=0;
 const cnt=r=>S.roles.filter(x=>x==r).length;
 if(cnt('H')!=1||cnt('F')!=({5:1,6:1,7:2,8:2,9:3,10:3})[n])die('roles',S);
 while(S.phase!='over'){ if(++steps>3000)die('loop',S);
  const tot=S.deck.length+S.disc.length+S.hand.length+S.lib+S.fas; if(tot!=17)die('17 cards '+tot,S);
  if(['nominate','vote'].includes(S.phase)&&S.deck.length<3)die('deck<3',S);
  const p=S.phase,s=S.step;let i,a;
  if(p=='roles'){i=S.seen.indexOf(false);a={k:'seen'}}
  else if(p=='vote'){i=E.living(S).find(j=>S.votes[j]===null);a={k:'vote',x:Math.random()<.6}}
  else if(p=='nominate'){i=S.pres;const e=E.eligible(S);if(!e.length)die('none',S);if(e.includes(S.lastC)||(E.living(S).length>5&&e.includes(S.lastP)))die('limit',S);a={k:'pick',x:e[R(e.length)]}}
  else if(p=='pcards'){i=S.pres;a={k:'card',x:R(3)}}
  else if(p=='ccards'){i=S.chan;a=S.fas==5&&!S.vetoRefused&&R(2)?{k:'veto'}:{k:'card',x:R(2)}}
  else if(p=='veto'){i=S.pres;a={k:'answer',x:!!R(2)}}
  else if(p=='peek'||p=='invview'){i=S.pres;a={k:'done'}}
  else {i=S.pres;const e=E.targets(S);if(!e.length)die('notarget '+p,S);a={k:'pick',x:e[R(e.length)]};
   if(p=='special'){const caller=S.pres;stats.special=(stats.special||0)+1}}
  if(E.act(S,(i+1)%n,{...a,s}) && !['roles','vote'].includes(p))die('wrong player '+p,S);
  if(S.step!=s||S.phase!=p)continue;
  a.s=s-1;if(E.act(S,i,a))die('stale',S);a.s=s;
  if(S.phase=='roles'&&S.seen[i]||S.phase=='vote'&&S.votes[i]!==null)continue;
  const pub=JSON.stringify(E.publicView(S));if(!E.act(S,i,a))die('rejected '+p+JSON.stringify(a),S);
  if(S.phase!='over'&&E.publicView(S).roles)die('leak',S);
  stats[p]=(stats[p]||0)+1;
 } const k=S.winner+': '+S.why.replace(/^[A-J] /,'X ');stats[k]=(stats[k]||0)+1}
// särfall
{const S=E.newGame([...'ABCDEFG']);S.phase='special';S.pres=2;S.step=9;E.act(S,2,{k:'pick',x:3,s:9});if(S.pres!=3)die('sp');E.act(S,3,{k:'pick',x:5,s:S.step});for(let i=0;i<7;i++)E.act(S,i,{k:'vote',x:false,s:S.step});if(S.pres!=3||S.tracker!=1)die('resume',S)}
{const S=E.newGame([...'ABCDEF']);S.phase='nominate';S.pres=0;E.act(S,0,{k:'pick',x:1,s:S.step});for(let i=0;i<6;i++)E.act(S,i,{k:'vote',x:i<3,s:S.step});if(S.lastVote.passed)die('tie',S)}
for(let n=5;n<11;n++){const S=E.newGame([...'ABCDEFGHIJ'].slice(0,n));const h=S.roles.indexOf('H'),f=S.roles.indexOf('F'),l=S.roles.indexOf('L');
 if((E.privateView(S,h).mates.length>0)!=(n<7)||!E.privateView(S,f).mates.some(m=>m[1]=='H')||E.privateView(S,l).mates.length)die('know',S)}
console.log('OK',stats);
