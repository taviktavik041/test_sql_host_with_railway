<script setup lang="ts">
import type { Trip } from '../services/types';
import StatusBadge from './StatusBadge.vue';

/** One trip in the search results list. */
defineProps<{ trip: Trip }>();

function when(iso: string): string {
  return new Date(iso).toLocaleString(undefined, {
    weekday: 'short',
    year: 'numeric',
    month: 'short',
    day: 'numeric',
    hour: '2-digit',
    minute: '2-digit',
  });
}
</script>

<template>
  <RouterLink
    :to="{ name: 'trip-details', params: { id: trip.tripId } }"
    class="block rounded-xl border border-slate-200 bg-white p-4 shadow-sm transition hover:-translate-y-0.5 hover:border-emerald-400 hover:shadow-md"
  >
    <div class="flex flex-wrap items-start justify-between gap-2">
      <div>
        <p class="font-semibold text-slate-900">{{ trip.route?.routeName }}</p>
        <p class="mt-0.5 text-sm text-slate-500">
          {{ trip.route?.startLocation }} &rarr; {{ trip.route?.endLocation }}
        </p>
      </div>
      <StatusBadge :status="trip.tripStatus" />
    </div>

    <div class="mt-3 flex flex-wrap items-center justify-between gap-3 text-sm">
      <span class="text-slate-600">{{ when(trip.departureTime) }}</span>
      <span class="flex items-center gap-3">
        <span class="text-slate-500">Bus {{ trip.shuttle?.plateNumber }}</span>
        <span
          class="rounded-full px-2.5 py-1 text-xs font-semibold"
          :class="trip.remainingSeats > 0 ? 'bg-emerald-100 text-emerald-700' : 'bg-red-100 text-red-700'"
        >
          {{ trip.remainingSeats > 0 ? `${trip.remainingSeats} seats left` : 'Full' }}
        </span>
      </span>
    </div>
  </RouterLink>
</template>
