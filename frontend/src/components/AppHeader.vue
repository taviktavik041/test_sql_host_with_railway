<script setup lang="ts">
import { useRouter } from 'vue-router';
import { useAuthStore } from '../stores/auth';
import { useToastStore } from '../stores/toast';

const auth = useAuthStore();
const toast = useToastStore();
const router = useRouter();

function logout() {
  auth.logout();
  toast.info('Logged out');
  router.push({ name: 'home' });
}
</script>

<template>
  <header class="sticky top-0 z-40 border-b border-slate-200 bg-white/90 backdrop-blur">
    <div class="mx-auto flex max-w-6xl flex-wrap items-center gap-x-6 gap-y-2 px-4 py-3">
      <RouterLink :to="{ name: 'home' }" class="flex items-center gap-2 font-bold text-slate-900">
        <span class="flex h-8 w-8 items-center justify-center rounded-lg bg-emerald-600 text-sm text-white">A02</span>
        Campus Shuttle
      </RouterLink>

      <nav class="flex flex-wrap items-center gap-4 text-sm font-medium text-slate-600">
        <RouterLink :to="{ name: 'trip-search' }" class="hover:text-emerald-700">Find trips</RouterLink>
        <RouterLink v-if="auth.isLoggedIn" :to="{ name: 'my-reservations' }" class="hover:text-emerald-700">
          My reservations
        </RouterLink>
        <RouterLink v-if="auth.isAdmin" :to="{ name: 'admin-dashboard' }" class="hover:text-emerald-700">
          Admin
        </RouterLink>
      </nav>

      <div class="ml-auto flex items-center gap-3 text-sm">
        <template v-if="auth.isLoggedIn">
          <span class="hidden text-slate-500 sm:inline">
            {{ auth.user?.name }}
            <span
              class="ml-1 rounded-full px-2 py-0.5 text-xs font-semibold"
              :class="auth.isAdmin ? 'bg-violet-100 text-violet-700' : 'bg-emerald-100 text-emerald-700'"
            >
              {{ auth.user?.role }}
            </span>
          </span>
          <button
            class="rounded-lg border border-slate-300 px-3 py-1.5 font-medium text-slate-700 hover:bg-slate-100"
            @click="logout"
          >
            Log out
          </button>
        </template>
        <template v-else>
          <RouterLink :to="{ name: 'login' }" class="font-medium text-slate-700 hover:text-emerald-700">Log in</RouterLink>
          <RouterLink
            :to="{ name: 'register' }"
            class="rounded-lg bg-emerald-600 px-3 py-1.5 font-semibold text-white hover:bg-emerald-700"
          >
            Sign up
          </RouterLink>
        </template>
      </div>
    </div>
  </header>
</template>
