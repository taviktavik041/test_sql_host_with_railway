<script setup lang="ts">
/** Small colored badge for any status string (trip/reservation/shuttle). */
const props = defineProps<{ status: string }>();

const colors: Record<string, string> = {
  SCHEDULED: 'bg-sky-100 text-sky-700',
  IN_PROGRESS: 'bg-amber-100 text-amber-700',
  COMPLETED: 'bg-slate-200 text-slate-600',
  CANCELLED: 'bg-red-100 text-red-700',
  CONFIRMED: 'bg-emerald-100 text-emerald-700',
  ACTIVE: 'bg-emerald-100 text-emerald-700',
  MAINTENANCE: 'bg-amber-100 text-amber-700',
  INACTIVE: 'bg-slate-200 text-slate-600',
  HIT: 'bg-emerald-100 text-emerald-700',
  MISS: 'bg-sky-100 text-sky-700',
  EXPIRED: 'bg-amber-100 text-amber-700',
  REFRESH: 'bg-violet-100 text-violet-700',
};
</script>

<template>
  <span
    class="inline-block rounded-full px-2.5 py-0.5 text-xs font-semibold"
    :class="colors[props.status] ?? 'bg-slate-100 text-slate-600'"
  >
    {{ props.status }}
  </span>
</template>
