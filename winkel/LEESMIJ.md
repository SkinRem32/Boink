# Alles voor de Play Store

In deze map staat wat je nodig hebt om BOINK! in te dienen bij Google Play.

| Bestand | Waar het heen gaat in Play Console |
|---|---|
| `play-store-teksten.md` | Store listing → App-naam, korte en volledige omschrijving, "Wat is er nieuw" |
| `schermafdruk-*.png` | Store listing → Telefoonschermafdrukken (minimaal 2, maximaal 8) |
| `uitgelichte-afbeelding-1024x500.png` | Store listing → Uitgelichte afbeelding (verplicht) |
| `../icon-512.png` | Store listing → App-icoon |
| `../privacy.html` | App-inhoud → Privacybeleid, als link: https://skinrem32.github.io/Boink/privacy.html |

De schermafdrukken zijn 1080 bij 1920, precies wat Google wil.

## Voordat je indient

1. **Vul je e-mailadres in** in `../privacy.html`. Zoek op `[E-MAILADRES]`.
2. **Vul de regio in** waar je Supabase-project draait. Zoek op `[REGIO]`.
3. **Zet `TESTMODUS` op `false`** bovenin het `<script>`-gedeelte van `../index.html`.
   Dan verdwijnt de knop om tussen gratis en betaald te wisselen.
4. Bouw daarna opnieuw, zodat de AAB die je uploadt die wijziging bevat.

## Wat er nog niet in zit

- Echte advertenties. Nu staat er alleen een scherm dat doet alsof.
- Echte aankopen. De betaalde versie is nu een schakelaar, geen betaling.

Zolang die er niet in zitten, vink je bij Play Console **"Bevat advertenties: nee"**
en **"Aankopen in app: nee"** aan. Komen ze er later bij, dan moet je dat aanpassen
én de privacyverklaring bijwerken.
