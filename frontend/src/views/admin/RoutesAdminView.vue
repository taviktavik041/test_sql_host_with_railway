<script setup lang="ts">
import { onMounted, reactive, ref } from 'vue';
import { api, errorMessage } from '../../services/api';
import type { Route } from '../../services/types';
import ConfirmModal from '../../components/ConfirmModal.vue';
import { useToastStore } from '../../stores/toast';

const toast = useToastStore();
const routes = ref<Route[]>([]);

// Modal state: null = closed, otherwise the route being edited (0 = create).
const editing = ref<number | null>(null);
const form = reactive({ routeName: '', startLocation: '', endLocation: '' });
const deleting = ref<Route | null>(null);

async function load() {
  try {
    const { data } = await api.get<Route[]>('/routes');
    routes.value = data;
  } catch (err) {
    toast.error(errorMessage(err));
  }
}

function openCreate() {
  editing.value = 0;
  form.routeName = '';
  form.startLocation = '';
  form.endLocation = '';
}

function openEdit(r: Route) {
  editing.value = r.routeId;
  form.routeName = r.routeName;
  form.startLocation = r.startLocation;
  form.endLocation = r.endLocation;
}

async function save() {
  try {
    if (editing.value === 0) {
      await api.post('/routes', form);
      toast.success('Route created');
    } else if (editing.value !== null) {
      await api.patch(`/routes/${editing.value}`, form);
      toast.success('Route updated');
    }
    editing.value = null;
    await load();
  } catch (err) {
    toast.error(errorMessage(err));
  }
}

async function remove() {
  if (!deleting.value) return;
  try {
    await api.delete(`/routes/${deleting.value.routeId}`);
    toast.success('Route deleted');
    await load();
  } catch (err) {
    toast.error(errorMessage(err)); // e.g. 409 when trips still use it
  } finally {
    deleting.value = null;
  }
}

onMounted(load);
</script>

<template>
  <div>
    <div class="mb-4 flex items-center justify-between">
      <p class="text-sm text-slate-500">{{ routes.length }} routes</p>
      <button class="rounded-lg bg-emerald-600 px-4 py-2 text-sm font-semibold text-white hover:bg-emerald-700" @click="openCreate">
        + New route
      </button>
    </div>

    <div class="overflow-x-auto rounded-xl border border-slate-200 bg-white shadow-sm">
      <table class="min-w-full text-sm">
        <thead class="bg-slate-50 text-left text-xs font-semibold uppercase tracking-wide text-slate-500">
          <tr>
            <th class="px-4 py-3">ID</th>
            <th class="px-4 py-3">Name</th>
            <th class="px-4 py-3">From</th>
            <th class="px-4 py-3">To</th>
            <th class="px-4 py-3 text-right">Actions</th>
          </tr>
        </thead>
        <tbody class="divide-y divide-slate-100">
          <tr v-for="r in routes" :key="r.routeId" class="hover:bg-slate-50">
            <td class="px-4 py-3 text-slate-500">{{ r.routeId }}</td>
            <td class="px-4 py-3 font-medium text-slate-800">{{ r.routeName }}</td>
            <td class="px-4 py-3 text-slate-600">{{ r.startLocation }}</td>
            <td class="px-4 py-3 text-slate-600">{{ r.endLocation }}</td>
            <td class="px-4 py-3 text-right">
              <button class="mr-3 font-medium text-sky-700 hover:underline" @click="openEdit(r)">Edit</button>
              <button class="font-medium text-red-600 hover:underline" @click="deleting = r">Delete</button>
            </td>
          </tr>
        </tbody>
      </table>
    </div>

    <!-- Create / edit modal -->
    <div v-if="editing !== null" class="fixed inset-0 z-50 flex items-center justify-center bg-black/40 p-4" @click.self="editing = null">
      <form class="w-full max-w-md rounded-xl bg-white p-6 shadow-2xl" @submit.prevent="save">
        <h3 class="text-lg font-bold text-slate-900">{{ editing === 0 ? 'New route' : `Edit route #${editing}` }}</h3>
        <div class="mt-4 space-y-3">
          <input v-model="form.routeName" required placeholder="Route name" class="input" />
          <input v-model="form.startLocation" required placeholder="Start location" class="input" />
          <input v-model="form.endLocation" required placeholder="End location" class="input" />
        </div>
        <div class="mt-5 flex justify-end gap-3">
          <button type="button" class="rounded-lg border border-slate-300 px-4 py-2 text-sm" @click="editing = null">Cancel</button>
          <button type="submit" class="rounded-lg bg-emerald-600 px-4 py-2 text-sm font-semibold text-white hover:bg-emerald-700">
            Save
          </button>
        </div>
      </form>
    </div>

    <ConfirmModal
      :open="deleting !== null"
      title="Delete this route?"
      message="This only works when no trips reference the route anymore - otherwise the API answers 409."
      confirm-label="Delete"
      danger
      @confirm="remove"
      @cancel="deleting = null"
    />
  </div>
</template>

