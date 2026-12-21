/**
 * Unit tests for the nearest *registered* station selection.
 * No database is touched: only the pure parsing, Haversine and ranking helpers.
 *
 * Run: NODE_ENV=test node --test test/registeredStationService.test.js
 */
const test = require('node:test');
const assert = require('node:assert/strict');

const {
  EARTH_RADIUS_KM,
  isValidCoordinate,
  parseCoordinate,
  haversineKm,
  selectNearestStation,
} = require('../services/registeredStationService');

const station = (id, lat, lng, extra = {}) => ({
  id,
  station_code: `TEST-${id}`,
  station_name: `Test Station ${id}`,
  district: 'Chennai',
  address: `${id} Test Road`,
  latitude: lat,
  longitude: lng,
  contact_number: '100',
  email: `station${id}@example.test`,
  is_active: true,
  ...extra,
});

test('Haversine uses R = 6371 km and one degree of latitude is ~111.19 km', () => {
  assert.equal(EARTH_RADIUS_KM, 6371);
  const km = haversineKm(0, 0, 0, 1);
  assert.ok(Math.abs(km - 111.1949) < 0.01, `expected ~111.19 km, got ${km}`);
});

test('coordinates are validated against legal ranges', () => {
  assert.equal(isValidCoordinate(13.0827, 80.2707), true);
  assert.equal(isValidCoordinate(-90, -180), true);
  assert.equal(isValidCoordinate(90, 180), true);
  assert.equal(isValidCoordinate(91, 80), false);
  assert.equal(isValidCoordinate(13, 181), false);
  assert.equal(isValidCoordinate('13', 80), false);
  assert.equal(isValidCoordinate(NaN, 80), false);
});

test('parseCoordinate rejects empty and non-numeric values', () => {
  assert.equal(parseCoordinate('13.0827'), 13.0827);
  assert.equal(parseCoordinate(13.0827), 13.0827);
  assert.equal(parseCoordinate(''), null);
  assert.equal(parseCoordinate(null), null);
  assert.equal(parseCoordinate(undefined), null);
  assert.equal(parseCoordinate('12abc'), null);
  assert.equal(parseCoordinate('   '), null);
});

test('selectNearestStation returns the shortest Haversine distance in metres', () => {
  const rows = [
    station(1, 13.1000, 80.2700),
    station(2, 13.0827, 80.2707), // Chennai centre, closest
    station(3, 13.2000, 80.3000),
  ];
  const result = selectNearestStation(rows, 13.0827, 80.2707);
  assert.ok(result);
  assert.equal(result.station.id, 2);
  assert.ok(result.distance_m < 100, `expected < 100 m, got ${result.distance_m}`);
});

test('ties are broken by the lowest station id deterministically', () => {
  const rows = [
    station(9, 13.0, 80.0),
    station(3, 13.0, 80.0),
    station(7, 13.0, 80.0),
  ];
  const result = selectNearestStation(rows, 13.0, 80.0);
  assert.equal(result.station.id, 3);
  assert.equal(result.distance_m, 0);
});

test('empty input returns null (unassigned path)', () => {
  assert.equal(selectNearestStation([], 13, 80), null);
  assert.equal(selectNearestStation(null, 13, 80), null);
});

test('rows with invalid station coordinates are skipped', () => {
  const rows = [
    station(1, 999, 80),
    station(2, 13.05, 80.25),
  ];
  const result = selectNearestStation(rows, 13.05, 80.25);
  assert.equal(result.station.id, 2);
});
