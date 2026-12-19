<script setup lang="ts">
/**
 * Simple yes/no confirmation dialog.
 * Usage: <ConfirmModal :open="asking" title="..." message="..." @confirm="doIt" @cancel="asking=false" />
 */
defineProps<{
  open: boolean;
  title: string;
  message: string;
  confirmLabel?: string;
  danger?: boolean;
}>();
const emit = defineEmits<{ confirm: []; cancel: [] }>();
</script>

<template>
  <div v-if="open" class="fixed inset-0 z-50 flex items-center justify-center bg-black/40 p-4" @click.self="emit('cancel')">
    <div class="w-full max-w-md rounded-xl bg-white p-6 shadow-2xl">
      <h3 class="text-lg font-bold text-slate-900">{{ title }}</h3>
      <p class="mt-2 text-sm text-slate-600">{{ message }}</p>
      <div class="mt-5 flex justify-end gap-3">
        <button
          class="rounded-lg border border-slate-300 px-4 py-2 text-sm font-medium hover:bg-slate-100"
          @click="emit('cancel')"
        >
          Cancel
        </button>
        <button
          class="rounded-lg px-4 py-2 text-sm font-semibold text-white"
          :class="danger ? 'bg-red-600 hover:bg-red-700' : 'bg-emerald-600 hover:bg-emerald-700'"
          @click="emit('confirm')"
        >
          {{ confirmLabel ?? 'Confirm' }}
        </button>
      </div>
    </div>
  </div>
</template>
