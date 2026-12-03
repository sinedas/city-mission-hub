# 020 – Pentagramos užduotis (timepointer)

**Būsena**: tekstas ir paveikslėlis paruošti 2026-11-24. Misija dar nepasirinkta, į `city-alert-data` neįrašyta.

## Idėja

Žaidėjas pagal užuominas suranda, kuriame pentagramos kampe stovi kiekviena stichija, mintyse nubrėžia žvaigždę viena linija ir sudeda stichijas ta tvarka, kuria jas paliečia. Atsakymas renkamas `timepointer` sąraše (rodyklėmis aukštyn / žemyn).

## Užduoties JSON

```json
{
  "type": "timepointer",
  "image": "pentagrama.svg",
  "text": [
    "Ant senos alchemiko durų išraižyta penkiakampė žvaigždė. Viršutiniame jos kampe budi Dvasia, o keturiuose likusiuose slepiasi stichijos.",
    "Sunkiosios stichijos – Žemė ir Vanduo – laikosi apačioje.",
    "Ugnis įsikūrusi dešinėje žvaigždės pusėje.",
    "Ugnis ir Vanduo nesutaria, todėl stovi kuo toliau vienas nuo kito.",
    "Orui lieka paskutinis laisvas kampas.",
    "Durys atsivers tik tam, kas nubrėš žvaigždę viena linija, nepakeldamas pieštuko. Pradėk nuo Dvasios ir pirmiausia leiskis žemyn į kairę. Sudėliok stichijas ta tvarka, kuria jas paliesi."
  ],
  "hint": {
    "text": [
      "Pirmiausia surask, kur stovi kiekviena stichija. Tada pirštu ant ekrano sek žvaigždės liniją: nuo viršaus žemyn į kairę, o kiekviename kampe sukis į kitą liniją."
    ]
  },
  "events": [
    { "name": "💧 Vanduo", "order": 1 },
    { "name": "🔥 Ugnis",  "order": 2 },
    { "name": "💨 Oras",   "order": 3 },
    { "name": "⛰️ Žemė",   "order": 4 }
  ],
  "attempts": 3
}
```

`id`, `points`, `time`, `radius` ir paveikslėlio kelias – pagal misiją, kai ji bus pasirinkta.

## Sprendimas

1. Žemė ir Vanduo užima abu apatinius kampus.
2. Ugnis dešinėje; apatinis dešinysis jau užimtas → Ugnis viršuje dešinėje.
3. Vanduo kuo toliau nuo Ugnies → apačioje kairėje; Žemė apačioje dešinėje.
4. Oras – viršuje kairėje.
5. Brėžimas: Dvasia → apačia kairėje (Vanduo) → viršus dešinėje (Ugnis) → viršus kairėje (Oras) → apačia dešinėje (Žemė) → atgal į Dvasią.

Atsakymas vienintelis: **Vanduo → Ugnis → Oras → Žemė**.

## Paveikslėlis

`pentagrama.svg` (1000×1000) šiame aplanke; PNG ar WebP misijai, jei reikės, eksportuojamas iš jo. Pentagrama apskritime, viršutinis kampas pažymėtas taškeliu (Dvasia), kiti keturi tušti – ant jų negali būti stichijų ženklų, kitaip atsakymas matosi iš karto.

## Atmesti variantai

- **Tikslios vietos tekste** („Žemė apačioje dešinėje“, „Vanduo apatinėje eilėje“) – per akivaizdu, nelieka ką spręsti.
- **„Vanduo įstrižai priešais Ugnį“** – „priešais“ galima suprasti kaip kitą kampą toje pačioje eilėje; tada tinka ir Ugnis viršuje kairėje, Vanduo viršuje dešinėje.
- **„Alchemiko svarstyklės“** (rikiuoti pagal svorį) – tekstas buvo nutrūkęs, o tvarka Ugnis → Oras → Vanduo → Žemė plačiai žinoma.
- **„Keturi vėjai ir žvaigždė“** (pagal laikrodžio rodyklę) – be papildomos užuominos Ugnis ir Vanduo sukeičiami, du teisingi atsakymai.

## Liko

- Pasirinkti misiją, įrašyti užduotį ir paveikslėlį į `city-alert-data`.
- Galbūt pasendinti paveikslėlį (išraižyta ant durų), kad tiktų prie teksto.
- Patikrinti telefone: ar emoji gerai rodomi `timepointer` sąraše (iOS mygtukų ir Android tempimo variante).
