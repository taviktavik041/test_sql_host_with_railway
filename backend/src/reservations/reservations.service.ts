import {
  BadRequestException,
  ConflictException,
  ForbiddenException,
  Injectable,
  NotFoundException,
} from '@nestjs/common';
import { Prisma } from '@prisma/client';
import { PrismaService } from '../prisma/prisma.service';
import { CreateReservationDto } from './dto/create-reservation.dto';
import { ReservationQueryDto } from './dto/query-reservation.dto';
import { JwtUser } from '../common/decorators/current-user.decorator';

const RESERVATION_INCLUDE = {
  trip: { include: { route: true, shuttle: true } },
  user: { select: { userId: true, email: true, name: true, role: true } },
} satisfies Prisma.ReservationInclude;

type ReservationWithTrip = Prisma.ReservationGetPayload<{
  include: typeof RESERVATION_INCLUDE;
}>;

interface LockedTrip {
  trip_id: number;
  trip_status: string;
  remaining_seats: number;
  total_capacity: number;
  shuttle_status: string;
}

interface LockedSeat {
  reservation_id: number;
  reservation_status: string;
}

/**
 * ReservationsService - the most important backend feature.
 *
 * BOOKING (create) runs inside ONE MySQL transaction:
 *
 *   1  validate DTO                (class-validator, global pipe)
 *   2  SELECT trip JOIN shuttle ... FOR UPDATE   -> locks the trip row
 *      (concurrent bookings of the same trip queue here, so nobody can
 *       read a stale remaining_seats value)
 *   3  trip must exist                -> 404
 *   4  trip_status must be SCHEDULED  -> 409
 *   5  shuttle_status must be ACTIVE  -> 409
 *   6  seatNumber within 1..capacity  -> 400
 *   7  SELECT the seat row ... FOR UPDATE
 *   8  seat CONFIRMED?                 -> 409 duplicate
 *   9  remaining_seats > 0             -> 409 full
 *  10  INSERT the reservation  (or FLIP a CANCELLED row back to CONFIRMED)
 *  11  UPDATE trips SET remaining_seats = remaining_seats - 1
 *      (guarded: AND remaining_seats > 0, must affect exactly 1 row)
 *  12  COMMIT -> return the reservation
 *
 * Any thrown error aborts the transaction -> NOTHING is half-applied.
 *
 * ACTIVE-SEAT UNIQUENESS (MySQL 8.4 design choice):
 *   The table keeps UNIQUE(trip_id, seat_number) - one row per seat,
 *   forever. A CANCELLED row does not occupy the seat (it is excluded
 *   from the confirmed count and remaining_seats was refunded).
 *   Re-booking flips the SAME row back to CONFIRMED. That is atomic,
 *   constraint-safe and needs no partial index (MySQL has none).
 *   The strategy mirrors the course stored procedure sp_reserve_seat.
 *
 * CANCELLATION:
 *   lock trip -> lock reservation -> require CONFIRMED -> flip to
 *   CANCELLED (conditional update, count must be 1) -> remaining_seats + 1
 *   guarded by capacity -> COMMIT. A repeated cancel hits the condition
 *   again and fails with 409, so the seat can only be restored ONCE.
 */
@Injectable()
export class ReservationsService {
  constructor(private readonly prisma: PrismaService) {}

  // ------------------------------------------------------------------
  // CREATE - transactional booking
  // ------------------------------------------------------------------
  async create(dto: CreateReservationDto, user: JwtUser): Promise<ReservationWithTrip> {
    return this.prisma.$transaction(async (tx) => {
      // --- 2: lock the trip row (and read shuttle facts) -------------
      const tripRows = await tx.$queryRaw<LockedTrip[]>`
        SELECT t.trip_id, t.trip_status, t.remaining_seats,
               s.total_capacity, s.shuttle_status
        FROM trips t
        JOIN shuttles s ON s.shuttle_id = t.shuttle_id
        WHERE t.trip_id = ${dto.tripId}
        FOR UPDATE`;

      if (tripRows.length === 0) throw new NotFoundException('Trip not found');
      const trip = tripRows[0];

      // --- 4/5/6: business rules ------------------------------------
      if (trip.trip_status !== 'SCHEDULED') {
        throw new ConflictException(
          `Trip is not open for reservations (status: ${trip.trip_status})`,
        );
      }
      if (trip.shuttle_status !== 'ACTIVE') {
        throw new ConflictException('Assigned shuttle is not ACTIVE - booking refused');
      }
      if (dto.seatNumber > trip.total_capacity) {
        throw new BadRequestException(
          `Invalid seat number: must be between 1 and ${trip.total_capacity}`,
        );
      }

      // --- 7: lock the seat row if it already exists -----------------
      const seatRows = await tx.$queryRaw<LockedSeat[]>`
        SELECT reservation_id, reservation_status
        FROM reservations
        WHERE trip_id = ${dto.tripId} AND seat_number = ${dto.seatNumber}
        FOR UPDATE`;

      if (seatRows[0]?.reservation_status === 'CONFIRMED') {
        throw new ConflictException('Seat already reserved');
      }

      // --- 9: availability (read under the lock - always fresh) ------
      if (trip.remaining_seats <= 0) {
        throw new ConflictException('No seats remaining on this trip');
      }

      // --- 10: write the reservation ---------------------------------
      let reservationId: number;
      if (seatRows.length > 0) {
        // Rebooking a CANCELLED seat: flip the existing row.
        await tx.reservation.update({
          where: { reservationId: seatRows[0].reservation_id },
          data: {
            passengerName: dto.passengerName,
            reservationStatus: 'CONFIRMED',
            reservationTime: new Date(),
            userId: user.sub,
          },
        });
        reservationId = seatRows[0].reservation_id;
      } else {
        const created = await tx.reservation.create({
          data: {
            tripId: dto.tripId,
            passengerName: dto.passengerName,
            seatNumber: dto.seatNumber,
            reservationStatus: 'CONFIRMED',
            userId: user.sub,
          },
        });
        reservationId = created.reservationId;
      }

      // --- 11: decrease remaining_seats exactly once ------------------
      const affected = await tx.$executeRaw`
        UPDATE trips
        SET remaining_seats = remaining_seats - 1
        WHERE trip_id = ${dto.tripId} AND remaining_seats > 0`;
      if (affected !== 1) {
        // Should be impossible while the trip row is locked - if it
        // happens, roll back instead of overselling.
        throw new ConflictException('Could not update seat count - booking cancelled');
      }

      // --- 12: COMMIT happens automatically when the callback returns
      const saved = await tx.reservation.findUnique({
        where: { reservationId },
        include: RESERVATION_INCLUDE,
      });
      if (!saved) throw new ConflictException('Reservation could not be read back');
      return saved;
    });
  }

  // ------------------------------------------------------------------
  // READ - one reservation (owner or admin)
  // ------------------------------------------------------------------
  async findOne(reservationId: number, user: JwtUser): Promise<ReservationWithTrip> {
    const reservation = await this.prisma.reservation.findUnique({
      where: { reservationId },
      include: RESERVATION_INCLUDE,
    });
    if (!reservation) throw new NotFoundException('Reservation not found');
    // Ownership rule: students only see their own bookings.
    if (user.role !== 'ADMIN' && reservation.userId !== user.sub) {
      throw new ForbiddenException('Permission denied');
    }
    return reservation;
  }

  // ------------------------------------------------------------------
  // READ - all reservations (ADMIN only, filterable)
  // ------------------------------------------------------------------
  async findAll(query: ReservationQueryDto) {
    const where: Prisma.ReservationWhereInput = {};
    if (query.tripId) where.tripId = query.tripId;
    if (query.status) where.reservationStatus = query.status;
    if (query.passengerName) {
      where.passengerName = { contains: query.passengerName };
    }

    const page = query.page ?? 1;
    const limit = query.limit ?? 20;

    const [total, data] = await this.prisma.$transaction([
      this.prisma.reservation.count({ where }),
      this.prisma.reservation.findMany({
        where,
        include: RESERVATION_INCLUDE,
        orderBy: { reservationTime: 'desc' },
        skip: (page - 1) * limit,
        take: limit,
      }),
    ]);

    return {
      data,
      meta: { page, limit, total, totalPages: Math.max(1, Math.ceil(total / limit)) },
    };
  }

  // ------------------------------------------------------------------
  // READ - my reservations (identity comes from the JWT, not the body)
  // ------------------------------------------------------------------
  async findMy(user: JwtUser): Promise<ReservationWithTrip[]> {
    return this.prisma.reservation.findMany({
      where: { userId: user.sub },
      include: RESERVATION_INCLUDE,
      orderBy: { reservationTime: 'desc' },
    });
  }

  // ------------------------------------------------------------------
  // CANCEL - atomic, exactly-once seat restore
  // ------------------------------------------------------------------
  async cancel(reservationId: number, user: JwtUser): Promise<ReservationWithTrip> {
    // Fast checks before opening a transaction (404 / 403 / 409).
    const existing = await this.prisma.reservation.findUnique({
      where: { reservationId },
      select: {
        reservationId: true,
        tripId: true,
        userId: true,
        reservationStatus: true,
      },
    });
    if (!existing) throw new NotFoundException('Reservation not found');
    if (user.role !== 'ADMIN' && existing.userId !== user.sub) {
      throw new ForbiddenException('Permission denied');
    }

    return this.prisma.$transaction(async (tx) => {
      // Same lock order as create(): trip first, then reservation row.
      const tripRows = await tx.$queryRaw<
        (LockedTrip & { trip_status: string })[]
      >`
        SELECT t.trip_id, t.trip_status, t.remaining_seats,
               s.total_capacity, s.shuttle_status
        FROM trips t
        JOIN shuttles s ON s.shuttle_id = t.shuttle_id
        WHERE t.trip_id = ${existing.tripId}
        FOR UPDATE`;
      if (tripRows.length === 0) throw new NotFoundException('Trip not found');
      const trip = tripRows[0];

      // Eligibility: a trip that already departed cannot be cancelled.
      if (trip.trip_status === 'COMPLETED' || trip.trip_status === 'IN_PROGRESS') {
        throw new ConflictException(
          `Cancellation not allowed: trip already ${trip.trip_status.toLowerCase()}`,
        );
      }

      const seatRows = await tx.$queryRaw<
        { reservation_id: number; reservation_status: string }[]
      >`
        SELECT reservation_id, reservation_status
        FROM reservations
        WHERE reservation_id = ${reservationId}
        FOR UPDATE`;
      if (seatRows.length === 0) throw new NotFoundException('Reservation not found');
      if (seatRows[0].reservation_status === 'CANCELLED') {
        throw new ConflictException('Reservation is already cancelled');
      }

      // Conditional flip: only CONFIRMED -> CANCELLED. count must be 1,
      // so a repeated cancellation can NEVER restore the seat twice.
      const flipped = await tx.reservation.updateMany({
        where: { reservationId, reservationStatus: 'CONFIRMED' },
        data: { reservationStatus: 'CANCELLED' },
      });
      if (flipped.count !== 1) {
        throw new ConflictException('Reservation is already cancelled');
      }

      // Restore exactly one seat, guarded by the shuttle capacity.
      const restored = await tx.$executeRaw`
        UPDATE trips
        SET remaining_seats = remaining_seats + 1
        WHERE trip_id = ${existing.tripId}
          AND remaining_seats < ${trip.total_capacity}`;
      if (restored !== 1) {
        throw new ConflictException(
          'Could not restore the seat - cancellation rolled back',
        );
      }

      const saved = await tx.reservation.findUnique({
        where: { reservationId },
        include: RESERVATION_INCLUDE,
      });
      if (!saved) throw new NotFoundException('Reservation not found');
      return saved;
    });
  }
}
