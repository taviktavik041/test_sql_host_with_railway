<script setup lang="ts">
import { computed } from 'vue';
import type { Seat } from '../services/types';

/**
 * Seat map rendered from BACKEND data (never hardcoded).
 * Seats are laid out 4 per row: 1-4 = A1..A4, 5-8 = B1..B4, ...
 * Clicking an available seat selects it (emit select).
 */
const props = defineProps<{
  seats: Seat[];
  selected: number | null;
  /** Set to false to make the map read-only (e.g. on a detail page). */
  selectable?: boolean;
}>();
const emit = defineEmits<{ select: [seatNumber: number] }>();

const rows = computed(() => {
  const out: { label: string; seats: Seat[] }[] = [];
  for (let i = 0; i < props.seats.length; i += 4) {
    const chunk = props.seats.slice(i, i + 4);
    // Row letter from the first seat label ("A1" -> "A").
    const letter = chunk[0]?.label.charAt(0) ?? '?';
    out.push({ label: letter, seats: chunk });
  }
  return out;
});

function click(seat: Seat) {
  if (props.selectable === false) return;
  if (seat.status === 'OCCUPIED') return;
  emit('select', seat.seatNumber);
}
</script>

<template>
  <div class="rounded-xl border border-slate-200 bg-white p-4 shadow-sm">
    <div class="mb-3 flex items-center justify-between text-xs font-medium text-slate-500">
      <span>Front of shuttle &rarr;</span>
      <span class="flex gap-3">
        <span class="flex items-center gap-1"><i class="h-3 w-3 rounded bg-emerald-500"></i> Free</span>
        <span class="flex items-center gap-1"><i class="h-3 w-3 rounded bg-slate-300"></i> Taken</span>
        <span class="flex items-center gap-1"><i class="h-3 w-3 rounded bg-sky-600"></i> Selected</span>
      </span>
    </div>

    <div class="space-y-2">
      <div v-for="row in rows" :key="row.label" class="flex items-center gap-2">
        <span class="w-4 text-center text-xs font-bold text-slate-400">{{ row.label }}</span>
        <button
          v-for="seat in row.seats"
          :key="seat.seatNumber"
          class="seat-btn"
          :disabled="seat.status === 'OCCUPIED'"
          :class="
            seat.status === 'OCCUPIED'
              ? 'cursor-not-allowed border-slate-200 bg-slate-200 text-slate-400'
              : selected === seat.seatNumber
                ? 'border-sky-600 bg-sky-600 text-white ring-2 ring-sky-300'
                : 'border-emerald-300 bg-emerald-50 text-emerald-700 hover:bg-emerald-100'
          "
          :title="`Seat ${seat.label} - ${seat.status.toLowerCase()}`"
          @click="click(seat)"
        >
          {{ seat.label }}
        </button>
      </div>
    </div>
  </div>
</template>
