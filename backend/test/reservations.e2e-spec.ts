import { INestApplication } from '@nestjs/common';
import request from 'supertest';
import { PrismaService } from '../src/prisma/prisma.service';
import {
  cleanupFixtureTrip,
  createFixtureTrip,
  createTestApp,
  FixtureTrip,
  registerAndLogin,
  cleanupTestUsers,
} from './test-app';

/**
 * Reservation flow against the REAL MySQL database:
 * booking, the concurrency race, ownership, cancellation.
 *
 * All tests use a private fixture trip (created in beforeAll) so the
 * seeded 2,010 trips are never modified by this suite.
 */
describe('Reservations', () => {
  let app: INestApplication;
  let prisma: PrismaService;
  let fixture: FixtureTrip;
  let adminToken: string;
  let studentA: { email: string; userId: number; token: string };
  let studentB: { email: string; userId: number; token: string };

  beforeAll(async () => {
    app = await createTestApp();
    prisma = app.get(PrismaService);
    const admin = await registerAndLogin(app, 'ADMIN', 'res.admin.');
    adminToken = admin.token;
    studentA = await registerAndLogin(app, 'STUDENT', 'res.a.');
    studentB = await registerAndLogin(app, 'STUDENT', 'res.b.');
    fixture = await createFixtureTrip(app, adminToken, 20);
  });

  afterAll(async () => {
    if (fixture) await cleanupFixtureTrip(app, adminToken, fixture);
    await cleanupTestUsers(app);
    await app.close();
  });

  it('requires login to book (401 without token)', async () => {
    await request(app.getHttpServer())
      .post('/api/v1/reservations')
      .send({ tripId: fixture.tripId, passengerName: 'No Token', seatNumber: 1 })
      .expect(401);
  });

  it('books a seat inside a transaction: 201 + user from JWT + seats decremented', async () => {
    const res = await request(app.getHttpServer())
      .post('/api/v1/reservations')
      .set('Authorization', `Bearer ${studentA.token}`)
      .send({ tripId: fixture.tripId, passengerName: 'Student A', seatNumber: 10 })
      .expect(201);

    expect(res.body).toMatchObject({
      tripId: fixture.tripId,
      seatNumber: 10,
      reservationStatus: 'CONFIRMED',
    });
    // userId comes from the JWT - the passengerName is only a label.
    expect(res.body.user.userId).toBe(studentA.userId);

    const trip = await prisma.trip.findUnique({ where: { tripId: fixture.tripId } });
    expect(trip?.remainingSeats).toBe(19);

    const rows = await prisma.reservation.findMany({
      where: { tripId: fixture.tripId, seatNumber: 10 },
    });
    expect(rows).toHaveLength(1);
    expect(rows[0].reservationStatus).toBe('CONFIRMED');
  });

  it('duplicate seat on the same trip returns 409', async () => {
    const res = await request(app.getHttpServer())
      .post('/api/v1/reservations')
      .set('Authorization', `Bearer ${studentB.token}`)
      .send({ tripId: fixture.tripId, passengerName: 'Student B', seatNumber: 10 })
      .expect(409);
    expect(res.body.message).toContain('already reserved');

    const trip = await prisma.trip.findUnique({ where: { tripId: fixture.tripId } });
    expect(trip?.remainingSeats).toBe(19); // no seat lost
  });

  /**
   * THE RACE TEST (core requirement):
   * 10 users book the EXACT SAME seat at the same time.
   * Row locks (SELECT ... FOR UPDATE) serialize them - exactly ONE 201,
   * the other nine get 409, one CONFIRMED row exists, seats -= 1 only once.
   */
  it('concurrent same-seat bookings: exactly one 201, nine 409, one row', async () => {
    const seat = 11;
    const before = await prisma.trip.findUnique({ where: { tripId: fixture.tripId } });

    // Ten different users, same seat, fired in parallel.
    const users = await Promise.all(
      Array.from({ length: 10 }, (_, i) => registerAndLogin(app, 'STUDENT', `race${i}.`)),
    );
    const responses = await Promise.all(
      users.map((u) =>
        request(app.getHttpServer())
          .post('/api/v1/reservations')
          .set('Authorization', `Bearer ${u.token}`)
          .send({ tripId: fixture.tripId, passengerName: `Racer ${u.userId}`, seatNumber: seat })
          .then((r) => r.status)
          .catch((e: { response?: { status?: number } }) => e.response?.status ?? 0),
      ),
    );

    const created = responses.filter((s) => s === 201);
    const conflicts = responses.filter((s) => s === 409);

    expect(created).toHaveLength(1);
    expect(conflicts).toHaveLength(9);

    // Database truth: exactly one CONFIRMED row for that seat...
    const rows = await prisma.reservation.findMany({
      where: { tripId: fixture.tripId, seatNumber: seat },
    });
    expect(rows).toHaveLength(1);
    expect(rows[0].reservationStatus).toBe('CONFIRMED');

    // ...and remaining_seats went down by exactly 1.
    const after = await prisma.trip.findUnique({ where: { tripId: fixture.tripId } });
    expect(after?.remainingSeats).toBe((before?.remainingSeats ?? 0) - 1);
  });

  it('seatNumber beyond the shuttle capacity returns 400', async () => {
    // The shuttle has `capacity` seats - seat 21 does not exist on it.
    const res = await request(app.getHttpServer())
      .post('/api/v1/reservations')
      .set('Authorization', `Bearer ${studentA.token}`)
      .send({ tripId: fixture.tripId, passengerName: 'Too Far', seatNumber: fixture.capacity + 1 })
      .expect(400);
    expect(JSON.stringify(res.body.message)).toContain('Invalid seat number');
  });

  it('booking a trip that does not exist returns 404', async () => {
    await request(app.getHttpServer())
      .post('/api/v1/reservations')
      .set('Authorization', `Bearer ${studentA.token}`)
      .send({ tripId: 9999999, passengerName: 'Ghost Trip', seatNumber: 1 })
      .expect(404);
  });

  it('seatNumber 0 returns 400 (validation)', async () => {
    const res = await request(app.getHttpServer())
      .post('/api/v1/reservations')
      .set('Authorization', `Bearer ${studentA.token}`)
      .send({ tripId: fixture.tripId, passengerName: 'Bad Seat', seatNumber: 0 })
      .expect(400);
    expect(JSON.stringify(res.body.message)).toContain('seatNumber');
  });

  it('student B can book their own (different) seat', async () => {
    const res = await request(app.getHttpServer())
      .post('/api/v1/reservations')
      .set('Authorization', `Bearer ${studentB.token}`)
      .send({ tripId: fixture.tripId, passengerName: 'Student B', seatNumber: 12 })
      .expect(201);
    expect(res.body.user.userId).toBe(studentB.userId);
  });

  it('users only see their own reservations in /reservations/my', async () => {
    const listA = await request(app.getHttpServer())
      .get('/api/v1/reservations/my')
      .set('Authorization', `Bearer ${studentA.token}`)
      .expect(200);
    expect(listA.body.length).toBeGreaterThan(0);
    for (const r of listA.body) {
      expect(r.user.userId).toBe(studentA.userId);
    }

    const listB = await request(app.getHttpServer())
      .get('/api/v1/reservations/my')
      .set('Authorization', `Bearer ${studentB.token}`)
      .expect(200);
    for (const r of listB.body) {
      expect(r.user.userId).toBe(studentB.userId);
    }
  });

  it("a student cannot read someone else's reservation (403), admin can", async () => {
    const listB = await request(app.getHttpServer())
      .get('/api/v1/reservations/my')
      .set('Authorization', `Bearer ${studentB.token}`)
      .expect(200);
    const bReservation = listB.body[0];

    // Owner can read it.
    await request(app.getHttpServer())
      .get(`/api/v1/reservations/${bReservation.reservationId}`)
      .set('Authorization', `Bearer ${studentB.token}`)
      .expect(200);

    // Another student cannot.
    await request(app.getHttpServer())
      .get(`/api/v1/reservations/${bReservation.reservationId}`)
      .set('Authorization', `Bearer ${studentA.token}`)
      .expect(403);

    // Admin can.
    await request(app.getHttpServer())
      .get(`/api/v1/reservations/${bReservation.reservationId}`)
      .set('Authorization', `Bearer ${adminToken}`)
      .expect(200);
  });

  it('cancellation is exactly-once: 200 then 409, seat restored once', async () => {
    const listA = await request(app.getHttpServer())
      .get('/api/v1/reservations/my')
      .set('Authorization', `Bearer ${studentA.token}`)
      .expect(200);
    const target = listA.body.find((r: { seatNumber: number }) => r.seatNumber === 10);
    const before = await prisma.trip.findUnique({ where: { tripId: fixture.tripId } });

    // First cancel works.
    const first = await request(app.getHttpServer())
      .patch(`/api/v1/reservations/${target.reservationId}/cancel`)
      .set('Authorization', `Bearer ${studentA.token}`)
      .expect(200);
    expect(first.body.reservationStatus).toBe('CANCELLED');

    const mid = await prisma.trip.findUnique({ where: { tripId: fixture.tripId } });
    expect(mid?.remainingSeats).toBe((before?.remainingSeats ?? 0) + 1);

    // Second cancel of the same row -> 409, seats NOT incremented again.
    const second = await request(app.getHttpServer())
      .patch(`/api/v1/reservations/${target.reservationId}/cancel`)
      .set('Authorization', `Bearer ${studentA.token}`)
      .expect(409);
    expect(second.body.message).toContain('already cancelled');

    const after = await prisma.trip.findUnique({ where: { tripId: fixture.tripId } });
    expect(after?.remainingSeats).toBe(mid?.remainingSeats);
  });

  it('re-booking a cancelled seat flips the SAME row back to CONFIRMED', async () => {
    const listA = await request(app.getHttpServer())
      .get('/api/v1/reservations/my')
      .set('Authorization', `Bearer ${studentA.token}`)
      .expect(200);
    const cancelled = listA.body.find(
      (r: { seatNumber: number; reservationStatus: string }) =>
        r.seatNumber === 10 && r.reservationStatus === 'CANCELLED',
    );
    expect(cancelled).toBeDefined();

    const res = await request(app.getHttpServer())
      .post('/api/v1/reservations')
      .set('Authorization', `Bearer ${studentA.token}`)
      .send({ tripId: fixture.tripId, passengerName: 'Student A', seatNumber: 10 })
      .expect(201);

    // Same reservation row reused - no duplicates ever.
    expect(res.body.reservationId).toBe(cancelled.reservationId);
    expect(res.body.reservationStatus).toBe('CONFIRMED');

    const rows = await prisma.reservation.findMany({
      where: { tripId: fixture.tripId, seatNumber: 10 },
    });
    expect(rows).toHaveLength(1);
  });

  it("another student cannot cancel someone else's reservation (403)", async () => {
    const listA = await request(app.getHttpServer())
      .get('/api/v1/reservations/my')
      .set('Authorization', `Bearer ${studentA.token}`)
      .expect(200);
    const target = listA.body[0];

    await request(app.getHttpServer())
      .patch(`/api/v1/reservations/${target.reservationId}/cancel`)
      .set('Authorization', `Bearer ${studentB.token}`)
      .expect(403);
  });
});
