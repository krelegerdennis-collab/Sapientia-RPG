'use strict';
const test = require('node:test');
const assert = require('node:assert');
const { startRelay, createRoom, joinRoom } = require('../test-support/helpers');

const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

// Een trage speler (frame van > 300 ms) moet na 'closed' nog kunnen lezen: de relay sluit zijn kant pas
// als de client zelf sluit, of na roomClosedLingerMs. closeLingerMs (fouten) blijft kort.
async function withRelay(overrides, fn) {
  const ctx = await startRelay(overrides);
  const clients = [];
  const track = (c) => {
    clients.push(c);
    return c;
  };
  try {
    await fn({ ...ctx, track });
  } finally {
    for (const c of clients) c.close();
    await ctx.relay.close();
  }
}

test('na host_left blijft de verbinding van de gast open tot roomClosedLingerMs', async () => {
  await withRelay({ closeLingerMs: 20, roomClosedLingerMs: 600 }, async ({ url, track }) => {
    const { host, code } = await createRoom(url);
    track(host);
    const { guest } = await joinRoom(url, code);
    track(guest);
    host.sendData(2, [7, 7]);
    host.close();
    const t0 = Date.now();
    assert.strictEqual((await guest.ctl('closed')).reason, 'host_left');
    await sleep(250);
    assert.ok(!guest.closed, 'relay sluit de gast niet na closeLingerMs (20 ms) maar pas na het plafond');
    await guest.waitClosed();
    assert.ok(Date.now() - t0 >= 500, 'plafond roomClosedLingerMs geldt');
  });
});

test('een gast die zelf sluit na closed hoeft niet op het plafond te wachten', async () => {
  await withRelay({ closeLingerMs: 20, roomClosedLingerMs: 5000 }, async ({ url, track }) => {
    const { host, code } = await createRoom(url);
    track(host);
    const { guest } = await joinRoom(url, code);
    track(guest);
    host.close();
    await guest.ctl('closed');
    const t0 = Date.now();
    guest.close();
    await guest.waitClosed();
    assert.ok(Date.now() - t0 < 2000, 'client-close is direct');
  });
});

test('zonder roomClosedLingerMs volgt het sluiten na closed closeLingerMs (bestaand gedrag)', async () => {
  await withRelay({ closeLingerMs: 60 }, async ({ url, track }) => {
    const { host, code } = await createRoom(url);
    track(host);
    const { guest } = await joinRoom(url, code);
    track(guest);
    host.close();
    await guest.ctl('closed');
    const t0 = Date.now();
    await guest.waitClosed();
    assert.ok(Date.now() - t0 < 1500, 'sluit na ongeveer closeLingerMs');
  });
});
