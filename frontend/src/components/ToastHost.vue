<script setup lang="ts">
import { useToastStore } from '../stores/toast';

const toast = useToastStore();

const kindClasses: Record<string, string> = {
  success: 'border-emerald-300 bg-emerald-50 text-emerald-800',
  error: 'border-red-300 bg-red-50 text-red-800',
  info: 'border-sky-300 bg-sky-50 text-sky-800',
};
</script>

<!-- Floating notifications, top-right corner. -->
<template>
  <div class="pointer-events-none fixed right-4 top-20 z-50 flex w-80 flex-col gap-2">
    <transition-group name="toast">
      <div
        v-for="t in toast.items"
        :key="t.id"
        class="pointer-events-auto rounded-lg border px-4 py-3 text-sm font-medium shadow-lg"
        :class="kindClasses[t.kind]"
        role="alert"
      >
        {{ t.text }}
        <button class="ml-2 float-right opacity-60 hover:opacity-100" @click="toast.remove(t.id)">&times;</button>
      </div>
    </transition-group>
  </div>
</template>

<style scoped>
.toast-enter-active,
.toast-leave-active {
  transition: all 0.25s ease;
}
.toast-enter-from,
.toast-leave-to {
  opacity: 0;
  transform: translateX(20px);
}
</style>
