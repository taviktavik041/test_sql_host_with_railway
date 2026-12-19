import { INestApplication } from '@nestjs/common';
import request from 'supertest';
import { createTestApp, registerAndLogin,
  cleanupTestUsers,
} from './test-app';

/**
 * Basic application contract tests:
 * public browsing works, the error format is consistent, Swagger exists.
 */
describe('App basics', () => {
  let app: INestApplication;

  beforeAll(async () => {
    app = await createTestApp();
  });

  afterAll(async () => {
    await cleanupTestUsers(app);
    await app.close();
  });

  it('GET /api/v1/routes is public and returns the seeded routes', async () => {
    const res = await request(app.getHttpServer()).get('/api/v1/routes').expect(200);
    expect(Array.isArray(res.body)).toBe(true);
    expect(res.body.length).toBeGreaterThanOrEqual(5);
    expect(res.body[0]).toHaveProperty('routeName');
  });

  it('unknown trip returns the standard 404 contract', async () => {
    const res = await request(app.getHttpServer()).get('/api/v1/trips/9999999').expect(404);
    expect(res.body).toMatchObject({ statusCode: 404, message: 'Trip not found' });
    expect(res.body).toHaveProperty('timestamp');
    expect(res.body).toHaveProperty('path');
  });

  it('protected endpoint without a token returns 401 with the standard contract', async () => {
    const res = await request(app.getHttpServer()).get('/api/v1/reservations/my').expect(401);
    expect(res.body).toMatchObject({ statusCode: 401, message: 'Authentication required' });
  });

  it('admin endpoint with a STUDENT token returns 403', async () => {
    const student = await registerAndLogin(app, 'STUDENT', 'app.');
    const res = await request(app.getHttpServer())
      .get('/api/v1/admin/stats')
      .set('Authorization', `Bearer ${student.token}`)
      .expect(403);
    expect(res.body).toMatchObject({ statusCode: 403, message: 'Permission denied' });
  });

  it('unknown JSON fields are rejected with 400 (no silent ignoring)', async () => {
    const student = await registerAndLogin(app, 'STUDENT', 'wl.');
    const res = await request(app.getHttpServer())
      .post('/api/v1/reservations')
      .set('Authorization', `Bearer ${student.token}`)
      .send({ tripId: 1, passengerName: 'X Y', seatNumber: 1, role: 'ADMIN' })
      .expect(400);
    expect(res.body.statusCode).toBe(400);
    expect(JSON.stringify(res.body.message)).toContain('role');
  });

  it('Swagger UI is served at /api/docs', async () => {
    const res = await request(app.getHttpServer()).get('/api/docs').expect(200);
    expect(res.text).toContain('swagger');
  });
});
