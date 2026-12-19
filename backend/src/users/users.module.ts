import { Module } from '@nestjs/common';
import { UsersService } from './users.service';

/**
 * UsersModule stores the login accounts (users table).
 * Only services use it (auth, reservations) - no public /users API
 * is exposed for this academic project.
 */
@Module({
  providers: [UsersService],
  exports: [UsersService],
})
export class UsersModule {}
