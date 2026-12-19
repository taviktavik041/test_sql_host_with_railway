import { INestApplication } from '@nestjs/common';
import request from 'supertest';
import { createTestApp,
  cleanupTestUsers,
} from './test-app';

/**
 * Trip browsing (public): list + filters + pagination, detail, seat map.
 */
describe('Trips browsing', () => {
  let app: INestApplication;

  beforeAll(async () => {
    app = await createTestApp();
  });

  afterAll(async () => {
    await cleanupTestUsers(app);
    await app.close();
  });

  it('lists trips with { data, meta } pagination', async () => {
    const res = await request(app.getHttpServer()).get('/api/v1/trips?page=1&limit=5').expect(200);
    expect(res.body.data).toHaveLength(5);
    expect(res.body.meta).toMatchObject({ page: 1, limit: 5 });
    expect(res.body.meta.total).toBeGreaterThanOrEqual(2010);
    expect(res.body.data[0]).toHaveProperty('route');
    expect(res.body.data[0]).toHaveProperty('shuttle');
  });

  it('filters by departureDate (whole day)', async () => {
    const res = await request(app.getHttpServer())
      .get('/api/v1/trips?departureDate=2026-01-05&limit=50')
      .expect(200);
    expect(res.body.data.length).toBeGreaterThan(0);
    for (const trip of res.body.data) {
      expect(trip.departureTime.startsWith('2026-01-05')).toBe(true);
    }
  });

  it('filters by startLocation substring (case-insensitive)', async () => {
    const res = await request(app.getHttpServer())
      .get('/api/v1/trips?startLocation=main gate&limit=20')
      .expect(200);
    expect(res.body.data.length).toBeGreaterThan(0);
    for (const trip of res.body.data) {
      expect(trip.route.startLocation.toLowerCase()).toContain('main gate');
    }
  });

  it('filters by trip status', async () => {
    const res = await request(app.getHttpServer())
      .get('/api/v1/trips?status=SCHEDULED&limit=10')
      .expect(200);
    for (const trip of res.body.data) {
      expect(trip.tripStatus).toBe('SCHEDULED');
    }
  });

  it('returns trip detail with nested route and shuttle', async () => {
    const res = await request(app.getHttpServer()).get('/api/v1/trips/1001').expect(200);
    expect(res.body).toMatchObject({ tripId: 1001, remainingSeats: 10 });
    expect(res.body.route).toHaveProperty('routeName');
    expect(res.body.shuttle).toHaveProperty('plateNumber');
  });

  it('seat map matches remaining seats (capacity - occupied = remaining)', async () => {
    const detail = await request(app.getHttpServer()).get('/api/v1/trips/1001').expect(200);
    const seats = await request(app.getHttpServer()).get('/api/v1/trips/1001/seats').expect(200);

    expect(seats.body.capacity).toBe(detail.body.shuttle.totalCapacity);
    expect(seats.body.remainingSeats).toBe(detail.body.remainingSeats);
    expect(seats.body.seats).toHaveLength(seats.body.capacity);

    const occupied = seats.body.seats.filter((s: { status: string }) => s.status === 'OCCUPIED');
    expect(occupied).toHaveLength(seats.body.capacity - detail.body.remainingSeats);
  });

  it('seat labels follow the 4-seats-per-row convention', async () => {
    const seats = await request(app.getHttpServer()).get('/api/v1/trips/1001/seats').expect(200);
    const labels = seats.body.seats.map((s: { label: string }) => s.label);
    expect(labels.slice(0, 6)).toEqual(['A1', 'A2', 'A3', 'A4', 'B1', 'B2']);
  });

  it('unknown trip id returns 404', async () => {
    await request(app.getHttpServer()).get('/api/v1/trips/9999999').expect(404);
  });
});
