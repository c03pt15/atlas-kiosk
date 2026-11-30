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
- Do not add "Call for applications" notices as cards.
- Preserve unrelated user changes in the working tree.

## Quick snapshot first

Run this before doing any research or editing:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File ".opencode/skills/update-events-training/snapshot.ps1"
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

- canonical EN URL, French URL, EN/FR titles, dates, meta lines and summaries
- `ENDS: yyyy-mm-dd [EXPIRED|ACTIVE|ONGOING|NO_DATE]`
- `TYPE`, `MODE`, and `AUDIENCE`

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
- Keep summaries concise (1-2 sentences), not full webpage copy.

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
- no "Call for applications" notices were added
- every new object has all `*Fr` counterparts
- every URL in `url` and `urlFr` returns HTTP 200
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
    desc: `Short English summary.`,
    descFr: `Court résumé en français.`,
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
    desc: `Short English summary.`,
    descFr: `Court résumé en français.`,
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
