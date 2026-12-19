import { defineStore } from 'pinia';

/**
 * Toast store - tiny notification queue shown by ToastHost.vue.
 * kind: 'success' | 'error' | 'info'
 */
export interface Toast {
  id: number;
  kind: 'success' | 'error' | 'info';
  text: string;
}

let nextId = 1;

export const useToastStore = defineStore('toast', {
  state: (): { items: Toast[] } => ({ items: [] }),
  actions: {
    push(kind: Toast['kind'], text: string) {
      const id = nextId++;
      this.items.push({ id, kind, text });
      // Auto-dismiss after 3.5 seconds.
      setTimeout(() => this.remove(id), 3500);
    },
    success(text: string) {
      this.push('success', text);
    },
    error(text: string) {
      this.push('error', text);
    },
    info(text: string) {
      this.push('info', text);
    },
    remove(id: number) {
      this.items = this.items.filter((t) => t.id !== id);
    },
  },
});
