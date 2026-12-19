import { ApiPropertyOptional } from '@nestjs/swagger';
import { Type } from 'class-transformer';
import {
  IsEnum,
  IsInt,
  IsOptional,
  IsString,
  Max,
  MaxLength,
  Min,
} from 'class-validator';

export enum ReservationStatusFilter {
  CONFIRMED = 'CONFIRMED',
  CANCELLED = 'CANCELLED',
}

/** Query string for GET /api/v1/reservations (ADMIN) */
export class ReservationQueryDto {
  @ApiPropertyOptional({ example: 1001 })
  @IsOptional()
  @Type(() => Number)
  @IsInt()
  @Min(1)
  tripId?: number;

  @ApiPropertyOptional({ enum: ReservationStatusFilter })
  @IsOptional()
  @IsEnum(ReservationStatusFilter)
  status?: ReservationStatusFilter;

  @ApiPropertyOptional({ example: 'Dara', description: 'Search passenger names' })
  @IsOptional()
  @IsString()
  @MaxLength(120)
  passengerName?: string;

  @ApiPropertyOptional({ example: 1, default: 1 })
  @IsOptional()
  @Type(() => Number)
  @IsInt()
  @Min(1)
  page?: number = 1;

  @ApiPropertyOptional({ example: 20, default: 20, maximum: 100 })
  @IsOptional()
  @Type(() => Number)
  @IsInt()
  @Min(1)
  @Max(100)
  limit?: number = 20;
}
