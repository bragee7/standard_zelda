/* =============================================================================
   Kaaval Uthavi — Web (TN Police Station Directory & SOS)
   Zero-dependency Node.js server:
     - serves ./public as static files (gzip/brotli, ETag, 304)
     - proxies the ERSS / SOS_MEAP backend (the upstream API sends no CORS
       headers, so the browser cannot call it directly)
     - caches the big, static payloads so repeat loads are instant
   Backend contract reverse-engineered from the APK (A3/e.smali, model/*.smali):
     GET  /public/api/SOS_MEAP/city-list
     GET  /public/api/SOS_MEAP/police-station-list
     GET  /public/api/SOS_MEAP/district-number-list
     GET  /public/api/SOS_MEAP/end-points
     POST /public/api/SOS_MEAP/police-station-locator  { "lat":"..","lng":".." }
   ========================================================================== */
'use strict';

const http = require('http');
const https = require('https');
const fs = require('fs');
const path = require('path');
const zlib = require('zlib');
const crypto = require('crypto');
const { URL } = require('url');

const PORT = process.env.PORT || 4173;
const HOST = process.env.HOST || '0.0.0.0';
const PUBLIC_DIR = path.join(__dirname, 'public');
const API_BASE = 'https://tn.erss.in/public/api/SOS_MEAP/';

const MIME = {
  '.html': 'text/html; charset=utf-8',
  '.css': 'text/css; charset=utf-8',
  '.js': 'text/javascript; charset=utf-8',
  '.json': 'application/json; charset=utf-8',
  '.svg': 'image/svg+xml',
  '.png': 'image/png',
  '.jpg': 'image/jpeg',
  '.ico': 'image/x-icon',
  '.webmanifest': 'application/manifest+json',
  '.woff2': 'font/woff2',
};

/* ------------------------------------------------------- compression ---- */
const COMPRESSIBLE = /^(text\/|application\/(json|javascript|manifest)|image\/svg)/;
function pickEncoding(req, buf, type) {
  const accept = String(req.headers['accept-encoding'] || '');
  if (!COMPRESSIBLE.test(type)) return null;
  if (!buf || buf.length < 1024) return null;
  if (/\bbr\b/.test(accept)) {
    return { enc: 'br', fn: (b, cb) => zlib.brotliCompress(b, {
      params: { [zlib.constants.BROTLI_PARAM_QUALITY]: 5, [zlib.constants.BROTLI_PARAM_SIZE_HINT]: b.length },
    }, cb) };
  }
  if (/\bgzip\b/.test(accept)) {
    return { enc: 'gzip', fn: (b, cb) => zlib.gzip(b, { level: 6 }, cb) };
  }
  if (/\bdeflate\b/.test(accept)) {
    return { enc: 'deflate', fn: (b, cb) => zlib.deflate(b, { level: 6 }, cb) };
  }
  return null;
}

function writeBody(req, res, buf, type, extraHeaders, statusCode) {
  const code = statusCode || 200;
  const etag = '"' + crypto.createHash('sha1').update(buf).digest('base64url').slice(0, 20) + '"';
  const headers = Object.assign({
    'Content-Type': type,
    ETag: etag,
    'Vary': 'Accept-Encoding',
  }, extraHeaders || {});

  if (code === 200 && req.headers['if-none-match'] === etag) {
    res.writeHead(304, headers);
    res.end();
    return;
  }

  const c = pickEncoding(req, buf, type);
  if (!c) {
    headers['Content-Length'] = buf.length;
    res.writeHead(code, headers);
    res.end(req.method === 'HEAD' ? undefined : buf);
    return;
  }
  c.fn(buf, (err, out) => {
    if (err) { res.writeHead(500); res.end('compress error'); return; }
    headers['Content-Encoding'] = c.enc;
    headers['Content-Length'] = out.length;
    res.writeHead(code, headers);
    res.end(req.method === 'HEAD' ? undefined : out);
  });
}

function sendJson(req, res, code, obj, extraHeaders) {
  const body = Buffer.from(JSON.stringify(obj));
  writeBody(req, res, body, MIME['.json'], Object.assign({
    'Access-Control-Allow-Origin': '*',
    'Cache-Control': 'no-cache',
  }, extraHeaders || {}), code);
}

/* ---------------------------------------------------------------- helpers */
function fetchUpstream(url, options, timeoutMs = 20000) {
  return new Promise((resolve, reject) => {
    const u = new URL(url);
    const lib = u.protocol === 'https:' ? https : http;
    const req = lib.request(
      {
        method: (options && options.method) || 'GET',
        hostname: u.hostname,
        port: u.port || (u.protocol === 'https:' ? 443 : 80),
        path: u.pathname + u.search,
        headers: Object.assign(
          { 'User-Agent': 'okhttp/4.9.0', 'Accept': 'application/json', 'Accept-Encoding': 'gzip' },
          (options && options.headers) || {}
        ),
        timeout: timeoutMs,
      },
      (r) => {
        let stream = r;
        if (r.headers['content-encoding'] === 'gzip') stream = r.pipe(zlib.createGunzip());
        let data = '';
        stream.setEncoding('utf8');
        stream.on('data', (c) => { data += c; });
        stream.on('end', () => {
          if (r.statusCode >= 200 && r.statusCode < 300) {
            try { resolve(JSON.parse(data)); } catch (e) { reject(new Error('upstream JSON parse failed: ' + data.slice(0, 200))); }
          } else {
            reject(new Error('upstream ' + r.statusCode + ' for ' + url + ' :: ' + data.slice(0, 200)));
          }
        });
      }
    );
    req.on('timeout', () => { req.destroy(new Error('upstream timeout')); });
    req.on('error', reject);
    if (options && options.body) req.write(options.body);
    req.end();
  });
}

/* ------------------------------------------------------------------ cache */
const cache = new Map();
async function cached(key, ttlMs, producer) {
  const hit = cache.get(key);
  const now = Date.now();
  if (hit && now - hit.at < ttlMs) return hit.value;
  try {
    const value = await producer();
    cache.set(key, { at: now, value });
    return value;
  } catch (err) {
    if (hit) return hit.value;          // stale-on-error fallback
    throw err;
  }
}

const TTL_LONG = 6 * 60 * 60 * 1000;    // 6h  — static directory data
const TTL_SHORT = 60 * 1000;           // 1m  — geo lookups

/* ------------------------------------------------------------ upstream API */
async function getCityList() {
  return cached('city-list', TTL_LONG, () => fetchUpstream(API_BASE + 'city-list'));
}
async function getStationList() {
  return cached('police-station-list', TTL_LONG, () => fetchUpstream(API_BASE + 'police-station-list'));
}
async function getDistrictNumbers() {
  return cached('district-number-list', TTL_LONG, () => fetchUpstream(API_BASE + 'district-number-list'));
}
async function getEndPoints() {
  return cached('end-points', TTL_LONG, () => fetchUpstream(API_BASE + 'end-points'));
}
async function getNearby(lat, lng) {
  // Round to ~100m so nearby requests share a cache slot.
  const key = 'nearby:' + lat.toFixed(3) + ',' + lng.toFixed(3);
  return cached(key, TTL_SHORT, () =>
    fetchUpstream(API_BASE + 'police-station-locator', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ lat: String(lat), lng: String(lng) }),
    })
  );
}

/* ------------------------------------------------- normalise station data */
function flattenStations(raw) {
  const list = Array.isArray(raw) ? raw : (raw && raw.station_list) || [];
  const out = [];
  for (const city of list) {
    const district = city.cityName || city.cityname || city.district || 'Unknown';
    const cityId = city.cityId || city.cityid || '';
    const stations = city.station || city.stations || [];
    for (const st of stations) {
      out.push({
        id: String(st.stationId || st.stationid || ''),
        name: st.stationName || st.stationname || 'Police Station',
        district,
        cityId: String(cityId),
      });
    }
  }
  return out;
}

/* ==========================================================================
   HYDRATOR
   The `police-station-locator` endpoint returns full station records but only
   for stations inside a radius around the given point. To build a complete
   detail set we sweep the state: probe a point, take the coordinates the
   response returns, and probe again from the furthest uncovered station.
   The sweep is cached for the process lifetime so the upstream is hit once per
   boot, not once per user.
   ======================================================================== */
const detailPool = new Map();      // normalised name -> full station record
const detailPoolMulti = new Map(); // normalised name -> [records] (name collisions)
const detailVersion = new Map();  // "id|name" -> detail epoch when it was completed
let detailEpoch = 0;              // increments every time a station gains details
const hydrateState = {
  running: false, done: false, probes: 0, found: 0, total: 0,
  startedAt: null, finishedAt: null, error: null,
};

const norm = (s) => String(s == null ? '' : s)
  .toLowerCase().replace(/\s+/g, ' ').replace(/[^a-z0-9 ]/g, '').trim();

const SEED_POINTS = [
  [13.0827, 80.2707],  // Chennai
  [13.1147, 80.1088],  // Avadi
  [12.9229, 79.4550],  // Tambaram
  [12.8342, 79.7036],  // Chengalpattu
  [12.6819, 79.9888],  // Kanchipuram
  [11.0168, 76.9558],  // Coimbatore
  [11.0141, 76.9558],  // Coimbatore City
  [10.9601, 78.0766],  // Karur
  [9.9252, 78.1198],   // Madurai
  [10.7870, 79.1378],  // Thanjavur
  [8.7139, 77.7567],   // Tirunelveli
  [8.7642, 78.1348],   // Thoothukudi
  [8.0883, 77.5385],   // Kanyakumari
  [11.3410, 77.7172],  // Erode
  [12.9165, 79.1325],  // Vellore
  [12.2253, 79.0747],  // Tiruvannamalai
  [11.6643, 78.1460],  // Salem
  [11.7789, 78.1460],  // Salem City
  [12.5266, 78.2141],  // Krishnagiri
  [9.3639, 78.8395],   // Ramanathapuram
  [9.5680, 77.9620],   // Virudhunagar
  [11.7480, 79.7714],  // Cuddalore
  [11.1401, 79.0782],  // Ariyalur
  [11.7389, 78.9570],  // Kallakurichi
  [13.1871, 79.3714],  // Viluppuram
  [11.9280, 79.4500],  // Villupuram
  [10.3624, 77.9695],  // Dindigul
  [12.1211, 78.1583],  // Dharmapuri
  [10.3833, 78.8001],  // Pudukkottai
  [11.2189, 78.1677],  // Namakkal
  [8.9594, 77.3152],   // Tenkasi
  [12.9249, 79.3308],  // Ranipet
  [12.4996, 78.5678],  // Tirupathur
  [11.4064, 76.6932],  // Nilgiris
  [11.1018, 79.6555],  // Mayiladuthurai
  [10.7660, 79.8420],  // Nagapattinam
  [11.2342, 79.2058],  // Perambalur
  [10.7905, 78.7047],  // Tiruchirappalli
  [10.0104, 77.4777],  // Theni
  [13.1231, 79.9120],  // Tiruvallur
  [13.1283, 80.0751],  // Tiruvottiyur
];

function degDist(a, b) {  // rough degree distance, good enough for coverage
  const dx = a[0] - b[0], dy = a[1] - b[1];
  return Math.sqrt(dx * dx + dy * dy);
}

const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

async function hydrate() {
  if (hydrateState.running) return;
  hydrateState.running = true;
  hydrateState.done = false;
  hydrateState.error = null;
  hydrateState.startedAt = Date.now();
  hydrateState.probes = 0;
  detailPool.clear();
  detailPoolMulti.clear();
  mergedCache = null;

  const probed = [];
  const queue = SEED_POINTS.slice();

  try {
    const raw = await getStationList();
    hydrateState.total = flattenStations(raw).length;

    let guard = 0;
    while (queue.length && guard < 500) {
      guard++;
      const pt = queue.shift();
      if (probed.some((p) => degDist(p, pt) < 0.07)) continue;   // ~8 km, already covered
      probed.push(pt);
      hydrateState.probes++;

      let data;
      try {
        data = await fetchUpstream(API_BASE + 'police-station-locator', {
          method: 'POST',
          headers: { 'Content-Type': 'application/json' },
          body: JSON.stringify({ lat: String(pt[0]), lng: String(pt[1]) }),
        });
      } catch (e) {
        await sleep(1200);
        continue;
      }
      const list = (data && data.stationlist) || [];
      for (const s of list) {
        const nk = norm(s.stationname);
        if (!nk) continue;
        if (!detailPool.has(nk)) {
          detailPool.set(nk, s);
          hydrateState.found++;
          detailEpoch++;
          mergedCache = null;
        }
        if (!detailPoolMulti.has(nk)) detailPoolMulti.set(nk, []);
        const arr = detailPoolMulti.get(nk);
        if (!arr.some((x) => norm(x.stationdistrict) === norm(s.stationdistrict))) arr.push(s);

        const la = parseFloat(s.stationlat), ln = parseFloat(s.stationlng);
        if (isFinite(la) && isFinite(ln)) {
          const p = [la, ln];
          if (!probed.some((q) => degDist(q, p) < 0.10)) queue.push(p);
        }
      }
      await sleep(220);                    // be gentle with the public backend
    }
  } catch (err) {
    hydrateState.error = String(err && err.message ? err.message : err);
  }

  hydrateState.running = false;
  hydrateState.done = true;
  hydrateState.finishedAt = Date.now();
  mergedCache = null;
  console.log('[hydrate] done — probes=' + hydrateState.probes +
              ' detailed=' + detailPool.size + '/' + hydrateState.total +
              ' in ' + Math.round((hydrateState.finishedAt - hydrateState.startedAt) / 1000) + 's');
}

function lookupDetail(s) {
  const nk = norm(s.name || s.stationname);
  const dk = norm(s.district || s.stationdistrict);
  const exact = detailPool.get(nk);
  if (exact) {
    if (!dk || !norm(exact.stationdistrict) || norm(exact.stationdistrict) === dk) return exact;
  }
  const multi = detailPoolMulti.get(nk);
  if (multi && multi.length) {
    const hit = multi.find((x) => norm(x.stationdistrict) === dk);
    if (hit) return hit;
    if (multi.length === 1) return multi[0];
  }
  return exact || null;
}

/* Merged directory is rebuilt only when the detail pool actually changes. */
let mergedCache = null;
function mergedStations() {
  if (mergedCache) return mergedCache;
  const raw = flattenStations(cache.get('police-station-list') ? cache.get('police-station-list').value : []);
  mergedCache = raw.map((s) => {
    const full = lookupDetail(s);
    if (!full) return s;
    const key = s.id + '|' + s.name;
    if (!detailVersion.has(key)) detailVersion.set(key, detailEpoch);
    return {
      id: s.id, name: s.name, district: s.district, cityId: s.cityId,
      stationname: full.stationname, stationcity: full.stationcity,
      stationdistrict: full.stationdistrict || s.district, stationaddress: full.stationaddress,
      stationphoneno: full.stationphoneno, stationlat: full.stationlat, stationlng: full.stationlng,
    };
  });
  return mergedCache;
}

/* ------------------------------------------------------------- routing -- */
/* Free, key-less, open routing services. Valhalla gives real turn-by-turn
   maneuvers; OSRM is the fallback (geometry + step list). Both are proxied
   here so the browser never talks to them directly and results are cached. */
const VALHALLA = 'https://valhalla1.openstreetmap.de/route';
const OSRM = 'https://router.project-osrm.org/route/v1/driving';
const OSRM_FALLBACK = 'https://routing.openstreetmap.de/routed-car/route/v1/driving';
const OSRM_TABLE = 'https://router.project-osrm.org/table/v1/driving';
const OSRM_TABLE_FALLBACK = 'https://routing.openstreetmap.de/routed-car/table/v1/driving';

/* Straight-line distance (metres) — cheap pre-filter before the road matrix. */
function straightMetres(a, b) {
  const R = 6371000, toRad = (x) => (x * Math.PI) / 180;
  const dLat = toRad(b.lat - a.lat), dLng = toRad(b.lng - a.lng);
  const la1 = toRad(a.lat), la2 = toRad(b.lat);
  const h = Math.sin(dLat / 2) ** 2 + Math.cos(la1) * Math.cos(la2) * Math.sin(dLng / 2) ** 2;
  return 2 * R * Math.asin(Math.sqrt(h));
}

/* Road-distance matrix from one source to many candidates, in ONE request. */
async function roadDistanceMatrix(from, points) {
  const coords = [from].concat(points).map((p) => p.lng + ',' + p.lat).join(';');
  const tryUrl = async (base) => {
    const j = await fetchUpstreamJson(base + '/' + coords + '?sources=0&annotations=distance');
    if (!j || !j.distances || !j.distances[0]) throw new Error('table: no matrix');
    return j.distances[0];
  };
  try { return await tryUrl(OSRM_TABLE); }
  catch (e) { return await tryUrl(OSRM_TABLE_FALLBACK); }
}

/** Decode a Google/Valhalla encoded polyline into [lat,lng] pairs. */
function decodePolyline(str, precision) {
  const factor = Math.pow(10, precision === undefined ? 6 : precision);
  const out = [];
  let i = 0, lat = 0, lng = 0;
  while (i < str.length) {
    let b, shift = 0, res = 0;
    do { b = str.charCodeAt(i++) - 63; res |= (b & 0x1f) << shift; shift += 5; } while (b >= 0x20);
    lat += (res & 1) ? ~(res >> 1) : (res >> 1);
    shift = 0; res = 0;
    do { b = str.charCodeAt(i++) - 63; res |= (b & 0x1f) << shift; shift += 5; } while (b >= 0x20);
    lng += (res & 1) ? ~(res >> 1) : (res >> 1);
    out.push([lat / factor, lng / factor]);
  }
  return out;
}

function iconFor(instruction, type) {
  const s = String(instruction || '').toLowerCase();
  if (/arrive|destination/.test(s) || type === 4 || type === 5 || type === 6) return 'arrive';
  if (/roundabout/.test(s) || type === 12 || type === 13) return 'roundabout';
  if (/u-?turn|turn around/.test(s) || type === 14) return 'uturn';
  if (/merge/.test(s)) return 'merge';
  if (/left/.test(s)) return 'left';
  if (/right/.test(s)) return 'right';
  if (/walk/.test(s)) return 'walk';
  if (type === 1 || type === 2 || type === 3) return 'start';
  return 'straight';
}

async function routeValhalla(from, to, mode, lang) {
  const costing = mode === 'walk' ? 'pedestrian' : (mode === 'bike' ? 'bicycle' : 'auto');
  const body = {
    locations: [{ lat: from.lat, lon: from.lng }, { lat: to.lat, lon: to.lng }],
    costing: costing,
    directions_options: { units: 'kilometers', language: lang || 'en-US' },
  };
  const url = VALHALLA + '?json=' + encodeURIComponent(JSON.stringify(body));
  const j = await fetchUpstreamJson(url);
  if (!j || !j.trip || j.trip.status !== 0) throw new Error('valhalla: ' + (j && j.error));
  const leg = j.trip.legs[0];
  const shape = j.trip.shape || (leg && leg.shape) || '';
  const geometry = shape ? decodePolyline(shape, 6) : [];
  const steps = (leg.maneuvers || []).map((m) => ({
    type: iconFor(m.instruction, m.type),
    instruction: m.instruction || '',
    street: m.street_names || '',
    distance: Math.round(m.length || 0),
    time: Math.round((m.time || 0)),
    lat: m.lat, lng: m.lon,
  }));
  return {
    source: 'valhalla',
    distance: Math.round((j.trip.summary.length || 0) * 1000),
    duration: Math.round(j.trip.summary.time || 0),
    geometry,
    steps,
  };
}

async function routeOSRM(from, to, base) {
  const url = base + '/' + from.lng + ',' + from.lat + ';' + to.lng + ',' + to.lat +
    '?overview=full&geometries=geojson&steps=true';
  const j = await fetchUpstreamJson(url);
  const r = j && j.routes && j.routes[0];
  if (!r) throw new Error('osrm: no route');
  const steps = [];
  (r.legs || []).forEach((leg) => (leg.steps || []).forEach((s) => {
    const m = s.maneuver || {};
    const t = m.type;
    const instr = t === 'depart' ? 'Head ' + (m.modifier || 'out')
      : t === 'arrive' ? 'You have arrived'
      : t === 'turn' ? 'Turn ' + (m.modifier || '') + (s.name ? ' onto ' + s.name : '')
      : t === 'continue' ? 'Continue onto ' + (s.name || 'the road')
      : t === 'roundabout' ? 'Enter the roundabout and take the ' + (m.modifier || '') + ' exit'
      : t === 'merge' ? 'Merge onto ' + (s.name || 'the road')
      : t === 'new name' ? 'Continue onto ' + (s.name || 'the road')
      : (s.name || 'Continue');
    steps.push({
      type: iconFor(instr, t === 'arrive' ? 4 : 0),
      instruction: instr.charAt(0).toUpperCase() + instr.slice(1),
      street: s.name || '',
      distance: Math.round(s.distance || 0),
      time: Math.round(s.duration || 0),
      lat: m.location ? m.location[1] : null, lng: m.location ? m.location[0] : null,
    });
  }));
  return {
    source: 'osrm',
    distance: Math.round(r.distance || 0),
    duration: Math.round(r.duration || 0),
    geometry: (r.geometry && r.geometry.coordinates || []).map((c) => [c[1], c[0]]),
    steps,
  };
}

function fetchUpstreamJson(url) {
  return new Promise((resolve, reject) => {
    const u = new URL(url);
    const lib = u.protocol === 'https:' ? https : http;
    const req = lib.request({
      method: 'GET', hostname: u.hostname, port: u.port || 443,
      path: u.pathname + u.search,
      headers: { 'User-Agent': 'kaaval-uthavi-web/1.0 (public safety app)', 'Accept': 'application/json' },
      timeout: 25000,
    }, (r) => {
      let d = '';
      r.setEncoding('utf8');
      r.on('data', (c) => { d += c; });
      r.on('end', () => {
        if (r.statusCode >= 200 && r.statusCode < 300) {
          try { resolve(JSON.parse(d)); } catch (e) { reject(new Error('route JSON parse failed')); }
        } else reject(new Error('route upstream ' + r.statusCode));
      });
    });
    req.on('timeout', () => req.destroy(new Error('route timeout')));
    req.on('error', reject);
    req.end();
  });
}

/* ------------------------------------------------------------- static file */
const staticCache = new Map();   // path -> { body, mtime }
function readStatic(filePath) {
  const st = fs.statSync(filePath);
  const hit = staticCache.get(filePath);
  if (hit && hit.mtime === st.mtimeMs) return hit.body;
  const body = fs.readFileSync(filePath);
  staticCache.set(filePath, { mtime: st.mtimeMs, body });
  return body;
}

function serveStatic(req, res, urlPath) {
  let rel = decodeURIComponent(urlPath.split('?')[0]);
  if (rel === '/' || rel === '') rel = '/index.html';
  const filePath = path.join(PUBLIC_DIR, path.normalize(rel).replace(/^([/\\])+/, ''));
  if (!filePath.startsWith(PUBLIC_DIR)) {
    res.writeHead(403).end('Forbidden');
    return;
  }
  let body, ext;
  try {
    body = readStatic(filePath);
    ext = path.extname(filePath).toLowerCase();
  } catch (err) {
    // SPA fallback
    try {
      body = readStatic(path.join(PUBLIC_DIR, 'index.html'));
      ext = '.html';
    } catch (e2) { res.writeHead(404).end('Not found'); return; }
  }
  const type = MIME[ext] || 'application/octet-stream';
  // Static assets are content-hashed by the ?v= query, so cache them hard.
  const cc = (req.url || '').indexOf('?v=') >= 0 ? 'public, max-age=604800, immutable' : 'no-cache';
  writeBody(req, res, body, type, { 'Cache-Control': cc }, 200);
}

/* ----------------------------------------------------------------- router */
function parsePoint(s) {
  if (!s) return null;
  const m = String(s).split(',').map(Number);
  if (m.length !== 2 || !isFinite(m[0]) || !isFinite(m[1])) return null;
  if (Math.abs(m[0]) > 90 || Math.abs(m[1]) > 180) return null;
  return { lat: m[0], lng: m[1] };
}

const server = http.createServer(async (req, res) => {
  const url = new URL(req.url, 'http://' + (req.headers.host || 'localhost'));
  const p = url.pathname;

  if (req.method === 'OPTIONS') {
    res.writeHead(204, {
      'Access-Control-Allow-Origin': '*',
      'Access-Control-Allow-Methods': 'GET,POST,OPTIONS',
      'Access-Control-Allow-Headers': 'Content-Type',
    });
    res.end();
    return;
  }

  try {
    if (p === '/api/health') {
      return sendJson(req, res, 200, { ok: true, uptime: process.uptime(), cached: cache.size, epoch: detailEpoch });
    }

    if (p === '/api/cities') {
      return sendJson(req, res, 200, await getCityList());
    }

    if (p === '/api/stations') {
      await getStationList();
      const stations = mergedStations();
      if (!hydrateState.done && !hydrateState.running) hydrate();   // kick off the sweep
      return sendJson(req, res, 200, {
        total: stations.length,
        detailed: detailPool.size,
        epoch: detailEpoch,
        stations,
      });
    }

    // Delta endpoint: only the stations whose details are NEWER than ?v=<epoch>
    if (p === '/api/stations/delta') {
      await getStationList();
      const all = mergedStations();
      const since = parseInt(url.searchParams.get('v') || '0', 10) || 0;
      if (since >= detailEpoch) {
        return sendJson(req, res, 200, { version: detailEpoch, changed: [] });
      }
      const changed = [];
      for (const s of all) {
        if (s.stationlat == null) continue;
        const v = detailVersion.get(s.id + '|' + s.name) || 0;
        if (v > since) changed.push(s);
      }
      return sendJson(req, res, 200, { version: detailEpoch, changed });
    }

    if (p === '/api/hydrate') {
      return sendJson(req, res, 200, {
        running: hydrateState.running,
        done: hydrateState.done,
        probes: hydrateState.probes,
        found: hydrateState.found,
        total: hydrateState.total,
        error: hydrateState.error,
      });
    }

    if (p === '/api/districts') {
      return sendJson(req, res, 200, await getDistrictNumbers());
    }

    if (p === '/api/config') {
      return sendJson(req, res, 200, await getEndPoints());
    }

    if (p === '/api/nearby') {
      const lat = parseFloat(url.searchParams.get('lat'));
      const lng = parseFloat(url.searchParams.get('lng'));
      if (!isFinite(lat) || !isFinite(lng)) {
        return sendJson(req, res, 400, { error: 'lat and lng query params are required' });
      }
      const data = await getNearby(lat, lng);
      const stations = (data && data.stationlist) || [];
      return sendJson(req, res, 200, { msg: (data && data.msg) || '', count: stations.length, stations });
    }

    if (p === '/api/helplines') {
      const cfg = await getEndPoints().catch(() => ({}));
      return sendJson(req, res, 200, {
        emergency: [
          { label: 'All India Emergency', number: '112', note: 'National emergency response' },
          { label: 'Police Control Room', number: '100', note: 'Tamil Nadu / India' },
          { label: 'Ambulance', number: '108', note: 'Emergency medical services' },
          { label: 'Fire & Rescue', number: '101', note: 'Fire / rescue services' },
          { label: 'Women Helpline', number: '1091', note: 'Women & child safety' },
          { label: 'Cyber Crime Helpline', number: '1930', note: 'Financial cyber fraud' },
        ],
        offline: cfg.offlinemno || '7997700100',
        bitly: {
          sos: cfg.kavalansosbitlyurl,
          app: cfg.kaavaluthvibitlyurl,
          dial100: cfg.dial100bitlyurl,
        },
      });
    }

    if (p === '/api/route') {
      const from = parsePoint(url.searchParams.get('from'));
      const to = parsePoint(url.searchParams.get('to'));
      const mode = (url.searchParams.get('mode') || 'auto').slice(0, 12);
      const lang = (url.searchParams.get('lang') || 'en-US').slice(0, 10);
      if (!from || !to) {
        return sendJson(req, res, 400, { error: 'from=lat,lng and to=lat,lng are required' });
      }
      const key = 'route:' + from.lat.toFixed(5) + ',' + from.lng.toFixed(5) + '>' +
                  to.lat.toFixed(5) + ',' + to.lng.toFixed(5) + ':' + mode;
      try {
        const data = await cached(key, 10 * 60 * 1000, async () => {
          try {
            return await routeValhalla(from, to, mode, lang);
          } catch (e1) {
            try { return await routeOSRM(from, to, OSRM); }
            catch (e2) { return await routeOSRM(from, to, OSRM_FALLBACK); }
          }
        });
        return sendJson(req, res, 200, data);
      } catch (e) {
        return sendJson(req, res, 502, { error: 'routing failed: ' + String(e && e.message ? e.message : e) });
      }
    }

    /* Shortest ROAD route to the nearest police station.
       Straight-line "nearest" is NOT the same as the shortest road route, so we
       take the K closest by air, ask OSRM for their real road distances in one
       matrix request, and pick the true road-nearest. */
    if (p === '/api/nearest-route') {
      const from = parsePoint(url.searchParams.get('from'));
      const mode = (url.searchParams.get('mode') || 'auto').slice(0, 12);
      const lang = (url.searchParams.get('lang') || 'en-US').slice(0, 10);
      const k = Math.max(1, Math.min(25, parseInt(url.searchParams.get('k') || '8', 10) || 8));
      if (!from) return sendJson(req, res, 400, { error: 'from=lat,lng is required' });

      const all = mergedStations().filter((s) => isFinite(s.stationlat) && isFinite(s.stationlng));
      if (!all.length) return sendJson(req, res, 503, { error: 'station directory not ready' });

      const byAir = all
        .map((s) => ({ s, air: straightMetres(from, { lat: s.stationlat, lng: s.stationlng }) }))
        .sort((x, y) => x.air - y.air)
        .slice(0, k);

      let matrix = null, best = byAir[0];
      try {
        matrix = await roadDistanceMatrix(from, byAir.map((c) => ({ lat: c.s.stationlat, lng: c.s.stationlng })));
        let bestRoad = Infinity;
        byAir.forEach((c, i) => {
          const road = (matrix && matrix[i] != null) ? matrix[i] : c.air;
          c.road = road;
          if (road < bestRoad) { bestRoad = road; best = c; }
        });
      } catch (e) {
        byAir.forEach((c) => { c.road = c.air; });
      }

      const dest = { lat: best.s.stationlat, lng: best.s.stationlng };
      const key = 'route:' + from.lat.toFixed(5) + ',' + from.lng.toFixed(5) + '>' +
                  dest.lat.toFixed(5) + ',' + dest.lng.toFixed(5) + ':' + mode;
      let data;
      try {
        data = await cached(key, 10 * 60 * 1000, async () => {
          try { return await routeValhalla(from, dest, mode, lang); }
          catch (e1) {
            try { return await routeOSRM(from, dest, OSRM); }
            catch (e2) { return await routeOSRM(from, dest, OSRM_FALLBACK); }
          }
        });
      } catch (e) {
        return sendJson(req, res, 502, { error: 'routing failed: ' + String(e && e.message ? e.message : e) });
      }

      return sendJson(req, res, 200, {
        route: data,
        station: best.s,
        candidates: byAir.map((c) => ({
          stationId: c.s.id, name: c.s.name || c.s.stationname,
          district: c.s.district, air: Math.round(c.air), road: Math.round(c.road || c.air),
        })),
      });
    }

    return serveStatic(req, res, p);
  } catch (err) {
    return sendJson(req, res, 502, { error: String(err && err.message ? err.message : err) });
  }
});

server.keepAliveTimeout = 65000;
server.headersTimeout = 70000;

server.listen(PORT, HOST, () => {
  console.log('Kaaval Uthavi web  ->  http://localhost:' + PORT);
  console.log('upstream: ' + API_BASE);
  // Warm the detail pool in the background so the first visitor already sees
  // full station records (address / phone / map coordinates).
  getStationList().then(() => hydrate()).catch(() => {});
});
