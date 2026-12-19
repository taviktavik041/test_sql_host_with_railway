<script setup lang="ts">
import AppHeader from './components/AppHeader.vue';
import ToastHost from './components/ToastHost.vue';
</script>

<template>
  <!-- One header for every page + the floating toast notifications. -->
  <div class="flex min-h-screen flex-col">
    <AppHeader />
    <main class="mx-auto w-full max-w-6xl flex-1 px-4 py-6">
      <RouterView />
    </main>
    <footer class="border-t border-slate-200 bg-white py-4 text-center text-sm text-slate-500">
      A02 - Campus Shuttle Seats &middot; coursework demo
    </footer>
    <ToastHost />
  </div>
</template>
