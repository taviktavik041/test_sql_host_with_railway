import {
  ConflictException,
  Injectable,
  NotFoundException,
} from '@nestjs/common';
import { Prisma } from '@prisma/client';
import { PrismaService } from '../prisma/prisma.service';
import { CreateTripDto } from './dto/create-trip.dto';
import { UpdateTripDto } from './dto/update-trip.dto';
import { TripQueryDto } from './dto/query-trip.dto';
import { CacheService } from '../cache/cache.service';

/** Always show route + shuttle together with a trip. */
const TRIP_INCLUDE = { route: true, shuttle: true } satisfies Prisma.TripInclude;

/** Seat label helper: 1 -> A1, 4 -> A4, 5 -> B1 (4 seats per row). */
export function seatLabel(seatNumber: number): string {
  const row = String.fromCharCode(65 + Math.floor((seatNumber - 1) / 4));
  const col = ((seatNumber - 1) % 4) + 1;
  return `${row}${col}`;
}

export interface PageMeta {
  page: number;
  limit: number;
  total: number;
  totalPages: number;
}

/**
 * TripsService = search/list trip details + admin CRUD.
 *
 * Trip search runs REAL MySQL queries through Prisma:
 * - filters are combined into a Prisma where-object,
 * - the response always embeds route + shuttle,
 * - results are paginated ({ data, meta }).
 */
@Injectable()
export class TripsService {
  constructor(
    private readonly prisma: PrismaService,
    private readonly cache: CacheService,
  ) {}

  async findAll(query: TripQueryDto): Promise<{
    data: Prisma.TripGetPayload<{ include: typeof TRIP_INCLUDE }>[];
    meta: PageMeta;
  }> {
    const where: Prisma.TripWhereInput = {};

    if (query.routeId) where.routeId = query.routeId;
    if (query.status) where.tripStatus = query.status;

    // departureDate = one calendar day: departure >= 00:00 AND < next 00:00
    if (query.departureDate) {
      const start = new Date(`${query.departureDate}T00:00:00`);
      const end = new Date(start.getTime() + 24 * 60 * 60 * 1000);
      where.departureTime = { gte: start, lt: end };
    }

    if (query.startLocation || query.endLocation) {
      const routeWhere: Prisma.RouteWhereInput = {};
      const and: Prisma.RouteWhereInput[] = [];
      if (query.startLocation) {
        and.push({ startLocation: { contains: query.startLocation } });
      }
      if (query.endLocation) {
        and.push({ endLocation: { contains: query.endLocation } });
      }
      routeWhere.AND = and;
      where.route = routeWhere;
    }

    const page = query.page ?? 1;
    const limit = query.limit ?? 20;

    const [total, data] = await this.prisma.$transaction([
      this.prisma.trip.count({ where }),
      this.prisma.trip.findMany({
        where,
        include: TRIP_INCLUDE,
        orderBy: { departureTime: 'asc' },
        skip: (page - 1) * limit,
        take: limit,
      }),
    ]);

    return {
      data,
      meta: { page, limit, total, totalPages: Math.max(1, Math.ceil(total / limit)) },
    };
  }

  async findOne(tripId: number): Promise<
    Prisma.TripGetPayload<{ include: typeof TRIP_INCLUDE }>
  > {
    const trip = await this.prisma.trip.findUnique({
      where: { tripId },
      include: TRIP_INCLUDE,
    });
    if (!trip) throw new NotFoundException('Trip not found');
    return trip;
  }

  /**
   * Seat map - ALWAYS read live from the database.
   * The frontend only renders this list; it never computes availability
   * itself. CANCELLED reservations do NOT occupy seats.
   */
  async getSeats(tripId: number) {
    const trip = await this.findOne(tripId);
    const confirmed = await this.prisma.reservation.findMany({
      where: { tripId, reservationStatus: 'CONFIRMED' },
      select: { seatNumber: true },
    });
    const occupied = new Set(confirmed.map((r) => r.seatNumber));
    const capacity = trip.shuttle.totalCapacity;

    const seats = Array.from({ length: capacity }, (_, i) => {
      const number = i + 1;
      return {
        number,
        label: seatLabel(number),
        status: occupied.has(number) ? ('OCCUPIED' as const) : ('AVAILABLE' as const),
      };
    });

    return {
      tripId: trip.tripId,
      routeName: trip.route.routeName,
      departureTime: trip.departureTime,
      tripStatus: trip.tripStatus,
      capacity,
      remainingSeats: trip.remainingSeats,
      seats,
    };
  }

  async create(dto: CreateTripDto) {
    const route = await this.prisma.route.findUnique({ where: { routeId: dto.routeId } });
    if (!route) throw new NotFoundException('Route not found');

    const shuttle = await this.prisma.shuttle.findUnique({
      where: { shuttleId: dto.shuttleId },
    });
    if (!shuttle) throw new NotFoundException('Shuttle not found');
    if (shuttle.shuttleStatus !== 'ACTIVE') {
      throw new ConflictException(
        'Cannot create trip: assigned shuttle is not ACTIVE',
      );
    }

    const trip = await this.prisma.trip.create({
      data: {
        routeId: dto.routeId,
        shuttleId: dto.shuttleId,
        departureTime: dto.departureTime,
        tripStatus: dto.tripStatus ?? 'SCHEDULED',
        // A brand-new trip starts with every seat free.
        remainingSeats: shuttle.totalCapacity,
      },
      include: TRIP_INCLUDE,
    });
    await this.cache.invalidateForTrip(trip.tripId);
    return trip;
  }

  async update(tripId: number, dto: UpdateTripDto) {
    const trip = await this.findOne(tripId); // 404 if missing

    if (dto.routeId !== undefined) {
      const route = await this.prisma.route.findUnique({
        where: { routeId: dto.routeId },
      });
      if (!route) throw new NotFoundException('Route not found');
    }

    let remainingSeats: number | undefined;
    if (dto.shuttleId !== undefined && dto.shuttleId !== trip.shuttleId) {
      // Re-assigning the vehicle: it must be ACTIVE and its capacity
      // must still fit every CONFIRMED booking already made.
      const shuttle = await this.prisma.shuttle.findUnique({
        where: { shuttleId: dto.shuttleId },
      });
      if (!shuttle) throw new NotFoundException('Shuttle not found');
      if (shuttle.shuttleStatus !== 'ACTIVE') {
        throw new ConflictException('Cannot assign trip to a non-ACTIVE shuttle');
      }
      const confirmed = await this.prisma.reservation.count({
        where: { tripId, reservationStatus: 'CONFIRMED' },
      });
      if (shuttle.totalCapacity < confirmed) {
        throw new ConflictException(
          `Cannot re-assign shuttle: ${confirmed} seats are already confirmed ` +
            `but the new shuttle only has ${shuttle.totalCapacity} seats`,
        );
      }
      remainingSeats = shuttle.totalCapacity - confirmed;
    }

    const updated = await this.prisma.trip.update({
      where: { tripId },
      data: {
        ...dto,
        ...(remainingSeats !== undefined ? { remainingSeats } : {}),
      },
      include: TRIP_INCLUDE,
    });
    // Cached copy (route name / departure time) may now be stale.
    await this.cache.invalidateForTrip(tripId);
    return updated;
  }

  async remove(tripId: number): Promise<{ deleted: true }> {
    await this.findOne(tripId);
    try {
      await this.prisma.trip.delete({ where: { tripId } });
    } catch {
      // Prisma P2003: reservations still reference this trip.
      throw new ConflictException(
        'Cannot delete trip: reservations already exist for it',
      );
    }
    await this.cache.invalidateForTrip(tripId);
    return { deleted: true };
  }
}
