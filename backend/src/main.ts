import { NestFactory } from '@nestjs/core';
import { AppModule } from './app.module';
import { configureApp } from './app.setup';

/**
 * Application entry point.
 *
 * Simple English:
 * 1. Create the NestJS app.
 * 2. Apply the shared setup (prefix /api/v1, validation, errors, Swagger)
 *    - same setup the automated tests use.
 * 3. Allow the Vue dev server (FRONTEND_URL) to call the API (CORS).
 * 4. Listen on 0.0.0.0 so the app is reachable from outside the sandbox.
 */
async function bootstrap(): Promise<void> {
  const app = await NestFactory.create(AppModule);

  configureApp(app);

  app.enableCors({
    origin: process.env.FRONTEND_URL ?? 'http://localhost:5173',
    credentials: true,
  });

  const port = Number(process.env.PORT ?? 3000);
  await app.listen(port, '0.0.0.0');
  // eslint-disable-next-line no-console
  console.log(`API listening on http://0.0.0.0:${port}/api/v1`);
  // eslint-disable-next-line no-console
  console.log(`Swagger docs : http://0.0.0.0:${port}/api/docs`);
}

void bootstrap();
