# Play Console: alle antwoorden op een rij

Dit is voor **BOINK!** zoals hij live gaat: gratis te downloaden, **met reclame**
(AdMob) en **met aankopen in de app** (munten en PRO).
Account: Polder Play, persoonlijk.

---

## 1. App maken

Play Console → **Alle apps** → **App maken**

| Vraag | Antwoord |
|---|---|
| App-naam | `BOINK!` |
| Standaardtaal | Nederlands (nl-NL) |
| App of game | **Game** |
| Gratis of betaald | **Gratis** (dit kan later nooit meer naar betaald, PRO gaat via aankopen in de app) |
| Verklaringen | Alle vinkjes aan |

---

## 2. App-inhoud (menu: Beleid → App-inhoud)

### Privacybeleid
```
https://skinrem32.github.io/Boink/privacy.html
```

### App-toegang
**Alle functionaliteit is beschikbaar zonder speciale toegang.**
(Inloggen is niet verplicht, je kunt meteen spelen.)

### Advertenties
**Ja, mijn app bevat advertenties.**

### Advertentie-ID
**Ja**, de app gebruikt een advertentie-ID.
Waarvoor: **Advertenties of marketing**.

### Leeftijdsclassificatie (vragenlijst)
| Vraag | Antwoord |
|---|---|
| E-mailadres | desk.general@outlook.com |
| Categorie | **Game** |
| Geweld | **Ja**, alleen tekenfilm/fantasie: je springt op monsters en schiet ze weg. Geen bloed, geen echte mensen. |
| Angst / eng | Nee |
| Seks, naakt | Nee |
| Grof taalgebruik | Nee |
| Drugs, alcohol, tabak | Nee |
| Gokken (met echt geld of casinospel) | Nee |
| Kunnen gebruikers met elkaar chatten of praten? | Nee (geen chat) |
| Kunnen gebruikers iets met elkaar delen of elkaar zien? | **Ja**: zelfverzonnen spelersnamen en clubnamen zijn voor anderen zichtbaar. Er is geen chat. Je kunt iemand blokkeren. |
| Deelt de app de locatie? | Nee |
| Kunnen gebruikers digitale spullen kopen? | **Ja** |

### Doelgroep en content
| Vraag | Antwoord |
|---|---|
| Leeftijdsgroepen | **13-15**, **16-17** en **18+** (NIET jonger dan 13) |
| Spreekt de app ook kinderen aan? | Nee |

### Nieuws-app / Overheid / Financieel / Gezondheid / COVID
Overal **Nee**.

### Gegevensveiligheid (Data safety)

**Algemeen**
| Vraag | Antwoord |
|---|---|
| Verzamelt of deelt je app gegevens? | **Ja** |
| Zijn alle gegevens versleuteld onderweg? | **Ja** |
| Kunnen gebruikers vragen om hun gegevens te wissen? | **Ja** |
| Link om account en gegevens te verwijderen | `https://skinrem32.github.io/Boink/privacy.html#verwijderen` |

**Welke gegevens** (bij alles: *Verzameld = ja*, *Gedeeld = nee*, *Tijdelijk = nee*)

| Gegevenstype | Verplicht of optioneel | Waarvoor |
|---|---|---|
| Persoonsgegevens → **Naam** (de zelfverzonnen spelersnaam) | Optioneel | App-functionaliteit |
| Persoonsgegevens → **E-mailadres** (alleen bij inloggen met Google) | Optioneel | Accountbeheer |
| Persoonsgegevens → **Gebruikers-ID's** (Google-id bij inloggen) | Optioneel | Accountbeheer |
| App-activiteit → **App-interacties** (scores, potjes, voortgang, je "geest" van je beste potje, clubverzoeken, maandprijzen) | Verplicht | App-functionaliteit, Analyse |
| Apparaat of andere ID's (de willekeurige spelerscode) | Verplicht | App-functionaliteit, Analyse |

| Financiële gegevens → **Aankoopgeschiedenis** (welk pakket, voor de cijfers) | Optioneel | Analyse |
| App-activiteit → **Andere door gebruikers gemaakte content** (de clubnaam) | Optioneel | App-functionaliteit |

**Gedeeld (alleen voor reclame):**
| Gegevenstype | Met wie | Waarvoor |
|---|---|---|
| Apparaat of andere ID's → **Advertentie-ID** | Google AdMob | Advertenties of marketing |
| App-activiteit → **App-interacties** | Google AdMob | Advertenties of marketing |
| Locatie → **Geschatte locatie** (AdMob kijkt naar het IP-adres) | Google AdMob | Advertenties of marketing |
| App-info en prestaties → **Diagnostiek** (AdMob) | Google AdMob | Advertenties of marketing, Analyse |

---

## 2b. AdMob: toestemmingsvenster aanzetten (verplicht in Europa)

In AdMob: **Privacy en berichten** → **Europese regelgeving** (GDPR) → **Bericht maken**.
Kies de app BOINK!, de talen (Nederlands en Engels zijn genoeg), en tik op **Publiceren**.
Zonder dit bericht krijgen spelers in Europa geen toestemmingsvraag, en laat Google daar
bijna geen reclames zien. Het spel vraagt het zelf al op het juiste moment.

---

## 3. Winkelvermelding (menu: Groeien → Winkelvermelding)

Teksten: zie `play-store-teksten.md`.

| Onderdeel | Bestand |
|---|---|
| App-icoon (512 x 512) | `../icon-512.png` |
| Uitgelichte afbeelding (1024 x 500) | `uitgelichte-afbeelding-1024x500.png` |
| Telefoonschermafdrukken | map `schermen-nl` (Nederlands) en `schermen-en` (Engels), 8 stuks elk |

**Winkelinstellingen**
| Vraag | Antwoord |
|---|---|
| Categorie | Game → **Arcade** |
| E-mailadres | desk.general@outlook.com |
| Website | `https://skinrem32.github.io` (nodig voor app-ads.txt van AdMob) |

---

## 4. Gesloten test (verplicht: 12 testers, 14 dagen)

1. Menu **Testen → Gesloten testen** → **Track maken** (of de standaard track "Closed testing").
2. **Testers** → **E-maillijst maken** → zet de Gmail-adressen van minstens 12 mensen erin.
   Tip: neem er 15, voor als iemand afhaakt.
3. **Release maken** → upload `BOINK-playstore.aab` (staat bij de nieuwste release op GitHub).
4. **Play App Signing**: kies **"Door Google gegenereerde sleutel gebruiken"** (standaard). Prima zo.
5. Release-notities: `Eerste testversie van BOINK!`
6. **Opslaan → Beoordelen → Uitrol naar gesloten test starten.**
7. Bij **Testers** staat een **deelnamelink**. Stuur die naar je testers.
   Ze moeten op de link tikken, "Tester worden" kiezen en de app via de Play Store installeren.
8. Testers moeten de app **14 dagen lang geïnstalleerd houden** (en af en toe spelen).
9. Na 14 dagen: **Dashboard → Productietoegang aanvragen**.

Let op: testers moeten een Gmail-adres (Google-account) gebruiken dat op hun
Android-telefoon in de Play Store staat. iPhone-testers tellen niet mee.

## Na de lancering: AdMob koppelen aan de Play Store

AdMob laat nu "Beperkte advertentieweergave" zien. Dat is normaal.
AdMob keurt een app pas als hij openbaar in een winkel staat en gekoppeld is.
Een gesloten test telt niet mee (AdMob kan geen privé-apps koppelen).

Doe dit pas als BOINK! **voor iedereen** in de Play Store staat:

1. AdMob → **Apps** → BOINK! → **Store toevoegen**.
2. Kies **Google Play** en zoek op `com.polderplay.boink`. Kies BOINK!.
3. De andere winkels (Amazon, Samsung, OPPO, VIVO, Xiaomi) leeg laten.
4. Lukt zoeken nog niet? Dat kan tot een week na publiceren duren. Probeer het later opnieuw.
5. Daarna keurt AdMob de app, meestal binnen 24 tot 48 uur. Dan verdwijnt de beperking.

In de app hoeft niks te veranderen: de echte reclamecodes zitten al in de Play-versie.
