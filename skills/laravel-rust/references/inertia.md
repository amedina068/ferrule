# Inertia v3 with React

Docs: `inertia.md` for the server API. For the client API (`@inertiajs/react`, `<Form>`, `useForm`, `<Deferred>`, visits), read https://inertiajs.com/docs/v3. Its server examples are Laravel PHP, so read the installed `inertia.md` for the Rust side.

For the UI rules (states, forms, a11y, copy), use the `inertia-dashboard-ux` skill.

## Server side

- Render from a `web` route: `inertia::render("Posts/Index", props! { posts })`. The name maps to `resources/js/pages/Posts/Index.tsx`.
- `props!` keeps the key case. Write `canEdit => can_edit` for camelCase.
- A prop in a false `if` inside `props!` is left out, not `null`.
- Send a struct with the fields that the page needs. Never send a model. Mothtrap shared the whole user model as `auth.user`. Each new column then reached every page. The fix sends `{id, name, email, two_factor_enabled}`.
- A member list sends `{id, name}`. Only roles that need emails get emails.
- `HandleInertiaRequests::share` runs before the handler. Wrap a shared value that the handler changes in `inertia::lazy`.
- Make each prop that runs a query a closure (`inertia::lazy`, `inertia::defer`, `inertia::optional`). A plain value runs its query also on a partial reload that does not ask for it.
- Defer secondary data (counts, filter options, charts) with `inertia::defer(...)`. Add `.rescue()`, so that one failed prop does not stop the others. Use `.group("name")` for a slow prop.
- Use `inertia::optional` for data that only a poll asks for.
- One-time messages: `inertia::flash("toast", "Project created.")?` before the redirect. Flash values are not props. React reads `usePage().flash`.
- After login and after logout, always redirect.
- On logout, call `inertia::clear_history()?`, and send `Cache-Control: no-store` on signed-in HTML. Without both, Back after logout showed organization data.
- Turn on history encryption for pages whose URL or props hold a token: `.encrypt_history(true)`. It needs HTTPS or `localhost`.
- For an external URL, return `inertia::location("https://...")`.

## Error pages

- `error_page()` in the scaffold returns `Some("Error")`. Make sure that `resources/js/pages/Error.tsx` exists. If it does not, every 403, 404 and 500 visit fails.
- The `Error` component gets `error.status` and `error.message`. Shared props can be missing on the error page, so treat them as optional.
- End `web.rs` with `route.fallback(async || laravel::abort(404))`.
- A CSRF failure is `403` with `X-CSRF-Error: token-mismatch`. Handle it on the client with `router.on("httpException", ...)` and that header. Code ported from Laravel PHP checks for `419`, and it misses this case.

## Root view

- The root view is `resources/views/app.html` (MiniJinja). The first page JSON goes inside it. Make sure that `</script>` and `<!--` in user data are escaped. Add a test with such text in a record title.
- For a CSP, set a nonce in middleware with `laravel::view::use_csp_nonce(nonce)`. The `vite()` output and inline scripts use it.
- The default asset version is a hash of the Vite manifest. Outside debug mode, restart the app after a frontend build.

## Client pitfalls

- Give `<Deferred>` a fallback that is not `null`, for example an empty fragment. A `null` fallback threw, and the page did not render.
- A visit that changes rows on the same page (a mutation, Undo, a step link) passes `preserveState: true`. Otherwise React mounts the page again and loses focus and refs.
- The page resolve callback returns the same component for each page name. Otherwise each partial reload mounts the page again.
- Keep search text in local state. Sync it from props only when the URL value differs from the last value that you sent. Server props overwrote keystrokes.
- Build each filter change from the newest requested state, not from `usePage().url`. Inertia cancels the earlier visit, so a quick second change lost the first.
- Parse `usePage().url` loosely. The server can normalize `tag[]=a` to `tag[0]=a` and sort the keys.
- Use one polling hook: a partial reload of named props, no second request while one runs, a pause while the tab is hidden, and a stop after a failure.
- Exclude `*.test.tsx` from the lazy page glob.
- Do not add a manual chunk group for the app shell. It made an import cycle, and every page rendered empty. Run the e2e tests after any chunk change.
- If SSR is on, keep the first server and client render the same. Pass times, locale and random values from props.
- If changes do not show, or Vite reports a manifest error, run `npm run build` or start `npm run dev`.
