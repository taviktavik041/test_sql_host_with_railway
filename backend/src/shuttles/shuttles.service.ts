import {
  ConflictException,
  Injectable,
  NotFoundException,
} from '@nestjs/common';
import { Shuttle } from '@prisma/client';
import { PrismaService } from '../prisma/prisma.service';
import { CreateShuttleDto } from './dto/create-shuttle.dto';
import { UpdateShuttleDto } from './dto/update-shuttle.dto';

/**
 * ShuttlesService = CRUD for shuttle vehicles.
 * totalCapacity > 0 is already enforced by the DTO and by the MySQL
 * CHECK constraint (chk_shuttles_capacity_positive).
 */
@Injectable()
export class ShuttlesService {
  constructor(private readonly prisma: PrismaService) {}

  findAll(): Promise<Shuttle[]> {
    return this.prisma.shuttle.findMany({ orderBy: { shuttleId: 'asc' } });
  }

  async findOne(shuttleId: number): Promise<Shuttle> {
    const shuttle = await this.prisma.shuttle.findUnique({ where: { shuttleId } });
    if (!shuttle) throw new NotFoundException('Shuttle not found');
    return shuttle;
  }

  create(dto: CreateShuttleDto): Promise<Shuttle> {
    return this.prisma.shuttle.create({
      data: {
        plateNumber: dto.plateNumber,
        totalCapacity: dto.totalCapacity,
        shuttleStatus: dto.shuttleStatus ?? 'ACTIVE',
      },
    });
  }

  async update(shuttleId: number, dto: UpdateShuttleDto): Promise<Shuttle> {
    await this.findOne(shuttleId);
    return this.prisma.shuttle.update({ where: { shuttleId }, data: { ...dto } });
  }

  async remove(shuttleId: number): Promise<{ deleted: true }> {
    await this.findOne(shuttleId);
    try {
      await this.prisma.shuttle.delete({ where: { shuttleId } });
    } catch {
      // Prisma P2003: trips still reference this shuttle.
      throw new ConflictException(
        'Cannot delete shuttle: trips are still assigned to it',
      );
    }
    return { deleted: true };
  }
}
