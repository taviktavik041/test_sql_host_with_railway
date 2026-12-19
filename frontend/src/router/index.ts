import { createRouter, createWebHistory, RouteRecordRaw } from 'vue-router';
import { useAuthStore } from '../stores/auth';

/**
 * Pages and their guards.
 *
 * meta.requiresAuth   -> must be logged in
 * meta.requiresAdmin  -> must be logged in AND role ADMIN
 * meta.guestOnly      -> already logged in users should not see login/register
 */
const routes: RouteRecordRaw[] = [
  { path: '/', name: 'home', component: () => import('../views/HomeView.vue') },
  { path: '/trips', name: 'trip-search', component: () => import('../views/trips/TripSearchView.vue') },
  { path: '/trips/:id', name: 'trip-details', component: () => import('../views/trips/TripDetailsView.vue'), props: true },
  { path: '/login', name: 'login', component: () => import('../views/auth/LoginView.vue'), meta: { guestOnly: true } },
  { path: '/register', name: 'register', component: () => import('../views/auth/RegisterView.vue'), meta: { guestOnly: true } },
  {
    path: '/reservations',
    name: 'my-reservations',
    component: () => import('../views/reservations/MyReservationsView.vue'),
    meta: { requiresAuth: true },
  },
  {
    path: '/reservations/:id',
    name: 'reservation-detail',
    component: () => import('../views/reservations/ReservationDetailView.vue'),
    props: true,
    meta: { requiresAuth: true },
  },
  {
    path: '/admin',
    component: () => import('../views/admin/AdminLayoutView.vue'),
    meta: { requiresAuth: true, requiresAdmin: true },
    children: [
      { path: '', redirect: '/admin/dashboard' },
      { path: 'dashboard', name: 'admin-dashboard', component: () => import('../views/admin/DashboardView.vue') },
      { path: 'routes', name: 'admin-routes', component: () => import('../views/admin/RoutesAdminView.vue') },
      { path: 'shuttles', name: 'admin-shuttles', component: () => import('../views/admin/ShuttlesAdminView.vue') },
      { path: 'trips', name: 'admin-trips', component: () => import('../views/admin/TripsAdminView.vue') },
      { path: 'reservations', name: 'admin-reservations', component: () => import('../views/admin/ReservationsAdminView.vue') },
    ],
  },
  { path: '/:pathMatch(.*)*', name: 'not-found', component: () => import('../views/NotFoundView.vue') },
];

const router = createRouter({
  history: createWebHistory(),
  routes,
  scrollBehavior() {
    return { top: 0 };
  },
});

router.beforeEach((to) => {
  const auth = useAuthStore();

  if (to.meta.requiresAuth && !auth.isLoggedIn) {
    return { name: 'login', query: { redirect: to.fullPath } };
  }
  if (to.meta.requiresAdmin && !auth.isAdmin) {
    return { name: 'home' };
  }
  if (to.meta.guestOnly && auth.isLoggedIn) {
    return { name: 'home' };
  }
  return true;
});

export default router;
