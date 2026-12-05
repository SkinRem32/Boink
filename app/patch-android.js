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

// 1a. Nieuwere Android-versie (35). Nodig voor AdMob, en de Play Store
//     vraagt dit sowieso voor nieuwe apps.
bewerk('android/variables.gradle', [
  ['compileSdk 35', /compileSdkVersion\s*=\s*\d+/, 'compileSdkVersion = 35'],
  ['targetSdk 35',  /targetSdkVersion\s*=\s*\d+/,  'targetSdkVersion = 35'],
  ['minSdk 23 (Android 6, nodig voor Google Play-aankopen)', /minSdkVersion\s*=\s*\d+/, 'minSdkVersion = 23'],
]);
bewerk('android/gradle.properties', [
  ['stil over sdk 35', /$/, '\nandroid.suppressUnsupportedCompileSdk=35\n'],
]);

// 1b. AdMob: de app-code moet in het manifest staan, anders start de app niet.
//     Zonder eigen code (geheim ADMOB_APP_ID) gebruiken we Googles testcode.
const ADMOB_APP_ID = process.env.ADMOB_APP_ID || 'ca-app-pub-3940256099942544~3347511713';
bewerk('android/app/src/main/AndroidManifest.xml', [
  ['admob app-code', /<application([^>]*)>/,
   '<application$1>\n        <meta-data android:name="com.google.android.gms.ads.APPLICATION_ID" android:value="' + ADMOB_APP_ID + '"/>'],
]);

// 1c. Inloggen met Google: na het inloggen stuurt de browser je terug naar
//     com.skinrem32.boink://login. Dit zorgt dat die link de app opent.
bewerk('android/app/src/main/AndroidManifest.xml', [
  ['terugkom-link na inloggen', /(<category android:name="android\.intent\.category\.LAUNCHER"\s*\/>\s*<\/intent-filter>)/,
   '$1\n            <intent-filter>\n                <action android:name="android.intent.action.VIEW" />\n                <category android:name="android.intent.category.DEFAULT" />\n                <category android:name="android.intent.category.BROWSABLE" />\n                <data android:scheme="com.skinrem32.boink" android:host="login" />\n            </intent-filter>'],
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
