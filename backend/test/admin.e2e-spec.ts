import { INestApplication } from '@nestjs/common';
import request from 'supertest';
import { PrismaService } from '../src/prisma/prisma.service';
import { createTestApp, registerAndLogin,
  cleanupTestUsers,
} from './test-app';

/**
 * Admin area: stats, CRUD for routes/shuttles/trips, reservation filters,
 * and role protection (401 without token, 403 for students).
 */
describe('Admin', () => {
  let app: INestApplication;
  let prisma: PrismaService;
  let adminToken: string;
  let studentToken: string;
  let fixtureRouteId: number;
  let fixtureShuttleId: number;
  let fixtureTripId: number;

  beforeAll(async () => {
    app = await createTestApp();
    prisma = app.get(PrismaService);
    adminToken = (await registerAndLogin(app, 'ADMIN', 'adm.')).token;
    studentToken = (await registerAndLogin(app, 'STUDENT', 'adm.stu.')).token;
  });

  afterAll(async () => {
    // Remove anything this suite created (children first).
    if (fixtureTripId) {
      await prisma.reservation.deleteMany({ where: { tripId: fixtureTripId } });
      await prisma.trip.deleteMany({ where: { tripId: fixtureTripId } });
    }
    if (fixtureRouteId) await prisma.route.deleteMany({ where: { routeId: fixtureRouteId } });
    if (fixtureShuttleId) {
      await prisma.shuttle.deleteMany({ where: { shuttleId: fixtureShuttleId } });
    }
    await cleanupTestUsers(app);
    await app.close();
  });

  it('GET /admin/stats returns real numbers matching the database', async () => {
    const res = await request(app.getHttpServer())
      .get('/api/v1/admin/stats')
      .set('Authorization', `Bearer ${adminToken}`)
      .expect(200);

    const [routes, shuttles, trips, reservations] = await Promise.all([
      prisma.route.count(),
      prisma.shuttle.count(),
      prisma.trip.count(),
      prisma.reservation.count(),
    ]);

    expect(res.body).toMatchObject({
      totalRoutes: routes,
      totalShuttles: shuttles,
      totalTrips: trips,
      totalReservations: reservations,
    });
    // Sanity: the seeded project data is present.
    expect(routes).toBeGreaterThanOrEqual(5);
    expect(trips).toBeGreaterThanOrEqual(2010);
    expect(reservations).toBeGreaterThanOrEqual(4062);
  });

  it('admin can create, read, update and delete a route', async () => {
    const http = app.getHttpServer();
    const created = await request(http)
      .post('/api/v1/routes')
      .set('Authorization', `Bearer ${adminToken}`)
      .send({
        routeName: `Admin CRUD Route ${Date.now()}`,
        startLocation: 'Alpha Hall',
        endLocation: 'Beta Lab',
      })
      .expect(201);
    fixtureRouteId = created.body.routeId;

    const listed = await request(http).get('/api/v1/routes').expect(200);
    expect(listed.body.some((r: { routeId: number }) => r.routeId === fixtureRouteId)).toBe(true);

    const patched = await request(http)
      .patch(`/api/v1/routes/${fixtureRouteId}`)
      .set('Authorization', `Bearer ${adminToken}`)
      .send({ routeName: 'Renamed Route' })
      .expect(200);
    expect(patched.body.routeName).toBe('Renamed Route');

    await request(http)
      .delete(`/api/v1/routes/${fixtureRouteId}`)
      .set('Authorization', `Bearer ${adminToken}`)
      .expect(200);
    fixtureRouteId = 0; // cleaned
  });

  it('student cannot create routes (403), guest cannot (401)', async () => {
    const http = app.getHttpServer();
    await request(http)
      .post('/api/v1/routes')
      .set('Authorization', `Bearer ${studentToken}`)
      .send({ routeName: 'Nope', startLocation: 'X', endLocation: 'Y' })
      .expect(403);

    await request(http)
      .post('/api/v1/routes')
      .send({ routeName: 'Nope', startLocation: 'X', endLocation: 'Y' })
      .expect(401);
  });

  it('admin can create a shuttle and a trip, then update the trip', async () => {
    const http = app.getHttpServer();

    const route = await request(http)
      .post('/api/v1/routes')
      .set('Authorization', `Bearer ${adminToken}`)
      .send({ routeName: `Trip Parent ${Date.now()}`, startLocation: 'S1', endLocation: 'S2' })
      .expect(201);
    fixtureRouteId = route.body.routeId;

    const shuttle = await request(http)
      .post('/api/v1/shuttles')
      .set('Authorization', `Bearer ${adminToken}`)
      .send({ plateNumber: `AD-${Date.now()}`, totalCapacity: 30 })
      .expect(201);
    fixtureShuttleId = shuttle.body.shuttleId;

    const trip = await request(http)
      .post('/api/v1/trips')
      .set('Authorization', `Bearer ${adminToken}`)
      .send({
        routeId: fixtureRouteId,
        shuttleId: fixtureShuttleId,
        departureTime: '2026-07-01T08:00:00',
        tripStatus: 'SCHEDULED',
      })
      .expect(201);
    fixtureTripId = trip.body.tripId;
    expect(trip.body).toMatchObject({ remainingSeats: 30, tripStatus: 'SCHEDULED' });

    // Update the departure time - must also invalidate the cache row.
    const patched = await request(http)
      .patch(`/api/v1/trips/${fixtureTripId}`)
      .set('Authorization', `Bearer ${adminToken}`)
      .send({ departureTime: '2026-07-01T09:30:00' })
      .expect(200);
    // Date part is preserved regardless of the server timezone.
    expect(String(patched.body.departureTime).startsWith('2026-07-01')).toBe(true);

    const cacheRow = await prisma.tripLookupCache.findUnique({
      where: { tripId: fixtureTripId },
    });
    expect(cacheRow).toBeNull(); // invalidated on mutation
  });

  it('remainingSeats cannot be set from the API (400)', async () => {
    const res = await request(app.getHttpServer())
      .patch(`/api/v1/trips/${fixtureTripId}`)
      .set('Authorization', `Bearer ${adminToken}`)
      .send({ remainingSeats: 999 })
      .expect(400);
    expect(JSON.stringify(res.body.message)).toContain('remainingSeats');
  });

  it('deleting a route that still has trips returns 409', async () => {
    const res = await request(app.getHttpServer())
      .delete(`/api/v1/routes/${fixtureRouteId}`)
      .set('Authorization', `Bearer ${adminToken}`)
      .expect(409);
    expect(res.body.message).toContain('trips are still assigned');
  });

  it('reservation list supports tripId / status / limit filters', async () => {
    const http = app.getHttpServer();

    const all = await request(http)
      .get('/api/v1/reservations?limit=10')
      .set('Authorization', `Bearer ${adminToken}`)
      .expect(200);
    expect(all.body.data).toHaveLength(10);
    expect(all.body.meta.total).toBeGreaterThanOrEqual(4062);

    const confirmed = await request(http)
      .get('/api/v1/reservations?status=CONFIRMED&limit=50')
      .set('Authorization', `Bearer ${adminToken}`)
      .expect(200);
    for (const r of confirmed.body.data) {
      expect(r.reservationStatus).toBe('CONFIRMED');
    }

    const byTrip = await request(http)
      .get('/api/v1/reservations?tripId=1001&limit=50')
      .set('Authorization', `Bearer ${adminToken}`)
      .expect(200);
    expect(byTrip.body.data.length).toBeGreaterThan(0);
    for (const r of byTrip.body.data) {
      expect(r.tripId).toBe(1001);
    }
  });

  it('students cannot list all reservations (403)', async () => {
    await request(app.getHttpServer())
      .get('/api/v1/reservations')
      .set('Authorization', `Bearer ${studentToken}`)
      .expect(403);
  });
});
