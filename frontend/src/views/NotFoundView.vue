<template>
  <div class="mx-auto mt-16 max-w-md text-center">
    <p class="text-6xl font-black text-emerald-600">404</p>
    <h1 class="mt-3 text-xl font-bold text-slate-900">Page not found</h1>
    <p class="mt-2 text-sm text-slate-500">The page you asked for does not exist.</p>
    <RouterLink
      :to="{ name: 'home' }"
      class="mt-6 inline-block rounded-lg bg-emerald-600 px-5 py-2.5 font-semibold text-white hover:bg-emerald-700"
    >
      Back home
    </RouterLink>
  </div>
</template>
