# Conținutul original al site-ului cnvais.ro

Copie completă a site-ului https://cnvais.ro/, făcută pe 6 decembrie 2026, ca sursă pentru noul site.

## Ce găsești aici

| Fișier / folder | Ce conține |
|---|---|
| `continut.json` | Tot conținutul structurat: 611 pagini (593 articole/pagini + 17 pagini de categorie + prima pagină). Pentru fiecare: titlu, dată, categorii, text introductiv (`sapou`), corpul articolului (HTML), galerie foto, atașamente, etichete. |
| `navigare.json` | Meniul principal (cu submeniuri), linkurile din subsol, siglele partenerilor, rețelele sociale. |
| `html/` | Codul HTML original al fiecărei pagini, exact cum l-a livrat serverul (inclusiv toate paginile din listele paginate, de ex. `evenimente__page-5.html`). |
| `fisiere/` | Toate fișierele referite din pagini: imagini (la rezoluția originală, nu miniaturile), PDF-uri, documente Word, video, audio. Structura de foldere e aceeași ca pe server (`articol/2026/12/...`, `inline-images/...`, `tema/...`). |
| `lista-fisiere.txt` | Lista tuturor fișierelor referite (adresa de pe server). |
| `fisiere-manifest.csv` | Pentru fiecare fișier: adresa de pe server, calea locală, mărimea, starea descărcării. |

## Rezultatul descărcării

- 4.242 de fișiere descărcate, aproximativ 3,74 GB. Prima descărcare a adus 3.834 de fișiere. Alte 408 documente, legate direct din textul articolelor, au fost adăugate tot pe 6 decembrie 2026, după verificarea tuturor legăturilor din site-ul nou.
- 18 fișiere nu există pe server (eroare 404): sunt linkuri deja stricate pe site-ul actual. Sunt marcate în `fisiere-manifest.csv` cu starea `http 404`.

## Categorii de articole

Evenimente (250), Proiecte (117), Concursuri și olimpiade (116), Resurse educaționale (40), Premii și distincții (27), Liceul nostru în presă (20), Catedre (10), Activități elevi (9), Reviste (3). Un articol poate fi în mai multe categorii.

## Câmpuri din `continut.json`

- `path` – adresa paginii pe site (ex. `/oferta-educationala`) – o păstrăm identică în site-ul nou, ca linkurile vechi să meargă în continuare.
- `type` – `node` (articol sau pagină), `listing` (pagină de categorie), `home`.
- `title`, `date`, `categories`
- `sapou` – textul introductiv (unde există), `body` – textul principal în HTML.
- `fields` – toate câmpurile Drupal ale paginii (inclusiv `field-file` = atașamente, `field-media-oembed-video` = video YouTube, `field-tags` = etichete).
- `gallery` – fotografiile din galeria articolului (calea către originale).
- `files` – toate fișierele folosite de pagină.
- `items` – pentru paginile de categorie: lista completă a articolelor (din toate paginile listei).
