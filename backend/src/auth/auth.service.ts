import {
  ConflictException,
  Injectable,
  UnauthorizedException,
} from '@nestjs/common';
import { JwtService } from '@nestjs/jwt';
import * as bcrypt from 'bcryptjs';
import { UsersService } from '../users/users.service';
import { RegisterDto } from './dto/register.dto';
import { LoginDto } from './dto/login.dto';
import { JwtUser } from '../common/decorators/current-user.decorator';

/** Safe user object - NEVER contains passwordHash. */
export interface SafeUser {
  userId: number;
  email: string;
  name: string;
  role: 'STUDENT' | 'ADMIN';
  createdAt: Date;
}

@Injectable()
export class AuthService {
  constructor(
    private readonly users: UsersService,
    private readonly jwt: JwtService,
  ) {}

  /** Create a new STUDENT account. Registration always creates STUDENT. */
  async register(dto: RegisterDto): Promise<{ accessToken: string; user: SafeUser }> {
    const existing = await this.users.findByEmail(dto.email);
    if (existing) {
      throw new ConflictException('An account with this email already exists');
    }
    // 10 salt rounds: one-way hash, the plain password is never saved.
    const passwordHash = await bcrypt.hash(dto.password, 10);
    const user = await this.users.create({
      email: dto.email,
      name: dto.name,
      passwordHash,
      role: 'STUDENT',
    });
    return { accessToken: await this.sign(user), user: this.safe(user) };
  }

  /** Check credentials and return a JWT. */
  async login(dto: LoginDto): Promise<{ accessToken: string; user: SafeUser }> {
    const user = await this.users.findByEmail(dto.email);
    // Same message for "no such user" and "wrong password"
    // so attackers cannot guess which emails exist.
    const ok = user ? await bcrypt.compare(dto.password, user.passwordHash) : false;
    if (!user || !ok) {
      throw new UnauthorizedException('Invalid email or password');
    }
    return { accessToken: await this.sign(user), user: this.safe(user) };
  }

  /** Current user from the verified token (never from a request body). */
  async me(currentUser: JwtUser): Promise<SafeUser> {
    const user = await this.users.findById(currentUser.sub);
    if (!user) throw new UnauthorizedException('Account no longer exists');
    return this.safe(user);
  }

  private async sign(user: {
    userId: number;
    email: string;
    name: string;
    role: string;
  }): Promise<string> {
    return this.jwt.signAsync({
      sub: user.userId,
      email: user.email,
      name: user.name,
      role: user.role,
    });
  }

  private safe(user: {
    userId: number;
    email: string;
    name: string;
    role: string;
    createdAt: Date;
  }): SafeUser {
    return {
      userId: user.userId,
      email: user.email,
      name: user.name,
      role: user.role as 'STUDENT' | 'ADMIN',
      createdAt: user.createdAt,
    };
  }
}
