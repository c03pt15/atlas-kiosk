---
name: update-events-training
description: Use when the user asks to update, refresh, or sync the kiosk Events or Training tabs, says "update events training", or supplies atlasveterans.ca Events/Training listing URLs. Syncs EVENTS_DATA and TRAINING_DATA in index.html in English and French.
---

# Update kiosk Events and Training

Sync the kiosk's Events and Training tabs with the current Atlas Institute
Events and Training pages, in both English and French.

## Source pages

Events:

- EN: https://atlasveterans.ca/community/events/
- FR: https://atlasveterans.ca/fr/communaute/evenements/

Training:

- EN: https://atlasveterans.ca/community/training/
- FR: https://atlasveterans.ca/fr/communaute/formation/

## Where the kiosk data lives

- `index.html` -> `const TRAINING_DATA = [` (near line 2475)
- `index.html` -> `const EVENTS_DATA = [` (near line 2622)
- IDs and format labels are auto-generated immediately after the arrays:
  `TRAINING_DATA.forEach(...)` and `EVENTS_DATA.forEach(...)`. Do not add
  `id`, `format`, or `formatFr` to the objects.
- Field documentation is in `ADD_TRAINING_EVENTS.md`.

## Important: the public listing pages use Ajax Load More

The Training page's server-rendered fallback may say "No upcoming workshops
available" even when the catalog contains current items. Do not treat that
fallback as the source of truth.

Use these sources instead:

1. The listing pages above for events and page copy.
2. The training archives for the three catalog sections:
   - https://atlasveterans.ca/?training_type=live-training
   - https://atlasveterans.ca/?training_type=self-paced-training
   - https://atlasveterans.ca/?training_type=learn-through-connection
3. The sitemaps for discovery:
   - https://atlasveterans.ca/event-sitemap.xml
   - https://atlasveterans.ca/workshop-sitemap.xml
4. Each item's detail page for the current title, date range, delivery mode,
   audience, and summary.

For every English detail page, find its French pair from the page head:

```html
<link rel="alternate" href="https://atlasveterans.ca/fr/..." hreflang="fr">
```

Use the canonical URL from the detail page, not an old slug.

## Selection rules

- Include upcoming and ongoing items.
- Remove items whose end date is in the past.
- Keep the existing categories:
  - `live` = Live training
  - `self` = Self-paced training
  - `connect` = Learn through connection
  - Use an array (for example `['live', 'self']`) when an item belongs to more
    than one section.
- Include ongoing/self-paced/community-of-practice items even though they have
  no fixed date.
- Do not add "Call for applications" notices as training cards unless the user
  explicitly asks for them.
- Keep card text concise (1-2 sentences), not the full webpage copy.
- Keep both languages complete. Every object must have its `*Fr` counterpart.

## Step-by-step workflow

1. Read `ADD_TRAINING_EVENTS.md` and locate the two arrays in `index.html`.
2. Fetch the four source pages. Extract:
   - page intro copy
   - upcoming events
   - event card descriptions
3. Enumerate training items from the three `?training_type=` archives and the
   workshop sitemap.
4. For each candidate item:
   - Open its English detail page.
   - Record title, date range, mode, audience, concise summary, canonical URL.
   - Open its French pair from the `hreflang="fr"` link and record the French
     title, date, meta line, summary, and URL.
   - Skip items whose end date has passed.
5. Replace the contents of `TRAINING_DATA` and `EVENTS_DATA`, preserving the
   existing object shape and array ordering.
   - Order live dated items by date first, then ongoing items.
6. Check whether the page intro copy changed. If it did, update the matching
   keys in `TRANSLATIONS.en` / `TRANSLATIONS.fr`:
   - `trainingFreeNote`
   - `eventsSub`
7. Verify:
   - every object has `titleFr`, `descFr`, `urlFr`, and `metaFr`
   - every URL returns HTTP 200
   - no past dated items remain
   - `git diff -- index.html` shows only intended data/copy changes
8. Open `index.html` in a browser, switch EN -> FR and back, and check both
   tabs render.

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
- Do not edit the render functions, selection logic, email sending, or layout
  unless the user asks for it.
