import { plainToInstance } from 'class-transformer';
import { IsInt, IsOptional, IsString, MinLength, validateSync } from 'class-validator';

/**
 * Environment variables are checked ONCE at startup.
 * If something is missing or wrong the app refuses to start,
 * instead of failing later with a confusing error.
 */
class EnvVariables {
  @IsString()
  DATABASE_URL!: string;

  @IsString()
  @MinLength(8, { message: 'JWT_SECRET must be at least 8 characters long' })
  JWT_SECRET!: string;

  @IsOptional()
  @IsInt()
  PORT?: number;

  @IsOptional()
  @IsString()
  FRONTEND_URL?: string;
}

export function validateEnv(config: Record<string, unknown>): EnvVariables {
  const validated = plainToInstance(EnvVariables, config, {
    enableImplicitConversion: true,
  });
  const errors = validateSync(validated, {
    skipMissingProperties: false,
  });
  if (errors.length > 0) {
    const details = errors
      .map((e) => `${Object.keys(e.constraints ?? {}).join(', ')}: ${e.toString()}`)
      .join(' | ');
    throw new Error(`Invalid environment configuration -> ${details}`);
  }
  return validated;
}
