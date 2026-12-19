import { createApp } from 'vue';
import { createPinia } from 'pinia';
import App from './App.vue';
import router from './router';
import './style.css';

/**
 * App entry point:
 * 1. Vue with Pinia (state) and Vue Router (pages).
 * 2. The auth store restores the session from localStorage before the
 *    first page renders (so guarded routes work immediately).
 */
const app = createApp(App);
const pinia = createPinia();

app.use(pinia);
app.use(router);

// Restore login state early (fire and forget - guarded routes wait via router).
import { useAuthStore } from './stores/auth';
const auth = useAuthStore();
void auth.restore();

app.mount('#app');
