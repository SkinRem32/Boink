/* Maakt het gegenereerde Android-project af:
   - app staat altijd rechtop (portrait)
   - schermvullend, geen statusbalk over het spel heen
   - versienummer uit het spel
   Draait na "npx cap add android". Mislukt een stukje, dan gaat de bouw door,
   maar staat er een duidelijke WAARSCHUWING in het logboek.                  */
const fs = require('fs');

const VERSIENAAM = process.env.BOINK_VERSIE || '10.2';
const VERSIECODE = process.env.BOINK_BUILD || '1';

let fouten = 0;

function bewerk(pad, stappen) {
  if (!fs.existsSync(pad)) { console.log('WAARSCHUWING: niet gevonden: ' + pad); fouten++; return; }
  let t = fs.readFileSync(pad, 'utf8');
  for (const [naam, zoek, vervang] of stappen) {
    if (typeof zoek !== 'string' && t.match(zoek) === null) { console.log('WAARSCHUWING: ' + naam + ' -> patroon niet gevonden in ' + pad); fouten++; continue; }
    if (typeof zoek === 'string' && t.indexOf(zoek) < 0) { console.log('WAARSCHUWING: ' + naam + ' -> tekst niet gevonden in ' + pad); fouten++; continue; }
    const voor = t;
    t = t.replace(zoek, vervang);
    console.log((t === voor ? 'ONVERANDERD: ' : 'OK: ') + naam);
    if (t === voor) fouten++;
  }
  fs.writeFileSync(pad, t);
}

// 1. Altijd rechtop
bewerk('android/app/src/main/AndroidManifest.xml', [
  ['altijd rechtop', /android:launchMode="singleTask"/,
   'android:launchMode="singleTask"\n            android:screenOrientation="portrait"'],
]);

// 2. Schermvullend
bewerk('android/app/src/main/res/values/styles.xml', [
  ['schermvullend', /(<style name="AppTheme[^"]*"[^>]*>)/g,
   '$1\n        <item name="android:windowFullscreen">true</item>'],
]);

// 3. Versienummer
bewerk('android/app/build.gradle', [
  ['versiecode', /versionCode\s+\d+/, 'versionCode ' + VERSIECODE],
  ['versienaam', /versionName\s+"[^"]*"/, 'versionName "' + VERSIENAAM + '"'],
]);

console.log(fouten === 0 ? '\nAlles gepatcht.' : '\n' + fouten + ' waarschuwing(en) - de app werkt wel, maar kijk hierboven.');
