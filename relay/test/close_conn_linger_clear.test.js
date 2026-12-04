'use strict';
const test = require('node:test');
const assert = require('node:assert');
const { WebSocket } = require('ws');
const { startRelay, createRoom, joinRoom } = require('../test-support/helpers');

const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

// closeConn moet een lopende linger-timer zelf opruimen, niet alleen onClose na het 'close'-event.
// We laten de linger-deadline sluiten (closeConn vanuit de timer): op de oude closeConn is de
// timer bij ws.close nog niet gecleared, na de fix wel. Eigen setTimeout-spy + concurrency:false
// (raakt linger_timer_clear.test.js niet).
const LINGER = 87;

test('closeConn ruimt een lopende linger-timer op vóór ws.close', { concurrency: false }, async () => {
  const created = [];
  const cleared = new Set();
  const closesAfterLinger = [];
  const realSet = global.setTimeout;
  const realClear = global.clearTimeout;
  const realWsClose = WebSocket.prototype.close;
  global.setTimeout = function patchedSet(fn, ms, ...rest) {
    const t = realSet(fn, ms, ...rest);
    if (ms === LINGER) created.push(t);
    return t;
  };
  global.clearTimeout = function patchedClear(t) {
    cleared.add(t);
    return realClear(t);
  };
  WebSocket.prototype.close = function patchedClose(...args) {
    if (created.length > 0) {
      closesAfterLinger.push({
        pending: created.filter((t) => !cleared.has(t)).length,
        cleared: created.filter((t) => cleared.has(t)).length,
      });
    }
    return realWsClose.apply(this, args);
  };
  const ctx = await startRelay({ closeLingerMs: 20, roomClosedLingerMs: LINGER });
  const clients = [];
  try {
    const { host, code } = await createRoom(ctx.url);
    clients.push(host);
    const { guest } = await joinRoom(ctx.url, code);
    clients.push(guest);
    host.close();
    await guest.ctl('closed');
    assert.ok(created.length >= 1, 'er staat een linger-timer voor de gast');
    assert.ok(created.some((t) => !cleared.has(t)), 'zolang de deadline niet om is, loopt de timer nog');
    const closesBeforeDeadline = closesAfterLinger.length;
    await sleep(LINGER + 80);
    const closesFromDeadline = closesAfterLinger.slice(closesBeforeDeadline);
    assert.ok(closesFromDeadline.length >= 1, 'de linger-deadline roept closeConn / ws.close aan');
    assert.strictEqual(closesFromDeadline[0].pending, 0,
      'closeConn heeft de linger-timer al geruimd vóór ws.close');
  } finally {
    for (const c of clients) c.close();
    await ctx.relay.close();
    WebSocket.prototype.close = realWsClose;
    global.setTimeout = realSet;
    global.clearTimeout = realClear;
  }
});
