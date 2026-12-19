/// <reference types="vite/client" />

/** Environment variables exposed by Vite (see .env / .env.example). */
interface ImportMetaEnv {
  readonly VITE_API_BASE_URL?: string;
}

interface ImportMeta {
  readonly env: ImportMetaEnv;
}
