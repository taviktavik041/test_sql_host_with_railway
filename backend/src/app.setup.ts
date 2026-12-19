import { INestApplication, ValidationPipe } from '@nestjs/common';
import { DocumentBuilder, SwaggerModule } from '@nestjs/swagger';
import { AllExceptionsFilter } from './common/filters/all-exceptions.filter';

/**
 * Shared application setup.
 *
 * Used by BOTH:
 *   - src/main.ts        (the real server)
 *   - test/*.spec.ts     (Jest + Supertest)
 * so tests always exercise exactly the same pipeline as production:
 * global prefix -> validation -> error filter -> Swagger.
 *
 * NOTE: the auth guards (JwtAuthGuard -> RolesGuard) are registered with
 * DI in AppModule (APP_GUARD), so they are active automatically for the
 * server AND for tests - no manual registration needed here.
 */
export function configureApp(app: INestApplication): void {
  // All business endpoints live under /api/v1 ... except Swagger (/api/docs).
  app.setGlobalPrefix('api/v1', { exclude: ['api/docs', 'api/docs/{*path}'] });

  // Reject unknown fields (e.g. a client trying to send userId/role)
  // and convert query strings ("?page=2") into numbers.
  app.useGlobalPipes(
    new ValidationPipe({
      whitelist: true,
      forbidNonWhitelisted: true,
      transform: true,
    }),
  );

  // Every unhandled error becomes the standard JSON error contract.
  app.useGlobalFilters(new AllExceptionsFilter());

  // Swagger UI at /api/docs
  const swaggerConfig = new DocumentBuilder()
    .setTitle('A02 - Campus Shuttle Seats API')
    .setDescription(
      'REST API for the campus shuttle reservation system. ' +
        'Reservation writes are validated inside a MySQL transaction with row locks.',
    )
    .setVersion('1.0')
    .addBearerAuth()
    .build();
  const document = SwaggerModule.createDocument(app, swaggerConfig);
  SwaggerModule.setup('api/docs', app, document, {
    swaggerOptions: { persistAuthorization: true },
  });
}
