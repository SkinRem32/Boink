# BOINK! 🎮

Spring zo hoog als je kunt! Een spel voor de telefoon, met 12 werelden,
eindbazen en power-ups. Voorbij de laatste wereld begint **Diepte 2**: alle
werelden opnieuw, maar zwaarder.

Elke dag speelt iedereen dezelfde **Dagelijkse Toren**: drie pogingen, je beste
telt, en je score deel je met één tik. Er is een wereldranglijst, een
maandklassement en een weekuitdaging. Je **spelerscode** zorgt dat je op je
telefoon en je pc dezelfde speler bent.

## ⬇️ Downloaden

### 👉 **https://skinrem32.github.io/Boink/downloaden.html**

Dit is de link om door te sturen. De pagina ziet zelf of iemand Android of een
iPhone heeft en wijst meteen de goede weg. Ook in het Engels.

| | |
|---|---|
| 🤖 **Android** | [BOINK.apk downloaden](https://github.com/SkinRem32/Boink/releases/latest/download/BOINK.apk): een echte app, werkt ook zonder internet. Je telefoon waarschuwt één keer dat hij niet uit de Play Store komt; op de downloadpagina staat stap voor stap hoe je daar doorheen komt. |
| 🍎 **iPhone & iPad** | Open https://skinrem32.github.io/Boink/ in **Safari** → deel-knopje → **Zet op beginscherm**. Je krijgt een eigen icoontje, schermvullend, hoogscores blijven bewaard. Apple staat zelf installeren niet toe, dus een App Store-app kan pas met een Apple-ontwikkelaarsaccount. |
| 💻 **Pc of zonder installeren** | https://skinrem32.github.io/Boink/ |

De APK-link wijst altijd naar de nieuwste versie, dus die kan je zo doorsturen.
Het bestand `BOINK-playstore.aab` bij een release is alleen voor Google Play en
kan je niet installeren. Staat er een `BOINK-ios-ongetekend.ipa` bij? Dat is de
iOS-bouw voor ontwikkelaars (Xcode of sideloaden).

---

## Wat staat hier?

| Bestand | Wat het is |
|---|---|
| `index.html` | Het hele spel. Alles zit in dit ene bestand. |
| `downloaden.html` | De downloadpagina met de keuze Android of iPhone. |
| `manifest.webmanifest` | Maakt er een installeerbare app van (naam, icoon, kleuren). |
| `sw.js` | Zorgt dat het spel ook zonder internet werkt. |
| `icon-*.png` | De app-iconen. |
| `app/` | De instellingen om er een echte Android-app van te maken. |
| `app/VERSION` | Het versienummer van de app. |
| `app/patch-android.js` | Zet de app rechtop, schermvullend en met het juiste versienummer. |
| `.github/workflows/android.yml` | GitHub bouwt hiermee automatisch de Android-app. |
| `.github/workflows/ios.yml` | GitHub bouwt hiermee de iPhone-app op een Mac. |
| `privacy.html` | De privacyverklaring die Google verplicht stelt. |
| `winkel/` | Alles voor de Play Store: teksten, schermafdrukken, uitgelichte afbeelding. |
| `supabase/` | De database-code voor de ranglijst en de Dagelijkse Toren. |

## Hoe zet ik het spel online?

Eenmalig instellen:

1. Ga in deze repository naar **Settings** → **Pages**.
2. Bij *Source* kies je **Deploy from a branch**.
3. Bij *Branch* kies je **main** en map **/ (root)**. Klik op **Save**.
4. Wacht een minuut. Je spel staat dan op **https://skinrem32.github.io/Boink/**

Daarna gaat het vanzelf: elke wijziging staat binnen een minuut online.

## Hoe krijg ik de app op mijn telefoon?

**Vaste downloadlink (altijd de nieuwste versie):**

https://github.com/SkinRem32/Boink/releases/latest/download/BOINK.apk

1. Open die link op je Android-telefoon.
2. Open het gedownloade bestand.
3. Android vraagt eenmalig om installeren uit deze bron toe te staan. Toestaan.
4. Klaar. BOINK! staat tussen je apps.

Die link mag je zo doorsturen naar vrienden. Hij wijst altijd naar de nieuwste versie.
Alle versies staan onder het tabblad **Releases**.

**Op de pc?** Android-apps draaien niet op Windows. Open daar
https://skinrem32.github.io/Boink/ en kies in Chrome of Edge *Installeren*
(het icoontje in de adresbalk). Dan staat BOINK! als los programma op je pc.

## En op de iPhone?

**Nu al, gratis:** open https://skinrem32.github.io/Boink/ in **Safari** op de iPhone,
tik op het deel-icoontje en kies **Zet op beginscherm**. Je krijgt een echt icoon,
schermvullend beeld en je kunt offline spelen. Dit werkt vandaag nog, voor iedereen.

**Een echte app in de App Store** kan ook, maar Apple werkt anders dan Google:

| | Android | iPhone |
|---|---|---|
| Kosten | 25 dollar, eenmalig | 99 dollar **per jaar** |
| Zomaar een bestand doorsturen | ja (de APK) | nee, dat staat Apple niet toe |
| Testen met vrienden | link doorsturen | via TestFlight, tot 10.000 testers |

De bouwstraat voor iOS staat al klaar: `.github/workflows/ios.yml` bouwt de
iPhone-app op een Mac bij GitHub. Zolang er geen Apple-account is wordt de app
niet ondertekend, dus die bouw is alleen een controle dat alles klopt.

Zodra er een Apple Developer-account is, zetten we deze secrets erbij en
gaat het naar TestFlight en de App Store:

| Secret | Wat erin komt |
|---|---|
| `APPLE_CERT_B64` | je ondertekencertificaat (.p12), als base64 |
| `APPLE_CERT_PASS` | het wachtwoord van dat certificaat |
| `APPLE_PROFILE_B64` | het provisioning profile, als base64 |
| `APPSTORE_KEY_ID` / `APPSTORE_ISSUER_ID` / `APPSTORE_KEY_B64` | de App Store Connect-sleutel om te uploaden |

## Over de ondertekensleutels

De app heet in de Play Store **com.polderplay.boink** (uitgever: Polder Play).

Er zijn twee sleutels:

| Sleutel | Waarvoor |
|---|---|
| `app/boink-test.keystore` | De **testversie** (BOINK.apk) om zelf rond te sturen. Open, geen geheim. |
| (geheim `ANDROID_UPLOAD_KEYSTORE_B64`) | De uploadsleutel voor de **Play Store-versie** (BOINK-playstore.aab). Staat NIET in de repo, alleen als GitHub-geheim. Reservekopie: Documenten\Polder Play sleutel op de pc. |

Het wachtwoord van de uploadsleutel staat als geheim in GitHub:
**Settings** → **Secrets and variables** → **Actions** → `ANDROID_UPLOAD_PASS`.
Staat dat geheim er niet, dan maakt de bouwer géén AAB. Zo komt er nooit per
ongeluk een AAB met de testsleutel bij Google.

De Play Store-versie is anders dan de testversie:
- geen knop om tussen gratis en betaald te wisselen (`TESTMODUS` uit)
- echte reclame (AdMob-blokken van Polder Play) en echt kopen via Google Play

Kwijt? Geen paniek: Google beheert de echte app-sleutel (Play App Signing).
Een kwijtgeraakte uploadsleutel kun je in de Play Console laten vervangen.

## Snelste weg: alle Supabase-stukken in één keer

Open `supabase/alles.sql`, verander `ZET-HIER-JE-CODE` in je eigen geheime code
(minstens 12 tekens) en plak het hele bestand in Supabase → SQL Editor → Run.
Dan staan ranking, toren, vriendprofielen, cijfers, uitnodigen en inloggen er
in één keer in. Vaker draaien kan geen kwaad.

## Optioneel: dagklassement voor de Dagelijkse Toren

De Toren werkt gewoon zonder dit. Wil je ook een lijstje met de beste spelers
van vandaag, plak dan `supabase/toren.sql` in Supabase → SQL Editor → Run.
Eén keer, daarna gaat het vanzelf.

## Optioneel: vriendprofielen ("Jij tegen je vriend")

Wil je dat vrienden elkaars level, poppetje en stats kunnen zien, plak dan ook
`supabase/profiel.sql` in Supabase → SQL Editor → Run. Zonder dit zien vrienden
alleen elkaars record, score van deze maand en toren van vandaag.

## Je cijfers bekijken (spelers, terugkomers, geld)

1. Open `supabase/cijfers.sql` en verander `JOUW-GEHEIME-CODE` in een eigen
   geheime code (minstens 12 tekens).
2. Plak het hele bestand in Supabase → SQL Editor → Run.
3. Open **https://skinrem32.github.io/Boink/cijfers.html** en vul je code in.

Het spel stuurt de cijfers vanzelf. Vul onderaan de pagina je eigen
spelerscode in, dan tel je zelf niet mee.

## Vrienden uitnodigen met bonus

Plak `supabase/uitnodigen.sql` in Supabase → SQL Editor → Run (na `cijfers.sql`).
Daarna werkt het vanzelf:
- Een nieuwe speler vult in zijn eerste week de code van een vriend in bij
  Vrienden en krijgt 1.000 munten.
- Haalt hij level 5, dan krijgt de vriend 1.500 munten.
- Koopt hij iets, dan krijgt de vriend 20% van die munten (PRO: 2.000).

## Evenementen en meldingen

Die werken vanzelf, zonder instellen. Evenementen staan in het spel bij
`EVENTEN` (Winterfeest, Valentijn, Pasen, Koningsdag, Zomerfeest, Halloween,
Sinterklaas). Meldingen komen van de telefoon zelf: hooguit één per dag, en
spelers kunnen ze uitzetten bij Instellingen.

## Inloggen met Google

Spelers kunnen zonder account spelen. Met inloggen staat hun voortgang veilig
op de server. Zonder deze stappen zegt de knop "komt binnenkort".

1. **Supabase:** plak `supabase/account.sql` in SQL Editor → Run.
2. **Google Cloud** (console.cloud.google.com): maak een project, vul het
   "OAuth-toestemmingsscherm" in (naam BOINK!, je e-mail, link naar
   `privacy.html`). Maak dan bij Credentials een **OAuth client ID** van het
   type **Web application**. Zet bij "Authorized redirect URIs":
   `https://nbnhmtxtaoovdwswltzm.supabase.co/auth/v1/callback`
3. **Supabase → Authentication → Sign In / Providers → Google:** aanzetten en de
   Client ID en Client Secret uit stap 2 plakken.
4. **Supabase → Authentication → URL Configuration → Redirect URLs:** voeg toe:
   - `com.polderplay.boink://login` (de app, vanaf de Play Store-versie)
   - `com.skinrem32.boink://login` (oude test-apps, mag blijven staan)
   - `https://skinrem32.github.io/Boink/**` (de website)

Klaar. Spelers vinden de knop bij Instellingen → Account.

Let op voor later (iPhone): als je in de App Store inloggen met Google
aanbiedt, vraagt Apple meestal ook "Inloggen met Apple". Dat regelen we als de
iPhone-versie zover is.

## Het spel aanpassen

Bijna alle instellingen staan bovenaan het `<script>`-gedeelte in `index.html`,
in gewone lijstjes met Nederlandse namen:

- `FASEN` – de 12 werelden: naam, hoogte, hoe moeilijk
- `SKINS` – de poppetjes in de winkel
- `UPGRADES` – wat je kunt verbeteren
- `BAZEN` – hoe sterk elke eindbaas is
- `PRESTATIES` – de bekers
- `SPEL` – springkracht, snelheid, zwaartekracht
- `MISSIES` – de dagelijkse missies
- `PAS_TREDEN` en `PAS_XP` – hoe lang de seizoenspas duurt
- `TOREN_POG` – aantal pogingen per dag in de Dagelijkse Toren
- `LAND_MARGE` – hoeveel je mag overhangen en toch nog op een platform landt
- `MUNTPAKKETTEN` en `PRO_PRIJS` – wat munten en PRO kosten. Let op: dit is
  alleen wat op het scherm staat. De echte prijs stel je in bij Google in de
  Play Console, bij het product met dezelfde code
- `PRO_VOORDELEN` – wat je krijgt als je PRO koopt
- `RECLAME_SEC` – hoe lang de reclame duurt bij de tweede en derde upgrade
- `TESTMODUS` – op `false` zetten voordat je het spel in de winkel zet
