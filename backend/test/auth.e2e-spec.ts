import { INestApplication } from '@nestjs/common';
import request from 'supertest';
import { createTestApp, login, registerAndLogin, registerUser,
  cleanupTestUsers,
} from './test-app';

/**
 * JWT authentication: register, login, /me, and failure cases.
 */
describe('Auth (JWT)', () => {
  let app: INestApplication;

  beforeAll(async () => {
    app = await createTestApp();
  });

  afterAll(async () => {
    await cleanupTestUsers(app);
    await app.close();
  });

  it('registers a STUDENT and never returns the password hash', async () => {
    const user = await registerUser(app, 'STUDENT', 'reg.');
    const res = await request(app.getHttpServer())
      .post('/api/v1/auth/register')
      .send({ email: `dup.${Date.now()}@campus.test`, password: 'Test1234!', name: 'Dup' })
      .expect(201);
    expect(res.body.user.email).toBeDefined();
    expect(res.body.accessToken).toBeDefined();
    expect(JSON.stringify(res.body)).not.toContain('passwordHash');
    expect(user.userId).toBeGreaterThan(0);
  });

  it('rejects a duplicate email with 409', async () => {
    const email = `same.${Date.now()}@campus.test`;
    await request(app.getHttpServer())
      .post('/api/v1/auth/register')
      .send({ email, password: 'Test1234!', name: 'First' })
      .expect(201);
    const res = await request(app.getHttpServer())
      .post('/api/v1/auth/register')
      .send({ email, password: 'Test1234!', name: 'Second' })
      .expect(409);
    expect(res.body.message).toContain('already exists');
  });

  it('login returns a token and the user profile', async () => {
    const user = await registerUser(app, 'STUDENT', 'login.');
    const res = await request(app.getHttpServer())
      .post('/api/v1/auth/login')
      .send({ email: user.email, password: user.password })
      .expect(201);
    expect(res.body.accessToken).toBeDefined();
    expect(res.body.user).toMatchObject({ email: user.email, role: 'STUDENT' });
    expect(JSON.stringify(res.body)).not.toContain('passwordHash');
  });

  it('login with a wrong password returns 401', async () => {
    const user = await registerUser(app, 'STUDENT', 'badpw.');
    const res = await request(app.getHttpServer())
      .post('/api/v1/auth/login')
      .send({ email: user.email, password: 'WrongPassword!' })
      .expect(401);
    expect(res.body.message).toContain('Invalid email or password');
  });

  it('login with an unknown email returns 401 (same message, no user enumeration)', async () => {
    const res = await request(app.getHttpServer())
      .post('/api/v1/auth/login')
      .send({ email: `nobody.${Date.now()}@campus.test`, password: 'Test1234!' })
      .expect(401);
    expect(res.body.message).toContain('Invalid email or password');
  });

  it('GET /auth/me returns the logged-in user, 401 otherwise', async () => {
    const user = await registerAndLogin(app, 'STUDENT', 'me.');
    const ok = await request(app.getHttpServer())
      .get('/api/v1/auth/me')
      .set('Authorization', `Bearer ${user.token}`)
      .expect(200);
    expect(ok.body).toMatchObject({ userId: user.userId, email: user.email, role: 'STUDENT' });

    await request(app.getHttpServer()).get('/api/v1/auth/me').expect(401);
  });

  it('a garbage token is rejected with 401', async () => {
    const res = await request(app.getHttpServer())
      .get('/api/v1/auth/me')
      .set('Authorization', 'Bearer not.a.real.token')
      .expect(401);
    expect(res.body.message).toContain('Invalid or expired token');
  });

  it('login is still possible via the helper (sanity)', async () => {
    const user = await registerUser(app, 'STUDENT', 'helper.');
    const token = await login(app, user.email, user.password);
    expect(token.split('.')).toHaveLength(3); // JWT = header.payload.signature
  });
});
