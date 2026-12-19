<script setup lang="ts">
/** Prev / page numbers / Next controls used by every table page. */
const props = defineProps<{ page: number; totalPages: number }>();
const emit = defineEmits<{ go: [page: number] }>();

function pages(): (number | '...')[] {
  const out: (number | '...')[] = [];
  const from = Math.max(1, props.page - 2);
  const to = Math.min(props.totalPages, props.page + 2);
  if (from > 1) out.push(1);
  if (from > 2) out.push('...');
  for (let i = from; i <= to; i++) out.push(i);
  if (to < props.totalPages - 1) out.push('...');
  if (to < props.totalPages) out.push(props.totalPages);
  return out;
}
</script>

<template>
  <nav v-if="totalPages > 1" class="mt-4 flex items-center justify-center gap-1 text-sm">
    <button
      class="rounded-lg border border-slate-300 px-3 py-1.5 disabled:opacity-40"
      :disabled="page <= 1"
      @click="emit('go', page - 1)"
    >
      &larr; Prev
    </button>
    <template v-for="(p, i) in pages()" :key="i">
      <span v-if="p === '...'" class="px-1 text-slate-400">&hellip;</span>
      <button
        v-else
        class="h-9 w-9 rounded-lg border"
        :class="p === page ? 'border-emerald-600 bg-emerald-600 font-semibold text-white' : 'border-slate-300 bg-white hover:bg-slate-100'"
        @click="emit('go', p)"
      >
        {{ p }}
      </button>
    </template>
    <button
      class="rounded-lg border border-slate-300 px-3 py-1.5 disabled:opacity-40"
      :disabled="page >= totalPages"
      @click="emit('go', page + 1)"
    >
      Next &rarr;
    </button>
  </nav>
</template>
