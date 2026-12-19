<script setup lang="ts">
import { onMounted, reactive, ref } from 'vue';
import { api, errorMessage } from '../../services/api';
import type { Route, Shuttle, Trip, TripPage, TripStatus } from '../../services/types';
import PaginationBar from '../../components/PaginationBar.vue';
import ConfirmModal from '../../components/ConfirmModal.vue';
import { useToastStore } from '../../stores/toast';

const toast = useToastStore();
const trips = ref<Trip[]>([]);
const meta = ref({ page: 1, limit: 10, total: 0, totalPages: 1 });
const routes = ref<Route[]>([]);
const shuttles = ref<Shuttle[]>([]);

const statusFilter = ref('');

const editing = ref<number | null>(null); // null closed, 0 = create
const form = reactive({
  routeId: 0,
  shuttleId: 0,
  departureTime: '',
  tripStatus: 'SCHEDULED' as TripStatus,
});
const deleting = ref<Trip | null>(null);

async function load() {
  try {
    const params: Record<string, unknown> = { page: meta.value.page, limit: meta.value.limit };
    if (statusFilter.value) params.status = statusFilter.value;
    const { data } = await api.get<TripPage>('/trips', { params });
    trips.value = data.data;
    meta.value = data.meta;
  } catch (err) {
    toast.error(errorMessage(err));
  }
}

async function loadOptions() {
  const [r, s] = await Promise.all([api.get<Route[]>('/routes'), api.get<Shuttle[]>('/shuttles')]);
  routes.value = r.data;
  shuttles.value = s.data;
}

function openCreate() {
  editing.value = 0;
  form.routeId = routes.value[0]?.routeId ?? 0;
  form.shuttleId = shuttles.value.find((s) => s.shuttleStatus === 'ACTIVE')?.shuttleId ?? 0;
  form.departureTime = '';
  form.tripStatus = 'SCHEDULED';
}

function openEdit(t: Trip) {
  editing.value = t.tripId;
  form.routeId = t.routeId;
  form.shuttleId = t.shuttleId;
  // datetime-local format without seconds/timezone
  const d = new Date(t.departureTime);
  const pad = (n: number) => String(n).padStart(2, '0');
  form.departureTime = `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())}T${pad(d.getHours())}:${pad(d.getMinutes())}`;
  form.tripStatus = t.tripStatus;
}

async function save() {
  try {
    if (editing.value === 0) {
      await api.post('/trips', {
        routeId: form.routeId,
        shuttleId: form.shuttleId,
        departureTime: form.departureTime,
        tripStatus: form.tripStatus,
      });
      toast.success('Trip created');
    } else if (editing.value !== null) {
      await api.patch(`/trips/${editing.value}`, {
        departureTime: form.departureTime,
        tripStatus: form.tripStatus,
      });
      toast.success('Trip updated (lookup cache invalidated)');
    }
    editing.value = null;
    await load();
  } catch (err) {
    toast.error(errorMessage(err));
  }
}

/** Quick status change directly from the table. */
async function changeStatus(t: Trip, status: TripStatus) {
  try {
    await api.patch(`/trips/${t.tripId}`, { tripStatus: status });
    toast.success(`Trip #${t.tripId} is now ${status}`);
    await load();
  } catch (err) {
    toast.error(errorMessage(err));
  }
}

async function remove() {
  if (!deleting.value) return;
  try {
    await api.delete(`/trips/${deleting.value.tripId}`);
    toast.success('Trip deleted');
    await load();
  } catch (err) {
    toast.error(errorMessage(err));
  } finally {
    deleting.value = null;
  }
}

function goPage(p: number) {
  meta.value.page = p;
  void load();
}

onMounted(async () => {
  await Promise.all([load(), loadOptions()]);
});
</script>

<template>
  <div>
    <div class="mb-4 flex flex-wrap items-center justify-between gap-3">
      <div class="flex items-center gap-3">
        <p class="text-sm text-slate-500">{{ meta.total }} trips</p>
        <select v-model="statusFilter" class="rounded-lg border border-slate-300 px-3 py-1.5 text-sm" @change="meta.page = 1; load()">
          <option value="">All statuses</option>
          <option value="SCHEDULED">SCHEDULED</option>
          <option value="IN_PROGRESS">IN_PROGRESS</option>
          <option value="COMPLETED">COMPLETED</option>
          <option value="CANCELLED">CANCELLED</option>
        </select>
      </div>
      <button class="rounded-lg bg-emerald-600 px-4 py-2 text-sm font-semibold text-white hover:bg-emerald-700" @click="openCreate">
        + New trip
      </button>
    </div>

    <div class="overflow-x-auto rounded-xl border border-slate-200 bg-white shadow-sm">
      <table class="min-w-full text-sm">
        <thead class="bg-slate-50 text-left text-xs font-semibold uppercase tracking-wide text-slate-500">
          <tr>
            <th class="px-4 py-3">ID</th>
            <th class="px-4 py-3">Route</th>
            <th class="px-4 py-3">Departs</th>
            <th class="px-4 py-3">Bus</th>
            <th class="px-4 py-3">Seats free</th>
            <th class="px-4 py-3">Status</th>
            <th class="px-4 py-3 text-right">Actions</th>
          </tr>
        </thead>
        <tbody class="divide-y divide-slate-100">
          <tr v-for="t in trips" :key="t.tripId" class="hover:bg-slate-50">
            <td class="px-4 py-3 text-slate-500">{{ t.tripId }}</td>
            <td class="px-4 py-3">
              <span class="font-medium text-slate-800">{{ t.route?.routeName }}</span>
              <div class="text-xs text-slate-500">{{ t.route?.startLocation }} &rarr; {{ t.route?.endLocation }}</div>
            </td>
            <td class="px-4 py-3 text-slate-600">{{ new Date(t.departureTime).toLocaleString() }}</td>
            <td class="px-4 py-3 font-mono text-xs text-slate-600">{{ t.shuttle?.plateNumber }}</td>
            <td class="px-4 py-3">
              <span
                class="rounded-full px-2 py-0.5 text-xs font-semibold"
                :class="t.remainingSeats > 0 ? 'bg-emerald-100 text-emerald-700' : 'bg-red-100 text-red-700'"
              >
                {{ t.remainingSeats }}
              </span>
            </td>
            <td class="px-4 py-3">
              <select
                :value="t.tripStatus"
                class="rounded-lg border border-slate-200 bg-white px-2 py-1 text-xs font-semibold"
                @change="changeStatus(t, ($event.target as HTMLSelectElement).value as TripStatus)"
              >
                <option value="SCHEDULED">SCHEDULED</option>
                <option value="IN_PROGRESS">IN_PROGRESS</option>
                <option value="COMPLETED">COMPLETED</option>
                <option value="CANCELLED">CANCELLED</option>
              </select>
            </td>
            <td class="px-4 py-3 text-right">
              <button class="mr-3 font-medium text-sky-700 hover:underline" @click="openEdit(t)">Edit</button>
              <button class="font-medium text-red-600 hover:underline" @click="deleting = t">Delete</button>
            </td>
          </tr>
        </tbody>
      </table>
    </div>

    <PaginationBar :page="meta.page" :total-pages="meta.totalPages" @go="goPage" />

    <!-- Create / edit modal -->
    <div v-if="editing !== null" class="fixed inset-0 z-50 flex items-center justify-center bg-black/40 p-4" @click.self="editing = null">
      <form class="w-full max-w-md rounded-xl bg-white p-6 shadow-2xl" @submit.prevent="save">
        <h3 class="text-lg font-bold text-slate-900">{{ editing === 0 ? 'New trip' : `Edit trip #${editing}` }}</h3>
        <div class="mt-4 space-y-3">
          <label v-if="editing === 0" class="block text-sm">
            <span class="mb-1 block text-slate-600">Route</span>
            <select v-model.number="form.routeId" required class="input">
              <option v-for="r in routes" :key="r.routeId" :value="r.routeId">{{ r.routeName }}</option>
            </select>
          </label>
          <label v-if="editing === 0" class="block text-sm">
            <span class="mb-1 block text-slate-600">Shuttle (ACTIVE only)</span>
            <select v-model.number="form.shuttleId" required class="input">
              <option v-for="s in shuttles" :key="s.shuttleId" :value="s.shuttleId" :disabled="s.shuttleStatus !== 'ACTIVE'">
                {{ s.plateNumber }} - {{ s.totalCapacity }} seats ({{ s.shuttleStatus }})
              </option>
            </select>
          </label>
          <label class="block text-sm">
            <span class="mb-1 block text-slate-600">Departure</span>
            <input v-model="form.departureTime" type="datetime-local" required class="input" />
          </label>
          <label class="block text-sm">
            <span class="mb-1 block text-slate-600">Status</span>
            <select v-model="form.tripStatus" class="input">
              <option value="SCHEDULED">SCHEDULED</option>
              <option value="IN_PROGRESS">IN_PROGRESS</option>
              <option value="COMPLETED">COMPLETED</option>
              <option value="CANCELLED">CANCELLED</option>
            </select>
          </label>
          <p class="text-xs text-slate-400">
            Free seats are never set by hand - a new trip starts with every seat free, and only
            bookings/cancellations change the count.
          </p>
        </div>
        <div class="mt-5 flex justify-end gap-3">
          <button type="button" class="rounded-lg border border-slate-300 px-4 py-2 text-sm" @click="editing = null">Cancel</button>
          <button type="submit" class="rounded-lg bg-emerald-600 px-4 py-2 text-sm font-semibold text-white hover:bg-emerald-700">Save</button>
        </div>
      </form>
    </div>

    <ConfirmModal
      :open="deleting !== null"
      title="Delete this trip?"
      message="Booked seats on this trip are deleted with it (admin cleanup). Normal students never see this option."
      confirm-label="Delete"
      danger
      @confirm="remove"
      @cancel="deleting = null"
    />
  </div>
</template>

