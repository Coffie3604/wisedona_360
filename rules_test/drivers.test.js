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

// The worker app's Earnings tab reads `commissions` (watchEarnings /
// watchLifetimePayout). Drivers must see their OWN splits only -- a split
// carries `commission`, the platform margin, which must not leak.
describe('commissions read scoping (worker earnings)', () => {
  function split(driverId, overrides = {}) {
    return {
      orderId: 'o1',
      driverId,
      customerId: 'cust-1',
      fare: 10,
      commission: 1.8,
      driverPayout: 8.2,
      settledAt: new Date(),
      ...overrides,
    };
  }

  test('driver CAN read their own commission split', async () => {
    const uid = 'worker-uid-8';
    await testEnv.withSecurityRulesDisabled(async (ctx) => {
      await ctx.firestore().doc('commissions/c1').set(split(uid));
    });

    const db = testEnv.authenticatedContext(uid).firestore();
    await assertSucceeds(db.doc('commissions/c1').get());
  });

  test("driver CANNOT read another driver's commission split", async () => {
    await testEnv.withSecurityRulesDisabled(async (ctx) => {
      await ctx.firestore().doc('commissions/c2').set(split('other-driver'));
    });

    const db = testEnv.authenticatedContext('worker-uid-9').firestore();
    await assertFails(db.doc('commissions/c2').get());
  });

  test('driver CANNOT list the whole commissions collection', async () => {
    const uid = 'worker-uid-10';
    await testEnv.withSecurityRulesDisabled(async (ctx) => {
      await ctx.firestore().doc('commissions/c3').set(split(uid));
      await ctx.firestore().doc('commissions/c4').set(split('other-driver'));
    });

    const db = testEnv.authenticatedContext(uid).firestore();
    await assertFails(db.collection('commissions').get());
  });

  test('driver CANNOT write a commission split', async () => {
    const uid = 'worker-uid-11';
    const db = testEnv.authenticatedContext(uid).firestore();
    await assertFails(db.doc('commissions/c5').set(split(uid)));
  });

  test('unauthenticated user CANNOT read a commission split', async () => {
    await testEnv.withSecurityRulesDisabled(async (ctx) => {
      await ctx.firestore().doc('commissions/c6').set(split('worker-uid-12'));
    });

    const db = testEnv.unauthenticatedContext().firestore();
    await assertFails(db.doc('commissions/c6').get());
  });
});

describe('driver order status transitions (worker app)', () => {
  const uid = 'worker-uid-30';

  // An order already assigned to `uid`, in the given status.
  function assignedOrder(status, overrides = {}) {
    return {
      customerId: 'customer-1',
      driverId: uid,
      driverName: 'Worker Driver',
      kind: 'delivery',
      status,
      fare: 12.5,
      commissionRate: 0.18,
      createdAt: new Date(),
      ...overrides,
    };
  }

  async function seed(status) {
    await testEnv.withSecurityRulesDisabled(async (ctx) => {
      // isVerifiedDriver() reads the driver doc, so the actor must exist
      // and be verified for the positive cases to be meaningful.
      await ctx.firestore().doc(`drivers/${uid}`).set(
        workerDriverDoc(uid, { verified: true })
      );
      await ctx.firestore().doc('orders/o1').set(assignedOrder(status));
    });
  }

  test('driver may advance accepted -> inProgress', async () => {
    await seed('accepted');
    const db = testEnv.authenticatedContext(uid).firestore();
    await assertSucceeds(
      db.doc('orders/o1').update({ status: 'inProgress' })
    );
  });

  test('driver may advance inProgress -> completed', async () => {
    await seed('inProgress');
    const db = testEnv.authenticatedContext(uid).firestore();
    await assertSucceeds(
      db.doc('orders/o1').update({ status: 'completed' })
    );
  });

  test('driver may NOT skip accepted -> completed', async () => {
    await seed('accepted');
    const db = testEnv.authenticatedContext(uid).firestore();
    await assertFails(
      db.doc('orders/o1').update({ status: 'completed' })
    );
  });

  test('driver may NOT rewind inProgress -> accepted', async () => {
    await seed('inProgress');
    const db = testEnv.authenticatedContext(uid).firestore();
    await assertFails(
      db.doc('orders/o1').update({ status: 'accepted' })
    );
  });

  test('driver may NOT rewind a job to pending', async () => {
    await seed('inProgress');
    const db = testEnv.authenticatedContext(uid).firestore();
    await assertFails(
      db.doc('orders/o1').update({ status: 'pending' })
    );
  });

  test('driver may NOT progress another driver\'s order', async () => {
    await testEnv.withSecurityRulesDisabled(async (ctx) => {
      await ctx.firestore().doc(`drivers/${uid}`).set(
        workerDriverDoc(uid, { verified: true })
      );
      await ctx.firestore().doc('orders/o2').set(
        assignedOrder('accepted', { driverId: 'someone-else' })
      );
    });
    const db = testEnv.authenticatedContext(uid).firestore();
    await assertFails(
      db.doc('orders/o2').update({ status: 'inProgress' })
    );
  });
});
