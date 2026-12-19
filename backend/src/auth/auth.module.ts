import { Module } from '@nestjs/common';
import { AuthService } from './auth.service';
import { AuthController } from './auth.controller';
import { UsersModule } from '../users/users.module';

/**
 * AuthModule: register + login + "who am I".
 * Passwords are hashed with bcryptjs - plain passwords are never stored
 * and password hashes are never returned by the API.
 */
@Module({
  imports: [UsersModule],
  controllers: [AuthController],
  providers: [AuthService],
})
export class AuthModule {}
