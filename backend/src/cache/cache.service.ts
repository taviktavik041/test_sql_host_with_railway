import { Injectable, NotFoundException } from '@nestjs/common';
import { PrismaService } from '../prisma/prisma.service';

export type CacheSource = 'HIT' | 'MISS' | 'EXPIRED' | 'REFRESH';

export interface CacheResult {
  source: CacheSource;
  tripId: number;
  cachedAt: Date | null;
  expiresAt: Date | null;
  trip: {
    tripId: number;
    routeName: string | null;
    departureTime: Date | null;
  };
  note: string;
}

const TTL_MINUTES = 5;

/**
 * CacheService implements the CACHE-ASIDE pattern against the existing
 * MySQL table `trip_lookup_cache` (academic simulation - NOT Redis).
 *
 * STEP 1  LOOKUP   : read the cache row.
 * STEP 2  HIT      : row exists and expires_at is in the future -> return it.
 * STEP 3  MISS     : no row -> read trips JOIN routes, UPSERT the copy,
 *                    return source = 'MISS'.
 * STEP 4  EXPIRED  : expires_at <= now -> same as MISS, but source = 'EXPIRED'.
 * STEP 5  REFRESH  : forced reload by an administrator.
 *
 * Rules:
 * - The cache is NEVER used for reservations or seat availability.
 * - populate() uses upsert() on the PRIMARY KEY, so two concurrent
 *   MISSes cannot create duplicate rows (race-safe population).
 * - Any admin change to a route or trip deletes the affected rows
 *   (invalidation) so the next read reloads fresh data.
 */
@Injectable()
export class CacheService {
  constructor(private readonly prisma: PrismaService) {}

  /** STEP 1-4: the read path of Cache-Aside. */
  async getTripWithCache(tripId: number): Promise<CacheResult> {
    const trip = await this.prisma.trip.findUnique({
      where: { tripId },
      include: { route: true },
    });
    if (!trip) throw new NotFoundException('Trip not found');

    const now = new Date();
    const entry = await this.prisma.tripLookupCache.findUnique({
      where: { tripId },
    });

    if (entry && entry.expiresAt && entry.expiresAt > now) {
      // ---- CACHE HIT: serve the stored copy without touching trips/routes.
      return {
        source: 'HIT',
        tripId: entry.tripId,
        cachedAt: entry.cachedAt,
        expiresAt: entry.expiresAt,
        trip: {
          tripId: entry.tripId,
          routeName: entry.routeName,
          departureTime: entry.departureTime,
        },
        note: 'Valid cache entry found - no join to trips/routes was needed.',
      };
    }

    const source: CacheSource = entry ? 'EXPIRED' : 'MISS';
    const fresh = await this.populate(tripId, trip.route.routeName, trip.departureTime);
    return {
      source,
      tripId,
      cachedAt: fresh.cachedAt,
      expiresAt: fresh.expiresAt,
      trip: {
        tripId: fresh.tripId,
        routeName: fresh.routeName,
        departureTime: fresh.departureTime,
      },
      note:
        source === 'MISS'
          ? 'No cache entry - loaded from trips JOIN routes and stored in trip_lookup_cache.'
          : 'Cache entry expired (expires_at <= NOW) - reloaded from the source tables.',
    };
  }

  /** STEP 5: administrator forces a reload. */
  async refresh(tripId: number): Promise<CacheResult> {
    const trip = await this.prisma.trip.findUnique({
      where: { tripId },
      include: { route: true },
    });
    if (!trip) throw new NotFoundException('Trip not found');
    const fresh = await this.populate(tripId, trip.route.routeName, trip.departureTime);
    return {
      source: 'REFRESH',
      tripId,
      cachedAt: fresh.cachedAt,
      expiresAt: fresh.expiresAt,
      trip: {
        tripId: fresh.tripId,
        routeName: fresh.routeName,
        departureTime: fresh.departureTime,
      },
      note: 'Cache entry rebuilt from the source tables on demand.',
    };
  }

  /** Administrator deletes the cached copy (invalidation). */
  async invalidate(tripId: number): Promise<{ hadEntry: boolean }> {
    const trip = await this.prisma.trip.findUnique({ where: { tripId } });
    if (!trip) throw new NotFoundException('Trip not found');
    const result = await this.prisma.tripLookupCache.deleteMany({
      where: { tripId },
    });
    return { hadEntry: result.count > 0 };
  }

  /** Called by TripsService after create/update/delete. */
  async invalidateForTrip(tripId: number): Promise<void> {
    await this.prisma.tripLookupCache.deleteMany({ where: { tripId } });
  }

  /** Called by RoutesService after a route rename/delete. */
  async invalidateForRoute(routeId: number): Promise<void> {
    const trips = await this.prisma.trip.findMany({
      where: { routeId },
      select: { tripId: true },
    });
    if (trips.length === 0) return;
    await this.prisma.tripLookupCache.deleteMany({
      where: { tripId: { in: trips.map((t) => t.tripId) } },
    });
  }

  /**
   * Write the cache copy. `upsert` (INSERT ... ON DUPLICATE KEY UPDATE)
   * makes concurrent population safe: only one row per trip can exist.
   */
  private populate(
    tripId: number,
    routeName: string,
    departureTime: Date,
  ): Promise<{
    tripId: number;
    routeName: string | null;
    departureTime: Date | null;
    cachedAt: Date | null;
    expiresAt: Date | null;
  }> {
    const now = new Date();
    const expiresAt = new Date(now.getTime() + TTL_MINUTES * 60 * 1000);
    return this.prisma.tripLookupCache.upsert({
      where: { tripId },
      create: { tripId, routeName, departureTime, cachedAt: now, expiresAt },
      update: { routeName, departureTime, cachedAt: now, expiresAt },
    });
  }
}
