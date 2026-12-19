<script setup lang="ts">
import { onMounted, reactive, ref } from 'vue';
import { api, errorMessage } from '../../services/api';
import type { Shuttle, ShuttleStatus } from '../../services/types';
import StatusBadge from '../../components/StatusBadge.vue';
import ConfirmModal from '../../components/ConfirmModal.vue';
import { useToastStore } from '../../stores/toast';

const toast = useToastStore();
const shuttles = ref<Shuttle[]>([]);

const editing = ref<number | null>(null);
const form = reactive({ plateNumber: '', totalCapacity: 30, shuttleStatus: 'ACTIVE' as ShuttleStatus });
const deleting = ref<Shuttle | null>(null);

async function load() {
  try {
    const { data } = await api.get<Shuttle[]>('/shuttles');
    shuttles.value = data;
  } catch (err) {
    toast.error(errorMessage(err));
  }
}

function openCreate() {
  editing.value = 0;
  form.plateNumber = '';
  form.totalCapacity = 30;
  form.shuttleStatus = 'ACTIVE';
}

function openEdit(s: Shuttle) {
  editing.value = s.shuttleId;
  form.plateNumber = s.plateNumber;
  form.totalCapacity = s.totalCapacity;
  form.shuttleStatus = s.shuttleStatus;
}

async function save() {
  try {
    if (editing.value === 0) {
      await api.post('/shuttles', form);
      toast.success('Shuttle created');
    } else if (editing.value !== null) {
      await api.patch(`/shuttles/${editing.value}`, form);
      toast.success('Shuttle updated');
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
    await api.delete(`/shuttles/${deleting.value.shuttleId}`);
    toast.success('Shuttle deleted');
    await load();
  } catch (err) {
    toast.error(errorMessage(err));
  } finally {
    deleting.value = null;
  }
}

onMounted(load);
</script>

<template>
  <div>
    <div class="mb-4 flex items-center justify-between">
      <p class="text-sm text-slate-500">{{ shuttles.length }} shuttles</p>
      <button class="rounded-lg bg-emerald-600 px-4 py-2 text-sm font-semibold text-white hover:bg-emerald-700" @click="openCreate">
        + New shuttle
      </button>
    </div>

    <div class="overflow-x-auto rounded-xl border border-slate-200 bg-white shadow-sm">
      <table class="min-w-full text-sm">
        <thead class="bg-slate-50 text-left text-xs font-semibold uppercase tracking-wide text-slate-500">
          <tr>
            <th class="px-4 py-3">ID</th>
            <th class="px-4 py-3">Plate</th>
            <th class="px-4 py-3">Capacity</th>
            <th class="px-4 py-3">Status</th>
            <th class="px-4 py-3 text-right">Actions</th>
          </tr>
        </thead>
        <tbody class="divide-y divide-slate-100">
          <tr v-for="s in shuttles" :key="s.shuttleId" class="hover:bg-slate-50">
            <td class="px-4 py-3 text-slate-500">{{ s.shuttleId }}</td>
            <td class="px-4 py-3 font-mono font-medium text-slate-800">{{ s.plateNumber }}</td>
            <td class="px-4 py-3 text-slate-600">{{ s.totalCapacity }} seats</td>
            <td class="px-4 py-3"><StatusBadge :status="s.shuttleStatus" /></td>
            <td class="px-4 py-3 text-right">
              <button class="mr-3 font-medium text-sky-700 hover:underline" @click="openEdit(s)">Edit</button>
              <button class="font-medium text-red-600 hover:underline" @click="deleting = s">Delete</button>
            </td>
          </tr>
        </tbody>
      </table>
    </div>

    <div v-if="editing !== null" class="fixed inset-0 z-50 flex items-center justify-center bg-black/40 p-4" @click.self="editing = null">
      <form class="w-full max-w-md rounded-xl bg-white p-6 shadow-2xl" @submit.prevent="save">
        <h3 class="text-lg font-bold text-slate-900">{{ editing === 0 ? 'New shuttle' : `Edit shuttle #${editing}` }}</h3>
        <div class="mt-4 space-y-3">
          <input v-model="form.plateNumber" required placeholder="Plate number (e.g. ST-001)" class="input" />
          <label class="block text-sm">
            <span class="mb-1 block text-slate-600">Capacity</span>
            <input v-model.number="form.totalCapacity" type="number" min="1" required class="input" />
          </label>
          <label class="block text-sm">
            <span class="mb-1 block text-slate-600">Status</span>
            <select v-model="form.shuttleStatus" class="input">
              <option value="ACTIVE">ACTIVE</option>
              <option value="MAINTENANCE">MAINTENANCE</option>
              <option value="INACTIVE">INACTIVE</option>
            </select>
          </label>
          <p class="text-xs text-slate-400">
            Lowering capacity below the number of confirmed bookings is rejected by the API (409).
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
      title="Delete this shuttle?"
      message="The API refuses (409) while trips still use this shuttle."
      confirm-label="Delete"
      danger
      @confirm="remove"
      @cancel="deleting = null"
    />
  </div>
</template>

