import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';
import { Type } from 'class-transformer';
import {
  IsEnum,
  IsInt,
  IsNotEmpty,
  IsOptional,
  Min,
} from 'class-validator';

export enum TripStatusInput {
  SCHEDULED = 'SCHEDULED',
  IN_PROGRESS = 'IN_PROGRESS',
  COMPLETED = 'COMPLETED',
  CANCELLED = 'CANCELLED',
}

/** Body for POST /api/v1/trips (ADMIN) */
export class CreateTripDto {
  @ApiProperty({ example: 1 })
  @IsInt()
  @Min(1)
  routeId!: number;

  @ApiProperty({ example: 1 })
  @IsInt()
  @Min(1)
  shuttleId!: number;

  @ApiProperty({
    example: '2026-03-10T08:00:00.000Z',
    description: 'ISO date-time of the departure',
  })
  @IsNotEmpty()
  @Type(() => Date)
  departureTime!: Date;

  @ApiPropertyOptional({ enum: TripStatusInput, default: 'SCHEDULED' })
  @IsOptional()
  @IsEnum(TripStatusInput)
  tripStatus?: TripStatusInput;
}
