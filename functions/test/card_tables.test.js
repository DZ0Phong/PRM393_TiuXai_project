'use strict';
const {test} = require('node:test');
const assert = require('node:assert/strict');
const {register} = require('../src/card_tables');

test('card timeout sweep continues after one table transaction fails', async () => {
  const attempted = [];
  const tables = Array.from({length: 51}, (_, i) => {
    const id = i === 0 ? 'broken' : `next-${i}`;
    return {id, ref: {id}, data: () => ({turnDeadline: {toMillis: () => 0}})};
  });
  let offset = 0;
  const db = {
    collection: () => ({
      where() { return this; }, orderBy() { return this; }, limit() { return this; },
      startAfter(last) { offset = tables.indexOf(last) + 1; return this; },
      get: async () => ({docs: tables.slice(offset, offset + 50)}),
    }),
    doc: path => ({path}),
    runTransaction: async fn => {
      const tableId = tables[attempted.length].id;
      attempted.push(tableId);
      if (tableId === 'broken') throw Error('corrupt table');
      await fn({get: async () => ({exists: false})});
    },
  };
  const {tickCardTables} = register({db, call: fn => fn, admin: () => {}});
  const original = console.error;
  const logged = [];
  console.error = (...args) => logged.push(args);
  try { await tickCardTables(); } finally { console.error = original; }
  assert.equal(attempted.length, 51);
  assert.equal(attempted[0], 'broken');
  assert.equal(attempted.at(-1), 'next-50');
  assert.equal(logged.length, 1);
  assert.equal(logged[0][1], 'broken');
});
