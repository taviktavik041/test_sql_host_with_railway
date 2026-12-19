import { defineConfig } from 'vite';
import vue from '@vitejs/plugin-vue';
import tailwindcss from '@tailwindcss/vite';

/**
 * Vite config.
 *
 * Simple English:
 * - The browser only ever calls relative URLs like /api/v1/trips.
 * - Vite's dev server forwards /api to the NestJS backend on port 3000.
 *   This way the frontend never hardcodes http://localhost:3000 and the
 *   same build works behind any proxy in production.
 * - host 0.0.0.0 so the preview environment can reach the dev server.
 */
export default defineConfig({
  plugins: [vue(), tailwindcss()],
  server: {
    host: '0.0.0.0',
    port: 5173,
    // The sandbox preview is served under a generated hostname - allow it.
    allowedHosts: true,
    proxy: {
      '/api': {
        target: 'http://127.0.0.1:3000',
        changeOrigin: true,
      },
    },
  },
});
