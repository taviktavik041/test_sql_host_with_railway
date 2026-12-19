/**
 * TypeScript shapes of the API responses (mirrors the backend DTOs).
 * Keeping them in one file makes it easy to see the whole data model.
 */

export interface Route {
  routeId: number;
  routeName: string;
  startLocation: string;
  endLocation: string;
  createdAt: string;
}

export type ShuttleStatus = 'ACTIVE' | 'MAINTENANCE' | 'INACTIVE';
export type TripStatus = 'SCHEDULED' | 'IN_PROGRESS' | 'COMPLETED' | 'CANCELLED';
export type ReservationStatus = 'CONFIRMED' | 'CANCELLED';
export type Role = 'STUDENT' | 'ADMIN';

export interface Shuttle {
  shuttleId: number;
  plateNumber: string;
  totalCapacity: number;
  shuttleStatus: ShuttleStatus;
  createdAt: string;
}

export interface Trip {
  tripId: number;
  routeId: number;
  shuttleId: number;
  departureTime: string;
  remainingSeats: number;
  tripStatus: TripStatus;
  createdAt: string;
  route?: Route;
  shuttle?: Shuttle;
}

export interface TripPage {
  data: Trip[];
  meta: PageMeta;
}

export interface PageMeta {
  page: number;
  limit: number;
  total: number;
  totalPages: number;
}

export type SeatStatus = 'AVAILABLE' | 'OCCUPIED';

export interface Seat {
  seatNumber: number;
  label: string;
  status: SeatStatus;
}

export interface SeatMapData {
  tripId: number;
  capacity: number;
  remainingSeats: number;
  seats: Seat[];
}

export interface User {
  userId: number;
  email: string;
  name: string;
  role: Role;
  createdAt: string;
}

export interface AuthResponse {
  accessToken: string;
  user: User;
}

export interface Reservation {
  reservationId: number;
  tripId: number;
  passengerName: string;
  seatNumber: number;
  reservationTime: string;
  reservationStatus: ReservationStatus;
  userId: number | null;
  trip?: Trip;
  user?: Pick<User, 'userId' | 'email' | 'name' | 'role'>;
}

export interface ReservationPage {
  data: Reservation[];
  meta: PageMeta;
}

export type CacheSource = 'HIT' | 'MISS' | 'EXPIRED' | 'REFRESH';

export interface CacheResult {
  source: CacheSource;
  note: string;
  trip: {
    tripId: number;
    routeName: string | null;
    departureTime: string | null;
  };
  cachedAt: string | null;
  expiresAt: string | null;
}

export interface AdminStats {
  totalRoutes: number;
  totalShuttles: number;
  totalTrips: number;
  totalReservations: number;
  confirmedReservations: number;
  availableSeats: number;
  upcomingTrips: number;
}
