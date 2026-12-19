# FRONTEND_GUIDE — Vue 3 app (beginner walkthrough)

## 1. Run it

```powershell
# terminal 1 - API (from repository root)
cd backend
npm install
npx prisma generate          # once, after clone
npx prisma db seed           # demo accounts (idempotent)
npm run dev                  # http://localhost:3000/api/v1

# terminal 2 - frontend (from repository root)
cd frontend
npm install
npm run dev                  # http://localhost:5173
```

Open **http://localhost:5173** — the browser talks only to `/api/v1` (relative), and Vite
forwards it to the backend (see `vite.config.ts` → `server.proxy`). No URL hardcoding, no mocks.

Demo logins (shown on the login page):
- student: `student@campus.edu` / `Student123!`
- admin: `admin@campus.edu` / `Admin123!`

## 2. Folder map (what to open when you need something)

| Path | What lives there |
|---|---|
| `src/main.ts` | creates Vue + Pinia + Router, restores the login session |
| `src/App.vue` | page shell: header, `<RouterView>`, footer, toasts |
| `src/router/index.ts` | every page (lazy-loaded) + navigation guards |
| `src/services/api.ts` | **the only place** that talks to the API (axios instance, JWT header, 401 handling, `errorMessage()`) |
| `src/services/types.ts` | TypeScript shapes of all API responses |
| `src/stores/auth.ts` | who am I? (token + user in localStorage) |
| `src/stores/toast.ts` | notification queue |
| `src/components/` | reusable pieces: `SeatMap`, `TripCard`, `AppHeader`, `ToastHost`, `StatusBadge`, `PaginationBar`, `ConfirmModal` |
| `src/views/HomeView.vue` | landing page + quick search |
| `src/views/trips/TripSearchView.vue` | filters + results + pagination |
| `src/views/trips/TripDetailsView.vue` | trip info, live seat map, booking form, cache panel |
| `src/views/auth/*` | login / register |
| `src/views/reservations/*` | my bookings, detail, cancel |
| `src/views/admin/*` | dashboard, routes, shuttles, trips, reservations (admin only) |

## 3. How a typical page works (TripSearchView as the example)

```ts
// 1. state
const trips = ref<Trip[]>([]);

// 2. load from the REAL API when the page opens
onMounted(() => load());
async function load() {
  const { data } = await api.get<TripPage>('/trips', { params: { page, limit, ...filters } });
  trips.value = data.data;          // backend returns { data, meta }
}

// 3. filters live in the URL → results are shareable links
router.push({ query: { startLocation: 'Main Gate' } });

// 4. errors become toasts, never silent
catch (err) { toast.error(errorMessage(err)); }
```

Rules used everywhere in this codebase:

1. **Never invent data** — if the API is down, show the error, don't fake a list.
2. **Never send identity fields** (`userId`, `role`) — the backend takes them from the JWT
   anyway, and its whitelist rejects them with 400.
3. **After a booking/cancel, reload** the seat map/list from the server instead of editing
   arrays locally — the server is the truth.
4. Reusable UI = a component in `components/`, page-specific UI = inline in the view.

## 4. Routing & guards

```ts
{ path: '/trips/:id',  meta: {} }                          // public
{ path: '/reservations',   meta: { requiresAuth: true } }  // must log in
{ path: '/admin',          meta: { requiresAuth: true, requiresAdmin: true } }
{ path: '/login',          meta: { guestOnly: true } }     // redirect away if already logged in
```

`router.beforeEach` checks `useAuthStore()` and redirects:
- not logged in → `/login?redirect=<where you wanted to go>`
- student on an admin page → home
- logged-in user opening `/login` → home

After login the intended page is restored from `?redirect=`.

## 5. Auth flow

1. `POST /auth/login` → `{ accessToken, user }`.
2. `auth.setSession()` stores both (localStorage key `a02_token`).
3. Every axios request attaches `Authorization: Bearer <token>` automatically.
4. On app start `auth.restore()` calls `GET /auth/me` — invalid token → silent logout.
5. Any 401 response (expired token) → clear storage and go to `/login`.

## 6. The seat map (why it looks the way it does)

`SeatMap.vue` receives `seats[]` straight from `GET /trips/:id/seats`:

- 4 seats per row → labels generated **by the backend** (`1→A1`, `5→B1`); the component just
  chunks the array into rows of 4 for display.
- `OCCUPIED` seats are disabled; clicking a free seat emits `select` to the parent.
- The parent (TripDetailsView) keeps `selected` and posts `{tripId, passengerName, seatNumber}`.
- After any booking the page reloads the map — two users racing for one seat always see the
  server's final answer (one of them gets a 409 toast).

## 7. Admin pages

`AdminLayoutView` adds a tab bar; each tab is an independent page that:

- loads its list from the API (`/routes`, `/shuttles`, `/trips`, `/reservations`),
- edits through a small modal (create = POST, edit = PATCH),
- deletes through `ConfirmModal` and shows the backend's 409 message when references exist,
- `TripsAdminView` can change `tripStatus` inline (PATCH) — which also invalidates the trip's
  lookup cache, visible on the next `GET /cache/trips/:id`.

## 8. Styling

Tailwind CSS v4 via `@tailwindcss/vite` — utilities directly in templates
(`class="rounded-xl border border-slate-200 bg-white p-4"`). Two custom classes live in
`src/style.css`: `.input` (form fields) and `.seat-btn` (seat squares). Note: with Tailwind v4,
`@apply` only works in the global stylesheet (or with `@reference`) — keep shared utilities there.

## 9. Build & check

```powershell
cd frontend
npm run build      # vue-tsc --noEmit && vite build  (must finish with "✓ built")
npm run preview    # serve the production build locally
```

Type errors block the build on purpose — fix them before committing.
