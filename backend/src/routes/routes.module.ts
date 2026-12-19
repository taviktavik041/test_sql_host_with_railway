import { Module } from '@nestjs/common';
import { RoutesService } from './routes.service';
import { RoutesController } from './routes.controller';
import { CacheModule } from '../cache/cache.module';

/** Routes feature: list/create/update/delete shuttle routes. */
@Module({
  imports: [CacheModule], // route renames must invalidate cached trips
  controllers: [RoutesController],
  providers: [RoutesService],
})
export class RoutesModule {}
