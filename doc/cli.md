# Command line

```bash
dart pub global activate .   # or: dart run bin/forgejo_toolkit.dart
forgejo_toolkit <group> <command> [options]
forgejo_toolkit help <group> # every command documents its own options
```

| Group      | Commands |
|------------|----------|
| `instance` | `create`, `start` |
| `user`     | `create`, `get`, `list`, `update`, `delete` (admin only) |
| `repo`     | `create`, `get`, `list`, `delete` |
| `label`    | `create`, `get`, `list`, `update`, `delete` |
| `issue`    | `create`, `get`, `list`, `close`, `comment`, `add-label`, `remove-label`, `clear-labels` |
| `pr`       | `create`, `list`, `merge`, `close`, `add-label`, `remove-label`, `clear-labels` |
| `backup`   | `create`, `restore`, `export`, `import` |

Global: `-h`, `-v/--verbose` (stack traces), `--version`.

## Connecting

All groups except `instance` and `backup` talk to a running instance. Flags win
over environment variables; a token wins over username and password; missing
credentials are a usage error.

| Flag              | Environment variable    |
|-------------------|-------------------------|
| `--url` (required) | `FORGEJO_URL`          |
| `--auth-token`    | `FORGEJO_AUTH_TOKEN`    |
| `--auth-username` / `--auth-password` | `FORGEJO_AUTH_USERNAME` / `FORGEJO_AUTH_PASSWORD` |

Prefer the variables: options are visible in the process list.

## Output and exit codes

Default is text; `--json` prints the API response (errors become JSON on
stderr); `-q/--quiet` prints only IDs or names. Results go to stdout, errors to
stderr. Exit codes: `0` success, `1` failure, `64` usage error.

```bash
export FORGEJO_URL=http://localhost:3000 FORGEJO_AUTH_TOKEN=...
forgejo_toolkit repo create --name my-project --auto-init
forgejo_toolkit label create --repo me/my-project --name bug --color ff0000
forgejo_toolkit issue create --repo me/my-project --title "It breaks" --labels bug --labels 3
forgejo_toolkit issue list --repo me/my-project --json
```

Label options (`--labels`, `--label`) take IDs, names or a mix; an unknown name
is a usage error listing the available labels.

## Instances

```bash
forgejo_toolkit instance create --admin-username siteadmin --show-password
forgejo_toolkit instance start --data-dir /path/to/data
```

Both run until Ctrl-C, then stop the instance (`create` also deletes a
temporary data dir). `create` takes `--version`, `--port`, `--data-dir`,
`--admin-username`, `--admin-email`, `--admin-password` /
`FORGEJO_ADMIN_PASSWORD` (default: random, printed only with
`--show-password`) and `--database-url postgres://user:pw@host[:port]/name` /
`FORGEJO_DATABASE_URL` (default: SQLite).

## Backups

```bash
forgejo_toolkit backup create  --data-dir DIR --output OUTDIR
forgejo_toolkit backup restore --backup-file FILE --target-dir DIR [--overwrite]
forgejo_toolkit backup export  --data-dir DIR --repo owner/repo --output OUTDIR
forgejo_toolkit backup import  --data-dir DIR --repo owner/repo --import-file FILE [--overwrite]
```

Stop the instance first. A PostgreSQL database is not included (`create` warns;
use `pg_dump`). `restore` and `import` refuse non-empty targets without
`--overwrite`.
