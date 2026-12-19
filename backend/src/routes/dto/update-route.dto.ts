import { PartialType } from '@nestjs/swagger';
import { CreateRouteDto } from './create-route.dto';

/** PATCH body = every CreateRouteDto field becomes optional. */
export class UpdateRouteDto extends PartialType(CreateRouteDto) {}
