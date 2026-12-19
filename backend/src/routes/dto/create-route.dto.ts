import { ApiProperty } from '@nestjs/swagger';
import { IsString, MaxLength, MinLength } from 'class-validator';

/** Body for POST /api/v1/routes (ADMIN) */
export class CreateRouteDto {
  @ApiProperty({ example: 'Main Gate Loop', maxLength: 150 })
  @IsString()
  @MinLength(3)
  @MaxLength(150)
  routeName!: string;

  @ApiProperty({ example: 'Main Gate', maxLength: 100 })
  @IsString()
  @MinLength(2)
  @MaxLength(100)
  startLocation!: string;

  @ApiProperty({ example: 'Engineering Building', maxLength: 100 })
  @IsString()
  @MinLength(2)
  @MaxLength(100)
  endLocation!: string;
}
