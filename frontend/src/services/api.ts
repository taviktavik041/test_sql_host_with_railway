import axios, { AxiosError } from 'axios';

/**
 * The ONE place where the frontend talks to the backend.
 *
 * Simple English:
 * - baseURL comes from .env (VITE_API_BASE_URL=/api/v1) and is relative,
 *   so the Vite dev server proxies every /api call to NestJS on :3000.
 * - Every request automatically attaches the JWT from localStorage.
 * - If the API answers 401 we log out and go to /login (unless already
 *   there), so users never see a "half logged in" screen.
 */
const TOKEN_KEY = 'a02_token';

export const api = axios.create({
  baseURL: import.meta.env.VITE_API_BASE_URL ?? '/api/v1',
  headers: { 'Content-Type': 'application/json' },
});

api.interceptors.request.use((config) => {
  const token = localStorage.getItem(TOKEN_KEY);
  if (token) {
    config.headers.Authorization = `Bearer ${token}`;
  }
  return config;
});

api.interceptors.response.use(
  (response) => response,
  (error: AxiosError<{ message?: string | string[] }>) => {
    if (error.response?.status === 401 && !window.location.pathname.startsWith('/login')) {
      localStorage.removeItem(TOKEN_KEY);
      window.location.href = '/login';
    }
    return Promise.reject(error);
  },
);

/** Extract the backend error message for showing it to the user. */
export function errorMessage(err: unknown): string {
  if (axios.isAxiosError(err)) {
    const message = err.response?.data?.message;
    if (Array.isArray(message)) return message.join(', ');
    if (typeof message === 'string') return message;
    if (err.message === 'Network Error') return 'Cannot reach the server - is the backend running?';
    return err.message;
  }
  return 'Unexpected error';
}
