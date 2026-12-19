<script setup lang="ts">
/** Admin shell: tab navigation + the active admin page. */
const tabs = [
  { name: 'admin-dashboard', label: 'Dashboard' },
  { name: 'admin-routes', label: 'Routes' },
  { name: 'admin-shuttles', label: 'Shuttles' },
  { name: 'admin-trips', label: 'Trips' },
  { name: 'admin-reservations', label: 'Reservations' },
];
</script>

<template>
  <div>
    <div class="mb-6 flex flex-wrap items-center justify-between gap-3">
      <div>
        <h1 class="text-2xl font-bold text-slate-900">Admin</h1>
        <p class="text-sm text-slate-500">Manage routes, shuttles, trips and review all bookings.</p>
      </div>
      <nav class="flex flex-wrap gap-1 rounded-xl bg-slate-100 p-1">
        <RouterLink
          v-for="t in tabs"
          :key="t.name"
          :to="{ name: t.name }"
          class="rounded-lg px-3 py-1.5 text-sm font-medium text-slate-600 hover:bg-white hover:text-slate-900"
          active-class="bg-white! text-slate-900! shadow-sm"
        >
          {{ t.label }}
        </RouterLink>
      </nav>
    </div>

    <RouterView />
  </div>
</template>
