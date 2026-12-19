import { Module } from '@nestjs/common';
import { TripsService } from './trips.service';
import { TripsController } from './trips.controller';
import { CacheModule } from '../cache/cache.module';

/** Trips feature: search, seat maps and admin CRUD. */
@Module({
  imports: [CacheModule], // trip updates must invalidate cached copies
  controllers: [TripsController],
  providers: [TripsService],
})
export class TripsModule {}
