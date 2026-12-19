<script setup lang="ts">
import { onMounted, ref } from 'vue';
import { useRouter } from 'vue-router';
import { api, errorMessage } from '../../services/api';
import type { Reservation } from '../../services/types';
import StatusBadge from '../../components/StatusBadge.vue';
import ConfirmModal from '../../components/ConfirmModal.vue';
import { useAuthStore } from '../../stores/auth';
import { useToastStore } from '../../stores/toast';

const props = defineProps<{ id: string }>();
const router = useRouter();
const auth = useAuthStore();
const toast = useToastStore();

const reservation = ref<Reservation | null>(null);
const ask = ref(false);

async function load() {
  try {
    const { data } = await api.get<Reservation>(`/reservations/${props.id}`);
    reservation.value = data;
  } catch (err) {
    toast.error(errorMessage(err));
    router.push({ name: 'my-reservations' });
  }
}

async function cancel() {
  try {
    await api.patch(`/reservations/${props.id}/cancel`);
    toast.success('Reservation cancelled');
    await load();
  } catch (err) {
    toast.error(errorMessage(err));
  } finally {
    ask.value = false;
  }
}

onMounted(load);
</script>

<template>
  <div v-if="reservation" class="mx-auto max-w-2xl">
    <div class="rounded-2xl border border-slate-200 bg-white p-6 shadow-sm">
      <div class="flex items-start justify-between">
        <div>
          <p class="text-xs font-semibold uppercase tracking-wide text-slate-400">Reservation</p>
          <h1 class="text-2xl font-bold text-slate-900">#{{ reservation.reservationId }}</h1>
        </div>
        <StatusBadge :status="reservation.reservationStatus" />
      </div>

      <dl class="mt-6 grid gap-4 sm:grid-cols-2">
        <div>
          <dt class="text-xs font-semibold uppercase text-slate-400">Trip</dt>
          <dd class="mt-1 font-medium text-slate-800">
            {{ reservation.trip?.route?.routeName ?? `Trip #${reservation.tripId}` }}
          </dd>
          <dd class="text-sm text-slate-500">
            {{ reservation.trip?.route?.startLocation }} &rarr; {{ reservation.trip?.route?.endLocation }}
          </dd>
        </div>
        <div>
          <dt class="text-xs font-semibold uppercase text-slate-400">Departs</dt>
          <dd class="mt-1 text-sm text-slate-700">
            {{ reservation.trip ? new Date(reservation.trip.departureTime).toLocaleString() : '-' }}
          </dd>
        </div>
        <div>
          <dt class="text-xs font-semibold uppercase text-slate-400">Passenger</dt>
          <dd class="mt-1 text-sm text-slate-700">{{ reservation.passengerName }}</dd>
        </div>
        <div>
          <dt class="text-xs font-semibold uppercase text-slate-400">Seat</dt>
          <dd class="mt-1 text-sm font-semibold text-slate-800">#{{ reservation.seatNumber }}</dd>
        </div>
        <div>
          <dt class="text-xs font-semibold uppercase text-slate-400">Booked at</dt>
          <dd class="mt-1 text-sm text-slate-700">{{ new Date(reservation.reservationTime).toLocaleString() }}</dd>
        </div>
        <div v-if="reservation.user">
          <dt class="text-xs font-semibold uppercase text-slate-400">Account</dt>
          <dd class="mt-1 text-sm text-slate-700">
            {{ reservation.user.name }} <span class="text-slate-400">({{ reservation.user.email }})</span>
          </dd>
        </div>
      </dl>

      <div class="mt-6 flex flex-wrap gap-3">
        <RouterLink
          :to="{ name: 'trip-details', params: { id: reservation.tripId } }"
          class="rounded-lg border border-slate-300 px-4 py-2 text-sm font-medium text-slate-700 hover:bg-slate-100"
        >
          View trip &amp; seat map
        </RouterLink>
        <button
          v-if="reservation.reservationStatus === 'CONFIRMED'"
          class="rounded-lg bg-red-600 px-4 py-2 text-sm font-semibold text-white hover:bg-red-700"
          @click="ask = true"
        >
          Cancel reservation
        </button>
        <span v-else class="self-center text-sm text-slate-400">
          Cancelled {{ reservation.userId === auth.user?.userId ? '' : '(admin view)' }}
        </span>
      </div>
    </div>

    <ConfirmModal
      :open="ask"
      title="Cancel this reservation?"
      message="The seat returns to the pool immediately. This action is atomic - it can only succeed once."
      confirm-label="Cancel reservation"
      danger
      @confirm="cancel"
      @cancel="ask = false"
    />
  </div>
  <p v-else class="text-slate-500">Loading reservation&hellip;</p>
</template>
