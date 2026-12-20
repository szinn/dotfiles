# Rust Conventions

- **Error handling:** `thiserror` for library crates, `anyhow` for binary crates
- **Testing:** Use `cargo-nextest` as the test runner; `cargo-insta` for snapshot testing (larger/structured output), regular assertions for simple checks
  - Put tests in inline `#[cfg(test)]` modules, not crate-local `tests/` directories. This includes tests using mocks, tempdirs, or an in-memory database
  - Tests that need an external service (e.g. a database or mail server container) or the assembled service layer go in a dedicated `crates/integration-tests` crate. Put external-service tests behind a cargo feature and `#[ignore]`
  - SeaORM adapter tests go in the adapter's own file, with a local `setup()` helper that connects to `sqlite::memory:` and runs migrations
  - `env!("CARGO_BIN_EXE_<name>")` doesn't work in inline modules, so test logic directly rather than spawning the binary
- **Workspace dependencies:** Define all deps in root `Cargo.toml` under `[workspace.dependencies]`; individual crates use `crate-name.workspace = true`
  - Version-only deps: inline format (`anyhow = "1.0.100"`)
- **Versioned records (SeaORM):** Every change to a record with a `version` column must increment `version`, no exceptions
  - `update_many()` and raw SQL bypass `before_save`, so add `.col_expr(Column::Version, Expr::col(Column::Version).add(1))` (needs `sea_orm::ExprTrait`)
  - Add a test asserting the bump, and re-read the entity before returning it
- **Commands:** If the project has a Justfile, use its recipes instead of bare `cargo`, including in subagent prompts; recipes carry project-specific flags and features. `cargo build -p <crate>` is fine when no recipe fits
- **Config:** Add a single value as a flat field on the top-level `Config`. Only group fields into a nested struct once there is a second related one

## Hexagonal services

For projects with a `core` domain crate, adapter crates, and a binary that wires them together:

- **Adapter-agnostic binary:** The binary passes config to each adapter crate's `create_xxx` factory and gets trait objects back. It never interprets paths or connection strings or creates directories, so swapping a backend (e.g. filesystem to S3) stays inside the adapter
- **Domain services:** Construct them inside core's `create_services()`, not in the binary
- **Subsystems:** Each crate with background work exposes one `XxxSubsystem` and its `create_xxx_subsystem()` factory. Child subsystems are `pub(crate)` and started in its `run()`; the binary starts one subsystem per crate
- **Job handlers:** Each crate that owns handlers exposes `register_handlers(&job_service)`. The binary calls each one directly after `create_services()`; no wrapper function or `inventory`/ctor self-registration
- **Errors:** Core has a single `Error` enum (with `ErrorKind`) in `error.rs`; domain modules don't define their own. Adapter crates may have their own enums for errors that never cross a core trait, such as startup failures
