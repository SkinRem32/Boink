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

// 1b2. Meldingen: geen "exacte wekker" nodig. Google Play wil die toestemming
//      alleen bij wekker- en agenda-apps, dus we halen hem weg.
bewerk('android/app/src/main/AndroidManifest.xml', [
  ['tools-naamruimte', /<manifest(?![^>]*xmlns:tools)/, '<manifest xmlns:tools="http://schemas.android.com/tools"'],
  ['geen exacte wekker', /(<application)/, '<uses-permission android:name="android.permission.SCHEDULE_EXACT_ALARM" tools:node="remove" />\n    $1'],
]);

// 1c. Inloggen met Google: na het inloggen stuurt de browser je terug naar
//     com.skinrem32.boink://login. Dit zorgt dat die link de app opent.
bewerk('android/app/src/main/AndroidManifest.xml', [
  ['terugkom-link na inloggen', /(<category android:name="android\.intent\.category\.LAUNCHER"\s*\/>\s*<\/intent-filter>)/,
   '$1\n            <intent-filter>\n                <action android:name="android.intent.action.VIEW" />\n                <category android:name="android.intent.category.DEFAULT" />\n                <category android:name="android.intent.category.BROWSABLE" />\n                <data android:scheme="com.skinrem32.boink" android:host="login" />\n            </intent-filter>'],
]);

// 1d. Meldingen: een klein wit icoontje (een rondje met twee oogjes) voor in de balk bovenin
{
  const map = 'android/app/src/main/res/drawable';
  fs.mkdirSync(map, { recursive: true });
  fs.writeFileSync(map + '/ic_stat_boink.xml',
`<vector xmlns:android="http://schemas.android.com/apk/res/android" android:width="24dp" android:height="24dp" android:viewportWidth="24" android:viewportHeight="24">
  <path android:fillColor="#FFFFFFFF" android:fillType="evenOdd"
    android:pathData="M12,2.5a9.5,9.5 0,1 1,0 19a9.5,9.5 0,1 1,0 -19z M8.6,8.2a2.2,2.6 0,1 0,0 5.2a2.2,2.6 0,1 0,0 -5.2z M15.4,8.2a2.2,2.6 0,1 0,0 5.2a2.2,2.6 0,1 0,0 -5.2z M8.2,15.6h7.6a3.8,2.6 0,0 1,-7.6 0z"/>
</vector>
`);
  console.log('  ok  meldingen-icoontje');
}

// 2. Schermvullend
bewerk('android/app/src/main/res/values/styles.xml', [
  ['schermvullend', /(<style name="AppTheme[^"]*"[^>]*>)/g,
   '$1\n        <item name="android:windowFullscreen">true</item>'],
]);

// 2b. Kantelen: een eigen koppeling met de zwaartekracht-sensor van de telefoon.
//     Sommige Android-telefoons geven de sensor niet door aan de webweergave,
//     dus lezen we hem hier zelf uit en sturen we hem naar het spel.
{
  const map = 'android/app/src/main/java/com/skinrem32/boink';
  if (!fs.existsSync(map)) { console.log('WAARSCHUWING: map niet gevonden: ' + map); fouten++; }
  else {
    fs.writeFileSync(map + '/KantelPlugin.java',
`package com.skinrem32.boink;

import android.content.Context;
import android.hardware.Sensor;
import android.hardware.SensorEvent;
import android.hardware.SensorEventListener;
import android.hardware.SensorManager;
import com.getcapacitor.JSObject;
import com.getcapacitor.Plugin;
import com.getcapacitor.PluginCall;
import com.getcapacitor.PluginMethod;
import com.getcapacitor.annotation.CapacitorPlugin;

@CapacitorPlugin(name = "Kantel")
public class KantelPlugin extends Plugin implements SensorEventListener {
    private SensorManager sm;
    private Sensor acc;
    private boolean aan = false;
    private long laatst = 0;

    @PluginMethod
    public void start(PluginCall call) {
        if (sm == null) sm = (SensorManager) getContext().getSystemService(Context.SENSOR_SERVICE);
        if (acc == null && sm != null) acc = sm.getDefaultSensor(Sensor.TYPE_ACCELEROMETER);
        JSObject r = new JSObject();
        r.put("ok", acc != null);
        if (acc != null && !aan) {
            sm.registerListener(this, acc, SensorManager.SENSOR_DELAY_GAME);
            aan = true;
        }
        call.resolve(r);
    }

    @PluginMethod
    public void stop(PluginCall call) {
        if (sm != null) sm.unregisterListener(this);
        aan = false;
        call.resolve();
    }

    @Override
    public void onSensorChanged(SensorEvent e) {
        long nu = System.currentTimeMillis();
        if (nu - laatst < 25) return;
        laatst = nu;
        JSObject d = new JSObject();
        d.put("x", (double) e.values[0]);
        d.put("y", (double) e.values[1]);
        d.put("z", (double) e.values[2]);
        notifyListeners("kantel", d);
    }

    @Override
    public void onAccuracyChanged(Sensor s, int a) { }

    @Override
    protected void handleOnPause() {
        if (sm != null && aan) sm.unregisterListener(this);
    }

    @Override
    protected void handleOnResume() {
        if (sm != null && acc != null && aan) sm.registerListener(this, acc, SensorManager.SENSOR_DELAY_GAME);
    }
}
`);
    fs.writeFileSync(map + '/MainActivity.java',
`package com.skinrem32.boink;

import android.os.Bundle;
import com.getcapacitor.BridgeActivity;

public class MainActivity extends BridgeActivity {
    @Override
    public void onCreate(Bundle savedInstanceState) {
        registerPlugin(KantelPlugin.class);
        super.onCreate(savedInstanceState);
    }
}
`);
    console.log('  ok  kantel-sensor (KantelPlugin)');
  }
}

// 3. Versienummer
bewerk('android/app/build.gradle', [
  ['versiecode', /versionCode\s+\d+/, 'versionCode ' + VERSIECODE],
  ['versienaam', /versionName\s+"[^"]*"/, 'versionName "' + VERSIENAAM + '"'],
]);

console.log(fouten === 0 ? '\nAlles gepatcht.' : '\n' + fouten + ' waarschuwing(en) - de app werkt wel, maar kijk hierboven.');
