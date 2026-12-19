<script setup lang="ts">
import { ref } from 'vue';
import { useRouter } from 'vue-router';
import { errorMessage } from '../../services/api';
import { useAuthStore } from '../../stores/auth';
import { useToastStore } from '../../stores/toast';

const auth = useAuthStore();
const toast = useToastStore();
const router = useRouter();

const name = ref('');
const email = ref('');
const password = ref('');
const confirm = ref('');
const error = ref('');

async function submit() {
  error.value = '';
  if (password.value !== confirm.value) {
    error.value = 'Passwords do not match';
    return;
  }
  try {
    await auth.register(name.value.trim(), email.value.trim(), password.value);
    toast.success('Account created - you are logged in!');
    router.push({ name: 'trip-search' });
  } catch (err) {
    error.value = errorMessage(err);
  }
}
</script>

<template>
  <div class="mx-auto mt-10 max-w-md">
    <div class="rounded-2xl border border-slate-200 bg-white p-8 shadow-sm">
      <h1 class="text-2xl font-bold text-slate-900">Create an account</h1>
      <p class="mt-1 text-sm text-slate-500">Registration always creates a STUDENT account.</p>

      <form class="mt-6 space-y-4" @submit.prevent="submit">
        <label class="block text-sm">
          <span class="mb-1 block font-medium text-slate-600">Full name</span>
          <input
            v-model="name"
            required
            autocomplete="name"
            placeholder="e.g. Sophea Chan"
            class="w-full rounded-lg border border-slate-300 px-3 py-2 focus:border-emerald-500 focus:outline-none focus:ring-1 focus:ring-emerald-500"
          />
        </label>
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
            minlength="8"
            autocomplete="new-password"
            placeholder="At least 8 characters"
            class="w-full rounded-lg border border-slate-300 px-3 py-2 focus:border-emerald-500 focus:outline-none focus:ring-1 focus:ring-emerald-500"
          />
        </label>
        <label class="block text-sm">
          <span class="mb-1 block font-medium text-slate-600">Repeat password</span>
          <input
            v-model="confirm"
            type="password"
            required
            autocomplete="new-password"
            placeholder="Type it again"
            class="w-full rounded-lg border border-slate-300 px-3 py-2 focus:border-emerald-500 focus:outline-none focus:ring-1 focus:ring-emerald-500"
          />
        </label>

        <p v-if="error" class="rounded-lg bg-red-50 px-3 py-2 text-sm text-red-700">{{ error }}</p>

        <button
          type="submit"
          class="w-full rounded-lg bg-emerald-600 px-4 py-2.5 font-semibold text-white hover:bg-emerald-700 disabled:opacity-50"
          :disabled="auth.loading"
        >
          {{ auth.loading ? 'Creating account...' : 'Sign up' }}
        </button>
      </form>

      <p class="mt-4 text-center text-sm text-slate-500">
        Already registered?
        <RouterLink :to="{ name: 'login' }" class="font-medium text-emerald-700 hover:underline">Log in</RouterLink>
      </p>
    </div>
  </div>
</template>
