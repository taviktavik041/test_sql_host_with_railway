import { Module } from '@nestjs/common';
import { AdminService } from './admin.service';
import { AdminController } from './admin.controller';

/** Admin dashboard statistics. */
@Module({
  controllers: [AdminController],
  providers: [AdminService],
})
export class AdminModule {}
