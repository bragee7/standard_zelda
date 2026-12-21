/**
 * End-to-end probe for the dual-destination SOS flow.
 *
 * Runs against a booted server + a throwaway TEST_DATABASE_URL database.
 * It creates its own admin/user/stations with E2E-* identifiers, then removes
 * only those rows.
 *
 *   node test/e2e.dual.mjs
 */

import assert from 'node:assert/strict';
import { createRequire } from 'node:module';
import path from 'node:path';

const require = createRequire(import.meta.url);
const { Pool } = require('pg');
const bcrypt = require('bcryptjs');
const { io } = require(
  path.join('D:', 'br_project', 'Zelda_nearest_lo_sos_sending',
    'Zelda_Dynamic_voice', 'zelda1', 'client', 'node_modules', 'socket.io-client')
);

const BASE = process.env.BASE_URL || 'http://localhost:5000';
const DB_URL = process.env.TEST_DATABASE_URL;
if (!DB_URL) {
  console.error('TEST_DATABASE_URL is required');
  process.exit(1);
}

const pool = new Pool({ connectionString: DB_URL });
const sql = async (text, params = []) => (await pool.query(text, params)).rows;

const results = [];
const check = (name, fn) => {
  try {
    const value = fn();
    results.push({ name, ok: true });
    console.log(`  PASS  ${name}${value === undefined ? '' : ` (${value})`}`);
  } catch (error) {
    results.push({ name, ok: false, error: error.message });
    console.log(`  FAIL  ${name}\n        ${error.message}`);
  }
};
const checkAsync = async (name, fn) => {
  try {
    const value = await fn();
    results.push({ name, ok: true });
    console.log(`  PASS  ${name}${value === undefined ? '' : ` (${value})`}`);
  } catch (error) {
    results.push({ name, ok: false, error: error.message });
    console.log(`  FAIL  ${name}\n        ${error.message}`);
  }
};

async function api(method, route, { token, body } = {}) {
  const headers = { 'content-type': 'application/json' };
  if (token) headers.authorization = `Bearer ${token}`;
  const response = await fetch(`${BASE}${route}`, {
    method,
    headers,
    body: body === undefined ? undefined : JSON.stringify(body),
  });
  const text = await response.text();
  let data = null;
  try { data = text ? JSON.parse(text) : null; } catch { data = text; }
  return { status: response.status, data };
}

function waitEvent(socket, event, predicate = () => true, timeoutMs = 6000) {
  return new Promise((resolve, reject) => {
    const timer = setTimeout(() => {
      socket.off(event, handler);
      reject(new Error(`timeout waiting for ${event}`));
    }, timeoutMs);
    function handler(payload) {
      if (!predicate(payload)) return;
      clearTimeout(timer);
      socket.off(event, handler);
      resolve(payload);
    }
    socket.on(event, handler);
  });
}

function expectNoEvent(socket, event, windowMs = 700) {
  return new Promise((resolve, reject) => {
    const handler = (payload) => {
      clearTimeout(timer);
      socket.off(event, handler);
      reject(new Error(`unexpected ${event}: ${JSON.stringify(payload).slice(0, 120)}`));
    };
    const timer = setTimeout(() => {
      socket.off(event, handler);
      resolve();
    }, windowMs);
    socket.on(event, handler);
  });
}

async function connect(token) {
  const socket = io(BASE, {
    auth: { token },
    transports: ['websocket'],
    reconnection: false,
    timeout: 5000,
  });
  await waitEvent(socket, 'connect');
  return socket;
}

async function cleanup() {
  await sql(`DELETE FROM sos_notifications WHERE sos_id IN (SELECT id FROM sos_cases WHERE user_email LIKE 'e2e-%@test.local')`);
  await sql(`DELETE FROM audit_log WHERE case_id IN (SELECT id FROM sos_cases WHERE user_email LIKE 'e2e-%@test.local')`);
  await sql(`DELETE FROM sos_cases WHERE user_email LIKE 'e2e-%@test.local'`);
  await sql(`DELETE FROM police_stations WHERE station_code LIKE 'E2E-%'`);
  await sql(`DELETE FROM users WHERE email LIKE 'e2e-%@test.local'`);
}

const sockets = [];

async function main() {
  console.log('\n== setup ==');
  await cleanup();

  const adminHash = await bcrypt.hash('E2eAdminPass1!', 10);
  const userHash = await bcrypt.hash('E2eUserPass1!', 10);
  await sql(
    `INSERT INTO users (name, email, password, role, is_verified)
     VALUES ('E2E Admin', 'e2e-admin@test.local', $1, 'admin', true)`,
    [adminHash]
  );
  await sql(
    `INSERT INTO users (name, email, password, role, is_verified)
     VALUES ('E2E User', 'e2e-user@test.local', $1, 'user', true)`,
    [userHash]
  );

  const adminLogin = await api('POST', '/api/auth/login', {
    body: { email: 'e2e-admin@test.local', password: 'E2eAdminPass1!' },
  });
  assert.equal(adminLogin.status, 200, JSON.stringify(adminLogin.data));
  const adminToken = adminLogin.data.token;
  const userToken = (await api('POST', '/api/auth/login', {
    body: { email: 'e2e-user@test.local', password: 'E2eUserPass1!' },
  })).data.token;

  const near = await api('POST', '/api/admin/police-stations', {
    token: adminToken,
    body: {
      stationName: 'E2E Near Station',
      stationCode: 'E2E-NEAR',
      district: 'Chennai',
      address: '1 E2E Road',
      latitude: 13.0827,
      longitude: 80.2707,
      contactNumber: '100',
      email: 'e2e-near@test.local',
      password: 'StationPass1!',
      isActive: true,
    },
  });
  const far = await api('POST', '/api/admin/police-stations', {
    token: adminToken,
    body: {
      stationName: 'E2E Far Station',
      stationCode: 'E2E-FAR',
      district: 'Chennai',
      address: '2 E2E Road',
      latitude: 13.2,
      longitude: 80.4,
      contactNumber: '100',
      email: 'e2e-far@test.local',
      password: 'StationPass1!',
      isActive: true,
    },
  });
  check('admin can create a police station', () => {
    assert.equal(near.status, 201, JSON.stringify(near.data));
    assert.ok(near.data.station && near.data.station.id);
    assert.equal(near.data.station.password_hash, undefined);
    return `id=${near.data.station.id}`;
  });
  check('second station created', () => assert.equal(far.status, 201));
  const nearId = near.data.station.id;
  const farId = far.data.station.id;

  const adminList = await api('GET', '/api/admin/police-stations', { token: adminToken });
  check('admin list returns stations and counts', () => {
    assert.ok(Array.isArray(adminList.data.stations));
    assert.ok(adminList.data.counts.total >= 2);
    return `${adminList.data.stations.length} rows`;
  });

  const badLogin = await api('POST', '/api/police-stations/login', {
    body: { email: 'e2e-near@test.local', password: 'wrong-password' },
  });
  check('wrong station password is rejected', () => assert.equal(badLogin.status, 401));

  const nearLogin = await api('POST', '/api/police-stations/login', {
    body: { email: 'e2e-near@test.local', password: 'StationPass1!' },
  });
  const farLogin = await api('POST', '/api/police-stations/login', {
    body: { email: 'e2e-far@test.local', password: 'StationPass1!' },
  });
  check('station login returns a station token', () => {
    assert.equal(nearLogin.status, 200, JSON.stringify(nearLogin.data));
    assert.ok(nearLogin.data.token);
    assert.equal(nearLogin.data.station.stationCode, 'E2E-NEAR');
    return nearLogin.data.station.stationId;
  });
  const nearToken = nearLogin.data.token;
  const farToken = farLogin.data.token;

  console.log('\n== sockets ==');
  const nearSocket = await connect(nearToken);
  const farSocket = await connect(farToken);
  const controlSocket = await connect((await api('POST', '/api/auth/login', {
    body: { email: 'police@guardian.com', password: 'police123' },
  })).data.token);
  sockets.push(nearSocket, farSocket, controlSocket);
  check('station and control-center sockets connected', () => {
    assert.ok(nearSocket.connected && farSocket.connected && controlSocket.connected);
  });

  console.log('\n== SOS creation + dual delivery ==');
  const controlNew = waitEvent(controlSocket, 'new_case');
  const nearNew = waitEvent(nearSocket, 'new_case');
  const sos1 = await api('POST', '/api/sos', {
    token: userToken,
    body: {
      latitude: 13.0827,
      longitude: 80.2707,
      locationLink: 'https://maps.google.com/?q=13.0827,80.2707',
      notes: 'E2E dual destination',
      clientReference: `e2e-${Date.now()}-a`,
      triggerType: 'manual',
    },
  });
  check('one SOS case is created and assigned to the nearest station', () => {
    assert.equal(sos1.status, 201, JSON.stringify(sos1.data));
    assert.equal(sos1.data.assignment.status, 'assigned');
    assert.equal(sos1.data.assignment.station.id, nearId);
    assert.ok(sos1.data.assignment.distanceM < 100);
    assert.equal(sos1.data.duplicate, false);
    return `sos=${sos1.data.case.id}`;
  });
  const sosId1 = sos1.data.case.id;

  const controlPayload = await controlNew.catch((e) => ({ error: e.message }));
  const nearPayload = await nearNew.catch((e) => ({ error: e.message }));
  check('control center receives new_case', () => {
    assert.ok(!controlPayload.error, controlPayload.error);
    assert.equal(Number(controlPayload.id), Number(sosId1));
  });
  check('assigned station receives the SAME SOS id', () => {
    assert.ok(!nearPayload.error, nearPayload.error);
    assert.equal(Number(nearPayload.id), Number(sosId1));
  });
  await checkAsync('other station receives nothing', () => expectNoEvent(farSocket, 'new_case'));

  const beforeAck = await api('GET', `/api/police-stations/cases/${sosId1}`, { token: nearToken });
  check('station sees its own notification ledger row', () => {
    assert.equal(beforeAck.status, 200, JSON.stringify(beforeAck.data));
    assert.equal(beforeAck.data.notifications.length, 1);
    assert.equal(beforeAck.data.notifications[0].destination_type, 'POLICE_STATION');
    assert.equal(Number(beforeAck.data.notifications[0].destination_id), nearId);
    return beforeAck.data.notifications[0].delivery_status;
  });

  nearSocket.emit('case:received', { sosId: sosId1 });
  await new Promise((r) => setTimeout(r, 400));
  const afterStationDelivered = await api('GET', `/api/police-stations/cases/${sosId1}`, { token: nearToken });
  check('station socket confirmation marks station delivery only', () => {
    assert.equal(afterStationDelivered.data.notifications[0].delivery_status, 'DELIVERED');
    assert.equal(afterStationDelivered.data.case.stationAcknowledgedAt, null);
  });

  const controlLedgerBeforeAck = await api('GET', `/api/sos/${sosId1}/notifications`, { token: adminToken });
  check('control-center delivery is still independent of station ack', () => {
    const controlRow = controlLedgerBeforeAck.data.notifications
      .find((row) => row.destination_type === 'CONTROL_CENTER');
    assert.ok(controlRow);
    assert.equal(controlRow.delivery_status, 'PENDING');
    assert.equal(controlRow.acknowledged_at, null);
  });

  controlSocket.emit('case:received', { sosId: sosId1 });
  await new Promise((r) => setTimeout(r, 400));
  const controlLedger = await api('GET', `/api/sos/${sosId1}/notifications`, { token: adminToken });
  check('control-center socket confirmation marks its own delivery', () => {
    const controlRow = controlLedger.data.notifications
      .find((row) => row.destination_type === 'CONTROL_CENTER');
    assert.equal(controlRow.delivery_status, 'DELIVERED');
    assert.equal(controlRow.acknowledged_at, null);
  });

  console.log('\n== acknowledgement + isolation ==');
  const stationAck = await api('PUT', `/api/police-stations/cases/${sosId1}/acknowledge`, { token: nearToken });
  check('station acknowledges its own case', () => {
    assert.equal(stationAck.status, 200, JSON.stringify(stationAck.data));
    assert.equal(stationAck.data.case.stationStatus, 'ACKNOWLEDGED');
    assert.ok(stationAck.data.case.stationAcknowledgedAt);
  });

  const policeDetail = await api('GET', `/api/sos/${sosId1}`, { token: adminToken });
  check('control center sees station acknowledgement without inheriting it', () => {
    assert.equal(policeDetail.status, 200);
    assert.ok(policeDetail.data.case.stationAcknowledgedAt);
    const controlRow = policeDetail.data.notifications
      .find((row) => row.destination_type === 'CONTROL_CENTER');
    assert.equal(controlRow.acknowledged_at, null);
    assert.ok(policeDetail.data.case.stationDeliveryStatus);
  });

  const controlAck = await api('PUT', `/api/sos/${sosId1}/acknowledge`, { token: adminToken });
  check('control center acknowledges independently', () => {
    assert.equal(controlAck.status, 200, JSON.stringify(controlAck.data));
    const row = controlAck.data.notifications
      .find((n) => n.destination_type === 'CONTROL_CENTER');
    assert.ok(row.acknowledged_at);
  });

  const farRead = await api('GET', `/api/police-stations/cases/${sosId1}`, { token: farToken });
  check('another station cannot read the case', () => assert.equal(farRead.status, 404));

  const farList = await api('GET', '/api/police-stations/cases', { token: farToken });
  check('another station list excludes the case', () => {
    assert.equal(farList.status, 200);
    assert.ok(!farList.data.cases.some((c) => Number(c.id) === Number(sosId1)));
  });

  console.log('\n== live location + case status ==');
  const controlLoc = waitEvent(controlSocket, 'location_updated', (p) => Number(p.id) === Number(sosId1));
  const stationLoc = waitEvent(nearSocket, 'location_updated', (p) => Number(p.id) === Number(sosId1));
  const moved = await api('PUT', `/api/sos/${sosId1}/location`, {
    token: userToken,
    body: { latitude: 13.09, longitude: 80.28, locationLink: 'https://maps.google.com/?q=13.09,80.28' },
  });
  check('user live-location update accepted', () => assert.equal(moved.status, 200, JSON.stringify(moved.data)));
  const locControl = await controlLoc.catch((e) => ({ error: e.message }));
  const locStation = await stationLoc.catch((e) => ({ error: e.message }));
  check('live location reaches control center', () => {
    assert.ok(!locControl.error, locControl.error);
    assert.equal(Number(locControl.latitude), 13.09);
  });
  check('live location reaches the assigned station', () => {
    assert.ok(!locStation.error, locStation.error);
    assert.equal(Number(locStation.longitude), 80.28);
  });
  const locCase = await api('GET', `/api/police-stations/cases/${sosId1}`, { token: nearToken });
  check('last location timestamp is persisted once', () => {
    const caseRow = locCase.data.case;
    assert.equal(Number(caseRow.latitude), 13.09);
    assert.ok(caseRow.lastLocationAt);
  });

  const statusEvent = waitEvent(nearSocket, 'case_status_changed', (p) => Number(p.id) === Number(sosId1));
  const responding = await api('PUT', `/api/police-stations/cases/${sosId1}/status`, {
    token: nearToken,
    body: { stationStatus: 'RESPONDING' },
  });
  check('station moves its case to RESPONDING', () => {
    assert.equal(responding.status, 200, JSON.stringify(responding.data));
    assert.equal(responding.data.case.stationStatus, 'RESPONDING');
  });
  await checkAsync('case_status_changed event reaches station', async () => {
    const payload = await statusEvent;
    assert.equal(payload.stationStatus, 'RESPONDING');
  });

  console.log('\n== reconnect replay ==');
  nearSocket.disconnect();
  const sos2 = await api('POST', '/api/sos', {
    token: userToken,
    body: {
      latitude: 13.0827,
      longitude: 80.2707,
      notes: 'E2E reconnect replay',
      clientReference: `e2e-${Date.now()}-b`,
    },
  });
  check('second SOS assigned while station offline', () => {
    assert.equal(sos2.status, 201, JSON.stringify(sos2.data));
    assert.equal(sos2.data.assignment.station.id, nearId);
    return `sos=${sos2.data.case.id}`;
  });
  const sosId2 = sos2.data.case.id;
  const pendingBeforeReconnect = await api('GET', `/api/police-stations/cases/${sosId2}`, { token: nearToken });
  check('pending station delivery exists before reconnect', () => {
    assert.equal(pendingBeforeReconnect.data.notifications[0].delivery_status, 'PENDING');
  });

  const freshNear = io(BASE, { auth: { token: nearToken }, transports: ['websocket'], reconnection: false });
  sockets.push(freshNear);
  const replayed = await waitEvent(freshNear, 'new_case', () => true, 8000)
    .catch((e) => ({ error: e.message }));
  check('reconnect replays the pending new_case to the station room', () => {
    assert.ok(!replayed.error, replayed.error);
    assert.equal(Number(replayed.id), Number(sosId2));
    assert.equal(replayed.replayed, true);
  });
  freshNear.emit('case:received', { sosId: sosId2 });
  await new Promise((r) => setTimeout(r, 400));
  const afterReplayAck = await api('GET', `/api/police-stations/cases/${sosId2}`, { token: nearToken });
  check('replayed delivery can be confirmed', () => {
    assert.equal(afterReplayAck.data.notifications[0].delivery_status, 'DELIVERED');
  });

  console.log('\n== no-station fallback ==');
  await api('PUT', `/api/admin/police-stations/${nearId}/status`, { token: adminToken, body: { isActive: false } });
  await api('PUT', `/api/admin/police-stations/${farId}/status`, { token: adminToken, body: { isActive: false } });
  const sos3 = await api('POST', '/api/sos', {
    token: userToken,
    body: {
      latitude: 13.0827,
      longitude: 80.2707,
      notes: 'E2E no station fallback',
      clientReference: `e2e-${Date.now()}-c`,
    },
  });
  check('SOS still persists with no active station', () => {
    assert.equal(sos3.status, 201, JSON.stringify(sos3.data));
    assert.equal(sos3.data.assignment.status, 'unassigned');
    assert.equal(sos3.data.assignment.reason, 'no_active_stations');
    assert.equal(sos3.data.case.assignedStationId, null);
    return `sos=${sos3.data.case.id}`;
  });
  const sosId3 = sos3.data.case.id;
  const fallbackLedger = await api('GET', `/api/sos/${sosId3}/notifications`, { token: adminToken });
  check('control-center-only notification ledger for unassigned case', () => {
    assert.equal(fallbackLedger.data.notifications.length, 1);
    assert.equal(fallbackLedger.data.notifications[0].destination_type, 'CONTROL_CENTER');
  });

  const invalidCoords = await api('POST', '/api/sos', {
    token: userToken,
    body: {
      latitude: 'not-a-number',
      longitude: 80.2707,
      notes: 'E2E invalid coords',
      clientReference: `e2e-${Date.now()}-d`,
    },
  });
  check('invalid coordinates do not fail SOS creation', () => {
    assert.equal(invalidCoords.status, 201, JSON.stringify(invalidCoords.data));
    assert.equal(invalidCoords.data.assignment.status, 'unassigned');
    assert.equal(invalidCoords.data.assignment.reason, 'invalid_coordinates');
  });

  console.log('\n== summary ==');
  const passed = results.filter((r) => r.ok).length;
  console.log(`${passed}/${results.length} checks passed`);
  if (passed !== results.length) {
    for (const row of results.filter((r) => !r.ok)) console.log(`  - ${row.name}: ${row.error}`);
    process.exitCode = 1;
  }
}

main()
  .catch((error) => {
    console.error('\nFATAL', error);
    process.exitCode = 1;
  })
  .finally(async () => {
    for (const socket of sockets) {
      try { socket.disconnect(); } catch {}
    }
    try { await cleanup(); } catch (error) { console.error('cleanup failed', error.message); }
    await pool.end();
  });
