import { Module } from '@nestjs/common';
import { ShuttlesService } from './shuttles.service';
import { ShuttlesController } from './shuttles.controller';

/** Shuttles feature: list/create/update/delete shuttle vehicles. */
@Module({
  controllers: [ShuttlesController],
  providers: [ShuttlesService],
})
export class ShuttlesModule {}
