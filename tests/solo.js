// En mobil i en sandlådad ram, som på claude.ai. Riktiga typsnitt.
const {chromium}=require('playwright'),fs=require('fs');
(async()=>{const b=await chromium.launch(process.env.HTTPS_PROXY?{proxy:{server:process.env.HTTPS_PROXY,bypass:'app.test'}}:{});
const c=await b.newContext({viewport:{width:360,height:780},deviceScaleFactor:1.5,ignoreHTTPSErrors:true});const p=await c.newPage(),errs=[];p.on('pageerror',e=>errs.push(e.message));
fs.mkdirSync(__dirname+'/bilder',{recursive:true});const html=fs.readFileSync(__dirname+'/../index.html','utf8');
await c.route('https://app.test/**',r=>r.fulfill({contentType:'text/html',body:r.request().url().includes('inner')?html:'<body style="margin:0"><iframe sandbox="allow-scripts" src="/inner" style="border:0;width:360px;height:780px"></iframe>'}));
await p.goto('https://app.test/');const f=p.frames().find(f=>f.url().includes('inner'));
await f.waitForSelector('[data-a=setup]');await p.waitForTimeout(2500);await p.screenshot({path:__dirname+'/bilder/f-home.png'});
await f.click('[data-a=setup]');for(let i=0;i<5;i++)await f.click('[data-a=add]');
await f.click('[data-a=solo]');const note=await f.textContent('#note');
const NM=['Åsa','Björn','Cecilia','Örjan','Eva','Fredrik','Gustav','Hanna','Ivar','Maximilian'];for(let i=0;i<10;i++)await f.fill('#n'+i,NM[i]);
await p.screenshot({path:__dirname+'/bilder/f-setup.png'});await f.click('[data-a=solo]');await f.waitForSelector('.task');await p.screenshot({path:__dirname+'/bilder/f-gate.png'});
let n=0;while(!await f.$('.end')&&n<4000){n++;await f.evaluate(()=>{const T=document.querySelector('.task');const q=s=>[...T.querySelectorAll(s)];const o=q('[data-a=open]')[0];if(o)return o.click();const s=q('[data-a=sel]');if(s.length)s[T.querySelector('.vote')?(Math.random()<.65?0:1):Math.floor(Math.random()*s.length)].click();const d=[...document.querySelectorAll('.task [data-a=do]:not([disabled])')];d[Math.floor(Math.random()*d.length)]?.click()});
 if(n==60){await f.click('[data-a=role]');await p.screenshot({path:__dirname+'/bilder/f-role.png'});await f.click('[data-a=close]')}}
const wide=await f.evaluate(()=>document.documentElement.scrollWidth>innerWidth);
await f.evaluate(()=>document.querySelector('.table').scrollIntoView({block:'center'}));await p.screenshot({path:__dirname+'/bilder/f-table.png'});
console.log('solo klart',n,'| för få namn:',note,'| overflow',wide,'| typsnitt',await f.evaluate(()=>document.fonts.check('800 20px "Grenze Gotisch"','åäö')&&[...document.fonts].filter(x=>x.status=='loaded').map(x=>x.family+x.weight)),'fel',errs);await b.close()})().catch(e=>{console.log(e);process.exit(1)});
