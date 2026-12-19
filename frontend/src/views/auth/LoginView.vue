<script setup lang="ts">
import { ref } from 'vue';
import { useRoute, useRouter } from 'vue-router';
import { errorMessage } from '../../services/api';
import { useAuthStore } from '../../stores/auth';
import { useToastStore } from '../../stores/toast';

const auth = useAuthStore();
const toast = useToastStore();
const router = useRouter();
const route = useRoute();

const email = ref('');
const password = ref('');
const error = ref('');

async function submit() {
  error.value = '';
  try {
    await auth.login(email.value.trim(), password.value);
    toast.success(`Welcome back, ${auth.user?.name}!`);
    const redirect = String(route.query.redirect ?? '');
    router.push(redirect || { name: auth.isAdmin ? 'admin-dashboard' : 'trip-search' });
  } catch (err) {
    error.value = errorMessage(err);
  }
}
</script>

<template>
  <div class="mx-auto mt-10 max-w-md">
    <div class="rounded-2xl border border-slate-200 bg-white p-8 shadow-sm">
      <h1 class="text-2xl font-bold text-slate-900">Log in</h1>
      <p class="mt-1 text-sm text-slate-500">Use your campus account to book and manage seats.</p>

      <form class="mt-6 space-y-4" @submit.prevent="submit">
        <label class="block text-sm">
          <span class="mb-1 block font-medium text-slate-600">Email</span>
          <input
            v-model="email"
            type="email"
            required
            autocomplete="email"
            placeholder="you@campus.edu"
            class="w-full rounded-lg border border-slate-300 px-3 py-2 focus:border-emerald-500 focus:outline-none focus:ring-1 focus:ring-emerald-500"
          />
        </label>
        <label class="block text-sm">
          <span class="mb-1 block font-medium text-slate-600">Password</span>
          <input
            v-model="password"
            type="password"
            required
            autocomplete="current-password"
            placeholder="Your password"
            class="w-full rounded-lg border border-slate-300 px-3 py-2 focus:border-emerald-500 focus:outline-none focus:ring-1 focus:ring-emerald-500"
          />
        </label>

        <p v-if="error" class="rounded-lg bg-red-50 px-3 py-2 text-sm text-red-700">{{ error }}</p>

        <button
          type="submit"
          class="w-full rounded-lg bg-emerald-600 px-4 py-2.5 font-semibold text-white hover:bg-emerald-700 disabled:opacity-50"
          :disabled="auth.loading"
        >
          {{ auth.loading ? 'Logging in...' : 'Log in' }}
        </button>
      </form>

      <p class="mt-4 text-center text-sm text-slate-500">
        No account?
        <RouterLink :to="{ name: 'register' }" class="font-medium text-emerald-700 hover:underline">Sign up</RouterLink>
      </p>

      <div class="mt-4 rounded-lg bg-slate-50 p-3 text-xs text-slate-500">
        Demo accounts: <code>student@campus.edu / Student123!</code> and
        <code>admin@campus.edu / Admin123!</code>
      </div>
    </div>
  </div>
</template>
