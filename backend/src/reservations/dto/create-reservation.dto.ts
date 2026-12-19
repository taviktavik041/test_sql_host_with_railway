import { ApiProperty } from '@nestjs/swagger';
import { IsInt, IsString, Max, MaxLength, Min, MinLength } from 'class-validator';

/**
 * Body for POST /api/v1/reservations (authenticated student).
 *
 * NOTE: there is NO userId field here on purpose - the owner always
 * comes from the verified JWT (@CurrentUser), never from the body.
 */
export class CreateReservationDto {
  @ApiProperty({ example: 1001 })
  @IsInt()
  @Min(1)
  tripId!: number;

  @ApiProperty({ example: 'Dara', minLength: 2, maxLength: 120 })
  @IsString()
  @MinLength(2)
  @MaxLength(120)
  passengerName!: string;

  @ApiProperty({
    example: 3,
    description: 'Seat number (1..capacity). The server re-validates everything.',
  })
  @IsInt()
  @Min(1)
  @Max(1000)
  seatNumber!: number;
}
