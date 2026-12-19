<script setup lang="ts">
import { onMounted, reactive, ref } from 'vue';
import { api, errorMessage } from '../../services/api';
import type { Reservation, ReservationPage, ReservationStatus } from '../../services/types';
import StatusBadge from '../../components/StatusBadge.vue';
import PaginationBar from '../../components/PaginationBar.vue';
import { useToastStore } from '../../stores/toast';

const toast = useToastStore();
const items = ref<Reservation[]>([]);
const meta = ref({ page: 1, limit: 20, total: 0, totalPages: 1 });

const filters = reactive({
  tripId: '',
  status: '' as ReservationStatus | '',
  passengerName: '',
});

async function load() {
  try {
    const params: Record<string, unknown> = { page: meta.value.page, limit: meta.value.limit };
    if (filters.tripId) params.tripId = Number(filters.tripId);
    if (filters.status) params.status = filters.status;
    if (filters.passengerName) params.passengerName = filters.passengerName;

    const { data } = await api.get<ReservationPage>('/reservations', { params });
    items.value = data.data;
    meta.value = data.meta;
  } catch (err) {
    toast.error(errorMessage(err));
  }
}

function apply() {
  meta.value.page = 1;
  void load();
}

function goPage(p: number) {
  meta.value.page = p;
  void load();
}

onMounted(load);
</script>

<template>
  <div>
    <!-- Filters -->
    <form class="mb-4 flex flex-wrap items-end gap-3 rounded-xl border border-slate-200 bg-white p-4" @submit.prevent="apply">
      <label class="text-sm">
        <span class="mb-1 block font-medium text-slate-600">Trip ID</span>
        <input v-model="filters.tripId" type="number" placeholder="e.g. 1001" class="input w-28" />
      </label>
      <label class="text-sm">
        <span class="mb-1 block font-medium text-slate-600">Status</span>
        <select v-model="filters.status" class="input">
          <option value="">Any</option>
          <option value="CONFIRMED">CONFIRMED</option>
          <option value="CANCELLED">CANCELLED</option>
        </select>
      </label>
      <label class="text-sm">
        <span class="mb-1 block font-medium text-slate-600">Passenger</span>
        <input v-model="filters.passengerName" placeholder="contains..." class="input w-44" />
      </label>
      <button type="submit" class="rounded-lg bg-emerald-600 px-4 py-2 text-sm font-semibold text-white hover:bg-emerald-700">
        Filter
      </button>
      <span class="ml-auto text-sm text-slate-500">{{ meta.total }} results</span>
    </form>

    <div class="overflow-x-auto rounded-xl border border-slate-200 bg-white shadow-sm">
      <table class="min-w-full text-sm">
        <thead class="bg-slate-50 text-left text-xs font-semibold uppercase tracking-wide text-slate-500">
          <tr>
            <th class="px-4 py-3">ID</th>
            <th class="px-4 py-3">Trip</th>
            <th class="px-4 py-3">Passenger</th>
            <th class="px-4 py-3">Seat</th>
            <th class="px-4 py-3">Booked at</th>
            <th class="px-4 py-3">Status</th>
          </tr>
        </thead>
        <tbody class="divide-y divide-slate-100">
          <tr v-for="r in items" :key="r.reservationId" class="hover:bg-slate-50">
            <td class="px-4 py-3 font-mono text-xs text-slate-500">{{ r.reservationId }}</td>
            <td class="px-4 py-3">
              <RouterLink :to="{ name: 'trip-details', params: { id: r.tripId } }" class="font-medium text-emerald-700 hover:underline">
                #{{ r.tripId }}
              </RouterLink>
              <div class="text-xs text-slate-500">{{ r.trip?.route?.routeName }}</div>
            </td>
            <td class="px-4 py-3">
              <div class="font-medium text-slate-800">{{ r.passengerName }}</div>
              <div class="text-xs text-slate-500">{{ r.user?.email ?? 'legacy booking (no account)' }}</div>
            </td>
            <td class="px-4 py-3 font-semibold">{{ r.seatNumber }}</td>
            <td class="px-4 py-3 text-slate-600">{{ new Date(r.reservationTime).toLocaleString() }}</td>
            <td class="px-4 py-3"><StatusBadge :status="r.reservationStatus" /></td>
          </tr>
          <tr v-if="!items.length">
            <td colspan="6" class="px-4 py-8 text-center text-slate-400">No reservations match these filters.</td>
          </tr>
        </tbody>
      </table>
    </div>

    <PaginationBar :page="meta.page" :total-pages="meta.totalPages" @go="goPage" />
  </div>
</template>

