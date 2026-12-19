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
 * Cache-Aside demo on the trip_lookup_cache table:
 * MISS -> populate -> HIT -> EXPIRED -> refresh -> invalidation.
 *
 * Uses a private fixture trip so seeded cache rows are untouched.
 */
describe('Trip lookup cache (Cache-Aside)', () => {
  let app: INestApplication;
  let prisma: PrismaService;
  let fixture: FixtureTrip;
  let adminToken: string;
  let studentToken: string;

  const get = () => request(app.getHttpServer()).get(`/api/v1/cache/trips/${fixture.tripId}`);

  beforeAll(async () => {
    app = await createTestApp();
    prisma = app.get(PrismaService);
    const admin = await registerAndLogin(app, 'ADMIN', 'cache.admin.');
    adminToken = admin.token;
    studentToken = (await registerAndLogin(app, 'STUDENT', 'cache.stu.')).token;
    fixture = await createFixtureTrip(app, adminToken, 20);
  });

  afterAll(async () => {
    if (fixture) await cleanupFixtureTrip(app, adminToken, fixture);
    await cleanupTestUsers(app);
    await app.close();
  });

  it('first read is a MISS and populates trip_lookup_cache', async () => {
    const res = await get().expect(200);
    expect(res.body.source).toBe('MISS');

    const row = await prisma.tripLookupCache.findUnique({
      where: { tripId: fixture.tripId },
    });
    expect(row).not.toBeNull();
    expect(row?.routeName).toBeTruthy();
    expect(row?.expiresAt).toBeTruthy();
  });

  it('second read is a HIT within the TTL', async () => {
    const res = await get().expect(200);
    expect(res.body.source).toBe('HIT');
    expect(res.body.expiresAt).toBeTruthy();
  });

  it('the cache response NEVER contains seat truth (never source of seats)', async () => {
    const res = await get().expect(200);
    // Only cached trip metadata - seats/remaining live in `trips` only.
    expect(res.body.trip).not.toHaveProperty('remainingSeats');
    expect(res.body.trip).not.toHaveProperty('seats');
  });

  it('an expired entry reports EXPIRED and is refreshed automatically', async () => {
    // Simulate TTL passing by moving expires_at into the past.
    await prisma.tripLookupCache.update({
      where: { tripId: fixture.tripId },
      data: { expiresAt: new Date(Date.now() - 60_000) },
    });

    const res = await get().expect(200);
    expect(res.body.source).toBe('EXPIRED');

    const row = await prisma.tripLookupCache.findUnique({
      where: { tripId: fixture.tripId },
    });
    expect(row?.expiresAt?.getTime()).toBeGreaterThan(Date.now()); // renewed
  });

  it('admin trip update invalidates the cache (next read = MISS)', async () => {
    // Warm the cache first.
    await get().expect(200);

    // Mutate the trip through the admin API.
    const patched = await request(app.getHttpServer())
      .patch(`/api/v1/trips/${fixture.tripId}`)
      .set('Authorization', `Bearer ${adminToken}`)
      .send({ departureTime: '2026-06-01T10:30:00' })
      .expect(200);

    const res = await get().expect(200);
    expect(res.body.source).toBe('MISS');
    // The rebuilt cache must carry the NEW departure time (string equality
    // with the API response - independent of server timezone).
    expect(res.body.trip.departureTime).toBe(patched.body.departureTime);
  });

  it('DELETE invalidation requires ADMIN (student gets 403)', async () => {
    await get().expect(200); // make sure a row exists

    await request(app.getHttpServer())
      .delete(`/api/v1/cache/trips/${fixture.tripId}`)
      .set('Authorization', `Bearer ${studentToken}`)
      .expect(403);

    // Row still there (student was blocked).
    const row = await prisma.tripLookupCache.findUnique({
      where: { tripId: fixture.tripId },
    });
    expect(row).not.toBeNull();

    // Admin delete removes it.
    await request(app.getHttpServer())
      .delete(`/api/v1/cache/trips/${fixture.tripId}`)
      .set('Authorization', `Bearer ${adminToken}`)
      .expect(200);

    const gone = await prisma.tripLookupCache.findUnique({
      where: { tripId: fixture.tripId },
    });
    expect(gone).toBeNull();
  });

  it('cache GET works for guests (public) and rebuilds after invalidation', async () => {
    const res = await get().expect(200); // row was deleted above
    expect(res.body.source).toBe('MISS');
  });
});
