import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';
import { IsEnum, IsInt, IsOptional, IsString, Matches, MaxLength, Min } from 'class-validator';

export enum ShuttleStatusInput {
  ACTIVE = 'ACTIVE',
  MAINTENANCE = 'MAINTENANCE',
  INACTIVE = 'INACTIVE',
}

/** Body for POST /api/v1/shuttles (ADMIN) */
export class CreateShuttleDto {
  @ApiProperty({ example: 'SH-1006', maxLength: 30 })
  @IsString()
  @Matches(/^[A-Za-z0-9-]+$/, {
    message: 'plateNumber may only contain letters, numbers and dashes',
  })
  @MaxLength(30)
  plateNumber!: string;

  @ApiProperty({ example: 24, minimum: 1 })
  @IsInt()
  @Min(1)
  totalCapacity!: number;

  @ApiPropertyOptional({ enum: ShuttleStatusInput, default: 'ACTIVE' })
  @IsOptional()
  @IsEnum(ShuttleStatusInput)
  shuttleStatus?: ShuttleStatusInput;
}
