import { Module } from '@nestjs/common';
import { APP_GUARD } from '@nestjs/core';
import { ConfigModule, ConfigService } from '@nestjs/config';
import { JwtModule } from '@nestjs/jwt';
import { validateEnv } from './config/env.validation';
import { PrismaModule } from './prisma/prisma.module';
import { JwtAuthGuard } from './common/guards/jwt-auth.guard';
import { RolesGuard } from './common/guards/roles.guard';
import { AuthModule } from './auth/auth.module';
import { UsersModule } from './users/users.module';
import { RoutesModule } from './routes/routes.module';
import { ShuttlesModule } from './shuttles/shuttles.module';
import { TripsModule } from './trips/trips.module';
import { ReservationsModule } from './reservations/reservations.module';
import { CacheModule } from './cache/cache.module';
import { AdminModule } from './admin/admin.module';

/**
 * Root module.
 *
 * - ConfigModule  : loads .env and VALIDATES it at startup (fail fast).
 * - JwtModule     : signs/verifies access tokens (global, so every
 *                   module can inject JwtService).
 * - PrismaModule  : one PrismaService for the whole app (global).
 * - Feature modules: auth, users, routes, shuttles, trips,
 *                   reservations, cache, admin.
 * - Global guards : JwtAuthGuard runs first (is the user logged in?),
 *                   then RolesGuard (is the role allowed?).
 *                   Routes marked with @Public() skip the login check.
 */
@Module({
  imports: [
    ConfigModule.forRoot({
      isGlobal: true,
      validate: validateEnv,
    }),
    JwtModule.registerAsync({
      global: true,
      inject: [ConfigService],
      useFactory: (config: ConfigService) => ({
        secret: config.get<string>('JWT_SECRET'),
        signOptions: { expiresIn: '12h' },
      }),
    }),
    PrismaModule,
    AuthModule,
    UsersModule,
    RoutesModule,
    ShuttlesModule,
    TripsModule,
    ReservationsModule,
    CacheModule,
    AdminModule,
  ],
  providers: [
    { provide: APP_GUARD, useClass: JwtAuthGuard },
    { provide: APP_GUARD, useClass: RolesGuard },
  ],
})
export class AppModule {}
