---
name: update-events-training
description: Use when the user asks to update, refresh, sync, or check the kiosk Events or Training tabs, says "update events training", or supplies atlasveterans.ca Events/Training listing URLs. Produces a quick missing/stale snapshot and adds only missing items to EVENTS_DATA and TRAINING_DATA in index.html; never rewrites existing cards or page intro copy.
---

# Update kiosk Events and Training

Answer one question: are the current atlasveterans.ca events and training
items already in the kiosk? Add only the missing items. Report stale items.
Do not rewrite anything that is already present.

## Hard limits

- Only the `TRAINING_DATA` and `EVENTS_DATA` arrays in `index.html` may be
  edited.
- Never edit page intro copy or any `TRANSLATIONS` keys, including
  `trainingSub`, `trainingFreeNote`, `eventsSub`, or titles/labels.
- Never edit an existing object. Do not change its title, dates, meta line,
  description, URL, category, or order.
- Do not create new descriptions for items already in the kiosk.
- Treat an Atlas item as already present when either its canonical URL or its
  normalized title matches an existing kiosk object, even if the saved URL is
  an old slug. Skip it.
- Never remove items automatically. Report removal candidates and wait for the
  user to ask.
- "Call for applications" notices are valid training cards when they are current.
  Add them like any other listing item when their end date is today or later.
  Skip only expired ones (ENDS before today).
- Preserve unrelated user changes in the working tree.

## Quick snapshot first

Run this before doing any research or editing:

```powershell
# Fast routine check (a few seconds; no card blurbs):
powershell -NoProfile -ExecutionPolicy Bypass -File ".opencode/skills/update-events-training/snapshot.ps1"

# Full run when adding items (renders the Ajax training listing for blurbs):
powershell -NoProfile -ExecutionPolicy Bypass -File ".opencode/skills/update-events-training/snapshot.ps1" -RenderPreviews

# URL verification:
powershell -NoProfile -ExecutionPolicy Bypass -File ".opencode/skills/update-events-training/snapshot.ps1" -VerifyUrls
```

The first command is the quick report. Add `-VerifyUrls` during verification to
check every `url` and `urlFr` in both arrays. The script is read-only. It
prints:

- current Atlas training/event links found on the listing and archive pages
- items missing from the kiosk, with EN/FR detail fields and expiry flags
- kiosk items not found on the current Atlas pages, with keep/review classes
- same-item/different-URL matches, which need no action by default
- HTTP status for every saved URL when `-VerifyUrls` is supplied
- source fetch failures

The training listing loads its cards with Ajax, so the script briefly renders
that page with a local Chrome or Edge (whichever it finds) to read the card
blurbs. By default the script skips rendering (fast, a few seconds) and marks
`CARD_PREVIEW` as not found. Pass `-RenderPreviews` when you need the exact
listing-card blurbs (for example, before adding a new item); it briefly renders
that page with a local Chrome or Edge. If no browser is found, it prints the
detail-page fields only.

Use the snapshot as the report. It fetches only missing-item detail pages and
prints the fields needed to add them; do not open other Atlas detail pages.

If both missing buckets are empty, or every missing item is marked `EXPIRED`,
stop. Report the result and make no edits. Do not "improve" existing cards.

## Source pages

Events:

- EN: https://atlasveterans.ca/community/events/
- FR: https://atlasveterans.ca/fr/communaute/evenements/

Training:

- EN: https://atlasveterans.ca/community/training/
- FR: https://atlasveterans.ca/fr/communaute/formation/

Training archives:

- https://atlasveterans.ca/?training_type=live-training
- https://atlasveterans.ca/?training_type=self-paced-training
- https://atlasveterans.ca/?training_type=learn-through-connection

Sitemaps used only to distinguish archived items from truly missing items:

- https://atlasveterans.ca/event-sitemap.xml
- https://atlasveterans.ca/workshop-sitemap.xml

The Training page's Ajax fallback may say "No upcoming workshops available"
even when the catalog has items. The snapshot script uses the archives and
sitemaps instead.

## Where the kiosk data lives

- `index.html` -> `const TRAINING_DATA = [` (near line 2485)
- `index.html` -> `const EVENTS_DATA = [` (near line 2632)
- IDs and format labels are auto-generated immediately after the arrays:
  `TRAINING_DATA.forEach(...)` and `EVENTS_DATA.forEach(...)`. Do not add
  `id`, `format`, or `formatFr` to new objects.
- Field documentation is in `ADD_TRAINING_EVENTS.md`.

## How to read the snapshot

### Missing from kiosk

These are candidates to add. The "Missing from kiosk - ... details" bucket
already contains, for each candidate:

- canonical EN URL, French URL, EN/FR titles, dates, meta lines and card previews
- `CARD_PREVIEW` / `FR_CARD_PREVIEW` are the exact blurbs shown on the listing
  cards on `/community/training/` and `/community/events/`. This is the text to
  copy into `desc` / `descFr`.
- `DETAIL_SUMMARY` / `DETAIL_ABOUT` are context from the detail page. Never use
  them as the card description.
- `ENDS: yyyy-mm-dd [EXPIRED|ACTIVE|ONGOING|NO_DATE]`
- `TYPE`, `MODE`, and `AUDIENCE`

If `CARD_PREVIEW` says "(not found - copy the blurb shown on the listing card)",
open the listing page in a browser and copy the blurb under that item's title.
Do not substitute the detail-page copy.

Use these fields instead of re-opening the detail pages. The French URL comes
from `<link rel="alternate" ... hreflang="fr">`; if that head link is absent,
the script falls back to the on-page language-switcher anchor
`<a ... hreflang="fr">`. Verify the URL before using it.

Append a new object only when the ENDS flag is `ACTIVE` or `ONGOING`, and only
after checking any `NO_DATE` case manually. If every missing item is `EXPIRED`,
report them and stop with no edits. Do not reorder existing objects.

### In kiosk but not on current Atlas pages

This is a removal-review bucket only. The snapshot adds a bracketed class:

- `KEEP (self-paced)`, `KEEP (ongoing)`, `KEEP (community of practice)`, and
  `KEEP (connection)` are keepers by default; do not inspect or remove them.
- `REVIEW (expired yyyy-mm-dd)` is the only removal candidate.
- `REVIEW (ends yyyy-mm-dd)` and `REVIEW (date not parsed)` need manual review.
- If the URL is in an Atlas sitemap, label it as archived/not current.
- If it is not in the sitemap either, label it as not found on Atlas.
- Do not remove anything unless the user explicitly asks after seeing the report.

### Same item, different URL

This means the title matched but the URL did not. Do nothing by default. Do
not "fix" old slugs unless the user explicitly asks.

## Adding only missing items

- Append new objects at the end of the relevant array.
- Keep the existing object shape and field order.
- Use the existing categories:
  - `live` = Live training
  - `self` = Self-paced training
  - `connect` = Learn through connection
  - Use an array such as `['live', 'self']` when more than one applies.
- Include ongoing/self-paced/community-of-practice items even without a fixed
  date.
- Keep both languages complete. Every new object needs `titleFr`, `metaFr`,
  `descFr`, and `urlFr`.
- Copy `desc` and `descFr` word for word from the listing card blurb. Do not
  paraphrase, shorten, summarize, or write your own sentences.
  - The blurb is the short paragraph under the title on the EN/FR training or
    events listing page. The snapshot prints it as `CARD_PREVIEW` /
    `FR_CARD_PREVIEW`.
  - Do not use the detail page's `Overview` / `Aperçu`, `About this course`, or
    speaker/agenda text for the card.
  - Keep the blurb's wording exactly, including any typo the site itself has.
  - If the listing card shows a closing "Continue reading..." sentence, keep it.
- The card blurb is normally a single short paragraph. Store it in a backtick
  template literal. Preserve `\n` only if the blurb itself has more than one
  paragraph. Cards render the full text, so there is no length limit.

## Verification

After any additions:

```powershell
git diff -- index.html
```

The diff must show only newly appended objects in `TRAINING_DATA` and/or
`EVENTS_DATA`. If it shows intro copy, translation keys, existing objects,
layout, render logic, or email code, undo those changes.

Run the snapshot with `-VerifyUrls` to check every saved URL at once.

Also confirm:

- no past dated items were added
- no expired "Call for applications" notices were added
- every new object has all `*Fr` counterparts
- every URL in `url` and `urlFr` returns HTTP 200
- `desc` and `descFr` match the listing card blurbs word for word
- both tabs still render in EN and FR

## Object templates

Training:

```js
{
    category: 'live',            // 'live' | 'self' | 'connect' | array
    year: '2027',
    day: '22–25',
    dayFr: '22–25',
    month: 'FEB',
    monthFr: 'FÉV',
    title: 'English title',
    titleFr: 'Titre français',
    meta: 'Type · Online · Audience',
    metaFr: 'Type · Participation virtuelle · Public',
    desc: `Listing card blurb, copied word for word.`,
    descFr: `Texte de la carte, copié mot pour mot.`,
    url: 'https://atlasveterans.ca/community/training/.../',
    urlFr: 'https://atlasveterans.ca/fr/communaute/formation/.../'
}
```

Events:

```js
{
    year: '2027',
    day: '28–29',
    dayFr: '28–29',
    month: 'JAN',
    monthFr: 'JAN',
    title: 'English title',
    titleFr: 'Titre français',
    location: 'Virtual · Free',
    locationFr: 'Virtuel · Gratuit',
    desc: `Event listing card blurb, copied word for word.`,
    descFr: `Texte de la carte de l'événement, copié mot pour mot.`,
    url: 'https://atlasveterans.ca/community/events/.../',
    urlFr: 'https://atlasveterans.ca/fr/communaute/evenements/.../'
}
```

## Gotchas

- Use the uppercase French month abbreviations already used in the file:
  `JAN`, `FÉV`, `MAR`, `AVR`, `MAI`, `JUN`, `JUL`, `AOÛ`, `SEP`, `OCT`,
  `NOV`, `DÉC`.
- Ongoing items use `year: ''`, `day: ''`, `month: 'Ongoing'`, and
  `monthFr: 'En continu'`.
- Use ` / ` between two dates or months (for example `27 / 30` and
  `OCT / MAR`).
- Use backticks for descriptions containing apostrophes, accents, or quotes.
- Escape single-quoted French titles that contain an apostrophe by switching
  the delimiter to double quotes, as the existing array does.
- `snapshot.ps1` is intentionally ASCII-only so it parses under Windows
  PowerShell 5.1.
