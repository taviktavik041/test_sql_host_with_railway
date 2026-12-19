<script setup lang="ts">
import { onMounted, ref } from 'vue';
import { api, errorMessage } from '../../services/api';
import type { AdminStats } from '../../services/types';
import { useToastStore } from '../../stores/toast';

const toast = useToastStore();
const stats = ref<AdminStats | null>(null);

const cards = [
  { key: 'totalRoutes', label: 'Routes', color: 'text-sky-600' },
  { key: 'totalShuttles', label: 'Shuttles', color: 'text-violet-600' },
  { key: 'totalTrips', label: 'Trips', color: 'text-emerald-600' },
  { key: 'totalReservations', label: 'Reservations', color: 'text-amber-600' },
  { key: 'confirmedReservations', label: 'Confirmed', color: 'text-emerald-600' },
  { key: 'availableSeats', label: 'Free seats', color: 'text-sky-600' },
  { key: 'upcomingTrips', label: 'Upcoming trips', color: 'text-rose-600' },
] as const;

onMounted(async () => {
  try {
    const { data } = await api.get<AdminStats>('/admin/stats');
    stats.value = data;
  } catch (err) {
    toast.error(errorMessage(err));
  }
});
</script>

<template>
  <div>
    <div v-if="stats" class="grid gap-4 sm:grid-cols-2 lg:grid-cols-4">
      <div v-for="c in cards" :key="c.key" class="rounded-xl border border-slate-200 bg-white p-5 shadow-sm">
        <p class="text-sm font-medium text-slate-500">{{ c.label }}</p>
        <p class="mt-2 text-3xl font-bold" :class="c.color">{{ stats[c.key] }}</p>
      </div>
    </div>
    <p v-else class="text-slate-500">Loading statistics&hellip;</p>

    <div class="mt-6 rounded-xl border border-slate-200 bg-white p-5 text-sm text-slate-600 shadow-sm">
      <p class="font-semibold text-slate-800">About these numbers</p>
      <p class="mt-1">
        Every value is computed live from MySQL through <code class="rounded bg-slate-100 px-1">GET /admin/stats</code>.
        "Free seats" sums <code class="rounded bg-slate-100 px-1">remaining_seats</code> across all SCHEDULED trips -
        the same number students see when booking.
      </p>
    </div>
  </div>
</template>
