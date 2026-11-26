'use strict';
const {Timestamp, FieldValue} = require('firebase-admin/firestore');
const {randomBytes} = require('node:crypto');
const {HttpsError} = require('firebase-functions/v2/https');
const poker = require('./poker_engine');
const baCay = require('./bacay_engine');
const engines = {poker, ba_cay: baCay};
const now = () => Timestamp.now();
const error = (message) => { throw new HttpsError('failed-precondition', message); };
const ident = (value) => { if (typeof value !== 'string' || !/^[A-Za-z0-9_-]{1,128}$/.test(value)) throw new HttpsError('invalid-argument', 'ID không hợp lệ'); return value; };
const why = (value) => { if (typeof value !== 'string' || value.trim().length < 5 || value.length > 300) throw new HttpsError('invalid-argument', 'Lý do phải có 5–300 ký tự'); return value.trim(); };
const safeGame = (value) => { if (!Object.hasOwn(engines, value)) throw new HttpsError('invalid-argument', 'Trò bài không hợp lệ'); return value; };
const humanSeat = (uid, stake) => ({uid, nickname: `Bạn ${uid.slice(0, 6)}`, stack: stake * 10});

function register({db, call, admin}) {
  const tableRef = (tableId) => db.doc(`cardTables/${ident(tableId)}`);
  const audit = (tx, actor, action, details) => tx.create(db.collection('auditLogs').doc(), {actor, action, details, at: now()});
  const walletOp = (tx, uid, opId, delta, balance, kind, tableId) => tx.create(db.doc(`users/${uid}/operations/${opId}`), {kind, tableId, delta, balance, at: now()});
  const assertUser = (snap, amount) => {
    if (!snap.exists || snap.data().blocked === true) error('Tài khoản không hoạt động');
    if (!Number.isSafeInteger(snap.data().balance) || snap.data().balance < amount) error('Không đủ điểm ảo');
  };
  // Read legacy tables/secrets too; new writes always keep configuration private.
  const configuration = (data, hidden) => ({
    botsEnabled: hidden?.botsEnabled ?? data.botsEnabled ?? false,
    maxBots: hidden?.maxBots ?? data.maxBots ?? 0,
    botUids: hidden?.botUids ?? data.seats.filter(s => s.isBot === true).map(s => s.uid),
    botCycles: hidden?.botCycles ?? {},
  });
  // Pool and per-table join cycles are private; the public table carries only opaque seat UIDs.
  async function reconcileBots(tx, ref, data, config, enabled, maxBots, humans = data.seats.filter(s => !config.botUids.includes(s.uid))) {
    const existing = data.seats.filter(s => config.botUids.includes(s.uid));
    const count = humans.length ? Math.min(enabled ? maxBots : 0, data.maxSeats - humans.length) : 0;
    const kept = existing.slice(0, count), removed = existing.slice(count);
    const poolRef = db.doc('cardBotPool/global');
    let pool, createPool = false;
    if (count > kept.length) {
      const poolSnap = await tx.get(poolRef);
      pool = poolSnap.exists ? poolSnap.data().uids : Array.from({length: 5}, () => randomBytes(21).toString('base64url'));
      if (!Array.isArray(pool) || pool.length !== 5 || new Set(pool).size !== 5) error('Pool bot không hợp lệ');
      createPool = !poolSnap.exists;
    }
    const botUids = kept.map(s => s.uid), botCycles = {...config.botCycles}, added = [];
    for (let i = kept.length; i < count; i++) {
      const uid = pool.find(id => !botUids.includes(id));
      if (!uid) error('Không còn bot');
      botUids.push(uid); added.push(humanSeat(uid, data.stake));
    }
    const wallets = new Map();
    for (const seat of [...removed, ...added]) wallets.set(seat.uid, await tx.get(db.doc(`users/${seat.uid}`)));
    const buyIn = data.stake * 10;
    if (createPool) tx.create(poolRef, {uids: pool, createdAt: now()});
    for (const seat of removed) {
      const snap = wallets.get(seat.uid);
      if (!snap.exists || snap.data().isBot !== true) error('Ví bot không còn');
      const balance = snap.data().balance + buyIn;
      if (!Number.isSafeInteger(balance)) error('Số dư vượt giới hạn');
      tx.update(snap.ref, {balance});
      walletOp(tx, seat.uid, `table_refund_${ref.id}${botCycles[seat.uid] > 1 ? `_${botCycles[seat.uid]}` : ''}`, buyIn, balance, 'table_refund', ref.id);
    }
    for (const seat of added) {
      const snap = wallets.get(seat.uid), balance = snap.exists ? snap.data().balance : 10000;
      if (snap.exists) {
        if (snap.data().isBot !== true) error('Ví bot không hợp lệ');
        assertUser(snap, buyIn);
        tx.update(snap.ref, {balance: balance - buyIn});
      } else {
        tx.create(snap.ref, {balance: balance - buyIn, isBot: true, nickname: seat.nickname, blocked: false, createdAt: now()});
        walletOp(tx, seat.uid, 'welcome', 10000, 10000, 'welcome', ref.id);
      }
      const cycle = (botCycles[seat.uid] || 0) + 1;
      botCycles[seat.uid] = cycle;
      walletOp(tx, seat.uid, `table_join_${ref.id}${cycle > 1 ? `_${cycle}` : ''}`, -buyIn, balance - buyIn, 'table_join', ref.id);
    }
    tx.update(ref, {seats: [...humans, ...kept, ...added], botsEnabled: FieldValue.delete(), maxBots: FieldValue.delete()});
    return {botsEnabled: enabled, maxBots: enabled ? maxBots : 0, botUids, botCycles};
  }
  function view(state, seats) {
    const raw = engines[state.game].publicView(state);
    // Explicit whitelist: a future engine field can never publish a deck or private hand.
    const publicSeats = (raw.seats || state.seats).map((s) => {
      const original = seats.find((seat) => seat.uid === s.uid);
      return {uid: s.uid, nickname: original.nickname, stack: s.stack, committed: s.committed || 0, roundBet: s.roundBet || 0, folded: s.folded === true};
    });
    const winners = (raw.winners || []).map((uid) => ({uid, nickname: seats.find((seat) => seat.uid === uid)?.nickname || uid}));
    return {seats: publicSeats, board: raw.board || [], pot: raw.pot ?? state.pot,
      ...(state.game === 'ba_cay' ? {dealerUid: state.dealerUid, nextDealerUid: state.nextDealerUid || null, rake: state.rake || 0} : {}), street: raw.street || state.street || 'showdown', turnUid: raw.turnUid || null, winners, status: state.phase === 'settled' ? 'settled' : 'playing',
      ...(state.phase === 'settled' ? {settledAt: now()} : {}), turnDeadline: state.phase === 'settled' ? null : Timestamp.fromMillis(Date.now() + 45000)};
  }
  function botActions(state, botUids, stake) {
    let steps = 0;
    while (state.phase !== 'settled' && botUids.includes(state.turnUid)) {
      if (++steps > 100) error('Vòng bot vượt giới hạn');
      const action = poker.chooseBotAction(state, state.turnUid);
      state = poker.act(state, state.turnUid, action, stake);
      if (state.phase === 'showdown') state = poker.settle(state);
    }
    return state;
  }
  function writeSettlement(tx, tableId, state, walletSnaps) {
    const stakeSum = state.seats.reduce((total, s) => total + s.stack, 0);
    const buyInSum = state.seats.length * state.stake * 10;
    if (stakeSum + (state.rake || 0) !== buyInSum) error('Bảo toàn điểm thất bại');
    for (const seat of state.seats) {
      const snap = walletSnaps.get(seat.uid);
      if (!snap?.exists) error('Ví người chơi không còn');
      const balance = snap.data().balance + seat.stack;
      if (!Number.isSafeInteger(balance)) error('Số dư vượt giới hạn');
      tx.update(snap.ref, {balance});
      walletOp(tx, seat.uid, `table_result_${tableId}`, seat.stack, balance, 'table_result', tableId);
    }
  }
  return {
    createCardTable: call(async (req) => {
      const game = safeGame(req.data?.game), stake = req.data?.stake, maxSeats = req.data?.maxSeats;
      if (!Number.isSafeInteger(stake) || stake < 10 || stake > 100 || !Number.isSafeInteger(maxSeats) || maxSeats < 2 || maxSeats > 6) throw new HttpsError('invalid-argument', 'Cược 10–100, 2–6 ghế');
      const uid = req.auth.uid, requestId = ident(req.data?.requestId);
      if (requestId.length < 8 || requestId.length > 80) throw new HttpsError('invalid-argument', 'requestId phải 8–80 ký tự');
      const ref = db.doc(`cardTables/${uid}_${requestId}`), user = db.doc(`users/${uid}`), buyIn = stake * 10;
      await db.runTransaction(async (tx) => {
        const [previous, snap] = await Promise.all([tx.get(ref), tx.get(user)]);
        if (previous.exists) {
          if (previous.data().ownerUid !== uid || previous.data().game !== game || previous.data().stake !== stake || previous.data().maxSeats !== maxSeats) throw new HttpsError('already-exists', 'requestId đã dùng cho bàn khác');
          return;
        }
        assertUser(snap, buyIn);
        const balance = snap.data().balance - buyIn;
        tx.update(user, {balance}); walletOp(tx, uid, `table_join_${ref.id}`, -buyIn, balance, 'table_join', ref.id);
        tx.create(ref, {game, stake, maxSeats, ownerUid: uid, status: 'waiting', actionVersion: 0, seats: [humanSeat(uid, stake)], board: [], pot: 0, createdAt: now()});
        tx.create(db.doc(`cardSecrets/${ref.id}`), {botsEnabled: false, maxBots: 0, botUids: [], botCycles: {}});
        audit(tx, uid, 'TABLE_CREATE', {tableId: ref.id, game, stake, buyIn});
      });
      return {tableId: ref.id};
    }),
    joinCardTable: call(async (req) => {
      const ref = tableRef(req.data?.tableId), secret = db.doc(`cardSecrets/${ref.id}`);
      const uid = req.auth.uid, user = db.doc(`users/${uid}`);
      return db.runTransaction(async (tx) => {
        const [table, hidden, wallet, refunded] = await Promise.all([tx.get(ref), tx.get(secret), tx.get(user), tx.get(user.collection('operations').doc(`table_refund_${ref.id}`))]);
        if (!table.exists || table.data().status !== 'waiting') error('Bàn không nhận người chơi');
        if (refunded.exists) error('Đã rời bàn; không thể tham gia lại phiên này');
        const data = table.data(), config = configuration(data, hidden.data());
        if (data.seats.some(s => s.uid === uid)) return {tableId: ref.id, alreadyJoined: true};
        const humans = data.seats.filter(s => !config.botUids.includes(s.uid));
        if (humans.length >= data.maxSeats) error('Bàn đã đủ ghế');
        const buyIn = data.stake * 10;
        assertUser(wallet, buyIn);
        const next = await reconcileBots(tx, ref, data, config, config.botsEnabled, config.maxBots, [...humans, humanSeat(uid, data.stake)]);
        const balance = wallet.data().balance - buyIn;
        tx.update(user, {balance}); walletOp(tx, uid, `table_join_${ref.id}`, -buyIn, balance, 'table_join', ref.id);
        tx.set(secret, next);
        audit(tx, uid, 'TABLE_JOIN', {tableId: ref.id, buyIn});
        return {tableId: ref.id};
      });
    }),
    leaveCardTable: call(async (req) => {
      const ref = tableRef(req.data?.tableId), secret = db.doc(`cardSecrets/${ref.id}`);
      const uid = req.auth.uid, user = db.doc(`users/${uid}`);
      return db.runTransaction(async (tx) => {
        const [table, hidden, wallet] = await Promise.all([tx.get(ref), tx.get(secret), tx.get(user)]);
        if (!table.exists) error('Không có bàn');
        const data = table.data(), config = configuration(data, hidden.data());
        if (data.status !== 'waiting') error('Đã bắt đầu; dùng hủy bàn để hoàn điểm');
        const humans = data.seats.filter(s => !config.botUids.includes(s.uid));
        if (!humans.some(s => s.uid === uid)) return {ok: true, alreadyLeft: true};
        const buyIn = data.stake * 10, balance = wallet.data().balance + buyIn;
        if (!Number.isSafeInteger(balance)) error('Số dư vượt giới hạn');
        const remaining = humans.filter(s => s.uid !== uid);
        const next = await reconcileBots(tx, ref, data, config, config.botsEnabled, config.maxBots, remaining);
        tx.update(user, {balance}); walletOp(tx, uid, `table_refund_${ref.id}`, buyIn, balance, 'table_refund', ref.id);
        tx.update(ref, {ownerUid: data.ownerUid === uid ? remaining[0]?.uid || null : data.ownerUid, status: remaining.length ? 'waiting' : 'cancelled'});
        tx.set(secret, next);
        audit(tx, uid, 'TABLE_LEAVE', {tableId: ref.id, buyIn});
        return {ok: true};
      });
    }),
    configureCardBots: call(async (req) => {
      admin(req);
      const ref = tableRef(req.data?.tableId), secret = db.doc(`cardSecrets/${ref.id}`);
      const enabled = req.data?.enabled, maxBots = req.data?.maxBots;
      if (typeof enabled !== 'boolean' || !Number.isSafeInteger(maxBots) || maxBots < 0 || maxBots > 5)
        throw new HttpsError('invalid-argument', 'Giới hạn bot không hợp lệ');
      return db.runTransaction(async (tx) => {
        const [table, hidden] = await Promise.all([tx.get(ref), tx.get(secret)]);
        if (!table.exists) error('Không có bàn');
        const data = table.data(), config = configuration(data, hidden.data());
        if (data.status !== 'waiting') error('Chỉ chỉnh bot khi bàn chờ');
        if (maxBots > data.maxSeats - 1) throw new HttpsError('invalid-argument', 'Bot vượt số ghế trống tối đa');
        const next = await reconcileBots(tx, ref, data, config, enabled, maxBots);
        tx.set(secret, next);
        audit(tx, req.auth.uid, 'TABLE_BOT_CONFIG', {tableId: ref.id, enabled, maxBots: next.maxBots});
        return {ok: true, botsEnabled: enabled, maxBots: next.maxBots};
      });
    }),
    getCardBotConfig: call(async (req) => {
      admin(req);
      const ref = tableRef(req.data?.tableId);
      const [table, hidden] = await Promise.all([ref.get(), db.doc(`cardSecrets/${ref.id}`).get()]);
      if (!table.exists) error('Không có bàn');
      const config = configuration(table.data(), hidden.data());
      return {botsEnabled: config.botsEnabled, maxBots: config.maxBots};
    }),
    startCardHand: call(async (req) => {
      const ref = tableRef(req.data?.tableId), secret = db.doc(`cardSecrets/${ref.id}`), actor = req.auth.uid;
      return db.runTransaction(async (tx) => {
        const [table, hidden] = await Promise.all([tx.get(ref), tx.get(secret)]);
        if (!table.exists) error('Không có bàn');
        const data = table.data();
        if (data.ownerUid !== actor && req.auth.token.admin !== true) throw new HttpsError('permission-denied', 'Chỉ chủ bàn hoặc Admin');
        if (['playing', 'settled'].includes(data.status)) return {tableId: ref.id, status: data.status, alreadyStarted: true};
        if (data.status !== 'waiting') error('Bàn không còn chờ');
        const seats = data.seats, config = configuration(data, hidden.data());
        if (seats.length < 2 || seats.length > data.maxSeats) error('Cần 2–6 người/bot và còn ghế trống');
        const wallets = new Map();
        for (const seat of seats) wallets.set(seat.uid, await tx.get(db.doc(`users/${seat.uid}`)));
        for (const seat of seats) if (!wallets.get(seat.uid).exists) error('Ví người chơi không còn');
        let state = engines[data.game].start(seats.map(({uid, stack}) => ({uid, stack})), data.stake);
        state.game = data.game; state.stake = data.stake;
        if (data.game === 'ba_cay') state = baCay.settle(state);
        else state = botActions(state, config.botUids, data.stake);
        state.game = data.game; state.stake = data.stake;
        const publicData = view(state, seats);
        if (state.phase === 'settled') writeSettlement(tx, ref.id, state, wallets);
        tx.set(secret, {state}, {merge: true});
        for (const seat of seats) tx.create(ref.collection('hands').doc(seat.uid), {cards: engines[data.game].privateHand(state, seat.uid), tableId: ref.id});
        tx.update(ref, {...publicData, botsEnabled: FieldValue.delete(), maxBots: FieldValue.delete(), actionVersion: 1, startedAt: now()});
        audit(tx, actor, 'TABLE_START', {tableId: ref.id, game: data.game, players: seats.map(s => ({uid: s.uid, isBot: config.botUids.includes(s.uid)})), status: publicData.status, rake: state.rake || 0});
        return {tableId: ref.id, status: publicData.status};
      });
    }),
    cardAction: call(async (req) => {
      const ref = tableRef(req.data?.tableId), secret = db.doc(`cardSecrets/${ref.id}`), uid = req.auth.uid;
      const version = req.data?.version, input = req.data?.type, raiseAmount = req.data?.amount;
      if (!Number.isSafeInteger(version) || version < 1) throw new HttpsError('invalid-argument', 'Phiên bản lượt không hợp lệ');
      if (!['check', 'bet', 'call', 'raise', 'fold', 'all-in'].includes(input)) throw new HttpsError('invalid-argument', 'Hành động không hợp lệ');
      if (input === 'raise' && (!Number.isSafeInteger(raiseAmount) || raiseAmount < 1))
        throw new HttpsError('invalid-argument', 'Mức tố không hợp lệ');
      if (input !== 'raise' && raiseAmount !== undefined)
        throw new HttpsError('invalid-argument', 'Chỉ tố mới có mức cược');
      const receipt = secret.collection('actions').doc(String(version));
      return db.runTransaction(async (tx) => {
        const [table, hidden, previous] = await Promise.all([tx.get(ref), tx.get(secret), tx.get(receipt)]);
        if (previous.exists) {
          const accepted = previous.data();
          if (accepted.uid !== uid) throw new HttpsError('permission-denied', 'Chưa tới lượt của bạn');
          if (accepted.type !== input || accepted.amount !== (input === 'raise' ? raiseAmount : null))
            throw new HttpsError('already-exists', 'Lượt đã dùng với hành động khác');
          return {status: accepted.status};
        }
        if (!table.exists || table.data().status !== 'playing' || !hidden.exists) error('Bàn chưa chơi hoặc đã kết thúc');
        const data = table.data();
        if (data.game !== 'poker') error('Ba Cây tự lật bài sau khi đủ ghế');
        if (version !== data.actionVersion) error('Lượt đã thay đổi; tải lại bàn');
        if (data.turnDeadline?.toMillis() <= Date.now()) error('Đã hết thời gian lượt');
        if (data.turnUid !== uid || !data.seats.some(s => s.uid === uid) || configuration(data, hidden.data()).botUids.includes(uid)) throw new HttpsError('permission-denied', 'Chưa tới lượt của bạn');
        if (input === 'raise' && raiseAmount < data.stake)
          throw new HttpsError('invalid-argument', 'Mức tố phải ít nhất bằng ante');
        let state = poker.act(hidden.data().state, uid,
          input === 'raise' ? {type: input, amount: raiseAmount} : {type: input}, data.stake);
        if (state.phase === 'showdown') state = poker.settle(state);
        state = botActions(state, configuration(data, hidden.data()).botUids, data.stake);
        state.game = data.game; state.stake = data.stake;
        let wallets;
        if (state.phase === 'settled') {
          wallets = new Map();
          for (const seat of state.seats) wallets.set(seat.uid, await tx.get(db.doc(`users/${seat.uid}`)));
        }
        const publicData = view(state, data.seats);
        if (state.phase === 'settled') writeSettlement(tx, ref.id, state, wallets);
        tx.update(secret, {state}); tx.update(ref, {...publicData, actionVersion: data.actionVersion + 1});
        tx.create(receipt, {uid, type: input, amount: input === 'raise' ? raiseAmount : null, status: publicData.status});
        audit(tx, uid, 'TABLE_ACTION', {tableId: ref.id, type: input, street: state.street, status: publicData.status});
        return {status: publicData.status};
      });
    }),
    cancelCardTable: call(async (req) => {
      admin(req);
      const ref = tableRef(req.data?.tableId), secret = db.doc(`cardSecrets/${ref.id}`), reason = why(req.data?.reason);
      return db.runTransaction(async (tx) => {
        const [table, hidden] = await Promise.all([tx.get(ref), tx.get(secret)]);
        if (!table.exists) error('Không có bàn');
        const data = table.data(), config = configuration(data, hidden.data());
        if (data.status === 'cancelled') return {ok: true, alreadyCancelled: true};
        if (data.status === 'settled') error('Không thể hủy đã chốt');
        const wallets = await Promise.all(data.seats.map((seat) => tx.get(db.doc(`users/${seat.uid}`))));
        data.seats.forEach((seat, i) => {
          const buyIn = data.stake * 10, balance = wallets[i].data().balance + buyIn;
          if (!Number.isSafeInteger(balance)) error('Số dư vượt giới hạn');
          tx.update(wallets[i].ref, {balance});
          const cycle = config.botUids.includes(seat.uid) ? config.botCycles[seat.uid] : 0;
          walletOp(tx, seat.uid, `table_refund_${ref.id}${cycle > 1 ? `_${cycle}` : ''}`, buyIn, balance, 'table_refund', ref.id);
        });
        tx.update(ref, {status: 'cancelled', cancelledAt: now(), turnUid: null});
        audit(tx, req.auth.uid, 'TABLE_CANCEL', {tableId: ref.id, reason, refundedPlayers: data.seats.length});
        return {ok: true};
      });
    }),
    // Scheduler invokes this without a player identity. It uses the same engine action validation.
    tickCardTables: async () => {
      let query = db.collection('cardTables').where('status', '==', 'playing').where('turnDeadline', '<=', now()).orderBy('turnDeadline').limit(50);
      while (true) {
        const playing = await query.get();
        for (const table of playing.docs) {
          if (table.data().turnDeadline?.toMillis() > Date.now()) continue;
          const secret = db.doc(`cardSecrets/${table.id}`);
          await db.runTransaction(async (tx) => {
            const [fresh, hidden] = await Promise.all([tx.get(table.ref), tx.get(secret)]);
            if (!fresh.exists || fresh.data().status !== 'playing' || fresh.data().turnDeadline?.toMillis() > Date.now()) return;
            let state = hidden.data().state;
            if (configuration(fresh.data(), hidden.data()).botUids.includes(state.turnUid)) state = botActions(state, configuration(fresh.data(), hidden.data()).botUids, fresh.data().stake);
            else {
              const type = poker.canCheck(state, state.turnUid) ? 'check' : 'fold';
              state = poker.act(state, state.turnUid, {type}, fresh.data().stake);
              if (state.phase === 'showdown') state = poker.settle(state);
              state = botActions(state, configuration(fresh.data(), hidden.data()).botUids, fresh.data().stake);
            }
            state.game = fresh.data().game; state.stake = fresh.data().stake;
            let wallets;
            if (state.phase === 'settled') {
              wallets = new Map();
              for (const seat of state.seats) wallets.set(seat.uid, await tx.get(db.doc(`users/${seat.uid}`)));
            }
            const publicData = view(state, fresh.data().seats);
            if (state.phase === 'settled') writeSettlement(tx, table.id, state, wallets);
            tx.update(secret, {state}); tx.update(table.ref, {...publicData, actionVersion: fresh.data().actionVersion + 1});
            audit(tx, 'scheduler', 'TABLE_TIMEOUT', {tableId: table.id, status: publicData.status});
          }).catch((cause) => console.error('Card timeout failed', table.id, cause));
        }
        if (playing.docs.length < 50) break;
        query = query.startAfter(playing.docs[playing.docs.length - 1]);
      }
    },
  };
}
module.exports = {register};
