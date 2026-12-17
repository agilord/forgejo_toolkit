@Timeout(Duration(minutes: 10))
library;

import 'dart:convert';
import 'dart:io';

import 'package:forgejo_toolkit/forgejo_toolkit.dart';
import 'package:http/http.dart' as http;
import 'package:test/test.dart';

import 'helpers/api_helpers.dart';
import 'helpers/test_instance.dart';

void main() {
  late ForgejoInstance instance;
  late ForgejoClient client;
  const owner = 'forgejo-admin';
  const repo = 'admin-repo';

  setUpAll(() async {
    instance = await TestInstanceHelper.createInstance(
      extraConfig: {
        'quota': {'ENABLED': 'true'},
        'federation': {'ENABLED': 'true'},
      },
    );
    client = TestInstanceHelper.createClient(instance);
    await client.repos.createCurrentUserRepo(
      const CreateRepoOption(name: repo, autoInit: true),
    );
    await client.orgs.create(const CreateOrgOption(username: 'admin-org'));
  });

  tearDownAll(() async {
    try {
      client.dispose();
      await instance.dispose();
    } catch (_) {}
  });

  group('Server information', () {
    test('version, nodeinfo and signing keys', () async {
      expect((await client.misc.getVersion()).version, isNotEmpty);
      await attempt(() => client.misc.getNodeInfo());
      await attempt(() => client.misc.getSigningKey());
      await attempt(() => client.misc.getSSHSigningKey());
    });

    test('templates', () async {
      final gitignores = await client.misc.listGitignoresTemplates();
      expect(gitignores, isNotEmpty);
      expect(
        await client.misc.getGitignoreTemplateInfo(gitignores.first),
        isNotNull,
      );
      final licenses = await client.misc.listLicenseTemplates();
      expect(licenses, isNotEmpty);
      expect(
        await client.misc.getLicenseTemplateInfo(licenses.first.key!),
        isNotNull,
      );
      final labels = await client.misc.listLabelTemplates();
      expect(labels, isNotEmpty);
      expect(await client.misc.getLabelTemplateInfo(labels.first), isNotEmpty);
    });

    test('markdown rendering', () async {
      final html = await client.misc.renderMarkdown(
        const MarkdownOption(text: '**bold**', mode: 'markdown'),
      );
      expect(html, contains('<strong>bold</strong>'));
      expect(await client.misc.renderMarkdownRaw('# Title'), contains('Title'));
      await client.misc.renderMarkup(
        const MarkupOption(text: '*it*', mode: 'markdown', filePath: 'a.md'),
      );
    });

    test('settings', () async {
      expect(await client.settings.getGeneralAPISettings(), isNotNull);
      expect(await client.settings.getGeneralAttachmentSettings(), isNotNull);
      expect(await client.settings.getGeneralRepositorySettings(), isNotNull);
      expect(await client.settings.getGeneralUISettings(), isNotNull);
      expect(await client.settings.getUserSettings(), isNotNull);
      final updated = await client.settings.updateUserSettings(
        const UserSettingsOptions(fullName: 'Administrator'),
      );
      expect(updated.fullName, 'Administrator');
    });
  });

  group('Administration', () {
    test('cron', () async {
      final tasks = await client.admin.cronList();
      expect(tasks, isNotEmpty);
      await attempt(() => client.admin.cronRun(tasks.first.name!));
    });

    test('user management', () async {
      final u = await client.users.createUser(
        const CreateUserOption(
          username: 'managed',
          email: 'managed@example.com',
          password: 'password123',
          mustChangePassword: false,
        ),
      );
      expect(u.login, 'managed');
      expect(await client.users.searchUsers(), isNotEmpty);
      final edited = await client.users.editUser(
        'managed',
        const EditUserOption(
          sourceId: 0,
          loginName: 'managed',
          fullName: 'Managed User',
        ),
      );
      expect(edited.fullName, 'Managed User');

      await client.users.renameUser(
        'managed',
        const RenameUserOption(newUsername: 'managed2'),
      );
      expect(await client.users.listUserEmails('managed2'), isNotEmpty);
      await attempt(
        () => client.users.deleteUserEmails(
          'managed2',
          const DeleteEmailOption(emails: ['nobody@example.com']),
        ),
      );

      final key = await client.users.createPublicKey(
        'managed2',
        CreateKeyOption(title: 'k', key: (await testSshKeys())[1]),
      );
      await client.users.deleteUserPublicKey('managed2', key.id!);

      await client.users.createOrg(
        'managed2',
        const CreateOrgOption(username: 'managed-org'),
      );
      await client.users.createRepo(
        'managed2',
        const CreateRepoOption(name: 'managed-repo'),
      );

      final t = await client.users.createUserAccessToken(
        'managed2',
        const CreateAccessTokenOption(name: 'tok', scopes: ['read:user']),
      );
      expect(t.sha1 ?? t.name, isNotNull);
      expect(await client.users.listUserAccessTokens('managed2'), isNotEmpty);
      await client.users.deleteUserAccessToken('managed2', t.name!);

      expect(await client.orgs.getAllOrgs(), isNotEmpty);
      expect(await client.emails.getAllEmails(), isNotEmpty);
      expect(await client.emails.searchEmails(q: 'managed'), isNotEmpty);

      await client.users.deleteUser('managed2', purge: true);
    });

    test('deprecated repository creation route', () async {
      final r = await client.misc.createOrgRepoDeprecated(
        'admin-org',
        const CreateRepoOption(name: 'deprecated-route'),
      );
      expect(r.name, 'deprecated-route');
    });

    test('unadopted repositories', () async {
      // Bare repositories on disk that Forgejo does not know are "unadopted".
      for (final name in ['orphan-adopt', 'orphan-delete']) {
        final dir = '${instance.dataDir}/repositories/$owner/$name.git';
        final init = await Process.run(
          'git',
          ['init', '--bare', dir],
          environment: {
            'HOME': '${instance.dataDir}/home',
            'GIT_CONFIG_NOSYSTEM': '1',
          },
        );
        expect(init.exitCode, 0, reason: '${init.stderr}');
      }
      final unadopted = await client.unadopted.unadoptedList();
      expect(
        unadopted,
        containsAll(['$owner/orphan-adopt', '$owner/orphan-delete']),
      );
      await client.unadopted.adoptRepository(owner, 'orphan-adopt');
      expect(
        (await client.repos.get(owner, 'orphan-adopt')).name,
        'orphan-adopt',
      );
      await client.unadopted.deleteUnadoptedRepository(owner, 'orphan-delete');
    });

    test('system webhooks', () async {
      final hook = await client.hooks.adminCreateHook(
        const CreateHookOption(
          type: 'forgejo',
          config: {'url': 'http://127.0.0.1:1/h', 'content_type': 'json'},
          events: ['push'],
          active: true,
        ),
      );
      expect(await client.hooks.adminListHooks(), isList);
      expect((await client.hooks.adminGetHook(hook.id!)).id, hook.id);
      await client.hooks.adminEditHook(
        hook.id!,
        const EditHookOption(active: false),
      );
      await client.hooks.adminDeleteHook(hook.id!);
    });

    test('quota rules and groups', () async {
      await client.quota.createQuotaRule(
        const CreateQuotaRuleOptions(
          name: 'small',
          limit: 1048576,
          subjects: ['size:all'],
        ),
      );
      expect(await client.quota.listQuotaRules(), hasLength(1));
      expect((await client.quota.getQuotaRule('small')).limit, 1048576);
      await client.quota.editQuotaRule(
        'small',
        const EditQuotaRuleOptions(limit: 2097152),
      );

      await client.quota.createQuotaGroup(
        const CreateQuotaGroupOptions(name: 'group'),
      );
      expect(await client.quota.listQuotaGroups(), isNotEmpty);
      await client.quota.getQuotaGroup('group');
      await client.quota.addRuleToQuotaGroup('group', 'small');
      await client.quota.addUserToQuotaGroup('group', owner);
      expect(await client.quota.listUsersInQuotaGroup('group'), hasLength(1));
      await client.users.getUserQuota(owner);
      await client.users.setUserQuotaGroups(
        owner,
        const SetUserQuotaGroupsOptions(groups: ['group']),
      );
      await client.quota.removeUserFromQuotaGroup('group', owner);
      await client.quota.removeRuleFromQuotaGroup('group', 'small');
      await client.quota.deleteQuotaGroup('group');
      await client.quota.deleteQuotaRule('small');
    });

    test('quota usage', () async {
      await client.quota.currentGetQuota();
      await client.quota.currentListQuotaArtifacts();
      await client.quota.currentListQuotaAttachments();
      await client.quota.currentListQuotaPackages();
      await client.quota.currentCheckQuota(subject: 'size:all');
      await client.quota.orgGetQuota('admin-org');
      await client.quota.orgListQuotaArtifacts('admin-org');
      await client.quota.orgListQuotaAttachments('admin-org');
      await client.quota.orgListQuotaPackages('admin-org');
      await client.quota.orgCheckQuota('admin-org', subject: 'size:all');
    });
  });

  group('Actions', () {
    test('repository secrets', () async {
      await client.secrets.updateRepoSecret(
        owner,
        repo,
        'TOKEN',
        const CreateOrUpdateSecretOption(data: 'value'),
      );
      expect(
        await client.secrets.repoListActionsSecrets(owner, repo),
        hasLength(1),
      );
      await client.secrets.deleteRepoSecret(owner, repo, 'TOKEN');
    });

    test('organization secrets', () async {
      await client.secrets.updateOrgSecret(
        'admin-org',
        'TOKEN',
        const CreateOrUpdateSecretOption(data: 'value'),
      );
      expect(
        await client.secrets.orgListActionsSecrets('admin-org'),
        hasLength(1),
      );
      await client.secrets.deleteOrgSecret('admin-org', 'TOKEN');
    });

    test('user secrets', () async {
      await client.secrets.updateUserSecret(
        'TOKEN',
        const CreateOrUpdateSecretOption(data: 'value'),
      );
      expect(await client.secrets.currentListActionsSecrets(), hasLength(1));
      await client.secrets.deleteUserSecret('TOKEN');
    });

    test('repository variables', () async {
      await client.variables.createRepoVariable(
        owner,
        repo,
        'MODE',
        const CreateVariableOption(value: 'a'),
      );
      expect(
        await client.variables.getRepoVariablesList(owner, repo),
        hasLength(1),
      );
      expect(
        (await client.variables.getRepoVariable(owner, repo, 'MODE')).data,
        'a',
      );
      await client.variables.updateRepoVariable(
        owner,
        repo,
        'MODE',
        const UpdateVariableOption(value: 'b'),
      );
      await client.variables.deleteRepoVariable(owner, repo, 'MODE');
    });

    test('organization variables', () async {
      await client.variables.createOrgVariable(
        'admin-org',
        'MODE',
        const CreateVariableOption(value: 'a'),
      );
      expect(
        await client.variables.getOrgVariablesList('admin-org'),
        hasLength(1),
      );
      await client.variables.getOrgVariable('admin-org', 'MODE');
      await client.variables.updateOrgVariable(
        'admin-org',
        'MODE',
        const UpdateVariableOption(value: 'b'),
      );
      await client.variables.deleteOrgVariable('admin-org', 'MODE');
    });

    test('user variables', () async {
      await client.variables.createUserVariable(
        'MODE',
        const CreateVariableOption(value: 'a'),
      );
      expect(await client.variables.getUserVariablesList(), hasLength(1));
      await client.variables.getUserVariable('MODE');
      await client.variables.updateUserVariable(
        'MODE',
        const UpdateVariableOption(value: 'b'),
      );
      await client.variables.deleteUserVariable('MODE');
    });

    test('runs, jobs, artifacts and tasks', () async {
      await client.repos.edit(
        owner,
        repo,
        const EditRepoOption(hasActions: true),
      );
      final runs = await client.runs.listActionRuns(owner, repo);
      expect(runs.workflowRuns, isNotNull);
      expect(await client.actions.listActionTasks(owner, repo), isNotNull);
      await attempt(() => client.actions.getActionsRun());
      await attempt(
        () => client.actions.dispatchWorkflow(
          owner,
          repo,
          'ci.yml',
          const DispatchWorkflowOption(ref: 'main'),
        ),
      );
      await attempt(() => client.runs.actionRun(owner, repo, 1));
      await attempt(() => client.runs.listActionRunJobs(owner, repo, 1));
      await attempt(() => client.runs.listActionRunArtifacts(owner, repo, 1));
      await attempt(() => client.runs.getActionRunLogs(owner, repo, 1));
      await attempt(() => client.runs.cancelActionRun(owner, repo, 1));
      await attempt(() => client.runs.rerunActionRun(owner, repo, 1));
      await attempt(() => client.runs.deleteActionRun(owner, repo, 1));
      await attempt(() => client.jobs.getActionJob(owner, repo, 1));
      await attempt(() => client.jobs.getActionJobLogs(owner, repo, 1));
      await attempt(() => client.jobs.rerunActionJob(owner, repo, 1));
      expect(
        await client.artifacts.listActionArtifacts(owner, repo),
        isNotNull,
      );
      await attempt(() => client.artifacts.getActionArtifact(owner, repo, 1));
      await attempt(
        () => client.artifacts.downloadActionArtifact(owner, repo, 1),
      );
      await attempt(
        () => client.artifacts.deleteActionArtifact(owner, repo, 1),
      );
    });

    test('runner registration tokens', () async {
      expect((await client.runners.getRegistrationToken()).token, isNotEmpty);
      expect(
        (await client.runners.adminGetRunnerRegistrationToken()).token,
        isNotEmpty,
      );
      expect(
        (await client.runners.orgGetRunnerRegistrationToken('admin-org')).token,
        isNotEmpty,
      );
      expect(
        (await client.runners.repoGetRunnerRegistrationToken(
          owner,
          repo,
        )).token,
        isNotEmpty,
      );
      expect(
        (await client.runners.currentGetRunnerRegistrationToken()).token,
        isNotEmpty,
      );
      expect(await client.runners.adminSearchRunJobs(), isNotNull);
    });

    test('runners', () async {
      const reg = RegisterRunnerOptions(name: 'r1');
      expect(await client.runners.getAdminRunners(), isNotNull);
      final a = await client.runners.registerAdminRunner(reg);
      await client.runners.getAdminRunner('${a.id}');
      await client.runners.deleteAdminRunner('${a.id}');
      expect(await client.runners.getActionRunJobs(), isNotNull);

      expect(await client.runners.getOrgRunners('admin-org'), isNotNull);
      final o = await client.runners.registerOrgRunner('admin-org', reg);
      await client.runners.getOrgRunner('admin-org', '${o.id}');
      await client.runners.deleteOrgRunner('admin-org', '${o.id}');
      expect(await client.runners.orgSearchRunJobs('admin-org'), isNotNull);

      expect(await client.runners.getRepoRunners(owner, repo), isNotNull);
      final r = await client.runners.registerRepoRunner(owner, repo, reg);
      await client.runners.getRepoRunner(owner, repo, '${r.id}');
      await client.runners.deleteRepoRunner(owner, repo, '${r.id}');
      expect(await client.runners.repoSearchRunJobs(owner, repo), isNotNull);

      expect(await client.runners.getUserRunners(), isNotNull);
      final u = await client.runners.registerUserRunner(reg);
      await client.runners.getUserRunner('${u.id}');
      await client.runners.deleteUserRunner('${u.id}');
      expect(await client.runners.currentSearchRunJobs(), isNotNull);
    });
  });

  group('Packages', () {
    test('package lifecycle', () async {
      // Packages are uploaded through the registry endpoints, which are not
      // part of the REST API; the REST API manages what was uploaded.
      final auth = base64Encode(utf8.encode('$owner:admin123'));
      final put = await http.put(
        Uri.parse(
          '${instance.baseUrl}/api/packages/$owner/generic/pkg/1.0.0/file.txt',
        ),
        headers: {'Authorization': 'Basic $auth'},
        body: 'package data',
      );
      expect(put.statusCode, anyOf(200, 201), reason: put.body);

      expect(await client.packages.listPackages(owner), isNotEmpty);
      expect(
        (await client.packages.getPackage(
          owner,
          'generic',
          'pkg',
          '1.0.0',
        )).version,
        '1.0.0',
      );
      expect(
        await client.packages.listPackageFiles(
          owner,
          'generic',
          'pkg',
          '1.0.0',
        ),
        hasLength(1),
      );
      await client.packages.linkPackage(owner, 'generic', 'pkg', repo);
      await client.packages.unlinkPackage(owner, 'generic', 'pkg');
      await client.packages.deletePackage(owner, 'generic', 'pkg', '1.0.0');
    });
  });

  group('Notifications', () {
    test('notification endpoints', () async {
      // Another user commenting on an admin's issue notifies the admin.
      await client.users.createUser(
        const CreateUserOption(
          username: 'chatty',
          email: 'chatty@example.com',
          password: 'password123',
          mustChangePassword: false,
        ),
      );
      final chatty = instance.getClient(
        username: 'chatty',
        password: 'password123',
        httpClient: TestInstanceHelper.recordingClient(),
      );
      final issue = await client.issues.createIssue(
        owner,
        repo,
        const CreateIssueOption(title: 'Notify me'),
      );
      await chatty.comments.createComment(
        owner,
        repo,
        issue.number!,
        const CreateIssueCommentOption(body: 'ping'),
      );
      chatty.dispose();

      final list = await eventually(() => client.notifications.getList());
      expect(list, isNotEmpty);
      expect((await client.notifications.newAvailable()).new_, greaterThan(0));
      final id = list.first.id!;
      expect((await client.notifications.getThread(id)).id, id);
      await client.notifications.readThread(id);
      expect(await client.notifications.getRepoList(owner, repo), isList);
      await client.notifications.readRepoList(owner, repo);
      await client.notifications.readList();
    });
  });

  group('ActivityPub', () {
    test('actor documents', () async {
      final me = await client.users.getCurrent();
      final r = await client.repos.get(owner, repo);
      expect(await client.activitypub.instanceActor(), isNotEmpty);
      // Everything but the instance actor requires HTTP signatures.
      await attempt(() => client.activitypub.person(me.id!));
      await attempt(() => client.activitypub.personFeed(me.id!));
      await attempt(() => client.activitypub.repository(r.id!));
    });

    test('inboxes, outboxes and follows need signed requests', () async {
      final me = await client.users.getCurrent();
      final r = await client.repos.get(owner, repo);
      await attempt(() => client.activitypub.instanceActorInbox());
      await attempt(() => client.activitypub.instanceActorOutbox());
      await attempt(() => client.activitypub.repositoryInbox(r.id!, {}));
      await attempt(() => client.activitypub.repositoryOutbox(r.id!));
      await attempt(() => client.activitypub.personInbox(me.id!));
      await attempt(() => client.activitypub.personActivityNote(me.id!, 1));
      await attempt(() => client.activitypub.personActivity(me.id!, 1));
      await attempt(
        () => client.activitypub.currentActivityPubFollow(
          const APRemoteFollowOption(target: 'someone@example.invalid'),
        ),
      );
    });
  });
}
