import { defineStore } from 'pinia';
import { api } from '../services/api';
import type { AuthResponse, User } from '../services/types';

const TOKEN_KEY = 'a02_token';

/**
 * Auth store - single source of truth for "who am I".
 *
 * Simple English:
 * - token + user are saved in localStorage so a refresh keeps you logged in.
 * - restore() runs once at startup and asks the API /auth/me with the saved
 *   token to make sure it is still valid.
 */
interface AuthState {
  token: string | null;
  user: User | null;
  loading: boolean;
}

export const useAuthStore = defineStore('auth', {
  state: (): AuthState => ({
    token: localStorage.getItem(TOKEN_KEY),
    user: null,
    loading: false,
  }),
  getters: {
    isLoggedIn: (s): boolean => s.token !== null && s.user !== null,
    isAdmin: (s): boolean => s.user?.role === 'ADMIN',
  },
  actions: {
    /** Re-validate the stored token and load the profile. */
    async restore() {
      if (!this.token) return;
      try {
        const { data } = await api.get<User>('/auth/me');
        this.user = data;
      } catch {
        // Token expired or revoked -> clean up.
        this.logout();
      }
    },
    async login(email: string, password: string) {
      this.loading = true;
      try {
        const { data } = await api.post<AuthResponse>('/auth/login', { email, password });
        this.setSession(data);
      } finally {
        this.loading = false;
      }
    },
    async register(name: string, email: string, password: string) {
      this.loading = true;
      try {
        const { data } = await api.post<AuthResponse>('/auth/register', { name, email, password });
        this.setSession(data);
      } finally {
        this.loading = false;
      }
    },
    setSession(data: AuthResponse) {
      this.token = data.accessToken;
      this.user = data.user;
      localStorage.setItem(TOKEN_KEY, data.accessToken);
    },
    logout() {
      this.token = null;
      this.user = null;
      localStorage.removeItem(TOKEN_KEY);
    },
  },
});
