<script setup lang="ts">
import { onMounted, ref } from 'vue';
import { api, errorMessage } from '../../services/api';
import type { Reservation } from '../../services/types';
import StatusBadge from '../../components/StatusBadge.vue';
import ConfirmModal from '../../components/ConfirmModal.vue';
import { useToastStore } from '../../stores/toast';

const toast = useToastStore();
const items = ref<Reservation[]>([]);
const loading = ref(true);

const askId = ref<number | null>(null);

async function load() {
  loading.value = true;
  try {
    const { data } = await api.get<Reservation[]>('/reservations/my');
    items.value = data;
  } catch (err) {
    toast.error(errorMessage(err));
  } finally {
    loading.value = false;
  }
}

async function cancelConfirmed() {
  if (askId.value === null) return;
  try {
    await api.patch(`/reservations/${askId.value}/cancel`);
    toast.success('Reservation cancelled - the seat is back in the pool');
    await load();
  } catch (err) {
    toast.error(errorMessage(err));
  } finally {
    askId.value = null;
  }
}

onMounted(load);
</script>

<template>
  <div>
    <h1 class="text-2xl font-bold text-slate-900">My reservations</h1>
    <p class="mt-1 text-sm text-slate-500">Everything you booked, straight from the API.</p>

    <div v-if="loading" class="mt-8 text-slate-500">Loading&hellip;</div>

    <div v-else-if="items.length" class="mt-6 overflow-x-auto rounded-xl border border-slate-200 bg-white shadow-sm">
      <table class="min-w-full text-sm">
        <thead class="bg-slate-50 text-left text-xs font-semibold uppercase tracking-wide text-slate-500">
          <tr>
            <th class="px-4 py-3">#</th>
            <th class="px-4 py-3">Trip</th>
            <th class="px-4 py-3">Departs</th>
            <th class="px-4 py-3">Seat</th>
            <th class="px-4 py-3">Status</th>
            <th class="px-4 py-3 text-right">Actions</th>
          </tr>
        </thead>
        <tbody class="divide-y divide-slate-100">
          <tr v-for="r in items" :key="r.reservationId" class="hover:bg-slate-50">
            <td class="px-4 py-3 font-mono text-xs text-slate-500">{{ r.reservationId }}</td>
            <td class="px-4 py-3">
              <RouterLink :to="{ name: 'trip-details', params: { id: r.tripId } }" class="font-medium text-emerald-700 hover:underline">
                {{ r.trip?.route?.routeName ?? `Trip #${r.tripId}` }}
              </RouterLink>
              <div class="text-xs text-slate-500">{{ r.trip?.route?.startLocation }} &rarr; {{ r.trip?.route?.endLocation }}</div>
            </td>
            <td class="px-4 py-3 text-slate-600">
              {{ r.trip ? new Date(r.trip.departureTime).toLocaleString() : '-' }}
            </td>
            <td class="px-4 py-3 font-semibold">{{ r.seatNumber }}</td>
            <td class="px-4 py-3"><StatusBadge :status="r.reservationStatus" /></td>
            <td class="px-4 py-3 text-right">
              <RouterLink
                :to="{ name: 'reservation-detail', params: { id: r.reservationId } }"
                class="mr-3 text-sm font-medium text-slate-600 hover:text-slate-900"
              >
                View
              </RouterLink>
              <button
                v-if="r.reservationStatus === 'CONFIRMED'"
                class="rounded-lg border border-red-200 px-3 py-1.5 text-sm font-medium text-red-600 hover:bg-red-50"
                @click="askId = r.reservationId"
              >
                Cancel
              </button>
            </td>
          </tr>
        </tbody>
      </table>
    </div>

    <p v-else class="mt-8 rounded-xl border border-dashed border-slate-300 bg-white p-8 text-center text-slate-500">
      You have no reservations yet.
      <RouterLink :to="{ name: 'trip-search' }" class="font-medium text-emerald-700 hover:underline">Find a trip</RouterLink>
    </p>

    <ConfirmModal
      :open="askId !== null"
      title="Cancel this reservation?"
      message="The seat returns to the pool immediately. This cannot be undone - you would need to book again."
      confirm-label="Cancel reservation"
      danger
      @confirm="cancelConfirmed"
      @cancel="askId = null"
    />
  </div>
</template>
