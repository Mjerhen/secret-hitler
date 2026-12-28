// Bygger index.html och startfilen för Windows av filerna i src/. Kör: node build.js
const fs=require('fs'),r=f=>fs.readFileSync(__dirname+'/src/'+f,'utf8');
// Bilderna läggs in i sidan, så att ingen kan se på nätverket eller laddtiden vilken roll någon får.
const dir=__dirname+'/src/bilder/',img=Object.fromEntries(fs.readdirSync(dir).filter(f=>f.endsWith('.webp')).sort().map(f=>[f.slice(0,-5),'data:image/webp;base64,'+fs.readFileSync(dir+f,'base64')]));
// Ikon och helskärmsläge. Startfilen för Windows har bara själva sidan, så där tas raderna bort.
const app=`<link rel="manifest" href="manifest.webmanifest?v=2"><link rel="icon" href="ikon/logo-192.png" type="image/png"><link rel="apple-touch-icon" href="ikon/logo-180.png">
<meta name="mobile-web-app-capable" content="yes"><meta name="apple-mobile-web-app-capable" content="yes"><meta name="apple-mobile-web-app-title" content="Secret Hitler"><meta name="apple-mobile-web-app-status-bar-style" content="black-translucent">
`;
const qr=r('qrcode.js');
fs.writeFileSync(__dirname+'/index.html',`<!DOCTYPE html>
<html lang="sv"><head><meta charset="utf-8"><title>Secret Hitler</title>
<meta name="claude:search" content="Secret Hitler på svenska: ett digitalt sällskapsspel med dolda roller för 5–10 spelare runt samma bord. Man skriver in spelarna i sittordning, får en hemlig roll, röstar om regeringar och antar lagar. Mörk affischstil i rött, blått och gult. Bluffspel, social deduction, party game.">
<meta name="viewport" content="width=device-width,initial-scale=1,viewport-fit=cover"><meta name="theme-color" content="#211a1c"><meta name="robots" content="noindex">
${app}<link rel="stylesheet" href="https://fonts.googleapis.com/css2?family=Grenze+Gotisch:wght@800&family=Jost:wght@400;500;600;700&display=swap">
<style>
${r('style.css')}</style></head><body><main id="app"></main><dialog id="dlg" aria-label="Dialog"></dialog>
<script>
${qr}
</script>
<script>
const IMG = ${JSON.stringify(img, null, 1)};
${r('engine.js')}
${r('net.js')}
${r('app.js')}</script></body></html>
`);

// Startfilen för Windows: en .bat som innehåller både servern och spelet.
{
  const html = fs.readFileSync(__dirname + '/index.html', 'utf8').replace(app, '').replace('</head>', '<script>self.SH_LOCAL = true</script></head>');
  const head = `@echo off
set "SH_FILE=%~f0"
powershell -NoProfile -ExecutionPolicy Bypass -Command "$t=[IO.File]::ReadAllText($env:SH_FILE,[Text.Encoding]::UTF8); $a=$t.IndexOf('#PS'+'#')+4; Invoke-Expression $t.Substring($a, $t.IndexOf('#HTML'+'#')-$a)"
pause
exit /b
`;
  // servern letar själv upp HTML-delen med LastIndexOf, så markören får inte finnas i spelet
  if (html.includes('#HTML#') || html.includes('#PS#') || r('server.ps1').includes('#HTML#')) throw Error('markör i innehållet');
  fs.writeFileSync(__dirname + '/Starta Secret Hitler.bat', (head + '#PS#\n' + r('server.ps1') + '#HTML#\n' + html).replace(/\r?\n/g, '\r\n'));
}
