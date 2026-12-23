---
name: inertia-dashboard-ux
description: UX, accessibility and copy rules for admin dashboards built with Inertia v3, React, TypeScript, Tailwind 4 and shadcn/ui on a Laravel for Rust (or any Inertia) backend. Covers page states, forms and feedback, focus and keyboard, screen readers, contrast, mobile, dark mode, and words on buttons and errors. Use when you build or change a dashboard page, form, list, dialog or toast, or review a frontend diff.
---

# Dashboard UX for Inertia and React

These rules come from the Mothtrap dashboard (December 2026). A black-box QA council of seven personas tested it: mobile, UX, angry user, technical, non-technical, accessibility and permissions. Two dogfood runs and a code review added more findings. Each rule names the finding that it fixes. For the Inertia server and client API, use the `laravel-rust` skill, reference `inertia.md`.

## 1. Page states

Each page lists its states, and each state has a design:

| State | What the user sees |
|---|---|
| Loading | A skeleton with the shape of the content, never an empty list |
| First run | "No data yet" with a link to the setup step |
| No results | "No match for these filters" with "Clear the filters" |
| Past the end | "This page is empty" with "Go to the first page" |
| No permission | One sentence with the reason, not disabled buttons with no explanation |
| Error | A message with "Try again" |
| Partial | Each deferred section loads or fails on its own |
| Read only | The actions are hidden, with one sentence that says why |

- Give each deferred prop `.rescue()` on the server. On the client, a failed section shows "This section did not load" and a "Try again" button that reloads only that prop. A skeleton never stays forever.
- Show a status only when it is true. Mothtrap showed "Last alert 7m ago" for a rule that sent nothing, and "sent" for a test email that the mailer only wrote to a log. Write "Never" and "Logged, not sent".
- A condition of the whole system (mail not configured, worker down) is a banner on each page that it affects.
- Send every `403`, `404`, `419`, `422`, `429`, `500` and network failure through one client handler. A `429` becomes a field error or a toast with the wait time, never a full-page error.
- If the session ends during a visit, redirect to login with "Your session ended. Log in again." Keep typed drafts (comments, long forms) in `sessionStorage` for each record, so that the user does not lose them.
- If a filter in the URL is not valid, redirect to the default list and show a toast that names the filter.
- The search placeholder says what the search covers. If the user types syntax that the search does not support, show a hint.

## 2. Forms and feedback

- Allow one request in flight for each action. A double click on "Rotate key" made two requests, and the second one killed the new key. Add an e2e test that double-clicks and counts requests.
- A loading button uses `aria-disabled="true"` and `aria-busy="true"`, and blocks clicks in a capture handler. Native `disabled` makes Chromium move focus to the body.
- Validate on the server. Show inline errors in the app style. Set `noValidate` on the form, so that the browser bubble does not show in another theme and language.
- Never cut input silently. Show a counter or a length error. Show a long value with an ellipsis and the full value in a tooltip or an expand.
- When a new submit starts, clear the old result. An old invite link stayed under a new error, and an admin can then send the wrong link.
- Clear a field error when the user edits that field.
- If a save fails with a `5xx` or a network error, show a banner with "Try again" and keep the input.
- A destructive dialog names the object and the result: "Rotate the key Production? The old key stops at once." Focus starts on "Cancel". Use one destructive style for one kind of action.
- The text of a consequence is exact, and the server enforces the same rule. A dialog said "all data is deleted", but the last owner was able to delete the account and leave an organization with no owner.
- Choose the channel by the message: a toast for the result of an action, inline text for a field, a banner for a page or system condition.
- Offer Undo only for a change that can be undone. Undo sends only the fields that the action changed.
- Related controls share one busy state, so that a second action cannot cancel the first and lose its Undo toast.
- Keep toasts off action bars. The bulk bar of Mothtrap sets a CSS variable, and the toaster offset adds it.
- For a failed remote call, the toast shows a fixed sentence and the status code. Never show the remote body.

## 3. Accessibility

- "Skip to main content" is the first Tab stop. Without it, the content was behind 11 Tab stops.
- After each Inertia navigation, move focus to the page `h1` (`tabIndex={-1}`). Each page has one `h1` and the landmarks `header`, `nav` and `main`.
- If an action replaces its button (Resolve becomes Unresolve), move focus to the new button.
- If a control can remove itself (a row delete, "Next" on the last page), give it a fallback focus target, usually the `h1`.
- Field errors: `aria-invalid` and `aria-describedby` on the input, an sr-only `role="alert"` summary, and focus on the first field with an error.
- A live region is in the DOM before its text changes. Never hide it with `hidden`, `display: none` or `empty:hidden`.
- With Sonner, blur the toaster before you move focus after a toast action, and do not race the exit animation. Sonner restores focus to its last element.
- No positive `tabindex`. The DOM order is the visual order.
- No `aria-label` on a plain `span`. A disabled nav control is a disabled `button`, or has a role and `aria-disabled`. A scrollable code block gets `tabIndex={0}` and a label.
- A toggle group (a theme picker) is a radio group or uses `aria-pressed`. Color alone does not show the selected item.
- Each input has a label. An icon button has an accessible name.
- Put the space before an sr-only span inside a button, and test the full accessible name. Prettier moved a space and produced "Revokethe invitation".
- Check soft badges and muted text for 4.5:1 contrast in both themes, with a token contrast script in CI. `text-red-600` on `bg-red-500/10` failed. Never use color as the only signal: "error" and "fatal" had the same red.
- Hotkeys do nothing while an input, a dialog or a menu has focus, or while a modifier key is down. Each hotkey has a visible button too.
- On a phone, Back closes an open dialog.

## 4. Words

- Use sentence case. Do not use an em dash.
- A button label is a verb and an object: "Send a test event", not "Submit" or "OK".
- An error says what happened, then what to do.
- A status label says what the system will do. "Resolved in 1.2" was shown for "resolved in the next release after 1.2".
- Explain each technical word in place, with a short hint or a help link.
- A control that shows only a name or an icon gets a visible label. An assignee button with only a name looked like the user menu.
- Use one date format. Render a `<time datetime="...">` with a UTC tooltip. Below 60 seconds, write "just now", not "0s ago".
- Remove starter-kit leftovers: the "Laravel" title suffix, "This is a secure area", two nav items with the same name.

## 5. Layout, mobile and dark mode

- Each desktop feature has a touch version. The header "select all" checkbox was missing in the card layout on phones.
- Touch targets are 44 px on a coarse pointer. Keep space between a safe button and a destructive button.
- No sideways scroll at 360 px. A tab strip fits or scrolls with a visible cue. A scroll box with sr-only or absolute children is `relative`, or the whole page scrolls sideways.
- Long identifiers (paths, class names) get break points: `table-fixed`, and `<wbr>` after `/`, `\` and `::`.
- Use design tokens only, no raw colors. The server renders the theme class from a cookie before the scripts load, so the page does not flash.
- The toaster theme follows a theme change. It was read one time at mount.
- One shared layout gives every page the same left edge.
- Do not edit the generated shadcn components in `components/ui/`. If you restyle a primitive, test each variant. A spinner next to `asChild` children broke `Slot`, and every signed-in page was blank.

## 6. Secrets on the client

- No secret in props. The shared `auth.user` is an allowlist of fields. A member list sends `{id, name}`.
- Show event data and user text as text. Do not use `dangerouslySetInnerHTML`.
- Show a new token one time, with a copy button and a clear "You cannot see this again" note.

## 7. Checks

1. Run `npm run check` (types, lint, format, contrast, unit tests) and `npm run build`.
2. Run axe in the e2e tests at 360 px and 1280 px, in light and dark. Wait for the theme class and for animations and toasts to end before the scan.
3. In e2e tests, wait for the `h1` before keyboard input on a lazy page. Control toast timing with `page.clock`.
4. Test each new page with the keyboard only: Tab order, focus after each action, Escape on dialogs.
5. Test each new page at 360 px wide with the longest real data that you have.
