import { INestApplication } from '@nestjs/common';
import { Test } from '@nestjs/testing';
import request from 'supertest';
import { AppModule } from '../src/app.module';
import { configureApp } from '../src/app.setup';
import { PrismaService } from '../src/prisma/prisma.service';

/**
 * Boots the REAL application (same AppModule + same configureApp as the
 * production server) in memory. Supertest then talks to it over HTTP,
 * and the app talks to the REAL MySQL database - no mocks anywhere.
 */
export async function createTestApp(): Promise<INestApplication> {
  const moduleRef = await Test.createTestingModule({ imports: [AppModule] }).compile();
  const app = moduleRef.createNestApplication();
  configureApp(app);
  await app.init();
  return app;
}

/** POST /auth/register and return the new account (for login afterwards). */
export async function registerUser(
  app: INestApplication,
  role: 'STUDENT' | 'ADMIN' = 'STUDENT',
  tag = '',
): Promise<{ email: string; password: string; userId: number }> {
  const email = `test.${role.toLowerCase()}.${tag}${Date.now()}.${Math.floor(Math.random() * 1e6)}@campus.test`;
  const password = 'Test1234!';
  const res = await request(app.getHttpServer())
    .post('/api/v1/auth/register')
    .send({ email, password, name: `Test ${role} ${tag}` })
    .expect(201);
  // Register responds with { accessToken, user } - never a flat user.
  return { email, password, userId: res.body.user.userId };
}

/** POST /auth/login and return the JWT. */
export async function login(
  app: INestApplication,
  email: string,
  password: string,
): Promise<string> {
  const res = await request(app.getHttpServer())
    .post('/api/v1/auth/login')
    .send({ email, password })
    .expect(201);
  return res.body.accessToken as string;
}

/**
 * Register + login in one call.
 *
 * NOTE: POST /auth/register ALWAYS creates a STUDENT (by design - the
 * public endpoint cannot mint admins). Test admins are promoted in the
 * database first, then logged in so the JWT carries role=ADMIN.
 */
export async function registerAndLogin(
  app: INestApplication,
  role: 'STUDENT' | 'ADMIN' = 'STUDENT',
  tag = '',
): Promise<{ email: string; password: string; userId: number; token: string }> {
  const user = await registerUser(app, role, tag);
  if (role === 'ADMIN') {
    const prisma = app.get(PrismaService);
    await prisma.user.update({
      where: { userId: user.userId },
      data: { role: 'ADMIN' },
    });
  }
  const token = await login(app, user.email, user.password);
  return { ...user, token };
}

/**
 * Deletes every account this test run created (all use @campus.test),
 * so repeated runs never accumulate users. Call in afterAll AFTER any
 * reservation cleanup (FK user_id -> SET NULL would fire otherwise,
 * but reservations are already gone by then).
 */
export async function cleanupTestUsers(app: INestApplication): Promise<void> {
  const prisma = app.get(PrismaService);
  await prisma.user.deleteMany({ where: { email: { endsWith: '@campus.test' } } });
}

export interface FixtureTrip {
  routeId: number;
  shuttleId: number;
  tripId: number;
  capacity: number;
}

/**
 * Creates a private route + shuttle + trip for one test suite
 * (so tests never fight over the seeded 2,010 trips).
 */
export async function createFixtureTrip(
  app: INestApplication,
  adminToken: string,
  capacity = 20,
): Promise<FixtureTrip> {
  const http = app.getHttpServer();
  const route = await request(http)
    .post('/api/v1/routes')
    .set('Authorization', `Bearer ${adminToken}`)
    .send({
      routeName: `Fixture Route ${Date.now()}`,
      startLocation: 'Test Start',
      endLocation: 'Test End',
    })
    .expect(201);

  const shuttle = await request(http)
    .post('/api/v1/shuttles')
    .set('Authorization', `Bearer ${adminToken}`)
    .send({ plateNumber: `TS-${Date.now()}-${Math.floor(Math.random() * 10000)}`, totalCapacity: capacity })
    .expect(201);

  const trip = await request(http)
    .post('/api/v1/trips')
    .set('Authorization', `Bearer ${adminToken}`)
    .send({
      routeId: route.body.routeId,
      shuttleId: shuttle.body.shuttleId,
      departureTime: '2026-06-01T09:00:00',
      // remainingSeats is NOT sent: the API starts the trip with every
      // seat free (remaining = shuttle.totalCapacity).
      tripStatus: 'SCHEDULED',
    })
    .expect(201);

  return { routeId: route.body.routeId, shuttleId: shuttle.body.shuttleId, tripId: trip.body.tripId, capacity };
}

/**
 * Removes a fixture trip and everything tests created around it.
 * Order matters: reservations -> trip -> route -> shuttle.
 */
export async function cleanupFixtureTrip(
  app: INestApplication,
  adminToken: string,
  fixture: FixtureTrip,
): Promise<void> {
  const prisma = app.get(PrismaService);
  const http = app.getHttpServer();

  await prisma.reservation.deleteMany({ where: { tripId: fixture.tripId } });
  await request(http)
    .delete(`/api/v1/trips/${fixture.tripId}`)
    .set('Authorization', `Bearer ${adminToken}`)
    .expect(200);
  await request(http)
    .delete(`/api/v1/routes/${fixture.routeId}`)
    .set('Authorization', `Bearer ${adminToken}`)
    .expect(200);
  await request(http)
    .delete(`/api/v1/shuttles/${fixture.shuttleId}`)
    .set('Authorization', `Bearer ${adminToken}`)
    .expect(200);
}
