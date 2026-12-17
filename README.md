# Forgejo Toolkit

Download and run local [Forgejo](https://forgejo.org) instances from Dart, and
talk to any Forgejo server through a typed client generated from its REST API.
Also: zip backups and a CLI ([doc/cli.md](doc/cli.md)).
Linux only (x86_64, arm64). Design and tests: [doc/design.md](doc/design.md).

```dart
import 'package:forgejo_toolkit/forgejo_toolkit.dart';

Future<void> main() async {
  final instance = await InstanceManager().createInstance(
    ForgejoInstanceConfig(
      adminUsername: 'siteadmin', // 'admin' is reserved; password is random
      // version, port, dataDir, adminPassword, extraConfig (app.ini) ...
      // database: ForgejoDatabase.postgres(name:, user:, password:),
    ),
  );
  final client = instance.getClient();
  final repo = await client.repos.createCurrentUserRepo(
    const CreateRepoOption(name: 'my-project', autoInit: true),
  );
  print(repo.fullName);

  // Any server: ForgejoClient(baseUrl: ..., auth: ForgejoAuth.token('...'))
  // Every list: paginate((page, limit) => client.repos.currentListRepos(...))
  client.dispose();
  await instance.dispose(); // stops Forgejo, deletes a temporary data dir
}
```

- `InstanceManager().startInstance(ForgejoStartConfig(dataDir: ...))` restarts
  an instance; pass a token to `getClient`.
- Operations are grouped by resource (`client.issues`, `client.pulls`, ...):
  path parameters are positional, the body last, queries named. Failures are
  `ForgejoException`s.
- `BackupManager` zips a stopped instance's data dir and exports/imports
  repositories. A PostgreSQL database is **not** included (use `pg_dump`);
  Forgejo cannot migrate between database engines.
