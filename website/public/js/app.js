/* =============================================================================
   Kaaval Uthavi Web — app logic
   Data source: same ERSS / SOS_MEAP backend the Android app uses, proxied
   through server.js (upstream sends no CORS headers).
   ========================================================================== */

/* ------------------------------------------------------------- i18n ---- */
const I18N = {
  en: {
    appName: 'Kaaval Uthavi', appSub: 'Tamil Nadu Police — Station Directory & SOS',
    navNearby: 'Nearby', navAll: 'All Stations', navMap: 'Map',
    navDistricts: 'Districts', navServices: 'E-Services',
    sos: 'EMERGENCY SOS', allIndia: 'All India', police: 'Police',
    ambulance: 'Ambulance', fire: 'Fire',
    yourLocation: 'Your location', locIdle: 'Waiting for location permission…',
    locDenied: 'Location blocked — use manual coordinates or a district search.',
    locFound: 'Location acquired', locRestored: 'Last known location restored',
    useLocation: 'Use my location', liveTrack: 'Live track', liveTrackOn: 'Stop live track',
    manualCoords: 'Or enter coordinates', go: 'Go',
    nearbyStations: 'Nearest police stations', allStations: 'All police stations',
    allDistricts: 'All districts', search: 'Search by name, district, id…',
    mapTitle: 'Station map', recenter: 'Recenter', fitAll: 'Fit all',
    mapHint: 'Click a marker to open the station details.',
    districtHelplines: 'District helpline numbers',
    eservices: 'Tamil Nadu Police e-services',
    eservHint: 'All destinations below are the same live endpoints the Kaaval Uthavi Android app opens.',
    callStation: 'Call station', whatsapp: 'WhatsApp', directions: 'Directions',
    copyCoords: 'Copy coords',
    sosTitle: 'Send an emergency alert',
    sosHint: 'Share your live location with the police control room and your emergency contacts.',
    call112: 'Call 112 (All India emergency)', call100: 'Call 100 (Police control room)',
    shareWa: 'Share on WhatsApp', openMap: 'Open my location in Maps', shareSms: 'Share via SMS',
    km: 'km', m: 'm', nearest: 'NEAREST', away: 'away', noPhone: 'No public number listed',
    loading: 'Loading…', noResults: 'Nothing matched your search.',
    copied: 'Coordinates copied to clipboard', noLoc: 'Location not available yet.',
    district: 'District', city: 'City / area', address: 'Address', phone: 'Phone',
    stationId: 'Station ID', coords: 'Coordinates', distance: 'Distance', name: 'Name',
    landline: 'Landline', mobile: 'Mobile', allDistrictsCount: 'districts',
    stStations: 'Police stations', stDistricts: 'Districts',
    stNearby: 'Near you', stDetail: 'Details loaded',
    sortByDistance: 'Sort: distance', sortByName: 'Sort: name',
    noLocTitle: 'No location yet', noLocBody: 'Allow location access or type coordinates to find the nearest stations.',
    noResultTitle: 'No matches', noResultBody: 'Try a different name, district or station id.',
    withPhone: 'Has phone', noPhoneBadge: 'No phone',
    clearSearch: 'Clear search',
    routeTitle: 'Route to a police station', routeNearest: '🧭 Route to nearest station',
    clearRoute: 'Clear route', routeHere: '🧭 Route here', pickOnMap: '📍 Pick on map',
    showOnMap: '📍 Show on map',
    followMe: '🎯 Follow me', followStop: '⏹ Stop following',
    modeDrive: '🚗 Drive', modeWalk: '🚶 Walk', modeBike: '🚲 Bike',
    routing: 'Calculating route…', toStation: 'Destination', duration: 'Duration',
    arriveBy: 'Arrive by', via: 'Via', turnByTurn: 'Turn-by-turn', min: 'min',
    offRoute: 'You have left the route — recalculating…', followingNow: 'Following your live location',
    pickHint: 'Tap anywhere on the map to set your location', picked: 'Location set from map',
  },
  ta: {
    appName: 'காவல் உதவி', appSub: 'தமிழ்நாடு காவல்துறை — காவல் நிலையங்கள் & SOS',
    navNearby: 'அருகில்', navAll: 'அனைத்து நிலையங்கள்', navMap: 'வரைபடம்',
    navDistricts: 'மாவட்டங்கள்', navServices: 'இ-சேவைகள்',
    sos: 'அவசர SOS', allIndia: 'இந்தியா', police: 'காவல்',
    ambulance: 'ஆம்புலன்ஸ்', fire: 'தீயணைப்பு',
    yourLocation: 'உங்கள் இருப்பிடம்', locIdle: 'இருப்பிட அனுமதியைக் காத்திருக்கிறது…',
    locDenied: 'இருப்பிடம் மறுக்கப்பட்டது — கைமுறையாக உள்ளிடவும்.',
    locFound: 'இருப்பிடம் கிடைத்தது', locRestored: 'கடைசி இருப்பிடம் மீட்டமைக்கப்பட்டது',
    useLocation: 'என் இருப்பிடத்தைப் பயன்படுத்து', liveTrack: 'தொடர்ச்சி கண்காணிப்பு',
    liveTrackOn: 'நிறுத்து',
    manualCoords: 'அல்லது ஆயத்தொகைகளை உள்ளிடவும்', go: 'செல்',
    nearbyStations: 'அருகிலுள்ள காவல் நிலையங்கள்', allStations: 'அனைத்து காவல் நிலையங்கள்',
    allDistricts: 'அனைத்து மாவட்டங்கள்', search: 'பெயர், மாவட்டம், எண் மூலம் தேடு…',
    mapTitle: 'நிலைய வரைபடம்', recenter: 'மீண்டும் மையம்', fitAll: 'அனைத்தும்',
    mapHint: 'விவரங்களுக்கு அடையாளத்தைத் தட்டவும்.',
    districtHelplines: 'மாவட்ட உதவி எண்கள்',
    eservices: 'தமிழ்நாடு காவல்துறை இ-சேவைகள்',
    eservHint: 'கீழே உள்ள அனைத்து இலக்குகளும் காவல் உதவி Android செயலியில் திறக்கப்படும் சேவைகளே.',
    callStation: 'நிலையத்தை அழை', whatsapp: 'வாட்ஸ்ஆப்', directions: 'வழி',
    copyCoords: 'ஆயத்தொகை நகலெடு',
    sosTitle: 'அவசர அறிவிப்பு அனுப்பு',
    sosHint: 'உங்கள் இருப்பிடத்தை காவல் கட்டுப்பாட்டு அறை மற்றும் அவசர தொடர்புகளுக்கு பகிர்.',
    call112: '112 அழை (இந்தியா அவசரம்)', call100: '100 அழை (காவல் கட்டுப்பாட்டு அறை)',
    shareWa: 'வாட்ஸ்ஆபில் பகிர்', openMap: 'வரைபடத்தில் என் இருப்பிடம்', shareSms: 'SMS மூலம் பகிர்',
    km: 'கி.மீ', m: 'மீ', nearest: 'அருகில்', away: 'தொலைவில்', noPhone: 'பொதுவான எண் இல்லை',
    loading: 'ஏற்றுகிறது…', noResults: 'தேடலுக்கு ஏதும் பொருந்தவில்லை.',
    copied: 'ஆயத்தொகை நகலெடுக்கப்பட்டது', noLoc: 'இருப்பிடம் இன்னும் கிடைக்கவில்லை.',
    district: 'மாவட்டம்', city: 'பகுதி', address: 'முகவரி', phone: 'தொலைபேசி',
    stationId: 'நிலைய எண்', coords: 'ஆயத்தொகை', distance: 'தூரம்', name: 'பெயர்',
    landline: 'நிலைந்தி', mobile: 'கைபேசி', allDistrictsCount: 'மாவட்டங்கள்',
    stStations: 'காவல் நிலையங்கள்', stDistricts: 'மாவட்டங்கள்',
    stNearby: 'அருகில்', stDetail: 'விவரங்கள் ஏற்றப்பட்டது',
    sortByDistance: 'வரிசை: தூரம்', sortByName: 'வரிசை: பெயர்',
    noLocTitle: 'இருப்பிடம் இல்லை', noLocBody: 'இருப்பிட அனுமதியை வழங்கவும் அல்லது ஆயத்தொகைகளை உள்ளிடவும்.',
    noResultTitle: 'பொருத்தம் இல்லை', noResultBody: 'வேறு பெயர், மாவட்டம் அல்லது எண் மூலம் முயற்சிக்கவும்.',
    withPhone: 'தொலைபேசி உள்ளது', noPhoneBadge: 'தொலைபேசி இல்லை',
    clearSearch: 'தேடலை அழி',
    routeTitle: 'காவல் நிலையத்திற்கு வழி', routeNearest: '🧭 அருகிலுள்ள நிலையத்திற்கு வழி',
    clearRoute: 'வழியை அழி', routeHere: '🧭 இங்கே வழி', pickOnMap: '📍 வரைபடத்தில் தேர்ந்தெடு',
    showOnMap: '📍 வரைபடத்தில் காட்டு',
    followMe: '🎯 என்னைப் பின்பற்று', followStop: '⏹ பின்பற்றுவதை நிறுத்து',
    modeDrive: '🚗 வாகனம்', modeWalk: '🚶 நடகை', modeBike: '🚲 சைக்கிள்',
    routing: 'வழி கணக்கிடப்படுகிறது…', toStation: 'இலக்கு', duration: 'நேரம்',
    arriveBy: 'வந்து சேரும் நேரம்', via: 'வழி', turnByTurn: 'திருப்பு வழிகாட்டல்', min: 'நிமிடம்',
    offRoute: 'நீங்கள் வழியிலிருந்து விலகியுள்ளீர்கள் — மீண்டும் கணக்கிடுகிறது…',
    followingNow: 'உங்கள் நேரடி இருப்பிடம் பின்பற்றப்படுகிறது',
    pickHint: 'உங்கள் இருப்பிடத்தை அமைக்க வரைபடத்தில் எங்கும் தட்டவும்', picked: 'வரைபடத்திலிருந்து இருப்பிடம் அமைக்கப்பட்டது',
  },
};

const state = {
  lang: (localStorage.getItem('kv_lang') || 'en'),
  theme: localStorage.getItem('kv_theme') || 'dark',
  tab: 'nearby',
  all: [],
  districts: [],
  nearby: [],
  detailByKey: {},
  byName: {},
  detailedCount: -1,
  renderGen: 0,
  sortMode: 'distance',
  user: null,          // { lat, lng, acc }
  watchId: null,
  followId: null,
  map: null,
  layer: null,
  meMarker: null,
  selected: null,
  mergedVersion: 0,
  stationSig: '',
  stationLayer: null,
  markerObjs: [],
  hlMarker: null,
};

/* ------------------------------------------------------------- helpers -- */
const $ = (s, r = document) => r.querySelector(s);
const $$ = (s, r = document) => Array.from(r.querySelectorAll(s));

function t(key) { return (I18N[state.lang] && I18N[state.lang][key]) || I18N.en[key] || key; }

function esc(s) {
  return String(s == null ? '' : s).replace(/[&<>"']/g, (c) =>
    ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
}

function toast(msg) {
  const el = $('#toast');
  el.textContent = msg;
  el.hidden = false;
  clearTimeout(el._t);
  el._t = setTimeout(() => { el.hidden = true; }, 2600);
}

function haversine(a, b) {          // metres
  const R = 6371000, toRad = (x) => (x * Math.PI) / 180;
  const dLat = toRad(b.lat - a.lat), dLng = toRad(b.lng - a.lng);
  const la1 = toRad(a.lat), la2 = toRad(b.lat);
  const h = Math.sin(dLat / 2) ** 2 + Math.cos(la1) * Math.cos(la2) * Math.sin(dLng / 2) ** 2;
  return 2 * R * Math.asin(Math.sqrt(h));
}

function fmtDist(m) {
  if (m == null || !isFinite(m)) return '—';
  if (m < 950) return Math.round(m / 10) * 10 + ' ' + t('m');
  return (m / 1000).toFixed(m < 9500 ? 2 : 1) + ' ' + t('km');
}

function tier(m) {
  if (m == null) return '';
  if (m < 1000) return 'tier1';
  if (m < 3000) return 'tier2';
  if (m < 10000) return 'tier3';
  return 'tierfar';
}

function fmtPhone(p) {
  if (!p) return '';
  const s = String(p).replace(/[^\d+]/g, '');
  if (s.length === 10) return '+91 ' + s;
  return p;
}

const inflight = new Map();
async function api(path) {
  if (inflight.has(path)) return inflight.get(path);
  const p = (async () => {
    const r = await fetch(path, { headers: { Accept: 'application/json' } });
    if (!r.ok) throw new Error('HTTP ' + r.status);
    return r.json();
  })();
  inflight.set(path, p);
  try { return await p; } finally { inflight.delete(path); }
}

function debounce(fn, ms) {
  let id;
  return (...a) => { clearTimeout(id); id = setTimeout(() => fn(...a), ms); };
}

/* ------------------------------------------------------------ i18n apply */
function applyI18n() {
  document.documentElement.setAttribute('lang', state.lang);
  document.documentElement.setAttribute('data-theme', state.theme);
  $$('[data-i18n]').forEach((el) => { el.textContent = t(el.dataset.i18n); });
  $$('[data-i18n-ph]').forEach((el) => { el.placeholder = t(el.dataset.i18nPh); });
  $('#langBtn').textContent = state.lang === 'en' ? 'தமிழ்' : 'EN';
  $('#sosBtn').querySelector('.soslabel').textContent = t('sos');
  $('#clearSearch').title = t('clearSearch');
  $('#clearDistSearch').title = t('clearSearch');
  $('#sortBtn').textContent = state.sortMode === 'distance' ? t('sortByDistance') : t('sortByName');
  renderAll();
}

function renderAll() {
  renderAllList();
  renderNearby();
  renderDistricts();
  renderServices();
  renderQuickDials();
  renderChips();
  updateStats();
  updateSosLinks();
}

/* ---------------------------------------------------------------- render */
function skeletonRows(n) {
  return Array.from({ length: n }, () =>
    '<div class="skel"><div class="sico"></div><div class="smain"><div class="sline w1"></div><div class="sline w2"></div></div><div class="sdist"></div></div>'
  ).join('');
}

function stationRow(st, distance) {
  const phone = st.stationphoneno && String(st.stationphoneno).trim();
  const name = esc(st.stationname || st.name || 'Police Station');
  const district = st.stationdistrict || st.district || '';
  const city = st.stationcity || '';
  const sub = esc([city, district].filter(Boolean).join(' • ') || '—');
  const dist = distance != null
    ? `<div class="stdist"><b>${fmtDist(distance)}</b><small>${esc(t('away'))}</small></div>`
    : '';
  const badge = `<span class="phonebadge ${phone ? '' : 'none'}">${phone ? '☎' : '—'}</span>`;
  return `<button class="stitem ${tier(distance)}" data-station='${esc(JSON.stringify(st))}'>
    <div class="sticon">🏛️</div>
    <div class="stmain">
      <div class="stname">${name}</div>
      <div class="stsub">${sub}</div>
    </div>
    ${badge}
    ${dist}
  </button>`;
}

function renderAllList() {
  const box = $('#allList');
  const q = ($('#searchBox').value || '').trim().toLowerCase();
  const d = $('#districtFilter').value;
  let list = state.all;
  if (d) list = list.filter((s) => s.district === d);
  if (q) {
    list = list.filter((s) =>
      (s.name || '').toLowerCase().includes(q) ||
      (s.district || '').toLowerCase().includes(q) ||
      String(s.id || '').includes(q));
  }
  $('#allCount').textContent = list.length + ' / ' + state.all.length;
  $('#clearSearch').hidden = !($('#searchBox').value || '').length;
  if (!list.length) {
    box.innerHTML = `<div class="empty"><b>${esc(t('noResultTitle'))}</b>${esc(t('noResultBody'))}</div>`;
    return;
  }
  // Render in chunks so 1500+ rows never blocks the main thread.
  const CHUNK = 200;
  const gen = ++state.renderGen;
  box.innerHTML = list.slice(0, CHUNK).map((s) => stationRow(s, null)).join('');
  const rest = list.slice(CHUNK);
  if (rest.length) {
    const loadMore = () => {
      if (gen !== state.renderGen) return;      // a newer render replaced us
      const take = rest.splice(0, CHUNK);
      box.insertAdjacentHTML('beforeend', take.map((s) => stationRow(s, null)).join(''));
      if (rest.length) setTimeout(loadMore, 0);
    };
    setTimeout(loadMore, 0);
  }
}

function renderNearby() {
  const box = $('#nearbyList');
  if (!state.nearby.length) {
    $('#nearbyCount').textContent = '0';
    box.innerHTML = state.user
      ? `<div class="empty"><b>${esc(t('noResultTitle'))}</b>${esc(t('noResultBody'))}</div>`
      : `<div class="empty"><b>${esc(t('noLocTitle'))}</b>${esc(t('noLocBody'))}</div>`;
    return;
  }
  let list = state.nearby.slice();
  if (state.sortMode === 'name') {
    list.sort((a, b) => (a.stationname || '').localeCompare(b.stationname || ''));
  }
  $('#nearbyCount').textContent = list.length;
  box.innerHTML = list.map((s) => stationRow(s, s._dist)).join('');
}

function renderDistricts() {
  const box = $('#distList');
  const q = ($('#distSearch').value || '').trim().toLowerCase();
  let list = state.districts;
  if (q) list = list.filter((d) => (d.districtname || '').toLowerCase().includes(q));
  $('#distCount').textContent = list.length + ' ' + t('allDistrictsCount');
  $('#clearDistSearch').hidden = !($('#distSearch').value || '').length;
  if (!list.length) {
    box.innerHTML = `<div class="empty"><b>${esc(t('noResultTitle'))}</b>${esc(t('noResultBody'))}</div>`;
    return;
  }
  box.innerHTML = list.map((d) => {
    const land = d.landline1 ? fmtPhone(d.landline1) : '';
    const mob = d.mobile ? fmtPhone(d.mobile) : '';
    const callNum = d.landline1 || d.mobile || '';
    return `<div class="stitem" style="cursor:default">
      <div class="sticon">☎️</div>
      <div class="stmain">
        <div class="stname">${esc(d.districtname)}</div>
        <div class="stsub">${esc(land)}${land && mob ? ' &nbsp;•&nbsp; ' : ''}${esc(mob)}</div>
      </div>
      ${callNum ? `<a class="btn small" href="tel:${esc(callNum)}">📞 ${esc(t('callStation'))}</a>` : ''}
    </div>`;
  }).join('');
}

/* E-services — every URL is taken from the decompiled Android app */
const SERVICES = [
  { icon: '🚨', name: 'Cyber Crime Portal', note: 'cybercrime.gov.in — report online fraud', url: 'https://cybercrime.gov.in/Webform/crmcondi.aspx' },
  { icon: '📄', name: 'FIR Status Check', note: 'CCTNS FIR status', url: 'https://eservices.tnpolice.gov.in/CCTNSNICSDC/FIRStatusCheck?6' },
  { icon: '⚖️', name: 'CSR Status Check', note: 'CCTNS CSR status', url: 'https://eservices.tnpolice.gov.in/CCTNSNICSDC/CSRStatusCheck?2' },
  { icon: '🚗', name: 'Stolen Vehicle Complaint', note: 'Citizen vehicle services', url: 'https://eservices.tnpolice.gov.in/CCTNSNICSDC/CitizenVehicleHome?1' },
  { icon: '📓', name: 'Lost Document Report', note: 'CCTNS lost document', url: 'https://eservices.tnpolice.gov.in/CCTNSNICSDC/wicket/page?4' },
  { icon: '🪪', name: 'Police Verification (PVS)', note: 'Apply / verify / status', url: 'https://eservices.tnpolice.gov.in/CCTNSNICSDC/NewRegister?2' },
  { icon: '🧾', name: 'Complaint Registration', note: 'CCTNS citizen complaint', url: 'https://eservices.tnpolice.gov.in/CCTNSNICSDC/ComplaintRegistrationPage?0' },
  { icon: '🛣️', name: 'Traffic & E-Challan', note: 'Parivahan accused challan', url: 'https://echallan.parivahan.gov.in/index/accused-challan' },
  { icon: '🏛️', name: 'TN Police Services Portal', note: 'eservices.tnpolice.gov.in', url: 'https://eservices.tnpolice.gov.in/CCTNSNICSDC/Index?0' },
  { icon: '📱', name: '112 India App', note: 'Pan-India emergency app', url: 'https://play.google.com/store/apps/details?id=in.cdac.ners.psa.mobile.android.national' },
  { icon: '🧑‍💻', name: 'TN Police Citizen Services', note: 'Companion citizen app', url: 'https://play.google.com/store/apps/details?id=com.phonegap.TNPoliceCitizenServices' },
  { icon: '🔒', name: 'Privacy Policy', note: 'Kaaval Uthavi', url: 'https://appkvl.spmcrdial100.in/privacypolicy/' },
  { icon: '📘', name: 'Facebook — TN Police', note: 'tnpoliceofficial', url: 'https://www.facebook.com/tnpoliceofficial' },
  { icon: '📸', name: 'Instagram — TN Police', note: 'tnpoliceofficial', url: 'https://instagram.com/tnpoliceofficial' },
  { icon: '🐦', name: 'X / Twitter — TN Police', note: 'tnpoliceoffl', url: 'https://twitter.com/tnpoliceoffl' },
  { icon: '▶️', name: 'YouTube — TN Police', url: 'https://www.youtube.com/c/TNPOLICEOFFICIAL' },
  { icon: '💬', name: 'WhatsApp — Dial 100', note: 'tnpdial100', url: 'https://www.facebook.com/tnpdial100' },
];

function renderServices() {
  $('#serviceGrid').innerHTML = SERVICES.map((s) => `
    <a class="svc" href="${esc(s.url)}" target="_blank" rel="noopener">
      <div class="ic">${s.icon}</div>
      <div><b>${esc(s.name)}</b><small>${esc(s.note)}</small></div>
    </a>`).join('');
}

const QUICK = [
  { n: '112', l: 'allIndia' }, { n: '100', l: 'police' },
  { n: '108', l: 'ambulance' }, { n: '101', l: 'fire' },
];
function renderQuickDials() {
  $('#quickdials').innerHTML = QUICK.map((q) =>
    `<a class="qd" href="tel:${q.n}"><b>${q.n}</b><small>${esc(t(q.l))}</small></a>`).join('');
}

function renderChips() {
  const row = $('#chipRow');
  const districts = Array.from(new Set(state.all.map((s) => s.district).filter(Boolean))).sort();
  if (!districts.length) { row.hidden = true; return; }
  row.hidden = false;
  const sel = $('#districtFilter').value;
  row.innerHTML = districts.slice(0, 24).map((d) =>
    `<button class="chip ${sel === d ? 'is-on' : ''}" data-district="${esc(d)}">${esc(d)}</button>`).join('');
}

function updateStats() {
  $('#stStations').textContent = state.all.length ? state.all.length.toLocaleString() : '—';
  $('#stDistricts').textContent = state.districts.length ? state.districts.length : '—';
  $('#stNearby').textContent = state.nearby.length ? state.nearby.length : '—';
  const d = state.all.filter((s) => s.stationlat != null).length;
  $('#stDetail').textContent = state.all.length ? d + '/' + state.all.length : '—';
}

/* ------------------------------------------------------------- geolocation */
function setUser(lat, lng, acc) {
  state.user = { lat, lng, acc };
  $('#latVal').textContent = lat.toFixed(6);
  $('#lngVal').textContent = lng.toFixed(6);
  $('#accVal').textContent = acc != null ? Math.round(acc) + ' m' : '—';
  const s = $('#locStatus');
  s.textContent = t('locFound');
  s.className = 'locstatus ok';
  $('#manLat').value = lat.toFixed(6);
  $('#manLng').value = lng.toFixed(6);
  try { localStorage.setItem('kv_loc', JSON.stringify({ lat, lng, acc })); } catch (e) {}
  updateSosLinks();
  drawMe();
}

function restoreUser() {
  try {
    const raw = localStorage.getItem('kv_loc');
    if (!raw) return false;
    const p = JSON.parse(raw);
    if (!isFinite(p.lat) || !isFinite(p.lng)) return false;
    setUser(p.lat, p.lng, p.acc || null);
    $('#locStatus').textContent = t('locRestored');
    return true;
  } catch (e) { return false; }
}

function locate() {
  const s = $('#locStatus');
  if (!navigator.geolocation) { s.textContent = t('locDenied'); s.className = 'locstatus err'; return; }
  s.textContent = t('locIdle'); s.className = 'locstatus';
  navigator.geolocation.getCurrentPosition(
    (p) => {
      const c = acceptFix(p);
      applyFix(c);
      findNearby();
    },
    () => {
      // Denied (or the prompt is still open) — keep a location we already have.
      if (state.user) { s.textContent = t('locFound'); s.className = 'locstatus ok'; return; }
      s.textContent = t('locDenied'); s.className = 'locstatus err';
    },
    { enableHighAccuracy: true, maximumAge: 0, timeout: 15000 }
  );
}

function watch() {
  if (state.watchId !== null) {
    navigator.geolocation.clearWatch(state.watchId);
    state.watchId = null;
    $('#watchBtn').textContent = t('liveTrack');
    $('#watchBtn').classList.remove('is-on');
    return;
  }
  if (!navigator.geolocation) return;
  state.watchId = navigator.geolocation.watchPosition(
    (p) => { setUser(p.coords.latitude, p.coords.longitude, p.coords.accuracy); findNearby(); },
    () => {},
    { enableHighAccuracy: true, timeout: 20000, maximumAge: 5000 }
  );
  $('#watchBtn').textContent = t('liveTrackOn');
  $('#watchBtn').classList.add('is-on');
}

/* --------------------------------------------------------------- nearby */
let nearbySeq = 0;
async function findNearby() {
  if (!state.user) return;
  const seq = ++nearbySeq;
  const box = $('#nearbyList');
  if (!state.nearby.length) box.innerHTML = skeletonRows(5);
  try {
    const { lat, lng } = state.user;
    const data = await api(`/api/nearby?lat=${lat.toFixed(6)}&lng=${lng.toFixed(6)}`);
    if (seq !== nearbySeq) return;              // a newer request won
    const list = (data.stations || []).map((s) => {
      const slat = parseFloat(s.stationlat), slng = parseFloat(s.stationlng);
      return Object.assign({}, s, {
        _dist: isFinite(slat) && isFinite(slng) ? haversine({ lat, lng }, { lat: slat, lng: slng }) : null,
        stationlat: slat, stationlng: slng,
      });
    }).sort((a, b) => (a._dist == null ? 1e12 : a._dist) - (b._dist == null ? 1e12 : b._dist));
    state.nearby = list;
    list.forEach((s) => { state.detailByKey[detailKey(s)] = s; });
    renderNearby();
    updateStats();
    drawStations(list);
    if (state.map && state.tab === 'map' && list.length) fitTo(list);
  } catch (e) {
    if (seq !== nearbySeq) return;
    box.innerHTML = `<div class="empty"><b>⚠ ${esc(t('loading'))}</b>${esc(String(e.message || e))}</div>`;
  }
}

/* ------------------------------------------------------------------ map */
function initMap() {
  if (state.map || typeof L === 'undefined') return;
  state.map = L.map('map', { zoomControl: true, attributionControl: true, preferCanvas: true })
    .setView([11.5, 78.4], 6);
  L.tileLayer('https://tile.openstreetmap.org/{z}/{x}/{y}.png', {
    maxZoom: 19, attribution: '&copy; OpenStreetMap contributors',
  }).addTo(state.map);
  state.layer = L.layerGroup().addTo(state.map);
  state.map.whenReady(() => {
    const sk = $('#mapSkeleton');
    if (sk) { sk.classList.add('gone'); setTimeout(() => sk.remove(), 320); }
  });
  state.map.on('click', (e) => {
    if (!route.picking) return;
    route.picking = false;
    $('#pickBtn').classList.remove('is-on');
    const hint = $('#pickHint'); if (hint) hint.remove();
    setUser(e.latlng.lat, e.latlng.lng, null);
    $('#locStatus').textContent = t('picked');
    findNearby();
    toast(t('picked'));
  });
  drawMe();                                   // in case the location was set first
  setTimeout(() => { state.map && state.map.invalidateSize(); }, 140);
}

function drawMe() {
  if (!state.map || !state.user) return;
  if (state.meMarker) state.map.removeLayer(state.meMarker);
  // DOM divIcon (not canvas) so the pulse animation actually renders.
  const icon = L.divIcon({
    className: '', iconSize: [22, 22], iconAnchor: [11, 11], popupAnchor: [0, -12],
    html: '<div class="me-pin"></div>',
  });
  state.meMarker = L.marker([state.user.lat, state.user.lng], { icon, zIndexOffset: 1000, interactive: false })
    .addTo(state.map);
  state.meMarker.bindPopup('🧍 ' + t('yourLocation'));
}

function drawStations(list) {
  if (!state.map) return;
  // Only rebuild the layer when the actual set changed — otherwise every GPS
  // tick would clear and re-create 75+ canvas markers and the map would
  // stutter while zooming.
  const sig = list.map((s) => s.stationid || s.name).join('|');
  if (sig === state.stationSig) { state.stationLayer = list; return; }
  state.stationSig = sig;
  state.stationLayer = list;
  state.layer.clearLayers();
  state.markerObjs = [];
  list.forEach((s) => {
    if (!isFinite(s.stationlat) || !isFinite(s.stationlng)) return;
    const m = L.circleMarker([s.stationlat, s.stationlng], {
      radius: 7, color: '#0b1220', weight: 2, fillColor: '#2f6df6', fillOpacity: 0.95,
    });
    m.on('click', () => { m.closePopup(); openStation(s); });
    m.addTo(state.layer);
    state.markerObjs.push(m);
  });
}

function fitTo(list) {
  if (!state.map || !list.length) return;
  const pts = list.filter((s) => isFinite(s.stationlat)).map((s) => [s.stationlat, s.stationlng]);
  if (state.user) pts.unshift([state.user.lat, state.user.lng]);
  if (!pts.length) return;
  state.map.fitBounds(L.latLngBounds(pts).pad(0.15));
}

/* --------------------------------------------------------- station modal */
function detailKey(st) {
  return ((st.stationname || st.name || '') + '|' + (st.stationdistrict || st.district || '')).toLowerCase().trim();
}

function enrich(st) {
  // The locator response has no station id — back-fill it from the directory.
  if (!st.stationid && !st.id) {
    const d = state.byName && state.byName[detailKey(st)];
    if (d) { st = Object.assign({}, st, { stationid: d.id, id: d.id }); }
  }
  if (st.stationlat != null && st.stationphoneno != null) return st;
  const full = state.detailByKey && state.detailByKey[detailKey(st)];
  return full ? Object.assign({}, full, st) : st;
}

function districtInfo(name) {
  return state.districts.find((d) => (d.districtname || '').toLowerCase() === String(name || '').toLowerCase());
}

function openStation(raw) {
  const st = enrich(raw);
  state.selected = st;
  const name = st.stationname || st.name || 'Police Station';
  const district = st.stationdistrict || st.district || '';
  const dist = st._dist != null ? fmtDist(st._dist) : '—';
  $('#smTitle').textContent = name;
  $('#smMeta').textContent = [st.stationcity, district].filter(Boolean).join(' • ') || '—';

  const phone = st.stationphoneno && String(st.stationphoneno).trim();
  const di = districtInfo(district);
  const rows = [
    [t('name'), name],
    [t('district'), district || '—'],
    [t('city'), st.stationcity || '—'],
    [t('address'), st.stationaddress || '—'],
    [t('phone'), phone ? fmtPhone(phone) : (di ? fmtPhone(di.landline1 || di.mobile) : t('noPhone'))],
  ];
  if (di) {
    rows.push([t('landline'), di.landline1 ? fmtPhone(di.landline1) : '—']);
    rows.push([t('mobile'), di.mobile ? fmtPhone(di.mobile) : '—']);
  }
  rows.push([t('stationId'), st.stationid || st.id || '—']);  rows.push([t('coords'), isFinite(st.stationlat) ? `${st.stationlat.toFixed(6)}, ${st.stationlng.toFixed(6)}` : '—']);
  rows.push([t('distance'), dist]);
  $('#smBody').innerHTML = rows.map(([k, v]) =>
    `<div class="kv"><div class="k">${esc(k)}</div><div class="v">${esc(v)}</div></div>`).join('');

  const callNum = phone || (di && (di.landline1 || di.mobile)) || '100';
  const call = $('#smCall');
  call.href = 'tel:' + callNum;
  call.classList.toggle('ghost', !phone);

  const gmap = isFinite(st.stationlat)
    ? `https://www.google.co.in/maps/search/?api=1&query=${st.stationlat},${st.stationlng}`
    : `https://www.google.co.in/maps/search/?api=1&query=${encodeURIComponent(name + ' ' + (st.stationcity || '') + ' ' + district)}`;
  $('#smDir').href = gmap;
  $('#smWa').href = `https://api.whatsapp.com/send?text=${encodeURIComponent(
    'Hi, I am in Emergency. I need Police Help\n' + name + ' — ' + (st.stationaddress || st.stationcity || '') + '\n' + gmap)}`;

  $('#stationModal').hidden = false;
}

function closeModals() { $('#stationModal').hidden = true; $('#sosModal').hidden = true; }

/* ----------------------------------------------------------- SOS helpers */
function updateSosLinks() {
  const u = state.user;
  const maps = u
    ? `https://www.google.co.in/maps/search/?api=1&query=${u.lat},${u.lng}`
    : 'https://www.google.co.in/maps';
  const msg = 'Hi, I am in Emergency. I need Police Help';
  $('#sosMap').href = maps;
  $('#sosWa').href = `https://api.whatsapp.com/send?text=${encodeURIComponent(msg + (u ? '\n' + maps : ''))}`;
  $('#sosSms').href = `sms:100?body=${encodeURIComponent(msg + (u ? '\n' + maps : ''))}`;
}

/* --------------------------------------------------------- hydration poll */
async function pollHydration() {
  try {
    const h = await api('/api/hydrate');
    const bar = $('#hydrateBar');
    if (h.done && h.found >= h.total) {
      bar.hidden = true;
      await refreshStations();
      return;
    }
    bar.hidden = false;
    const pct = h.total ? Math.min(100, Math.round((h.found / h.total) * 100)) : 0;
    $('#hbarFill').style.width = pct + '%';
    $('#hbarTxt').textContent = `Loading full station details… ${h.found}/${h.total} (${pct}%)`;
    if (h.found !== state.detailedCount) {
      state.detailedCount = h.found;
      await refreshStations();
    }
  } catch (e) { /* ignore */ }
  setTimeout(pollHydration, 4000);
}

/* Only pull the changed rows — never re-download the whole 400 KB directory. */
async function refreshStations() {
  try {
    const d = await api('/api/stations/delta?v=' + state.mergedVersion);
    if (!d.changed || !d.changed.length) { state.mergedVersion = d.version; updateStats(); return; }
    state.mergedVersion = d.version;
    const byKey = {};
    state.all.forEach((s) => { byKey[s.id + '|' + s.name] = s; });
    d.changed.forEach((c) => {
      const k = c.id + '|' + c.name;
      if (byKey[k]) Object.assign(byKey[k], c);
      state.detailByKey[detailKey(c)] = c;
    });
    renderAllList();
    updateStats();
  } catch (e) { /* ignore */ }
}

/* ==========================================================================
   ROUTING  (free, key-less: Valhalla primary, OSRM fallback via the server)
   ========================================================================== */
const route = {
  data: null,          // { distance, duration, geometry, steps, source }
  dest: null,          // destination station object
  layer: null,         // polyline layer
  destMarker: null,
  startMarker: null,
  picking: false,      // "pick my location on the map" mode
  following: false,    // follow-me mode
  lastRequest: 0,
  offRoute: false,
  recalcTimer: null,
};

const STEP_ICON = {
  start: '▶️', straight: '⬆️', left: '↰', right: '↱', uturn: '↩️',
  merge: '⤴️', roundabout: '↻', arrive: '🏁', walk: '🚶', 'merge-left': '↰',
};

const OFFROUTE_M = 120;   // metres of drift before we call it "off route"

function nearestStation(lat, lng) {
  let best = null, bd = Infinity;
  for (const s of state.all) {
    if (!isFinite(s.stationlat) || !isFinite(s.stationlng)) continue;
    const d = haversine({ lat, lng }, { lat: s.stationlat, lng: s.stationlng });
    if (d < bd) { bd = d; best = s; }
  }
  return best ? { station: best, dist: bd } : null;
}

async function computeRoute(dest) {
  if (!state.user || !dest) { toast(t('noLoc')); return; }
  const sum = $('#routeSummary');
  sum.hidden = false;
  sum.innerHTML = `<div class="rs" style="grid-column:1/-1"><small>${esc(t('routing'))}</small><b>…</b></div>`;
  const mode = $('#routeMode').value;
  try {
    const d = await api(`/api/route?from=${state.user.lat.toFixed(6)},${state.user.lng.toFixed(6)}` +
                        `&to=${dest.stationlat.toFixed(6)},${dest.stationlng.toFixed(6)}&mode=${mode}`);
    route.data = d;
    route.dest = dest;
    route.lastRequest = Date.now();
    route.offRoute = false;
    const ob = $('#offRouteBar'); if (ob) ob.remove();     // the new route starts here
    renderRoute();
    drawRoute();
    switchTab('map');
  } catch (e) {
    sum.innerHTML = `<div class="rs" style="grid-column:1/-1;border-color:var(--red)"><small>⚠</small><b>${esc(String(e.message || e))}</b></div>`;
  }
}

/* Shortest ROAD route to the nearest station.
   The server takes the K closest by air, asks OSRM for their real road
   distances in one matrix request, and routes to the true road-nearest. */
async function routeToNearestRoad() {
  if (!state.user) { toast(t('noLoc')); return; }
  const sum = $('#routeSummary');
  sum.hidden = false;
  sum.innerHTML = `<div class="rs" style="grid-column:1/-1"><small>${esc(t('routing'))}</small><b>…</b></div>`;
  const mode = $('#routeMode').value;
  try {
    const d = await api(`/api/nearest-route?from=${state.user.lat.toFixed(6)},${state.user.lng.toFixed(6)}` +
                        `&k=10&mode=${mode}`);
    const st = d.station || {};
    route.data = d.route;
    route.dest = Object.assign({}, st, {
      stationname: st.stationname || st.name,
      stationlat: parseFloat(st.stationlat), stationlng: parseFloat(st.stationlng),
    });
    route.candidates = d.candidates || [];
    route.lastRequest = Date.now();
    route.offRoute = false;
    const ob = $('#offRouteBar'); if (ob) ob.remove();
    renderRoute();
    drawRoute();
    switchTab('map');
  } catch (e) {
    sum.innerHTML = `<div class="rs" style="grid-column:1/-1;border-color:var(--red)"><small>⚠</small><b>${esc(String(e.message || e))}</b></div>`;
  }
}

function renderRoute() {
  const d = route.data;
  if (!d) return;
  const mins = Math.max(1, Math.round(d.duration / 60));
  const eta = new Date(Date.now() + d.duration * 1000);
  const etaTxt = eta.toLocaleTimeString([], { hour: '2-digit', minute: '2-digit' });
  $('#routeSummary').hidden = false;
  $('#routeSummary').innerHTML = `
    <div class="rs"><small>${esc(t('toStation'))}</small><b>${esc(route.dest.stationname || route.dest.name || '')}</b></div>
    <div class="rs"><small>${esc(t('distance'))}</small><b class="hl">${(d.distance / 1000).toFixed(2)} ${esc(t('km'))}</b></div>
    <div class="rs"><small>${esc(t('duration'))}</small><b class="hl">${mins} ${esc(t('min'))}</b></div>
    <div class="rs"><small>${esc(t('arriveBy'))}</small><b>${esc(etaTxt)}</b></div>
    <div class="rs"><small>${esc(t('via'))}</small><b>${esc(d.source || '')}</b></div>`;

  const box = $('#routeSteps');
  box.hidden = false;
  box.innerHTML = `<div class="rs-head">${esc(t('turnByTurn'))}</div>` +
    (d.steps || []).map((s, i) => {
      const cls = s.type === 'start' ? ' is-start' : (s.type === 'arrive' ? ' is-end' : '');
      return `<div class="rstep${cls}">
        <div class="rico">${STEP_ICON[s.type] || '⬆️'}</div>
        <div class="rtxt">
          <div class="rinstr">${esc(s.instruction)}</div>
          <div class="rdist">${s.distance ? (s.distance > 950 ? (s.distance / 1000).toFixed(1) + ' ' + t('km') : s.distance + ' ' + t('m')) : ''}</div>
        </div>
      </div>`;
    }).join('');
}

function drawRoute() {
  if (!state.map || !route.data) return;
  initMap();
  if (route.layer) state.map.removeLayer(route.layer);
  if (route.destMarker) state.map.removeLayer(route.destMarker);
  if (route.startMarker) state.map.removeLayer(route.startMarker);

  const geo = route.data.geometry || [];
  if (geo.length > 1) {
    route.layer = L.polyline(geo, { color: '#f2b134', weight: 6, opacity: 0.95, lineJoin: 'round' })
      .addTo(state.map);
  }
  if (state.user) {
    route.startMarker = L.marker([state.user.lat, state.user.lng], {
      icon: L.divIcon({ className: '', iconSize: [28, 28], iconAnchor: [14, 14], html: '<div class="routepin"><span>🟢</span></div>' }),
      zIndexOffset: 900, interactive: false,
    }).addTo(state.map);
  }
  if (route.dest) {
    route.destMarker = L.marker([route.dest.stationlat, route.dest.stationlng], {
      icon: L.divIcon({ className: '', iconSize: [30, 30], iconAnchor: [15, 30], html: '<div class="routepin dest"><span>🏛️</span></div>' }),
      zIndexOffset: 950,
    }).addTo(state.map).bindPopup('<b>' + esc(route.dest.stationname || '') + '</b>');
  }
  if (geo.length > 1) {
    state.map.fitBounds(L.latLngBounds(geo).pad(0.12));
  }
  // The map may still be hidden at this point — re-fit once it is visible.
  if (state.tab !== 'map') setTimeout(() => {
    if (state.map && state.tab === 'map' && route.data && route.data.geometry.length > 1) {
      state.map.invalidateSize();
      state.map.fitBounds(L.latLngBounds(route.data.geometry).pad(0.12));
    }
  }, 260);
}

function clearRoute() {
  route.data = null; route.dest = null; route.offRoute = false;
  if (route.recalcTimer) { clearTimeout(route.recalcTimer); route.recalcTimer = null; }
  if (state.map) {
    if (route.layer) { state.map.removeLayer(route.layer); route.layer = null; }
    if (route.destMarker) { state.map.removeLayer(route.destMarker); route.destMarker = null; }
    if (route.startMarker) { state.map.removeLayer(route.startMarker); route.startMarker = null; }
  }
  $('#routeSummary').hidden = true;
  $('#routeSteps').hidden = true;
  $('#offRouteBar') && $('#offRouteBar').remove();
  $('#followBar') && $('#followBar').remove();
}

/* Perpendicular distance from a point to the route polyline (metres).
   Projects lat/lng to local metres around the point, then measures the
   distance from the origin to each segment. */
const M_PER_DEG_LAT = 110574;
const M_PER_DEG_LON = 111320;
function distanceToRoute(pt, geo) {
  if (!geo || geo.length < 2) return Infinity;
  const kx = Math.cos((pt.lat * Math.PI) / 180) * M_PER_DEG_LON;
  const ky = M_PER_DEG_LAT;
  let min = Infinity;
  for (let i = 0; i < geo.length - 1; i++) {
    const a = geo[i], b = geo[i + 1];
    if (!a || !b) continue;
    const ax = (a[1] - pt.lng) * kx, ay = (a[0] - pt.lat) * ky;
    const bx = (b[1] - pt.lng) * kx, by = (b[0] - pt.lat) * ky;
    const dx = bx - ax, dy = by - ay;
    const len2 = dx * dx + dy * dy;
    let t = len2 ? ((0 - ax) * dx + (0 - ay) * dy) / len2 : 0;
    t = t < 0 ? 0 : (t > 1 ? 1 : t);
    const px = ax + t * dx, py = ay + t * dy;
    const d = Math.sqrt(px * px + py * py);
    if (d < min) min = d;
  }
  return min;
}

/* ------------------------------------------------- best GPS fix handling */
/* GPS gives noisy readings. Keep the most accurate one seen in the last
   12 seconds (lowest `accuracy`) instead of blindly taking the newest. */
const fix = { best: null, at: 0 };
function acceptFix(p) {
  const acc = p.coords.accuracy;
  const now = Date.now();
  if (!isFinite(acc)) return p.coords;
  if (now - fix.at > 12000) { fix.best = null; fix.at = now; }
  if (!fix.best || acc < fix.best.accuracy - 3) { fix.best = { accuracy: acc }; fix.at = now; }
  return p.coords;
}

function applyFix(coords, opts) {
  const o = opts || {};
  const lat = coords.latitude, lng = coords.longitude;
  state.user = { lat, lng, acc: coords.accuracy };
  $('#latVal').textContent = lat.toFixed(6);
  $('#lngVal').textContent = lng.toFixed(6);
  $('#accVal').textContent = isFinite(coords.accuracy) ? Math.round(coords.accuracy) + ' m' : '—';
  $('#manLat').value = lat.toFixed(6);
  $('#manLng').value = lng.toFixed(6);
  try { localStorage.setItem('kv_loc', JSON.stringify({ lat, lng, acc: coords.accuracy })); } catch (e) {}
  updateSosLinks();
  drawMe();
  if (o.follow && state.map) followMap(lat, lng);
}

/* Keep the map glued to the user while following. */
function followMap(lat, lng) {
  if (!state.map) return;
  const z = state.map.getZoom();
  const target = [lat, lng];
  if (state.map.getCenter().distanceTo && typeof L !== 'undefined') {
    const c = state.map.getCenter();
    if (Math.abs(c.lat - lat) < 1e-7 && Math.abs(c.lng - lng) < 1e-7) return;
  }
  state.map.panTo(target, { animate: true, duration: 0.4, noMoveStart: true });
  if (z && state.map.getZoom() !== z) state.map.setZoom(z, { animate: false });
}

/* ------------------------------------------------- follow-me / live GPS */
function toggleFollow() {
  if (route.following) {
    route.following = false;
    if (state.followId !== null && state.followId !== undefined) {
      navigator.geolocation.clearWatch(state.followId);
      state.followId = null;
    }
    $('#followBtn').classList.remove('is-on');
    $('#followBtn').textContent = t('followMe');
    const b = $('#followBar'); if (b) b.remove();
    return;
  }
  if (!navigator.geolocation) { toast(t('locDenied')); return; }
  route.following = true;
  $('#followBtn').classList.add('is-on');
  $('#followBtn').textContent = t('followStop');
  const b = document.createElement('div');
  b.id = 'followBar'; b.className = 'following';
  b.textContent = '🎯 ' + t('followingNow');
  $('#panel-nearby .locbox').appendChild(b);
  switchTab('map');

  state.followId = navigator.geolocation.watchPosition(
    (p) => {
      const c = acceptFix(p);
      applyFix(c, { follow: true });
      if (!state.nearby.length) findNearby();
      // Off-route detection + polite auto-recalc (>= 120 m drift, >= 15 s apart)
      if (route.data && route.dest) {
        const drift = distanceToRoute({ lat: c.latitude, lng: c.longitude }, route.data.geometry);
        const off = drift > OFFROUTE_M;
        if (off !== route.offRoute) {
          route.offRoute = off;
          const bar = $('#offRouteBar');
          if (off) {
            if (!bar) {
              const o = document.createElement('div');
              o.id = 'offRouteBar'; o.className = 'offroute';
              o.textContent = '⚠ ' + t('offRoute');
              $('#panel-nearby .routebox').appendChild(o);
            }
          } else if (bar) bar.remove();
        }
        if (off) {
          // Schedule the recalc on a timer — do not depend on the next GPS
          // event arriving, or the reroute never happens while standing still.
          if (!route.recalcTimer) {
            const wait = Math.max(0, 15000 - (Date.now() - route.lastRequest));
            route.recalcTimer = setTimeout(() => {
              route.recalcTimer = null;
              if (route.data && route.dest && route.offRoute) computeRoute(route.dest);
            }, wait + 50);
          }
        } else if (route.recalcTimer) {
          clearTimeout(route.recalcTimer);
          route.recalcTimer = null;
        }
      }
    },
    () => { toast(t('locDenied')); toggleFollow(); },
    { enableHighAccuracy: true, maximumAge: 0, timeout: 20000 }
  );
}

/* ------------------------------------------------------------------ boot */
async function boot() {
  applyI18n();
  initMap();

  $('#allList').innerHTML = skeletonRows(8);
  $('#nearbyList').innerHTML = skeletonRows(4);

  try {
    const [st, dt, cfg] = await Promise.all([
      api('/api/stations').catch(() => ({ stations: [], total: 0 })),
      api('/api/districts').catch(() => ({ list: [] })),
      api('/api/config').catch(() => ({})),
    ]);
    state.all = st.stations || [];
    state.districts = dt.list || [];
    state.mergedVersion = st.epoch || 0;
    state.detailByKey = {};
    state.byName = {};
    state.all.forEach((s) => {
      if (s.stationlat != null) state.detailByKey[detailKey(s)] = s;
      state.byName[detailKey(s)] = s;          // name|district -> directory row (has the id)
    });
    $('#districtFilter').innerHTML =
      `<option value="">${esc(t('allDistricts'))}</option>` +
      Array.from(new Set(state.all.map((s) => s.district).filter(Boolean)))
        .sort().map((d) => `<option value="${esc(d)}">${esc(d)}</option>`).join('');
    renderAllList();
    renderDistricts();
    renderChips();
    updateStats();
    pollHydration();
  } catch (e) { console.error('BOOT DATA LOAD FAILED', e); }

  // Frame the whole state until we know where the user is.
  if (state.map) state.map.fitBounds([[8.08, 76.9], [13.55, 80.6]], { padding: [20, 20] });

  // Restore the last known location first, then try the live one.
  const had = restoreUser();
  if (had) findNearby();
  locate();
}

/* ------------------------------------------------------------- listeners */
function switchTab(tab) {
  state.tab = tab;
  $$('.navbtn').forEach((x) => {
    const on = x.dataset.tab === tab;
    x.classList.toggle('is-active', on);
    x.setAttribute('aria-selected', on ? 'true' : 'false');
  });
  $$('.panel').forEach((p) => p.classList.remove('is-active'));
  $('#panel-' + tab).classList.add('is-active');
  if (tab === 'map') {
    initMap();
    setTimeout(() => {
      if (!state.map) return;
      state.map.invalidateSize();
      drawMe();
      const geo = route.data && route.data.geometry;
      if (geo && geo.length > 1) {
        // The panel was hidden when the route was computed, so fit again now.
        state.map.fitBounds(L.latLngBounds(geo).pad(0.12));
      } else if (state.nearby.length) {
        fitTo(state.nearby);
      } else if (state.user) {
        state.map.setView([state.user.lat, state.user.lng], 13);
      }
    }, 140);
  }
  if (tab === 'all') { const s = $('#searchBox'); if (s) s.focus({ preventScroll: true }); }
}

function wire() {
  $$('.navbtn').forEach((b) => b.addEventListener('click', () => switchTab(b.dataset.tab)));
  $$('[data-goto]').forEach((a) => a.addEventListener('click', (e) => { e.preventDefault(); switchTab(a.dataset.goto); }));

  $('#locBtn').addEventListener('click', locate);
  $('#watchBtn').addEventListener('click', watch);

  const runManual = () => {
    const la = parseFloat($('#manLat').value), ln = parseFloat($('#manLng').value);
    if (!isFinite(la) || !isFinite(ln)) { toast(t('noLoc')); return; }
    setUser(la, ln, null); findNearby();
  };
  $('#manBtn').addEventListener('click', runManual);
  $('#manLat').addEventListener('keydown', (e) => { if (e.key === 'Enter') runManual(); });
  $('#manLng').addEventListener('keydown', (e) => { if (e.key === 'Enter') runManual(); });
  $$('[data-preset]').forEach((c) => c.addEventListener('click', () => {
    const [a, b] = c.dataset.preset.split(',');
    $('#manLat').value = a; $('#manLng').value = b; runManual();
  }));

  const onSearch = debounce(() => { renderAllList(); }, 110);
  $('#searchBox').addEventListener('input', onSearch);
  $('#clearSearch').addEventListener('click', () => { $('#searchBox').value = ''; renderAllList(); $('#searchBox').focus(); });
  $('#distSearch').addEventListener('input', debounce(renderDistricts, 110));
  $('#clearDistSearch').addEventListener('click', () => { $('#distSearch').value = ''; renderDistricts(); $('#distSearch').focus(); });

  $('#districtFilter').addEventListener('change', () => { renderAllList(); renderChips(); });
  $('#chipRow').addEventListener('click', (e) => {
    const c = e.target.closest('[data-district]');
    if (!c) return;
    const sel = $('#districtFilter').value;
    $('#districtFilter').value = sel === c.dataset.district ? '' : c.dataset.district;
    renderAllList(); renderChips();
  });

  $('#sortBtn').addEventListener('click', () => {
    state.sortMode = state.sortMode === 'distance' ? 'name' : 'distance';
    $('#sortBtn').textContent = state.sortMode === 'distance' ? t('sortByDistance') : t('sortByName');
    renderNearby();
  });

  $('#mapRecenter').addEventListener('click', () => {
    if (state.user) { state.map.setView([state.user.lat, state.user.lng], 14); drawMe(); }
    else toast(t('noLoc'));
  });
  $('#mapFit').addEventListener('click', () => {
    if (!state.map) return;
    if (state.nearby.length) fitTo(state.nearby);
    else state.map.fitBounds([[8.08, 76.9], [13.55, 80.6]], { padding: [20, 20] });
  });

  $('#sosBtn').addEventListener('click', () => { $('#sosModal').hidden = false; updateSosLinks(); });
  $$('[data-close]').forEach((el) => el.addEventListener('click', closeModals));
  document.addEventListener('keydown', (e) => {
    if (e.key === 'Escape') { closeModals(); return; }
    if (e.key === '/' && document.activeElement.tagName !== 'INPUT' && document.activeElement.tagName !== 'SELECT') {
      e.preventDefault();
      switchTab('all'); setTimeout(() => $('#searchBox').focus(), 60);
    }
  });

  /* ---------------- ROUTING CONTROLS ---------------- */
  $('#routeNearest').addEventListener('click', () => {
    if (!state.user) { toast(t('noLoc')); return; }
    routeToNearestRoad();
  });
  $('#routeClear').addEventListener('click', clearRoute);
  $('#smRoute').addEventListener('click', () => {
    const s = state.selected;
    if (!s) return;
    $('#stationModal').hidden = true;
    if (!isFinite(s.stationlat)) { toast(t('noLoc')); return; }
    computeRoute(s);
  });
  $('#routeMode').addEventListener('change', () => {
    if (route.dest) computeRoute(route.dest);
  });

  /* ------------- PICK MY LOCATION ON THE MAP ------------- */
  $('#pickBtn').addEventListener('click', () => {
    initMap();
    switchTab('map');
    route.picking = !route.picking;
    $('#pickBtn').classList.toggle('is-on', route.picking);
    const hint = $('#pickHint');
    if (route.picking) {
      if (!hint) {
        const h = document.createElement('div');
        h.id = 'pickHint'; h.className = 'pickhint'; h.textContent = t('pickHint');
        $('#map').parentElement.appendChild(h);
      }
    } else if (hint) hint.remove();
  });

  /* --------------------- FOLLOW ME --------------------- */
  $('#followBtn').addEventListener('click', toggleFollow);

  const openFromList = (e) => {
    const b = e.target.closest('[data-station]');
    if (b) openStation(JSON.parse(b.dataset.station));
  };
  $('#allList').addEventListener('click', openFromList);
  $('#nearbyList').addEventListener('click', openFromList);

  $('#smShow').addEventListener('click', () => {
    const s = state.selected;
    if (!s || !isFinite(s.stationlat)) { toast(t('noLoc')); return; }
    const lat = parseFloat(s.stationlat), lng = parseFloat(s.stationlng);
    initMap();
    $('#stationModal').hidden = true;
    switchTab('map');
    setTimeout(() => {
      if (!state.map) return;
      state.map.invalidateSize();
      state.map.setView([lat, lng], 16, { animate: true });
      if (state.hlMarker) state.map.removeLayer(state.hlMarker);
      state.hlMarker = L.circleMarker([lat, lng], {
        radius: 10, color: '#fff', weight: 3, fillColor: '#f2b134', fillOpacity: 1, zIndexOffset: 800,
      }).addTo(state.map).bindPopup('<b>' + esc(s.stationname || s.name || '') + '</b>').openPopup();
    }, 150);
  });

  $('#smCopy').addEventListener('click', async () => {    const s = state.selected;
    if (!s || !isFinite(s.stationlat)) { toast(t('noLoc')); return; }
    const txt = `${s.stationlat.toFixed(6)}, ${s.stationlng.toFixed(6)}`;
    let done = false;
    try {
      if (navigator.clipboard && window.isSecureContext) {
        // The clipboard promise can HANG (not reject) when the document is not
        // focused — race it against a timeout so the fallback always runs.
        await Promise.race([
          navigator.clipboard.writeText(txt).then(() => { done = true; }),
          new Promise((_, rej) => setTimeout(() => rej(new Error('clipboard timeout')), 350)),
        ]);
        done = true;
      }
    } catch (e) { /* fall through to the legacy path */ }
    if (!done) {
      // Legacy fallback for non-focused documents / denied permission.
      try {
        const ta = document.createElement('textarea');
        ta.value = txt;
        ta.setAttribute('readonly', '');
        ta.style.cssText = 'position:fixed;top:-1000px;opacity:0';
        document.body.appendChild(ta);
        ta.select();
        ta.setSelectionRange(0, txt.length);
        done = document.execCommand('copy');
        document.body.removeChild(ta);
      } catch (e) { done = false; }
    }
    toast(done ? t('copied') : txt);
  });

  $('#themeBtn').addEventListener('click', () => {
    state.theme = state.theme === 'dark' ? 'light' : 'dark';
    localStorage.setItem('kv_theme', state.theme);
    applyI18n();
  });
  $('#langBtn').addEventListener('click', () => {
    state.lang = state.lang === 'en' ? 'ta' : 'en';
    localStorage.setItem('kv_lang', state.lang);
    applyI18n();
  });
}

wire();
boot();

// Expose for debugging / automated performance checks.
window.__kaaval = state;
