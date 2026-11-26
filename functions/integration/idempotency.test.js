'use strict';
const {test} = require('node:test');
const assert = require('node:assert/strict');
const {initializeApp, deleteApp} = require('firebase/app');
const {getAuth, connectAuthEmulator, createUserWithEmailAndPassword} = require('firebase/auth');
const {getFunctions, connectFunctionsEmulator, httpsCallable} = require('firebase/functions');
const {initializeApp: adminApp, deleteApp: deleteAdminApp} = require('firebase-admin/app');
const {getFirestore, Timestamp} = require('firebase-admin/firestore');

test('colliding round/request ID pairs cannot replay a bet or refund for another round', async () => {
  if (!/^(127\.0\.0\.1|localhost|\[::1\]):\d+$/.test(process.env.FIRESTORE_EMULATOR_HOST || ''))
    throw Error('Refusing to seed rounds without a local Firestore emulator');
  const projectId = 'demo-tai-xiu';
  const admin = adminApp({projectId}, `idempotency-${Date.now()}`);
  const db = getFirestore(admin);
  const app = initializeApp({projectId, apiKey: 'demo-key', appId: 'demo'}, `idempotency-client-${Date.now()}`);
  try {
    const auth = getAuth(app);
    connectAuthEmulator(auth, `http://127.0.0.1:${process.env.TEST_AUTH_PORT || 9099}`, {disableWarnings: true});
    const functions = getFunctions(app, 'asia-southeast1');
    connectFunctionsEmulator(functions, '127.0.0.1', Number(process.env.TEST_FUNCTIONS_PORT || 5001));
    const {user} = await createUserWithEmailAndPassword(auth, `idempotency-${Date.now()}@example.com`, 'password123');
    const call = async (name, data) => (await httpsCallable(functions, name)(data)).data;
    await call('ensureProfile', {});
    const prefix = `collision${Date.now()}`;
    const first = `${prefix}_a_b`, second = `${prefix}_a`;
    for (const roundId of [first, second]) {
      await db.doc(`rounds/${roundId}`).set({game: 'bau_cua', status: 'open',
        closesAt: Timestamp.fromMillis(Date.now() + 120000), betCount: 0});
    }
    const betOne = {roundId: first, side: 'cua', amount: 1000, requestId: 'c'};
    const betTwo = {roundId: second, side: 'cua', amount: 1000, requestId: 'b_c'};
    await call('placeBet', betOne);
    const balance = (await db.doc(`users/${user.uid}`).get()).data().balance;
    await assert.rejects(call('placeBet', betTwo), {code: 'functions/already-exists'});
    assert.equal((await db.doc(`users/${user.uid}`).get()).data().balance, balance);
    assert.equal((await db.doc(`rounds/${second}/bets/${user.uid}`).get()).exists, false);
    await call('placeBet', {...betTwo, requestId: 'independent'});
    await call('refundMyBet', {roundId: first, requestId: 'c'});
    const before = (await db.doc(`users/${user.uid}`).get()).data().balance;
    await assert.rejects(call('refundMyBet', {roundId: second, requestId: 'b_c'}),
      {code: 'functions/already-exists'});
    assert.equal((await db.doc(`users/${user.uid}`).get()).data().balance, before);
    assert.equal((await db.doc(`rounds/${second}/bets/${user.uid}`).get()).data().amount, 1000);
    assert.equal((await call('refundMyBet', {roundId: first, requestId: 'c'})).delta, 1000);
    const xFirst = `${prefix}_x_a_b`, xSecond = `${prefix}_x_a`;
    for (const roundId of [xFirst, xSecond]) {
      await db.doc(`rounds/${roundId}`).set({game: 'xoc_xoc', status: 'open',
        closesAt: Timestamp.fromMillis(Date.now() + 120000), betCount: 0});
    }
    await call('placeBets', {roundId: xFirst, stakes: {chan: 1000}, requestId: 'c'});
    const xBalance = (await db.doc(`users/${user.uid}`).get()).data().balance;
    await assert.rejects(call('placeBets', {roundId: xSecond, stakes: {chan: 1000}, requestId: 'b_c'}),
      {code: 'functions/already-exists'});
    assert.equal((await db.doc(`users/${user.uid}`).get()).data().balance, xBalance);
    assert.equal((await db.doc(`rounds/${xSecond}/bets/${user.uid}`).get()).exists, false);
  } finally {
    await deleteApp(app);
    await deleteAdminApp(admin);
  }
});
