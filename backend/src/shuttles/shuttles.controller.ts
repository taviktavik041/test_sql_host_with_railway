import {
  Body,
  Controller,
  Delete,
  Get,
  Param,
  ParseIntPipe,
  Patch,
  Post,
} from '@nestjs/common';
import { ApiBearerAuth, ApiOperation, ApiTags } from '@nestjs/swagger';
import { ShuttlesService } from './shuttles.service';
import { CreateShuttleDto } from './dto/create-shuttle.dto';
import { UpdateShuttleDto } from './dto/update-shuttle.dto';
import { Roles } from '../common/decorators/roles.decorator';
import { Public } from '../common/decorators/public.decorator';

@ApiTags('shuttles')
@Controller('shuttles')
export class ShuttlesController {
  constructor(private readonly shuttles: ShuttlesService) {}

  @Public()
  @Get()
  @ApiOperation({ summary: 'List all shuttles (public)' })
  findAll() {
    return this.shuttles.findAll();
  }

  @Public()
  @Get(':id')
  @ApiOperation({ summary: 'One shuttle by id (public)' })
  findOne(@Param('id', ParseIntPipe) id: number) {
    return this.shuttles.findOne(id);
  }

  @Post()
  @Roles('ADMIN')
  @ApiBearerAuth()
  @ApiOperation({ summary: 'Create a shuttle (ADMIN)' })
  create(@Body() dto: CreateShuttleDto) {
    return this.shuttles.create(dto);
  }

  @Patch(':id')
  @Roles('ADMIN')
  @ApiBearerAuth()
  @ApiOperation({ summary: 'Update a shuttle / change status (ADMIN)' })
  update(@Param('id', ParseIntPipe) id: number, @Body() dto: UpdateShuttleDto) {
    return this.shuttles.update(id, dto);
  }

  @Delete(':id')
  @Roles('ADMIN')
  @ApiBearerAuth()
  @ApiOperation({ summary: 'Delete a shuttle only when no trips reference it (ADMIN)' })
  remove(@Param('id', ParseIntPipe) id: number) {
    return this.shuttles.remove(id);
  }
}
