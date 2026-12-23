# Jobs, workflows, events, the schedule and tasks

Docs: `queues.md`, `workflows.md`, `events.md`, `scheduling.md`, `tasks.md`, `mail.md`, `notifications.md`.

## Choose the primitive

- A queued job: work off the request, with retries. Examples: webhooks, exports, uploads.
- A workflow: a process of many steps over hours or days, with sleeps or waits for a callback.
- An event and `#[listener]` functions: side effects of one action, kept apart from it.
- `laravel::task`: light concurrency in the process, with no retries and no durability.

## Jobs

```rust
use laravel::queue::{Queueable, job};

#[derive(Queueable)]
pub struct SendWebhook {
    pub delivery_id: i64,
}

#[job(name = "webhooks.send", tries = 3, backoff = [10.seconds(), 1.minutes()], timeout = 30.seconds())]
impl SendWebhook {
    pub async fn handle(self) -> laravel::Result<()> {
        // ...
        Ok(())
    }
}
```

- Store ids or owned values in a job, never references. A model field stores only its key, and the worker loads the row again.
- The defaults are 1 try and a 60-second timeout. Set them on `#[job(...)]`. `queue:work` has no flags for them.
- Set `name` for a stable payload name.
- A job must be safe to run twice. A retry after a timeout can run it again.
- Restart the workers on each deploy.
- Queued jobs can hold the only copy of work that a user waits for. Drain the queue (`queue:work --stop-when-empty`) before a migration that changes the job tables.
- Write the "done" mark of a unit of work in the same transaction as the jobs that it queues. Mothtrap queued alert jobs in one transaction and marked the signal done in a second statement. A crash between them sent the alert two times.
- Log a failed attempt at `warn` and the last attempt at `error`, with the full cause chain.

## Discovery

`#[job]`, `#[workflow]`, `#[listener]`, `#[command]` and `#[schedule::tasks]` are found only in modules that compile. A missing `mod` line removes them with no warning. After you add a file, run the command or the test that uses it.

## Workflows

- `handle` must be deterministic on replay. Put each side effect and each non-deterministic read in `run.step("name", ...)`.
- Wait with `run.sleep(...)`. Never block a worker with `tokio::time::sleep`.
- Add the tables with `laravel::workflow::tables!()`. New apps do not have them.

## The schedule

- Keep each scheduled callback thin: dispatch a job or call an action. Then a test can call the action directly.
- Use `without_overlapping` and `on_one_runner` when more than one server runs `schedule:run`.

## Long-running loops and spawned tasks

These rules apply to any loop that you start: a worker, a dispatcher, a poller.

- Do not drop a `JoinHandle`. Tokio catches a panic of a task in its handle. A dropped handle means that the loop stops silently. Check the result, log it, then restart the loop or exit the process.
- Use `JoinSet` or `TaskTracker` so that shutdown can wait for the tasks.
- On `SIGTERM`, stop new work, finish the current batch, and stop within a deadline. The server stops after `SERVER_SHUTDOWN_TIMEOUT` (20 seconds by default).
- Use `tokio::time::interval` with `MissedTickBehavior::Delay` or `Skip`. The default `Burst` fires many ticks after a stall.
- An empty tick must be cheap. Do not query the database on each tick when there is no work.
- Move blocking file I/O and CPU work to `spawn_blocking`. Mothtrap moved its spool reads to a blocking thread, and the longest timer gap fell from about 300 ms to about 3 ms.
- Give each external wait a timeout, also a database write in a batch.
- Use bounded channels and caps on queues on disk. When full, answer `429` or `503`. Do not grow memory or disk.

## Mail

- Laravel for Rust does not bundle an SMTP transport. The bundled transports are `resend`, `ses`, `log` (the default) and `failover`. For SMTP, write a custom transport.
- With the `log` transport, nothing leaves the server. Say "logged, not sent" in the UI and in any `doctor` check. Do not say "sent".
