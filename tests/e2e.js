// Spelar hela partier med simulerade mobiler. Kör: node tests/e2e.js 5,7,10
const PORT=+process.argv[3]||8123,OUT=process.argv[4]||__dirname+'/bilder';require('fs').mkdirSync(OUT,{recursive:true});const http=require('http'),fs=require('fs'),{WebSocketServer,createWebSocketStream}=require('ws');
const {chromium}=require('playwright');
(async()=>{
 const A=require('aedes');const broker=A.Aedes?.createBroker?await A.Aedes.createBroker():A();
 const srv=http.createServer((q,r)=>{r.setHeader('content-type','text/html');r.end(fs.readFileSync(__dirname+'/../index.html'))});
 new WebSocketServer({server:srv,handleProtocols:()=>'mqtt'}).on('connection',(w,q)=>{const s=createWebSocketStream(w);s.on('error',()=>{});broker.handle(s,q)});
 const LOCAL=process.argv[5];if(!LOCAL)await new Promise(r=>srv.listen(PORT,r));const BASE=LOCAL||`http://localhost:${PORT}`;
 const b=await chromium.launch();const errs=[];
 const phone=async()=>{const c=await b.newContext({viewport:{width:390,height:844},deviceScaleFactor:1.5,isMobile:true,hasTouch:true});
  await c.route(/googleapis|gstatic/,r=>r.abort());
  await c.addInitScript(P=>{self.SH_BROKERS=[`ws://localhost:${P}/a`,`ws://localhost:${P}/b`]},PORT);
  const p=await c.newPage();p.on('pageerror',e=>errs.push(e.message));p.on('console',m=>{if(['error','warning'].includes(m.type())&&!/ERR_FAILED/.test(m.text()))errs.push(m.text())});return p};
 const shot=(p,n)=>p.screenshot({path:`${OUT}/${n}.png`,fullPage:true});
 const NAMES=['Anna','Björn','Cecilia','David','Eva','Fredrik','Gustav','Hanna','Ivar','Maximilian'];
 const counts=(process.argv[2]||'5,7,10').split(',').map(Number);
 for(const n of counts){const t0=Date.now();
  const P=[];for(let i=0;i<n;i++)P.push(await phone());
  const h=P[0];await h.goto(BASE+'/');if(n==5)await shot(h,'home');
  await h.click('[data-a=setup]');for(let i=5;i<n;i++)await h.click('[data-a=add]');
  for(let i=0;i<n;i++)await h.fill('#n'+i,NAMES[i]);if(n==5)await shot(h,'setup');
  await h.click('[data-a=multi]');await h.waitForSelector('.qr svg');
  const code=(await h.textContent('.code')).trim();
  await h.click('.free button >> nth=0');
  for(let i=1;i<n;i++){ if(i==1){await P[i].goto(BASE+'/');await P[i].fill('#code',code.toLowerCase());await P[i].click('[data-a=join]')}else await P[i].goto(BASE+'/#'+code);
   await P[i].waitForSelector('.free button');await P[i].click(`.free button >> nth=${i}`);await P[i].waitForSelector('.free .mine')}
  await h.waitForSelector('[data-a=start]:not([disabled])');if(n==5){await shot(h,'lobby')}
  await h.click('[data-a=start]');
  let shots=new Set(),idle=0,moves=0,reloaded=0,kicked=0;
  while(true){let did=false;
   if(await h.$('.end'))break;
   if(moves==30&&!reloaded++){await P[2].reload();await h.reload();}
   if(moves==40&&!kicked++){ // byt mobil för spelare 3
     await h.click('[data-a=menu]');await h.click('#dlg summary');await h.click('#dlg [data-a=kick] >> nth=2');
     const old=P[3];await old.context().close();P[3]=await phone();await P[3].goto(BASE+'/#'+code);await P[3].waitForSelector('.task [data-a=claim]');await P[3].click('.task [data-a=claim]');}
   for(let i=0;i<n;i++){const p=P[i];
    const r=await p.evaluate((big)=>{const T=document.querySelector('.task:not(.wait)');if(!T)return null;
     const q=s=>[...T.querySelectorAll(s)];const o=q('[data-a=open]')[0];if(o){o.click();return 'cover'}
     const claim=q('[data-a=claim]')[0];if(claim)return null;
     const s=q('[data-a=sel]');const head=T.querySelector('h2')?.textContent||'';
     if(s.length){const i=T.querySelector('.vote')?(Math.random()<.65?0:1):Math.floor(Math.random()*s.length);s[i].click();return 'sel:'+head.slice(0,22)}
     return null},0);
    if(r){did=true;const k=r+n;const key=r.replace(/\d+$/,'');if(!shots.has(key)&&shots.size<30&&(n==7||n==10&&/Avr|Utl|Gran|Björn|Anna/.test(key))){shots.add(key);if(r!='cover')await shot(p,'g'+n+'-'+shots.size)}}
    const d=await p.evaluate(()=>{const T=document.querySelector('.task:not(.wait)');const b=T?[...T.querySelectorAll('[data-a=do]:not([disabled])')]:[];if(!b.length)return null;const x=b[Math.floor(Math.random()*b.length)];const l=T.querySelector('.hand:not(:has(button)),.role')?1:0;const t=x.textContent;self.__l=l;return {t,l,i:document.querySelectorAll('[data-a=do]').length&&b.indexOf(x)}});
    if(d){if(d.l&&!shots.has(d.t+n)&&n!=5){shots.add(d.t+n);await shot(p,'r'+n+'-'+shots.size)}
     await p.evaluate(i=>document.querySelectorAll('.task [data-a=do]:not([disabled])')[i]?.click(),d.i);did=true;moves++}
   }
   if(did)idle=0;else{await h.waitForTimeout(60);if(++idle>400){console.log('FAST',n,await Promise.all(P.map(p=>p.$eval('.task',e=>e.innerText).catch(()=>'-'))));await shot(h,'stuck');process.exit(1)}}
  }
  await h.waitForTimeout(300);await shot(P[1],'end'+n);
  const same=await Promise.all(P.map(p=>p.$eval('.end',e=>e.innerText).catch(()=>'SAKNAS')));
  const over=await Promise.all(P.map(p=>p.evaluate(()=>document.documentElement.scrollWidth>innerWidth)));
  console.log(n,'spelare klart',moves,'drag',(Date.now()-t0)/1000+'s',new Set(same).size==1?'alla ser samma slut':same,over.some(Boolean)?'OVERFLOW':'');
  if(n==5){await h.click('[data-a=again]');await P[4].waitForSelector('[data-a=open]');console.log('nytt parti ok')}
  for(const p of P)await p.context().close();
 }
 console.log('fel:',[...new Set(errs)]);await b.close();process.exit(0)
})().catch(e=>{console.log(e);process.exit(1)});
