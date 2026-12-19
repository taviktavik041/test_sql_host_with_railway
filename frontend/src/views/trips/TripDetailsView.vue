<script setup lang="ts">
import { onMounted, ref, watch } from 'vue';
import { useRoute, useRouter } from 'vue-router';
import { api, errorMessage } from '../../services/api';
import type { CacheResult, Reservation, Seat, SeatMapData, Trip } from '../../services/types';
import SeatMap from '../../components/SeatMap.vue';
import StatusBadge from '../../components/StatusBadge.vue';
import { useAuthStore } from '../../stores/auth';
import { useToastStore } from '../../stores/toast';

const props = defineProps<{ id: string }>();
const route = useRoute();
const router = useRouter();
const auth = useAuthStore();
const toast = useToastStore();

const trip = ref<Trip | null>(null);
const seatMap = ref<SeatMapData | null>(null);
const cache = ref<CacheResult | null>(null);
const selected = ref<number | null>(null);
const passengerName = ref('');
const busy = ref(false);

async function load() {
  try {
    const tripId = Number(props.id);
    const [t, s] = await Promise.all([
      api.get<Trip>(`/trips/${tripId}`),
      api.get<SeatMapData>(`/trips/${tripId}/seats`),
    ]);
    trip.value = t.data;
    seatMap.value = s.data;
    selected.value = null;
    // Optional cache demo panel - public GET, shows HIT/MISS/EXPIRED.
    try {
      const c = await api.get<CacheResult>(`/cache/trips/${tripId}`);
      cache.value = c.data;
    } catch {
      cache.value = null;
    }
  } catch (err) {
    toast.error(errorMessage(err));
    router.push({ name: 'trip-search' });
  }
}

async function book() {
  if (!auth.isLoggedIn) {
    toast.info('Please log in to reserve a seat');
    router.push({ name: 'login', query: { redirect: route.fullPath } });
    return;
  }
  if (!selected.value) {
    toast.error('Pick a free seat first');
    return;
  }
  if (!passengerName.value.trim()) {
    toast.error('Enter the passenger name');
    return;
  }

  busy.value = true;
  try {
    await api.post<Reservation>('/reservations', {
      tripId: Number(props.id),
      passengerName: passengerName.value.trim(),
      seatNumber: selected.value,
    });
    toast.success(`Seat reserved! Confirmation #${selected.value}`);
    await load();
  } catch (err) {
    toast.error(errorMessage(err));
    await load(); // seat map may have changed under us
  } finally {
    busy.value = false;
  }
}

onMounted(load);
watch(() => props.id, load);
</script>

<template>
  <div v-if="trip">
    <div class="flex flex-wrap items-start justify-between gap-3">
      <div>
        <h1 class="text-2xl font-bold text-slate-900">{{ trip.route?.routeName }}</h1>
        <p class="mt-1 text-slate-600">
          {{ trip.route?.startLocation }} &rarr; {{ trip.route?.endLocation }}
          &middot; {{ new Date(trip.departureTime).toLocaleString() }}
        </p>
      </div>
      <StatusBadge :status="trip.tripStatus" />
    </div>

    <div class="mt-6 grid gap-6 lg:grid-cols-2">
      <!-- Seat map -->
      <div>
        <div class="mb-3 flex items-center justify-between">
          <h2 class="font-semibold text-slate-900">Seat map</h2>
          <span class="text-sm text-slate-500">
            <b class="text-emerald-700">{{ seatMap?.remainingSeats }}</b> / {{ seatMap?.capacity }} free
          </span>
        </div>
        <SeatMap
          v-if="seatMap"
          :seats="seatMap.seats"
          :selected="selected"
          @select="(n) => (selected = n)"
        />
      </div>

      <!-- Booking panel -->
      <div class="space-y-4">
        <div class="rounded-xl border border-slate-200 bg-white p-5 shadow-sm">
          <h2 class="font-semibold text-slate-900">Reserve</h2>
          <p class="mt-1 text-sm text-slate-500">
            Bus {{ trip.shuttle?.plateNumber }} &middot; {{ trip.shuttle?.totalCapacity }} seats
            &middot; {{ trip.remainingSeats }} remaining
          </p>

          <label class="mt-4 block text-sm">
            <span class="mb-1 block font-medium text-slate-600">Passenger name</span>
            <input
              v-model="passengerName"
              :disabled="trip.remainingSeats === 0"
              placeholder="Name shown on the booking"
              class="w-full rounded-lg border border-slate-300 px-3 py-2 text-sm focus:border-emerald-500 focus:outline-none focus:ring-1 focus:ring-emerald-500 disabled:bg-slate-100"
            />
          </label>

          <p class="mt-3 text-sm text-slate-600">
            Selected seat:
            <b v-if="selected">
              {{ seatMap?.seats.find((s: Seat) => s.seatNumber === selected)?.label ?? selected }}
            </b>
            <span v-else class="text-slate-400">none yet - click a green seat</span>
          </p>

          <button
            class="mt-4 w-full rounded-lg bg-emerald-600 px-4 py-2.5 font-semibold text-white hover:bg-emerald-700 disabled:opacity-50"
            :disabled="busy || trip.remainingSeats === 0 || trip.tripStatus !== 'SCHEDULED'"
            @click="book"
          >
            <span v-if="busy">Reserving&hellip;</span>
            <span v-else-if="trip.remainingSeats === 0">Trip full</span>
            <span v-else-if="trip.tripStatus !== 'SCHEDULED'">Not bookable ({{ trip.tripStatus }})</span>
            <span v-else>Reserve seat</span>
          </button>
          <p class="mt-2 text-xs text-slate-400">
            Booking runs inside a MySQL transaction with row locks - concurrent clicks on the same
            seat can only produce one reservation.
          </p>
        </div>

        <!-- Cache-Aside demo panel -->
        <div v-if="cache" class="rounded-xl border border-slate-200 bg-white p-5 shadow-sm">
          <div class="flex items-center justify-between">
            <h2 class="font-semibold text-slate-900">Lookup cache</h2>
            <StatusBadge :status="cache.source" />
          </div>
          <p class="mt-2 text-xs text-slate-500">{{ cache.note }}</p>
          <p class="mt-2 text-xs text-slate-400">
            Cached at: {{ cache.cachedAt ? new Date(cache.cachedAt).toLocaleTimeString() : '-' }}
            &middot; Expires: {{ cache.expiresAt ? new Date(cache.expiresAt).toLocaleTimeString() : '-' }}
          </p>
          <p class="mt-2 text-xs text-slate-400">
            Note: this cache stores trip LOOKUP data only - seat availability always comes from
            the live trips/reservations tables.
          </p>
        </div>
      </div>
    </div>
  </div>
  <p v-else class="text-slate-500">Loading trip&hellip;</p>
</template>
