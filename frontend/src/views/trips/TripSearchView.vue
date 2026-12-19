<script setup lang="ts">
import { onMounted, reactive, ref, watch } from 'vue';
import { useRoute, useRouter } from 'vue-router';
import { api, errorMessage } from '../../services/api';
import type { Trip, TripPage, TripStatus } from '../../services/types';
import TripCard from '../../components/TripCard.vue';
import PaginationBar from '../../components/PaginationBar.vue';
import { useToastStore } from '../../stores/toast';

const route = useRoute();
const router = useRouter();
const toast = useToastStore();

const trips = ref<Trip[]>([]);
const total = ref(0);
const totalPages = ref(1);
const loading = ref(false);

const filters = reactive({
  startLocation: '',
  endLocation: '',
  departureDate: '',
  status: '' as TripStatus | '',
  page: 1,
  limit: 10,
});

/** Read filters from the URL so search results are shareable links. */
function readQuery() {
  filters.startLocation = String(route.query.startLocation ?? '');
  filters.endLocation = String(route.query.endLocation ?? '');
  filters.departureDate = String(route.query.departureDate ?? '');
  filters.status = String(route.query.status ?? '') as TripStatus | '';
  filters.page = Number(route.query.page ?? 1);
}

async function load() {
  loading.value = true;
  try {
    const params: Record<string, unknown> = { page: filters.page, limit: filters.limit };
    if (filters.startLocation) params.startLocation = filters.startLocation;
    if (filters.endLocation) params.endLocation = filters.endLocation;
    if (filters.departureDate) params.departureDate = filters.departureDate;
    if (filters.status) params.status = filters.status;

    const { data } = await api.get<TripPage>('/trips', { params });
    trips.value = data.data;
    total.value = data.meta.total;
    totalPages.value = data.meta.totalPages;
  } catch (err) {
    toast.error(errorMessage(err));
  } finally {
    loading.value = false;
  }
}

function apply() {
  filters.page = 1;
  // Put the filters into the URL (shareable) and reload.
  router.push({
    query: {
      ...(filters.startLocation ? { startLocation: filters.startLocation } : {}),
      ...(filters.endLocation ? { endLocation: filters.endLocation } : {}),
      ...(filters.departureDate ? { departureDate: filters.departureDate } : {}),
      ...(filters.status ? { status: filters.status } : {}),
    },
  });
}

function goPage(p: number) {
  filters.page = p;
  router.push({ query: { ...route.query, page: p } });
}

onMounted(() => {
  readQuery();
  void load();
});
watch(() => route.query, () => {
  readQuery();
  void load();
});
</script>

<template>
  <div>
    <h1 class="text-2xl font-bold text-slate-900">Find a trip</h1>
    <p class="mt-1 text-sm text-slate-500">Showing {{ trips.length }} of {{ total }} trips (live from MySQL via the API).</p>

    <!-- Filters -->
    <form class="mt-4 grid gap-3 rounded-xl border border-slate-200 bg-white p-4 md:grid-cols-5" @submit.prevent="apply">
      <label class="text-sm">
        <span class="mb-1 block font-medium text-slate-600">From</span>
        <input v-model="filters.startLocation" placeholder="Start location" class="input" />
      </label>
      <label class="text-sm">
        <span class="mb-1 block font-medium text-slate-600">To</span>
        <input v-model="filters.endLocation" placeholder="Destination" class="input" />
      </label>
      <label class="text-sm">
        <span class="mb-1 block font-medium text-slate-600">Date</span>
        <input v-model="filters.departureDate" type="date" class="input" />
      </label>
      <label class="text-sm">
        <span class="mb-1 block font-medium text-slate-600">Status</span>
        <select v-model="filters.status" class="input">
          <option value="">Any</option>
          <option value="SCHEDULED">Scheduled</option>
          <option value="IN_PROGRESS">In progress</option>
          <option value="COMPLETED">Completed</option>
          <option value="CANCELLED">Cancelled</option>
        </select>
      </label>
      <button type="submit" class="rounded-lg bg-emerald-600 px-4 py-2 font-semibold text-white hover:bg-emerald-700 md:mt-6">
        Search
      </button>
    </form>

    <!-- Results -->
    <div v-if="loading" class="mt-8 text-center text-slate-500">Loading&hellip;</div>
    <div v-else-if="trips.length" class="mt-6 grid gap-4 md:grid-cols-2">
      <TripCard v-for="t in trips" :key="t.tripId" :trip="t" />
    </div>
    <p v-else class="mt-8 rounded-xl border border-dashed border-slate-300 bg-white p-8 text-center text-slate-500">
      No trips match these filters. Try widening the search.
    </p>

    <PaginationBar :page="filters.page" :total-pages="totalPages" @go="goPage" />
  </div>
</template>

