# Design

`forgejo_toolkit` automates Forgejo for tests, agents and CI: it runs local
instances and talks to them (or any server) through a typed client. All
failures are `ForgejoException`s; the library never prints (the CLI writes
through its runner's sinks).

## Binaries and instances

`BinaryManager` resolves `latest` (falling back to the newest cached version
offline), downloads from Codeberg, verifies the `.sha256` and caches under
`$XDG_CACHE_HOME/forgejo_toolkit` (default `~/.cache/...`). Downloads go
through a temporary file and a rename, so none is ever partial.

`InstanceManager.createInstance` writes `conf/app.ini` (`AppIni`), starts
`forgejo web`, waits for `/api/healthz` and creates the admin user;
`startInstance` restarts an existing data dir. A temporary data dir is removed
by `dispose()`, and a failed creation cleans up after itself.

- **Ports.** Free ports are found by binding, which is racy: if Forgejo reports
  its port taken (and `port` was `0`), or a stored port was taken since the
  last run, the instance moves to another port in `app.ini` and restarts.
- **Isolation.** Forgejo runs with `HOME` and the SSH root inside the data dir,
  never touching the real `~/.ssh` or `~/.gitconfig`.
- **Credentials.** Never in process arguments. Only `createInstance` knows the
  admin credentials; after `startInstance`, `getClient` needs explicit ones.
- **Database.** SQLite by default; `ForgejoDatabase` points at an existing
  PostgreSQL. Forgejo cannot migrate between engines, and backups only cover
  the data dir (`BackupManager.externalDatabase`).
- **Diagnostics.** `recentOutput` holds Forgejo's last lines; `waitUntilReady`
  fails early with them when Forgejo exits.

## API client

The API is generated from the swagger spec, never edited by hand:

```
tool/fetch_swagger.dart -> tool/spec/swagger.v1.json -> tool/generate.dart
                                    -> lib/src/api/generated/ (committed)
```

`fetch_swagger.dart` stores the spec served by a throw-away instance. The spec
is committed, so generation is offline and an update is a reviewable diff.
`dart run tool/update_api.dart [--version X] [--test]` does both steps and lists
added, removed and renamed operations (`--test` also requires full coverage).
CI runs `generate.dart --check`; a weekly job checks the latest release.

- **Transport.** `ForgejoClient` (the only hand-written part) implements
  `ForgejoTransport.call`: authentication, query/JSON/text/multipart encoding,
  response decoding, non-2xx to `ForgejoException`.
- **Groups.** By resource from the URL, not Forgejo's tags: the scope
  (`/repos/{owner}/{repo}`, `/orgs/{org}`, `/user`) is stripped and the next
  segment names the group; big groups are split, tiny ones folded into the
  scope's. Methods use the `operationId` (scope kept on collisions, e.g.
  `repoListHooks`). Path parameters are positional, the body is last, query and
  form parameters are named.
- **Models.** One class per definition with `fromJson`/`toJson`; fields are
  nullable unless required, `date-time` is `DateTime`, keywords get a trailing
  `_` (`do_`).

## Tests

Mostly integration tests against real instances, one per file on a free port,
in parallel; `postgres_test.dart` uses a throw-away `postgres` container
(skipped without `docker`). Instances and `git` run with an isolated `HOME`;
SSH and GPG keys are generated, not checked in.

Test helpers record every API call; coverage compares them to the operations:

```bash
rm -rf .dart_tool/api_coverage && dart test
dart run tool/api_coverage.dart --min 100
```

Operations that cannot succeed on a plain instance are listed with a reason in
`tool/spec/coverage_exclusions.txt`.
