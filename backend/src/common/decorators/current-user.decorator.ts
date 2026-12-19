import { createParamDecorator, ExecutionContext } from '@nestjs/common';

/**
 * Injects the JWT payload of the current user into a controller method.
 * Example:  async findMy(@CurrentUser() user: JwtUser) { ... }
 *
 * NEVER trust an id coming from the request body for ownership checks -
 * always use this value, it comes from the verified token.
 */
export interface JwtUser {
  sub: number; // user id
  email: string;
  name: string;
  role: 'STUDENT' | 'ADMIN';
}

export const CurrentUser = createParamDecorator(
  (_data: unknown, ctx: ExecutionContext): JwtUser => {
    const request = ctx.switchToHttp().getRequest();
    return request.user as JwtUser;
  },
);
