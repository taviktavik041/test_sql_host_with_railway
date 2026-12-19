import { PartialType } from '@nestjs/swagger';
import { CreateShuttleDto } from './create-shuttle.dto';

/** PATCH body for /api/v1/shuttles/:id - every field optional. */
export class UpdateShuttleDto extends PartialType(CreateShuttleDto) {}
