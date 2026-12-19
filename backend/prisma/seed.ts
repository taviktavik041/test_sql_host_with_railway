/**
 * Prisma seed - creates ONLY the two demo login accounts.
 * Idempotent: running it twice does not duplicate anything.
 *
 * The 2,000+ trip/reservation rows already live in the database
 * (created by database/02_seed_data.sql and 03_generate_sample_data.sql)
 * - they are intentionally NOT duplicated here.
 *
 * Demo credentials (placeholder, safe for coursework):
 *   admin@campus.edu   / Admin123!   (ADMIN)
 *   student@campus.edu / Student123! (STUDENT)
 */
import { PrismaClient } from '@prisma/client';
import * as bcrypt from 'bcryptjs';

const prisma = new PrismaClient();

async function main(): Promise<void> {
  const users = [
    {
      email: 'admin@campus.edu',
      name: 'Campus Admin',
      password: 'Admin123!',
      role: 'ADMIN' as const,
    },
    {
      email: 'student@campus.edu',
      name: 'Demo Student',
      password: 'Student123!',
      role: 'STUDENT' as const,
    },
  ];

  for (const u of users) {
    const existing = await prisma.user.findUnique({ where: { email: u.email } });
    if (existing) {
      console.log(`seed: ${u.email} already exists - skipped`);
      continue;
    }
    await prisma.user.create({
      data: {
        email: u.email,
        name: u.name,
        passwordHash: await bcrypt.hash(u.password, 10),
        role: u.role,
      },
    });
    console.log(`seed: created ${u.role} account ${u.email}`);
  }
}

main()
  .catch((e) => {
    console.error(e);
    process.exit(1);
  })
  .finally(() => prisma.$disconnect());
