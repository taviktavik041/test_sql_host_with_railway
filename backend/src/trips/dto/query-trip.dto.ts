import { ApiPropertyOptional } from '@nestjs/swagger';
import { Type } from 'class-transformer';
import {
  IsEnum,
  IsInt,
  IsISO8601,
  IsOptional,
  IsString,
  Max,
  MaxLength,
  Min,
} from 'class-validator';

export enum TripStatusFilter {
  SCHEDULED = 'SCHEDULED',
  IN_PROGRESS = 'IN_PROGRESS',
  COMPLETED = 'COMPLETED',
  CANCELLED = 'CANCELLED',
}

/**
 * Query string for GET /api/v1/trips
 * All fields optional; @Type converts "2" -> 2 so Prisma gets numbers.
 */
export class TripQueryDto {
  @ApiPropertyOptional({ example: 1 })
  @IsOptional()
  @Type(() => Number)
  @IsInt()
  @Min(1)
  routeId?: number;

  @ApiPropertyOptional({
    example: '2026-03-10',
    description: 'Departure date (YYYY-MM-DD), matches one calendar day',
  })
  @IsOptional()
  @IsISO8601()
  departureDate?: string;

  @ApiPropertyOptional({ example: 'Main Gate' })
  @IsOptional()
  @IsString()
  @MaxLength(100)
  startLocation?: string;

  @ApiPropertyOptional({ example: 'Engineering Building' })
  @IsOptional()
  @IsString()
  @MaxLength(100)
  endLocation?: string;

  @ApiPropertyOptional({ enum: TripStatusFilter })
  @IsOptional()
  @IsEnum(TripStatusFilter)
  status?: TripStatusFilter;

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
