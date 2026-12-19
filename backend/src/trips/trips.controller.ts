import {
  Body,
  Controller,
  Delete,
  Get,
  Param,
  ParseIntPipe,
  Patch,
  Post,
  Query,
} from '@nestjs/common';
import { ApiBearerAuth, ApiOperation, ApiTags } from '@nestjs/swagger';
import { TripsService } from './trips.service';
import { CreateTripDto } from './dto/create-trip.dto';
import { UpdateTripDto } from './dto/update-trip.dto';
import { TripQueryDto } from './dto/query-trip.dto';
import { Roles } from '../common/decorators/roles.decorator';
import { Public } from '../common/decorators/public.decorator';

@ApiTags('trips')
@Controller('trips')
export class TripsController {
  constructor(private readonly trips: TripsService) {}

  @Public()
  @Get()
  @ApiOperation({
    summary:
      'Search trips (public). Filters: routeId, departureDate, startLocation, endLocation, status, page, limit',
  })
  findAll(@Query() query: TripQueryDto) {
    return this.trips.findAll(query);
  }

  @Public()
  @Get(':id')
  @ApiOperation({ summary: 'Trip details with route + shuttle (public)' })
  findOne(@Param('id', ParseIntPipe) id: number) {
    return this.trips.findOne(id);
  }

  @Public()
  @Get(':id/seats')
  @ApiOperation({
    summary:
      'Live seat map for a trip (public). Occupied seats come from CONFIRMED reservations in MySQL.',
  })
  getSeats(@Param('id', ParseIntPipe) id: number) {
    return this.trips.getSeats(id);
  }

  @Post()
  @Roles('ADMIN')
  @ApiBearerAuth()
  @ApiOperation({ summary: 'Create a trip (ADMIN) - route/shuttle validated' })
  create(@Body() dto: CreateTripDto) {
    return this.trips.create(dto);
  }

  @Patch(':id')
  @Roles('ADMIN')
  @ApiBearerAuth()
  @ApiOperation({
    summary:
      'Update a trip (ADMIN). remaining_seats is NOT editable; cache is invalidated.',
  })
  update(@Param('id', ParseIntPipe) id: number, @Body() dto: UpdateTripDto) {
    return this.trips.update(id, dto);
  }

  @Delete(':id')
  @Roles('ADMIN')
  @ApiBearerAuth()
  @ApiOperation({ summary: 'Delete a trip only when no reservations exist (ADMIN)' })
  remove(@Param('id', ParseIntPipe) id: number) {
    return this.trips.remove(id);
  }
}
