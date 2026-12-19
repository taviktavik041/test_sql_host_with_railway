import { ApiProperty } from '@nestjs/swagger';
import { IsEmail, IsString, MinLength } from 'class-validator';

/** Body for POST /api/v1/auth/login */
export class LoginDto {
  @ApiProperty({ example: 'student@campus.edu' })
  @IsEmail()
  email!: string;

  @ApiProperty({ example: 'Passw0rd!' })
  @IsString()
  @MinLength(6)
  password!: string;
}
