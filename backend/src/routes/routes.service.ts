import {
  ConflictException,
  Injectable,
  NotFoundException,
} from '@nestjs/common';
import { Route } from '@prisma/client';
import { PrismaService } from '../prisma/prisma.service';
import { CreateRouteDto } from './dto/create-route.dto';
import { UpdateRouteDto } from './dto/update-route.dto';
import { CacheService } from '../cache/cache.service';

/**
 * RoutesService = CRUD for shuttle routes.
 * Delete is "safe deletion": if any trip still uses the route the DB
 * foreign key would refuse - we catch that and return a friendly 409.
 */
@Injectable()
export class RoutesService {
  constructor(
    private readonly prisma: PrismaService,
    private readonly cache: CacheService,
  ) {}

  findAll(): Promise<Route[]> {
    return this.prisma.route.findMany({ orderBy: { routeId: 'asc' } });
  }

  async findOne(routeId: number): Promise<Route> {
    const route = await this.prisma.route.findUnique({ where: { routeId } });
    if (!route) throw new NotFoundException('Route not found');
    return route;
  }

  create(dto: CreateRouteDto): Promise<Route> {
    return this.prisma.route.create({ data: dto });
  }

  async update(routeId: number, dto: UpdateRouteDto): Promise<Route> {
    await this.findOne(routeId); // 404 if it does not exist
    const updated = await this.prisma.route.update({
      where: { routeId },
      data: dto,
    });
    // A renamed route must not be served from a stale cache entry.
    await this.cache.invalidateForRoute(routeId);
    return updated;
  }

  async remove(routeId: number): Promise<{ deleted: true }> {
    await this.findOne(routeId);
    try {
      await this.prisma.route.delete({ where: { routeId } });
    } catch {
      // Prisma P2003: trips still reference this route.
      throw new ConflictException(
        'Cannot delete route: trips are still assigned to it',
      );
    }
    await this.cache.invalidateForRoute(routeId);
    return { deleted: true };
  }
}
