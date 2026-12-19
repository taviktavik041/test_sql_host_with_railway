import { Injectable } from '@nestjs/common';
import { User } from '@prisma/client';
import { PrismaService } from '../prisma/prisma.service';

export interface CreateUserInput {
  email: string;
  name: string;
  passwordHash: string;
  role: 'STUDENT' | 'ADMIN';
}

/**
 * Thin data-access layer around the `users` table.
 * Keeps Prisma calls in one place for anything related to accounts.
 */
@Injectable()
export class UsersService {
  constructor(private readonly prisma: PrismaService) {}

  findByEmail(email: string): Promise<User | null> {
    return this.prisma.user.findUnique({ where: { email } });
  }

  findById(userId: number): Promise<User | null> {
    return this.prisma.user.findUnique({ where: { userId } });
  }

  create(input: CreateUserInput): Promise<User> {
    return this.prisma.user.create({ data: input });
  }
}
