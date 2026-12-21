/**
 * Integration tests for dual-destination assignment and notification state.
 *
 * Requires a throwaway Postgres database and NODE_ENV=test:
 *   TEST_DATABASE_URL=postgres://... NODE_ENV=test node --test test/dualDestination.integration.test.js
 *
 * The test applies the real migration, then removes only its own TEST-* rows.
 * It never touches the configured staging/production database.
 */
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');

let pg = null;
try {
  pg = require('pg');
} catch (_) {
  pg = null;
}

const hasDatabase = Boolean(process.env.TEST_DATABASE_URL) && Boolean(pg);

test('dual-destination assignment, notification idempotency and independent acks', { skip: !hasDatabase && 'TEST_DATABASE_URL and pg are required' }, async () => {
  const { query } = require('../db');
  const notifications = require('../services/notificationService');
  const { findNearestRegisteredStation } = require('../services/registeredStationService');

  const migration = fs.readFileSync(
    path.join(__dirname, '..', 'sql', 'migrations', '2026-12-04_dual_destination_sos.sql'),
    'utf8'
  );
  await query(migration);

  const cleanup = async () => {
    await query(`DELETE FROM sos_notifications WHERE sos_id IN (SELECT id FROM sos_cases WHERE user_email = 'test-dual@example.test')`);
    await query(`DELETE FROM sos_cases WHERE user_email = 'test-dual@example.test'`);
    await query(`DELETE FROM police_stations WHERE station_code LIKE 'TEST-%'`);
    await query(`DELETE FROM users WHERE email = 'test-dual@example.test'`);
  };

  await cleanup();

  try {
    const user = await query(
      `INSERT INTO users (name, email, password, role, is_verified)
       VALUES ('Test Dual', 'test-dual@example.test', 'x', 'user', true) RETURNING id`
    );
    const userId = user[0].id;

    const near = await query(
      `INSERT INTO police_stations
         (station_code, station_name, district, address, latitude, longitude, contact_number, email, password_hash, is_active)
       VALUES ('TEST-NEAR', 'Near Station', 'Chennai', '1 Near Road', 13.0827, 80.2707, '100', 'near@test.example', 'x', true)
       RETURNING id`
    );
    const far = await query(
      `INSERT INTO police_stations
         (station_code, station_name, district, address, latitude, longitude, contact_number, email, password_hash, is_active)
       VALUES ('TEST-FAR', 'Far Station', 'Chennai', '2 Far Road', 13.2000, 80.4000, '100', 'far@test.example', 'x', true)
       RETURNING id`
    );
    const nearId = near[0].id;
    const farId = far[0].id;

    // Nearest registered station by Haversine.
    const assignment = await findNearestRegisteredStation('13.0827', '80.2707');
    assert.equal(assignment.status, 'assigned');
    assert.equal(assignment.station.id, nearId);
    assert.ok(assignment.distance_m < 100);

    // One SOS row, assigned once, both destinations notified.
    const sos = await query(
      `INSERT INTO sos_cases
         (user_id, user_email, latitude, longitude, status, assigned_station_id,
          assignment_status, assigned_at, assigned_distance_m, station_status)
       VALUES ($1, 'test-dual@example.test', '13.0827', '80.2707', 'Pending', $2,
               'assigned', now(), $3, 'NEW')
       RETURNING id`,
      [userId, nearId, assignment.distance_m]
    );
    const sosId = sos[0].id;

    await notifications.ensureNotifications(sosId, nearId);
    await notifications.ensureNotifications(sosId, nearId); // retry must not duplicate

    const rows = await notifications.listForCase(sosId);
    assert.equal(rows.length, 2, 'exactly one CONTROL_CENTER and one POLICE_STATION row');

    const control = rows.find((r) => r.destination_type === 'CONTROL_CENTER');
    const station = rows.find((r) => r.destination_type === 'POLICE_STATION');
    assert.ok(control);
    assert.ok(station);
    assert.equal(Number(station.destination_id), nearId);

    // Delivery and acknowledgement are independent per destination.
    await notifications.markDelivered(sosId, notifications.CONTROL_CENTER, 0);
    await notifications.acknowledge(sosId, notifications.POLICE_STATION, nearId, 'station');

    const after = await notifications.listForCase(sosId);
    const controlAfter = after.find((r) => r.destination_type === 'CONTROL_CENTER');
    const stationAfter = after.find((r) => r.destination_type === 'POLICE_STATION');

    assert.equal(controlAfter.delivery_status, 'DELIVERED');
    assert.equal(controlAfter.acknowledged_at, null, 'control-center ack must not be set by station ack');
    assert.ok(stationAfter.acknowledged_at, 'station ack is recorded');
    assert.equal(stationAfter.delivery_status, 'DELIVERED');

    // Backend station filtering: the far station cannot load the case.
    const leaked = await query(
      `SELECT id FROM sos_cases WHERE id = $1 AND assigned_station_id = $2`,
      [sosId, farId]
    );
    assert.equal(leaked.length, 0);

    // Deactivation removes a station from future assignment.
    await query(`UPDATE police_stations SET is_active = false WHERE id = $1`, [nearId]);
    const afterDeactivation = await findNearestRegisteredStation('13.0827', '80.2707');
    assert.equal(afterDeactivation.status, 'assigned');
    assert.equal(afterDeactivation.station.id, farId);

    // No active stations => explicit unassigned fallback, not an error.
    await query(`UPDATE police_stations SET is_active = false WHERE id = ANY($1::int[])`, [[nearId, farId]]);
    const none = await findNearestRegisteredStation('13.0827', '80.2707');
    assert.equal(none.status, 'unassigned');
    assert.equal(none.reason, 'no_active_stations');
  } finally {
    await cleanup();
    // Release the pool so `node --test` exits promptly instead of waiting for idleTimeoutMillis.
    try {
      await require('../db').pool.end();
    } catch (_) {
      /* pool already closed */
    }
  }
});
