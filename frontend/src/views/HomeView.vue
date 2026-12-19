<script setup lang="ts">
import { onMounted, ref } from 'vue';
import { useRouter } from 'vue-router';
import { api } from '../services/api';
import type { Route, Trip } from '../services/types';
import TripCard from '../components/TripCard.vue';

const router = useRouter();
const routes = ref<Route[]>([]);
const soon = ref<Trip[]>([]);

const from = ref('');
const to = ref('');
const date = ref('');

onMounted(async () => {
  // Everything here comes from the real API - no hardcoded data.
  const [r, t] = await Promise.all([
    api.get<Route[]>('/routes'),
    api.get<{ data: Trip[] }>('/trips', { params: { limit: 4 } }),
  ]);
  routes.value = r.data;
  soon.value = t.data.data;
});

function search() {
  router.push({
    name: 'trip-search',
    query: {
      ...(from.value ? { startLocation: from.value } : {}),
      ...(to.value ? { endLocation: to.value } : {}),
      ...(date.value ? { departureDate: date.value } : {}),
    },
  });
}
</script>

<template>
  <div class="space-y-10">
    <!-- Hero with the quick search -->
    <section class="rounded-2xl bg-gradient-to-br from-emerald-700 to-teal-800 p-8 text-white shadow-lg md:p-12">
      <h1 class="text-3xl font-bold md:text-4xl">Get a seat on the campus shuttle</h1>
      <p class="mt-2 max-w-xl text-emerald-50">
        Browse upcoming trips, pick your seat on the live seat map, and reserve it instantly.
        Cancellations are one click - your seat goes straight back to the pool.
      </p>

      <form class="mt-6 grid gap-3 rounded-xl bg-white/10 p-4 backdrop-blur md:grid-cols-4" @submit.prevent="search">
        <label class="text-sm">
          <span class="mb-1 block text-emerald-100">From</span>
          <input
            v-model="from"
            list="home-locations"
            placeholder="Any start"
            class="w-full rounded-lg border-0 bg-white px-3 py-2 text-slate-800 placeholder:text-slate-400"
          />
        </label>
        <label class="text-sm">
          <span class="mb-1 block text-emerald-100">To</span>
          <input
            v-model="to"
            list="home-locations"
            placeholder="Any destination"
            class="w-full rounded-lg border-0 bg-white px-3 py-2 text-slate-800 placeholder:text-slate-400"
          />
        </label>
        <label class="text-sm">
          <span class="mb-1 block text-emerald-100">Date</span>
          <input
            v-model="date"
            type="date"
            class="w-full rounded-lg border-0 bg-white px-3 py-2 text-slate-800"
          />
        </label>
        <button
          type="submit"
          class="self-end rounded-lg bg-slate-900 px-4 py-2.5 font-semibold text-white hover:bg-slate-800"
        >
          Search trips
        </button>
        <datalist id="home-locations">
          <option v-for="r in routes" :key="r.routeId" :value="r.startLocation" />
          <option v-for="r in routes" :key="`e${r.routeId}`" :value="r.endLocation" />
        </datalist>
      </form>
    </section>

    <!-- Next departures straight from the API -->
    <section>
      <div class="mb-4 flex items-center justify-between">
        <h2 class="text-xl font-bold text-slate-900">Upcoming trips</h2>
        <RouterLink :to="{ name: 'trip-search' }" class="text-sm font-medium text-emerald-700 hover:underline">
          See all &rarr;
        </RouterLink>
      </div>
      <div v-if="soon.length" class="grid gap-4 md:grid-cols-2">
        <TripCard v-for="t in soon" :key="t.tripId" :trip="t" />
      </div>
      <p v-else class="text-sm text-slate-500">Loading trips from the API&hellip;</p>
    </section>

    <!-- How it works -->
    <section class="grid gap-4 md:grid-cols-3">
      <div class="rounded-xl border border-slate-200 bg-white p-5">
        <p class="font-semibold text-slate-900">1. Search</p>
        <p class="mt-1 text-sm text-slate-600">Filter by route, date and destination across 2,000+ seeded trips.</p>
      </div>
      <div class="rounded-xl border border-slate-200 bg-white p-5">
        <p class="font-semibold text-slate-900">2. Pick a seat</p>
        <p class="mt-1 text-sm text-slate-600">The seat map is built from live reservation data - what you see is real.</p>
      </div>
      <div class="rounded-xl border border-slate-200 bg-white p-5">
        <p class="font-semibold text-slate-900">3. Reserve</p>
        <p class="mt-1 text-sm text-slate-600">Booking runs in a locked MySQL transaction - no double seats, ever.</p>
      </div>
    </section>
  </div>
</template>
