# Kaaval Uthavi — Web

A web build of **Kaaval Uthavi** (Tamil Nadu Police citizen safety app) — a live
police-station directory with your location, nearest-station lookup, station
details, district helplines and SOS.

Everything here was reverse-engineered from the installed Android package
`com.amtexsystems.kaavaluthavi` **v1.0.18 (code 18)** (Tamil Nadu Police / Govt
of India ERSS backend).

---

## Run it

```bash
cd website
npm start          # or: node server.js
# -> http://localhost:4173
```

No dependencies. No build step. Node 16+.

```bash
PORT=8080 node server.js     # different port
```

---

## Features

| Tab / control | What it does |
|---|---|
| **Nearby** | Asks for your location, calls the ERSS locator, and lists the nearest stations **sorted by real distance** (haversine, metres → km). |
| **🧭 Route to nearest station** | Computs a real **turn-by-turn road route** to the police station with the **shortest road distance** — not merely the closest one in a straight line (see below). Distance, duration, ETA and every manoeuvre. Drawn on the map as a gold polyline with start/destination pins. |
| **Route here** | Same routing, but to **any** station you tap in the directory or the nearby list. |
| **🚗 / 🚶 / 🚲 mode** | Drive, walk or bike routing — each returns its own distance and duration. |
| **📍 Pick on map** | Tap **anywhere on the map** to set your exact location (overrides GPS). The nearest stations and any active route recompute instantly. |
| **🎯 Follow me** | Live GPS tracking: the marker follows you, the map auto-recentres, and if you **drift more than 120 m off the route** you get an "you have left the route" banner and the route is recalculated automatically. |
| **Live track** | `watchPosition` — re-queries the station list as you move. |
| **Manual coords** | Type any lat/lng to query a spot the browser can't geolocate. **5 one-tap city presets** (Chennai, Coimbatore, Madurai, Tirunelveli, Thanjavur). |
| **All Stations** | The complete directory (**1,317 stations / 46 districts**), searchable by name, district or station id, with a district dropdown **and one-tap district chips**. |
| **Map** | Leaflet + OpenStreetMap, **canvas renderer** (fast with 200+ markers). Blue dot per station, pulsing red dot for you. Click a marker → full station card. Recenter / Fit all. |
| **Station card** | Name, district, city/area, address, phone, district landline + mobile, station id, coordinates, distance — plus **Call**, **Route here**, **WhatsApp**, **Directions**, **Copy coords**. |
| **Districts** | Landline + mobile control-room numbers for all 46 districts, searchable, tap-to-call. |
| **E-Services** | 17 live destinations — cyber crime, FIR status, CSR status, stolen vehicle, lost document, PVS, complaint registration, e-challan, TN Police portal, 112 India app, privacy policy, all official social accounts. |
| **SOS** | Big red button → call 112 / 100, share on WhatsApp or SMS with your live location, open Maps. Uses the app's exact message: *"Hi, I am in Emergency. I need Police Help"*. |
| **Stat strip** | Live counters: stations, districts, near you, details loaded. |
| **Sort** | Toggle the nearby list between distance and name. |
| **Language** | English ⇄ தமிழ் toggle (the app ships both) — the whole UI including the route panel and units. |
| **Theme** | Dark / light, remembered in `localStorage`. |
| **Keyboard** | `/` jumps to the directory + focuses search. `Esc` closes any modal. |
| **Location memory** | Last known position is persisted, so a reload keeps your spot instead of resetting. |

### Routing — free and key-less

No Google Maps API key, no billing, no quotas. The server proxies two
open routing services and falls back between them:

| Service | Role | Notes |
|---|---|---|
| **Valhalla** `valhalla1.openstreetmap.de` | primary | returns ready-made turn-by-turn instructions, supports `auto` / `pedestrian` / `bicycle` |
| **OSRM** `router.project-osrm.org` | fallback | GeoJSON geometry + step list; instructions synthesised from the manoeuvre types |
| **OSRM (DE)** `routing.openstreetmap.de` | second fallback | same API, different operator |

Valhalla's encoded polyline is decoded server-side; OSRM's GeoJSON is converted
to the same shape, so the client gets one uniform response:

```json
{ "source": "valhalla", "distance": 2926, "duration": 641,
  "geometry": [[11.016828, 76.955801], ...],
  "steps": [{ "type": "left", "instruction": "Turn left onto NH181",
              "distance": 120, "lat": 11.017, "lng": 76.956 }] }
```

Routes are cached for 10 minutes per (from, to, mode) so panning the map never
re-hits the upstream.

### Shortest road route, not shortest straight line

"Nearest" by straight line is **not** the same as the shortest road route. The
server therefore:

1. takes the **K = 10 closest stations by air** from the full 1,283-station
   detailed set,
2. asks **OSRM's table service** for the real **road distance** to all ten in
   **one** request (`/table/v1/driving/{coords}?sources=0&annotations=distance`),
3. routes to whichever station has the **shortest road distance**.

Measured example from Coimbatore:

```
station                 straight-line    REAL ROAD
C3 Sai Baba Colony PS         1182 m        1182 m   ← chosen
C1 Kattoor PS                1375 m        1563 m
C4 Rathinapuri PS            1730 m        1995 m
B2 R.S Puram PS              1440 m        2261 m   ← straight-line says 3rd, road says 5th
C2 Race Course PS            2417 m        2762 m
```

### Location accuracy

* `enableHighAccuracy: true`, `maximumAge: 0` on every GPS request.
* Readings are **not** taken blindly — the app keeps the **most accurate fix
  (lowest `accuracy`) seen in the last 12 seconds**, so a noisy reading cannot
  drag the position off.
* The last known position is persisted to `localStorage` and restored on load,
  so a reload never leaves you at (0, 0).

### Follow me

* `watchPosition` drives a live marker on the map.
* The map **pans** (`panTo`, animated) to follow you and **keeps your zoom**
  level — it never yanks the view back out.
* Off-route detection compares your position to the route polyline with a proper
  point-to-segment projection in local metres; **> 120 m** of drift raises the
  "you have left the route" banner and schedules a recalculation.
* The recalculation is **timer-driven**, not tied to the next GPS event — so it
  still fires if you stop moving.

---

## Performance

Measured on this machine, cold server, real Chrome.

### Wire size — brotli + gzip + ETag/304

| Endpoint | Uncompressed | On the wire | Time |
|---|---|---|---|
| `/api/stations` (1,317 rows) | **398.8 KB** | **53.8 KB** (brotli) | 427 ms → **152 ms** |
| `/api/stations` revalidated | — | **0 KB** (304) | **92 ms** |
| `/api/nearby?lat&lng` | 19 KB | **2.9 KB** | **25–90 ms** |
| `/` (HTML) | 9.4 KB | **3.1 KB** | 21 ms |
| `/js/app.js` | 27 KB | **9.9 KB** | 30 ms |

### Browser timings

```
DOMContentLoaded   232 ms
load                288 ms
First Contentful    456 ms
requests            13
JS errors           0
```

### What was done

**Server**
- `brotli` → `gzip` → `deflate` content negotiation on every response.
- `ETag` + `If-None-Match` → `304 Not Modified` (no body).
- `Cache-Control: public, max-age=604800, immutable` on `?v=`-hashed assets.
- Upstream responses are gunzipped in-process.
- `keepAliveTimeout` 65 s so the browser reuses the socket.
- Merged directory is **rebuilt only when the detail pool actually changes**.

**Client**
- `/api/stations/delta?v=<epoch>` returns **only the rows whose details are new**
  — the client never re-downloads the 400 KB directory during hydration.
- Chunked list rendering (200 rows/tick) with a render-generation guard, so a
  fast re-filter can't append stale rows.
- `content-visibility: auto` on list rows — the browser skips off-screen layout.
- `preferCanvas: true` on Leaflet — one canvas for 200+ markers.
- Debounced search (110 ms) and district search.
- Skeleton loaders instead of "Loading…" text.
- `Promise.race` guard on the clipboard API (it can *hang*, not reject, when the
  document is unfocused) with a `execCommand` fallback.
- The "you" marker is a DOM `divIcon` (so the pulse animation actually runs)
  even though the map itself renders on canvas.

---

## Backend contract (recovered from the APK)

The upstream API is `https://tn.erss.in/public/api/SOS_MEAP/`. It sends **no CORS
headers**, so the browser cannot call it directly — `server.js` proxies it.

| Endpoint | Method | Body | Returns |
|---|---|---|---|
| `city-list` | GET | — | `{ city_list: [{ cityname, cityid }] }` |
| `police-station-list` | GET | — | `[{ cityName, cityId, station: [{ stationName, stationId }] }]` |
| `district-number-list` | GET | — | `{ list: [{ districtname, landline1, landline2, mobile }] }` |
| `end-points` | GET | — | `{ baseapiurl, offlinemno, bitly links, terms urls, ... }` |
| `police-station-locator` | **POST** | `{"lat":"13.0827","lng":"80.2707"}` | `{ msg, stationlist: [{ stationname, stationdistrict, stationaddress, stationcity, stationphoneno, stationlat, stationlng }] }` |

### How the request shape was recovered

* `smali/A3/e.smali` — the endpoint constants (`->s:Ljava/lang/String;` =
  `police-station-locator`, etc.) and the response parsers.
* `smali/A3/b$a.smali` — the param enum (`latitude`, `longitude`, `mediaName`, `mediaPath`).
* `smali/model/StationResponse.smali` / `smali/model/Stationlist.smali` — the
  `@SerializedName` bindings, i.e. the exact JSON keys:
  `status`, `msg`, `stationlist[]`, and inside each item
  `stationname`, `stationcity`, `stationdistrict`, `stationaddress`,
  `stationphoneno`, `stationlat`, `stationlng`.
* `decompiled/.../MyLocation.java` — `h(map, 112)` reads `map.get("stationList")`
  and `Stationlist.c()/.d()/.e()` are lat / lng / name, confirming the shape.
* The live endpoint answers **405 on GET** and **200 on POST** with
  `{"lat":"…","lng":"…"}` (note: `lat`/`lng`, *not* `latitude`/`longitude`).

---

## Server API (this app)

| Route | Purpose |
|---|---|
| `GET /api/health` | uptime + cache size + detail epoch |
| `GET /api/stations` | full directory, merged with hydrated details |
| `GET /api/stations/delta?v=` | only the stations whose details are newer than `v` |
| `GET /api/nearby?lat=&lng=` | stations near a point, from the upstream locator |
| `GET /api/route?from=lat,lng&to=lat,lng&mode=auto\|walk\|bike` | turn-by-turn route (Valhalla → OSRM → OSRM-DE) |
| `GET /api/districts` | district control-room numbers |
| `GET /api/cities` | city list |
| `GET /api/config` | `end-points` config (offline number, bitly links) |
| `GET /api/helplines` | emergency numbers (112/100/108/101/1091/1930) |
| `GET /api/hydrate` | hydration progress |

### Caching

* `city-list`, `police-station-list`, `district-number-list`, `end-points` → **6 h**
* `police-station-locator` → **1 min**, keyed by lat/lng rounded to ~100 m
* stale-on-error: if the upstream fails, the last good payload is served.

---

## The hydrator (full details for every station)

`police-station-list` gives only *name + id*. `police-station-locator` gives the
full record but only for stations **within a radius** of the point you send.

So on boot the server starts a background sweep:

1. Probe a set of seed points spread across Tamil Nadu.
2. Every response returns station coordinates — use the *furthest uncovered*
   station as the next probe point.
3. Repeat until no new coverage is found.

That fills a detail pool for the whole state (**1,283 / 1,317 = 97.4 %** in
~55 s over 156 probes), and the client polls `/api/hydrate` and fills the
directory in live with a progress bar. The sweep is polite (220 ms between
calls) and the result is cached for the process lifetime.

The 34 stations that remain are in very remote terrain (Nilgiris, Kanyakumari
hills) the locator radius never reaches — those cards show the district
control-room number and a Maps search instead.

---

## Layout

```
website/
├── server.js              # zero-dep Node proxy + static server + hydrator
├── package.json
└── public/
    ├── index.html
    ├── css/style.css      # dark/light theme, responsive, skeletons
    └── js/app.js          # ES module: i18n, geo, map, rendering
```

## Test results

**111 / 111 automated checks pass, 0 JavaScript errors** (Chrome via CDP, desktop
1512×950 + mobile 390×844 @3x).

**Core suite — 63/63**
```
TAB nearby/all/map/districts/services        6
BRAND  THEME toggle/back  LANG toggle/back  3
LANG i18n                                   1
LOC  WATCH on/off  PRESETS x5  MANUAL        4
NEARBY count  SORT name  SORT distance       3
ALL rows  SEARCH  SEARCH clear  FILTER      4
CHIP on  CHIP off                            2
MODAL open/rows/phone/dir/wa/route-btn/show-btn/copy/close-x/close-bg/esc  11
MAP tiles/canvas/me-pin/pulse/aligned/zoom-smooth/tap-station/tap-full/fit/recenter  9
DIST rows/calls/search/clear                4
SVC 17  SVC hrefs                            2
SOS open/112/100/wa/maps/sms/close          6
QUICK dials  KBD /  STATS  NO OVERFLOW       4
```

**Routing suite — 21/21**
```
ROUTE summary  km/min/eta/via  steps+icons  auto-map  zoomed  pins  6
ROUTE clear  walk-longer  bike  here        4
PICK on/set/refresh                          3
FOLLOW on/pos+acc/marker-moved/no-false-offroute/offroute/auto-recalc/bar-cleared/off  8
```

**Mobile suite — 27/27**
```
M tab x5 + M no-overflow x5                 10
M tap-targets  M location  M nearby  M rows  M all-rows  5
M route  M route-steps  M map-fits           3
M modal-fits  M modal-rows  M modal-actions  M modal-close  4
M sos  M follow-on  M follow-pos  M follow-ov  M follow-off  5
```

### Map performance

```
20 zoom steps      ~25 ms total  (≈1 ms per step)
animated zoom      no stutter
marker layer       NOT rebuilt on zoom or on GPS updates
```

### Bugs found and fixed by these tests

1. `el.dataset.i18n-ph` — a hyphen made it a subtraction, breaking every
   placeholder. → `i18nPh`.
2. Chunked list rendering appended stale rows after a fast re-filter
   (1317 → 1584 rows). → render-generation guard.
3. The "you" marker never appeared when the map was created *after* the
   location was set. → `drawMe()` inside `initMap()` and on every map tab.
4. `preferCanvas` put markers on canvas, so the pulsing "you" dot lost its CSS
   animation. → DOM `divIcon` for the user, canvas for the 200+ stations.
5. `navigator.clipboard.writeText` **hangs** (not rejects) in an unfocused
   document, so the copy button did nothing. → `Promise.race` timeout +
   `execCommand` fallback.
6. `writeBody()` hardcoded HTTP 200, so **every error response was a 200**.
   → status code plumbed through.
7. `distanceToRoute()` measured the *segment length*, not the distance from
   the point to the route — off-route detection could never fire.
   → proper point-to-segment projection in local metres.
8. Off-route threshold of 60 m produced false positives on ordinary GPS
   jitter. → 120 m.
9. The off-route banner never cleared after an automatic recalculation.
   → bar synced to state, removed on every successful route.
10. The map fitted its bounds while the panel was still `display:none`, so
    routes came out zoomed to the whole state. → re-fit after
    `invalidateSize()`.
11. **The map page was completely broken** — `class="mapwrap"` sat on `#map`
    itself, so `position:absolute; inset:0` escaped to the viewport: the map
    rendered at `top:0` across the full window width and the card collapsed to
    110 px. → wrapper `<div class="mapwrap"><div id="map"></div></div>`.
12. The SOS button's pulse ring (a scaled border) created **24 px of
    horizontal page overflow on every tab** on a phone. → box-shadow ring
    (shadows don't extend the scrollable overflow area).
13. `content-visibility: auto` collapsed off-screen station rows to 24 px
    (padding only) — the row height was wrong and the tap targets were tiny.
    → `min-height` + a correct `contain-intrinsic-size`.
14. The off-route auto-recalc only ran on the *next* GPS event, so it never
    fired while the phone was stationary. → timer-driven recalculation.
15. `Recenter` / `Fit all` were 35 px tall on a phone. → 38 px min-height.
16. **The sticky header's `backdrop-filter` forced the compositor to re-blur
    everything behind it on every map tile repaint** — the single biggest cause
    of the zoom lag. → opaque header, no backdrop filter.
17. **The marker layer was cleared and rebuilt on every GPS tick**, so 75
    canvas markers were re-created continuously. → rebuild only when the
    station set actually changes.
18. **Leaflet's popup pane (z-index 700) and controls (800) rendered on top of
    the station modal (z-index 100)** — the detail card was hidden behind the
    map. → modal 2000, toast 3000, and the redundant per-marker popups removed
    so a tap opens the full card.
19. The locator API returns no station id, so the detail card showed
    "Station ID —". → back-filled from the directory by name + district.
20. Added **Show on map** — centres the map on the station with a gold
    highlight marker.

## Notes

* Map tiles: OpenStreetMap (free, no key). Leaflet from unpkg.
* The `SOS` share message, the e-service URLs, the emergency numbers and the
  Tamil/English split all come from the decompiled Android app.
* This is an unofficial web client of a public government directory — it is not
  affiliated with or endorsed by the Tamil Nadu Police or the ERSS.

## Files this was built from

* `../full_reverse/decompiled/` — all 52 decompiled app classes
* `../full_reverse/apktool_decode/` — manifest, smali, resources
* `../features/` — the same source organised by feature, plus
  `API_KEYS_AND_SECRETS.md`
