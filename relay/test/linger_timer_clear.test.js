'use strict';
const test = require('node:test');
const assert = require('node:assert');
const { startRelay, createRoom, joinRoom } = require('../test-support/helpers');

const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

// De linger-timer na 'closed' (roomClosedLingerMs, 10 s) moet weg zodra de client zelf sluit: geen timer per
// gesloten verbinding die tot het plafond blijft hangen. Een uniek plafond (12345 ms) maakt de timer herkenbaar.
const CEILING = 12345;

test('client-close ruimt de linger-timer van een gesloten kamer op', async () => {
  const created = [];
  const cleared = new Set();
  const realSet = global.setTimeout;
  const realClear = global.clearTimeout;
  global.setTimeout = function patchedSet(fn, ms, ...rest) {
    const t = realSet(fn, ms, ...rest);
    if (ms === CEILING) created.push(t);
    return t;
  };
  global.clearTimeout = function patchedClear(t) {
    cleared.add(t);
    return realClear(t);
  };
  const ctx = await startRelay({ closeLingerMs: 20, roomClosedLingerMs: CEILING });
  const clients = [];
  try {
    const { host, code } = await createRoom(ctx.url);
    clients.push(host);
    const { guest } = await joinRoom(ctx.url, code);
    clients.push(guest);
    host.close();
    await guest.ctl('closed');
    assert.ok(created.length >= 1, 'er staat een linger-timer voor de gast');
    assert.ok(created.some((t) => !cleared.has(t)), 'zolang de gast open is, loopt de timer nog');
    guest.close();
    await guest.waitClosed();
    await sleep(100);
    assert.strictEqual(created.filter((t) => cleared.has(t)).length, created.length,
      'alle linger-timers zijn opgeruimd nadat beide kanten gesloten zijn');
  } finally {
    for (const c of clients) c.close();
    await ctx.relay.close();
    global.setTimeout = realSet;
    global.clearTimeout = realClear;
  }
});

test('kick + host weg: geen linger-timer blijft achter (ook niet voor de al gesloten host-verbinding)', async () => {
  const created = [];
  const cleared = new Set();
  const realSet = global.setTimeout;
  const realClear = global.clearTimeout;
  global.setTimeout = function patchedSet(fn, ms, ...rest) {
    const t = realSet(fn, ms, ...rest);
    if (ms === CEILING) created.push(t);
    return t;
  };
  global.clearTimeout = function patchedClear(t) {
    cleared.add(t);
    return realClear(t);
  };
  const ctx = await startRelay({ closeLingerMs: 20, roomClosedLingerMs: CEILING });
  const clients = [];
  try {
    const { host, code } = await createRoom(ctx.url);
    clients.push(host);
    const { guest } = await joinRoom(ctx.url, code);
    clients.push(guest);
    // Kick (linger voor de gast) en daarna de host weg (kamer dicht): de host-verbinding is dan al dicht en
    // krijgt geen eigen timer meer.
    host.send({ t: 'kick', peer: 2 });
    await guest.ctl('closed');
    host.close();
    await sleep(100);
    guest.close();
    await guest.waitClosed();
    await sleep(100);
    assert.ok(created.length >= 1);
    assert.strictEqual(created.filter((t) => cleared.has(t)).length, created.length, 'geen timer blijft staan');
  } finally {
    for (const c of clients) c.close();
    await ctx.relay.close();
    global.setTimeout = realSet;
    global.clearTimeout = realClear;
  }
});
