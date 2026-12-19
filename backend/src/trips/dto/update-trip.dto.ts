import { ApiPropertyOptional } from '@nestjs/swagger';
import { Type } from 'class-transformer';
import { IsEnum, IsInt, IsOptional, Min } from 'class-validator';
import { TripStatusInput } from './create-trip.dto';

/**
 * PATCH body for /api/v1/trips/:id (ADMIN).
 * NOTE: remaining_seats is intentionally NOT editable here - it is only
 * changed inside reservation/cancellation transactions.
 */
export class UpdateTripDto {
  @ApiPropertyOptional({ example: 2 })
  @IsOptional()
  @IsInt()
  @Min(1)
  routeId?: number;

  @ApiPropertyOptional({ example: 2 })
  @IsOptional()
  @IsInt()
  @Min(1)
  shuttleId?: number;

  @ApiPropertyOptional({ example: '2026-03-10T09:30:00.000Z' })
  @IsOptional()
  @Type(() => Date)
  departureTime?: Date;

  @ApiPropertyOptional({ enum: TripStatusInput })
  @IsOptional()
  @IsEnum(TripStatusInput)
  tripStatus?: TripStatusInput;
}
