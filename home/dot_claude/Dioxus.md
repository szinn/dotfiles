# Dioxus Conventions

Learned on Dioxus 0.7 fullstack; re-check against the project's version.

## Suspense scope

`use_server_future(...)?` suspends everything up to the nearest `SuspenseBoundary`.

- Keep layout (e.g. a NavBar) stable during auth checks: put the `?` in a child `AuthGate`
  component that wraps only `Outlet`, and wrap `AuthGate` in a `SuspenseBoundary`.
- Without `?`, it returns `Result<Resource<T>, RenderError>`; match on it to avoid suspending.

## No-flash pattern for always-visible async components

`use_server_future` briefly re-enters Pending on re-render even when its dependencies haven't
changed. With `?` inside a `SuspenseBoundary`, the fallback flashes on every navigation and
adjacent items jump. Split the component in two:

- **Loader:** runs `use_server_future`, writes to a `GlobalSignal`, renders `rsx! {}`.
  Goes inside the boundary.
- **Display:** only reads the `GlobalSignal`, so it never suspends. Goes outside the boundary.

```rust
static MY_DATA: GlobalSignal<Option<T>> = Signal::global(|| None);

#[component]
fn MyDataLoader() -> Element {
    let result = use_server_future(fetch_data)?;
    use_effect(move || {
        if let Some(Ok(val)) = result() {
            let val = Some(val);
            // Peek before writing to avoid redundant re-renders
            if *MY_DATA.peek() != val {
                *MY_DATA.write() = val;
            }
        }
    });
    rsx! {}
}

// In the parent:
SuspenseBoundary { fallback: |_| rsx! {}, MyDataLoader {} }
MyDisplay {}
```

## Isolate `use_route`

Put `use_route` subscriptions in leaf components. In a parent that contains a
`SuspenseBoundary`, each route change re-renders the parent and can trigger the same flash.

## Live updates over SSE

Send a coarse "X changed" signal and let the client re-fetch; don't push record data. The
re-fetch already scopes results to the user, so events need no per-user filtering.

- **Core:** an `EventService` port over `tokio::sync::broadcast`, with a payload-less `AppEvent`
  enum. Services publish after a successful write.
- **Server:** one auth-gated SSE endpoint (`GET /api/v1/events`), debounced (~500ms, deduplicated
  by event type) with keep-alive.
- **Client:** one `EventSource`, opened once authenticated, bumps a `GlobalSignal<u32>` revision.
  Resources that read the revision re-fetch. Close and reopen it on mount so logout/login recovers.

For a new kind of update, add an `AppEvent` variant and publisher rather than another endpoint.
Reference implementations: BookBoss and MailKeep (`crates/frontend/src/server/events.rs`).
