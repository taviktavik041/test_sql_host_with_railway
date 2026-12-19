import { Module } from '@nestjs/common';
import { CacheService } from './cache.service';
import { CacheController } from './cache.controller';

/**
 * CacheModule = Cache-Aside demonstration over trip_lookup_cache.
 * Exported so Routes/Trips services can invalidate entries after updates.
 */
@Module({
  controllers: [CacheController],
  providers: [CacheService],
  exports: [CacheService],
})
export class CacheModule {}
