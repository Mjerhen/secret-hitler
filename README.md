# Secret Hitler på mobilen

En svensk, inofficiell mobilversion av sällskapsspelet Secret Hitler för 5–10 spelare runt samma bord. Var och en använder sin egen mobil. Appen delar ut roller, räknar röster och sköter lagkorten, och ni sköter bluffandet.

## Spela

1. En person öppnar sidan, trycker på "Skapa ett spel" och skriver in namnen i sittordning.
2. De andra skannar QR-koden, eller skriver in spelkoden, och väljer sitt namn.
3. Den som skapade spelet delar ut rollerna och har sidan öppen under hela partiet.

Det går också att skicka runt en enda mobil.

**Som app:** öppna sidan i Safari på iPhone och välj Dela → Lägg till på hemskärmen. På Android: Chrome-menyn → Lägg till på startskärmen.

**Utan internet:** dubbelklicka på `Starta Secret Hitler.bat` på en Windows-dator. Mobilerna behöver vara på samma wifi som datorn.

## Så fungerar det

Sidan är en enda HTML-fil utan egen server. Spelet körs i webbläsaren hos den som skapar det. Mobilerna hittar varandra via öppna MQTT-servrar (EMQX, HiveMQ och Mosquitto). Trafiken krypteras med en nyckel ur spelkoden, och varje spelares hemligheter krypteras dessutom så att bara den spelarens mobil kan läsa dem. Med den lokala startfilen går allt i stället okrypterat genom datorn på ert eget nätverk.

## Ändra i spelet

Koden ligger i `src/`. Kör `node build.js` för att bygga om `index.html` och startfilen. Ändra inte de två filerna direkt.

`npm install`, `npx playwright install chromium` och `npm test` spelar igenom hela partier med simulerade mobiler.

## Upphov och licens

[Secret Hitler](https://www.secrethitler.com/) är skapat av Mike Boxleiter, Tommy Maranges och Mac Schubert och licensierat under [CC BY-NC-SA 4.0](https://creativecommons.org/licenses/by-nc-sa/4.0/deed.sv).

Den här versionen är en bearbetning och är inte gjord eller godkänd av upphovspersonerna. Det här är ändrat:

- Bilderna i `src/bilder/` är beskurna, förminskade och färglagda från originalets svartvita utskriftsversion.
- Reglerna är överförda till en app, och texterna är skrivna på svenska.
- Appikonen är originalets logotyp på en ny bakgrund. Spelplanernas ramar och kortbaksidan är nya.

Versionen delas under samma licens, se [LICENSE](LICENSE). Den får inte användas kommersiellt, och den får inte läggas upp i någon appbutik utan upphovspersonernas godkännande.

Rubrikerna är satta i Grenze Gotisch och övrig text i Jost, två fria typsnitt (SIL Open Font License) som hämtas från Google Fonts.

QR-koderna skapas med [qrcode-generator](https://github.com/kazuhikoarase/qrcode-generator) av Kazuhiko Arase, MIT-licens.
