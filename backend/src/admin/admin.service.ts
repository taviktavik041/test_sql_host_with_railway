import { Injectable } from '@nestjs/common';
import { PrismaService } from '../prisma/prisma.service';

export interface AdminStats {
  totalRoutes: number;
  totalShuttles: number;
  totalTrips: number;
  totalReservations: number;
  confirmedReservations: number;
  availableSeats: number;
  upcomingTrips: number;
}

/**
 * Dashboard numbers - every value is a real aggregate query,
 * nothing is hardcoded in the frontend.
 */
@Injectable()
export class AdminService {
  constructor(private readonly prisma: PrismaService) {}

  async getStats(): Promise<AdminStats> {
    const now = new Date();
    const [
      totalRoutes,
      totalShuttles,
      totalTrips,
      totalReservations,
      confirmedReservations,
      seatAggregate,
      upcomingTrips,
    ] = await this.prisma.$transaction([
      this.prisma.route.count(),
      this.prisma.shuttle.count(),
      this.prisma.trip.count(),
      this.prisma.reservation.count(),
      this.prisma.reservation.count({ where: { reservationStatus: 'CONFIRMED' } }),
      this.prisma.trip.aggregate({
        where: { tripStatus: 'SCHEDULED' },
        _sum: { remainingSeats: true },
      }),
      this.prisma.trip.count({
        where: { tripStatus: 'SCHEDULED', departureTime: { gte: now } },
      }),
    ]);

    return {
      totalRoutes,
      totalShuttles,
      totalTrips,
      totalReservations,
      confirmedReservations,
      availableSeats: seatAggregate._sum.remainingSeats ?? 0,
      upcomingTrips,
    };
  }
}
