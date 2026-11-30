# BOINK! 🎮

Spring zo hoog als je kunt! Een spel voor de telefoon, met 10 levels, eindbazen en power-ups.

**Spelen in je browser:** https://skinrem32.github.io/boink/

---

## Wat staat hier?

| Bestand | Wat het is |
|---|---|
| `index.html` | Het hele spel. Alles zit in dit ene bestand. |
| `manifest.webmanifest` | Maakt er een installeerbare app van (naam, icoon, kleuren). |
| `sw.js` | Zorgt dat het spel ook zonder internet werkt. |
| `icon-*.png` | De app-iconen. |
| `app/` | De instellingen om er een echte Android-app van te maken. |
| `.github/workflows/android.yml` | GitHub bouwt hiermee automatisch de app. |

## Hoe zet ik het spel online?

Eenmalig instellen:

1. Ga in deze repository naar **Settings** → **Pages**.
2. Bij *Source* kies je **Deploy from a branch**.
3. Bij *Branch* kies je **main** en map **/ (root)**. Klik op **Save**.
4. Wacht een minuut. Je spel staat dan op **https://skinrem32.github.io/boink/**

Daarna gaat het vanzelf: elke wijziging staat binnen een minuut online.

## Hoe krijg ik de app op mijn telefoon?

1. Ga naar het tabblad **Actions**.
2. Klik op de bovenste run van **Android-app bouwen**.
3. Scroll naar beneden naar **Artifacts** en download **BOINK-app-apk**.
4. Pak het zip-bestand uit, stuur de `.apk` naar je Android-telefoon en open hem.
5. Je telefoon vraagt om apps uit "onbekende bronnen" toe te staan. Zeg ja.

De app wordt automatisch opnieuw gebouwd bij elke wijziging.

## Later: naar de Play Store

Voor de Play Store heb je een `.aab`-bestand nodig dat **ondertekend** is met jouw eigen sleutel.
De `.aab` die hier wordt gebouwd is nog niet ondertekend. Dat regelen we als je een
Google Play-ontwikkelaarsaccount hebt (eenmalig 25 dollar).

⚠️ Bewaar je ondertekensleutel later héél goed. Zonder die sleutel kun je geen updates meer uitbrengen.

## Het spel aanpassen

Bijna alle instellingen staan bovenaan het `<script>`-gedeelte in `index.html`,
in gewone lijstjes met Nederlandse namen:

- `FASEN` – de 10 levels: naam, hoogte, hoe moeilijk
- `SKINS` – de poppetjes in de winkel
- `UPGRADES` – wat je kunt verbeteren
- `BAZEN` – hoe sterk elke eindbaas is
- `PRESTATIES` – de bekers
- `SPEL` – springkracht, snelheid, zwaartekracht
