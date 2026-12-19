import { Controller, Delete, Get, Param, ParseIntPipe, Post } from '@nestjs/common';
import { ApiBearerAuth, ApiOperation, ApiTags } from '@nestjs/swagger';
import { CacheService } from './cache.service';
import { Roles } from '../common/decorators/roles.decorator';
import { Public } from '../common/decorators/public.decorator';

/**
 * Cache demonstration endpoints (academic Cache-Aside simulation).
 * They expose metadata (source = HIT / MISS / EXPIRED / REFRESH) so the
 * class can SEE the pattern working. No secrets are returned.
 */
@ApiTags('cache')
@Controller('cache/trips')
export class CacheController {
  constructor(private readonly cache: CacheService) {}

  @Public()
  @Get(':tripId')
  @ApiOperation({
    summary: 'Cache-Aside lookup (public): returns source HIT, MISS or EXPIRED',
  })
  get(@Param('tripId', ParseIntPipe) tripId: number) {
    return this.cache.getTripWithCache(tripId);
  }

  @Delete(':tripId')
  @Roles('ADMIN')
  @ApiBearerAuth()
  @ApiOperation({ summary: 'Invalidate the cached trip copy (ADMIN)' })
  remove(@Param('tripId', ParseIntPipe) tripId: number) {
    return this.cache.invalidate(tripId);
  }

  @Post(':tripId/refresh')
  @Roles('ADMIN')
  @ApiBearerAuth()
  @ApiOperation({ summary: 'Force a cache reload from the source tables (ADMIN)' })
  refresh(@Param('tripId', ParseIntPipe) tripId: number) {
    return this.cache.refresh(tripId);
  }
}
