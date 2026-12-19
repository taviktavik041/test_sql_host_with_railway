import { SetMetadata } from '@nestjs/common';

/** Marks a route as PUBLIC: JwtAuthGuard will not require a token. */
export const IS_PUBLIC_KEY = 'isPublic';
export const Public = () => SetMetadata(IS_PUBLIC_KEY, true);
