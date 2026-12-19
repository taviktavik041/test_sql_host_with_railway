import {
  Body,
  Controller,
  Get,
  Param,
  ParseIntPipe,
  Patch,
  Post,
  Query,
} from '@nestjs/common';
import { ApiBearerAuth, ApiOperation, ApiTags } from '@nestjs/swagger';
import { ReservationsService } from './reservations.service';
import { CreateReservationDto } from './dto/create-reservation.dto';
import { ReservationQueryDto } from './dto/query-reservation.dto';
import { Roles } from '../common/decorators/roles.decorator';
import { CurrentUser, JwtUser } from '../common/decorators/current-user.decorator';

@ApiTags('reservations')
@ApiBearerAuth()
@Controller('reservations')
export class ReservationsController {
  constructor(private readonly reservations: ReservationsService) {}

  @Post()
  @ApiOperation({
    summary:
      'Reserve a seat (logged-in user). Owner comes from the JWT; the server re-validates trip, shuttle, seat and availability inside a transaction.',
  })
  create(@Body() dto: CreateReservationDto, @CurrentUser() user: JwtUser) {
    return this.reservations.create(dto, user);
  }

  // NOTE: "my" MUST be declared before ":id" - otherwise Express matches
  // "my" as an id and ParseIntPipe would reject it.
  @Get('my')
  @ApiOperation({ summary: 'My reservations (identity from the JWT)' })
  findMy(@CurrentUser() user: JwtUser) {
    return this.reservations.findMy(user);
  }

  @Get()
  @Roles('ADMIN')
  @ApiOperation({
    summary:
      'All reservations (ADMIN). Filters: tripId, status, passengerName, page, limit',
  })
  findAll(@Query() query: ReservationQueryDto) {
    return this.reservations.findAll(query);
  }

  @Get(':id')
  @ApiOperation({ summary: 'One reservation - owner or ADMIN only' })
  findOne(@Param('id', ParseIntPipe) id: number, @CurrentUser() user: JwtUser) {
    return this.reservations.findOne(id, user);
  }

  @Patch(':id/cancel')
  @ApiOperation({
    summary:
      'Cancel a reservation - owner or ADMIN. Restores the seat exactly once (repeat calls return 409).',
  })
  cancel(@Param('id', ParseIntPipe) id: number, @CurrentUser() user: JwtUser) {
    return this.reservations.cancel(id, user);
  }
}
