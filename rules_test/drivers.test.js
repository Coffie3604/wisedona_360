const fs = require('fs');
const path = require('path');
const { test, before, after, beforeEach, describe } = require('node:test');
const {
  initializeTestEnvironment,
  assertFails,
  assertSucceeds,
} = require('@firebase/rules-unit-testing');

const RULES = fs.readFileSync(
  path.resolve(__dirname, '..', 'firestore.rules'),
  'utf8'
);

let testEnv;

before(async () => {
  testEnv = await initializeTestEnvironment({
    projectId: 'wisedona-rules-test',
    firestore: { rules: RULES, host: '127.0.0.1', port: 8080 },
  });
});

after(async () => {
  await testEnv.cleanup();
});

beforeEach(async () => {
  await testEnv.clearFirestore();
});

// A driver doc as the WORKER app writes it: keyed by uid, with uid field.
function workerDriverDoc(uid, overrides = {}) {
  return {
    uid,
    name: 'Worker Driver',
    phone: '+10000000000',
    vehicle: 'bike',
    isOnline: false,
    verified: false,
    rating: 5.0,
    tripsCompleted: 0,
    types: ['delivery'],
    ...overrides,
  };
}

describe('driver self-registration (worker app)', () => {
  test('driver can create their own doc keyed by uid WITH uid field', async () => {
    const uid = 'worker-uid-1';
    const db = testEnv.authenticatedContext(uid).firestore();
    await assertSucceeds(db.doc(`drivers/${uid}`).set(workerDriverDoc(uid)));
  });

  test('driver CANNOT create a doc without the uid field', async () => {
    const uid = 'worker-uid-2';
    const db = testEnv.authenticatedContext(uid).firestore();
    const bad = workerDriverDoc(uid);
    delete bad.uid;
    await assertFails(db.doc(`drivers/${uid}`).set(bad));
  });

  test('driver CANNOT create a doc claiming another uid', async () => {
    const uid = 'worker-uid-3';
    const db = testEnv.authenticatedContext(uid).firestore();
    await assertFails(
      db.doc(`drivers/${uid}`).set(workerDriverDoc('someone-else'))
    );
  });

  test('driver CANNOT self-create as already verified', async () => {
    const uid = 'worker-uid-4';
    const db = testEnv.authenticatedContext(uid).firestore();
    await assertFails(
      db.doc(`drivers/${uid}`).set(workerDriverDoc(uid, { verified: true }))
    );
  });

  test('driver CANNOT create a doc under a different doc id', async () => {
    const uid = 'worker-uid-5';
    const db = testEnv.authenticatedContext(uid).firestore();
    await assertFails(db.doc('drivers/d1').set(workerDriverDoc(uid)));
  });
});

describe('isVerifiedDriver gate', () => {
  test('unverified driver cannot accept an order', async () => {
    const uid = 'worker-uid-6';
    await testEnv.withSecurityRulesDisabled(async (ctx) => {
      const db = ctx.firestore();
      await db.doc(`drivers/${uid}`).set(workerDriverDoc(uid));
      await db.doc('orders/o1').set({
        customerId: 'cust-1',
        status: 'pending',
        kind: 'delivery',
        total: 10,
      });
    });

    const db = testEnv.authenticatedContext(uid).firestore();
    await assertFails(
      db.doc('orders/o1').set({
        customerId: 'cust-1',
        status: 'accepted',
        kind: 'delivery',
        total: 10,
        driverId: uid,
      })
    );
  });

  test('verified driver CAN accept an order', async () => {
    const uid = 'worker-uid-7';
    await testEnv.withSecurityRulesDisabled(async (ctx) => {
      const db = ctx.firestore();
      await db.doc(`drivers/${uid}`).set(workerDriverDoc(uid, { verified: true }));
      await db.doc('orders/o2').set({
        customerId: 'cust-1',
        status: 'pending',
        kind: 'delivery',
        total: 10,
      });
    });

    const db = testEnv.authenticatedContext(uid).firestore();
    await assertSucceeds(
      db.doc('orders/o2').set({
        customerId: 'cust-1',
        status: 'accepted',
        kind: 'delivery',
        total: 10,
        driverId: uid,
      })
    );
  });
});
