@Timeout(Duration(minutes: 10))
library;

import 'package:forgejo_toolkit/forgejo_toolkit.dart';
import 'package:test/test.dart';

import 'helpers/api_helpers.dart';
import 'helpers/test_instance.dart';

void main() {
  late ForgejoInstance instance;
  late ForgejoClient client;
  late ForgejoClient other;
  const me = 'forgejo-admin';

  setUpAll(() async {
    instance = await TestInstanceHelper.createInstance();
    client = TestInstanceHelper.createClient(instance);
    await client.users.createUser(
      const CreateUserOption(
        username: 'friend',
        email: 'friend@example.com',
        password: 'password123',
        mustChangePassword: false,
      ),
    );
    other = instance.getClient(
      username: 'friend',
      password: 'password123',
      httpClient: TestInstanceHelper.recordingClient(),
    );
  });

  tearDownAll(() async {
    try {
      client.dispose();
      other.dispose();
      await instance.dispose();
    } catch (_) {}
  });

  group('Profile', () {
    test('current and public users', () async {
      expect((await client.users.getCurrent()).login, me);
      expect((await client.users.get('friend')).login, 'friend');
      expect((await client.users.search(q: 'friend'))['data'], isNotEmpty);
      expect(await client.users.getHeatmapData(me), isList);
    });

    test('emails', () async {
      await client.emails.addEmail(
        const CreateEmailOption(emails: ['second@example.com']),
      );
      expect(await client.emails.listEmails(), hasLength(2));
      await client.emails.deleteEmail(
        const DeleteEmailOption(emails: ['second@example.com']),
      );
    });

    test('avatar', () async {
      await attempt(
        () => client.avatar.currentUpdateAvatar(
          const UpdateUserAvatarOption(image: tinyPngBase64),
        ),
      );
      await attempt(() => client.avatar.currentDeleteAvatar());
    });
  });

  group('Keys', () {
    test('SSH keys', () async {
      final k = await client.keys.currentPostKey(
        CreateKeyOption(title: 'laptop', key: (await testSshKeys())[2]),
      );
      expect(await client.keys.currentListKeys(), hasLength(1));
      expect((await client.keys.currentGetKey(k.id!)).title, 'laptop');
      expect(await client.keys.userListKeys(me), hasLength(1));
      await client.keys.currentDeleteKey(k.id!);
    });

    test('GPG keys', () async {
      final gpgKey = await testGpgKey();
      if (gpgKey == null) {
        markTestSkipped('gpg is not installed');
        return;
      }
      final k = await attempt(
        () => client.gpgKeys.currentPostGPGKey(
          CreateGPGKeyOption(armoredPublicKey: gpgKey.publicKey),
        ),
      );
      expect(k, isNotNull, reason: 'the throw-away GPG key must be accepted');
      expect(await client.gpgKeys.currentListGPGKeys(), isNotEmpty);
      expect(await client.gpgKeys.listGPGKeys(me), isNotEmpty);
      await client.gpgKeys.currentGetGPGKey(k!.id!);
      final token = await client.users.getVerificationToken();
      expect(token, isNotEmpty);
      final verified = await client.users.verifyGPGKey(
        VerifyGPGKeyOption(
          armoredSignature: await gpgKey.sign(token),
          keyId: k.keyId!,
        ),
      );
      expect(verified.verified, isTrue);
      await client.gpgKeys.currentDeleteGPGKey(k.id!);
    });
  });

  group('Access tokens and applications', () {
    test('tokens', () async {
      final t = await client.tokens.createToken(
        me,
        const CreateAccessTokenOption(name: 'ci', scopes: ['all']),
      );
      expect(t.sha1, isNotEmpty);
      expect(await client.tokens.getTokens(me), isNotEmpty);
      // The new token authenticates API calls.
      final withToken = instance.getClient(
        token: t.sha1,
        httpClient: TestInstanceHelper.recordingClient(),
      );
      expect((await withToken.users.getCurrent()).login, me);
      withToken.dispose();
      await client.tokens.deleteAccessToken(me, t.name!);
    });

    test('OAuth2 applications', () async {
      final app = await client.applications.createOAuth2Application(
        const CreateOAuth2ApplicationOptions(
          name: 'app',
          redirectUris: ['http://localhost/callback'],
          confidentialClient: true,
        ),
      );
      expect(app.clientSecret, isNotEmpty);
      expect(await client.applications.getOAuth2Applications(), hasLength(1));
      expect(
        (await client.applications.getOAuth2Application(app.id!)).name,
        'app',
      );
      final updated = await client.applications.updateOAuth2Application(
        app.id!,
        const CreateOAuth2ApplicationOptions(
          name: 'renamed',
          redirectUris: ['http://localhost/callback'],
        ),
      );
      expect(updated.name, 'renamed');
      await client.applications.deleteOAuth2Application(app.id!);
    });
  });

  group('Social', () {
    test('following', () async {
      await client.following.currentPutFollow('friend');
      await client.following.currentCheckFollowing('friend');
      expect(await client.following.currentListFollowing(), hasLength(1));
      expect(await client.following.listFollowing(me), hasLength(1));
      await client.following.checkFollowing(me, 'friend');
      expect(await client.users.listFollowers('friend'), hasLength(1));
      expect(await other.users.currentListFollowers(), hasLength(1));
      await client.following.currentDeleteFollow('friend');
    });

    test('blocking', () async {
      await client.users.blockUser('friend');
      expect(await client.users.listBlockedUsers(), isNotEmpty);
      await client.users.unblockUser('friend');
    });

    test('user webhooks', () async {
      final h = await client.hooks.currentCreateHook(
        const CreateHookOption(
          type: 'forgejo',
          config: {'url': 'http://127.0.0.1:1/h', 'content_type': 'json'},
          events: ['push'],
          active: true,
        ),
      );
      expect(await client.hooks.currentListHooks(), hasLength(1));
      expect((await client.hooks.currentGetHook(h.id!)).id, h.id);
      await client.hooks.currentEditHook(
        h.id!,
        const EditHookOption(active: false),
      );
      await client.hooks.currentDeleteHook(h.id!);
    });

    test('activity feeds', () async {
      expect(await client.activities.userListActivityFeeds(me), isList);
    });
  });

  group('Organizations', () {
    const org = 'club';

    test('organization lifecycle', () async {
      final created = await client.orgs.create(
        const CreateOrgOption(username: org, fullName: 'The Club'),
      );
      expect(created.name, org);
      expect((await client.orgs.get(org)).fullName, 'The Club');
      expect(await client.orgs.getAll(), isNotEmpty);
      expect(await client.orgs.listCurrentUserOrgs(), isNotEmpty);
      expect(await client.orgs.listUserOrgs(me), isNotEmpty);
      await client.orgs.getUserPermissions(me, org);
      final edited = await client.orgs.edit(
        org,
        const EditOrgOption(description: 'Edited'),
      );
      expect(edited.description, 'Edited');
      await attempt(
        () => client.avatar.orgUpdateAvatar(
          org,
          const UpdateUserAvatarOption(image: tinyPngBase64),
        ),
      );
      await attempt(() => client.avatar.orgDeleteAvatar(org));
      final orgRepo = await client.repos.createOrgRepo(
        org,
        const CreateRepoOption(name: 'club-repo'),
      );
      expect(orgRepo.owner?.login, org);
      expect(await client.repos.orgListRepos(org), hasLength(1));
      await client.repos.delete(org, 'club-repo');
      await client.orgs.renameOrg(org, const RenameOrgOption(newName: 'club2'));
      await client.orgs.renameOrg('club2', const RenameOrgOption(newName: org));
    });

    test('blocking users', () async {
      await client.orgs.blockUser(org, 'friend');
      expect(await client.orgs.listBlockedUsers(org), isNotEmpty);
      await client.orgs.unblockUser(org, 'friend');
    });

    test('members', () async {
      final team = (await client.teams.orgListTeams(org)).first;
      await client.teams.addTeamMember(team.id!, 'friend');
      expect(await client.members.listMembers(org), hasLength(2));
      await client.members.isMember(org, 'friend');
      await other.publicMembers.publicizeMember(org, 'friend');
      expect(await client.publicMembers.listPublicMembers(org), isNotEmpty);
      await client.publicMembers.isPublicMember(org, 'friend');
      await other.publicMembers.concealMember(org, 'friend');
      await client.members.deleteMember(org, 'friend');
    });

    test('teams', () async {
      final team = await client.teams.createTeam(
        org,
        const CreateTeamOption(
          name: 'devs',
          description: 'Developers',
          permission: 'write',
          includesAllRepositories: false,
          units: ['repo.code', 'repo.issues', 'repo.pulls'],
        ),
      );
      final id = team.id!;
      expect(await client.teams.orgListTeams(org), hasLength(2));
      expect(await client.teams.teamSearch(org, q: 'dev'), isNotNull);
      expect((await client.teams.getTeam(id)).name, 'devs');
      await client.teams.editTeam(
        id,
        const EditTeamOption(name: 'devs', description: 'Edited'),
      );
      expect(await client.teams.currentListTeams(), isNotEmpty);

      await client.teams.addTeamMember(id, 'friend');
      expect(await client.teams.listTeamMembers(id), hasLength(1));
      expect((await client.teams.listTeamMember(id, 'friend')).login, 'friend');
      await client.teams.removeTeamMember(id, 'friend');

      await client.repos.createOrgRepo(org, const CreateRepoOption(name: 'r'));
      await client.teams.addTeamRepository(id, org, 'r');
      expect(await client.teams.listTeamRepos(id), hasLength(1));
      await client.teams.listTeamRepo(id, org, 'r');
      await client.teams.removeTeamRepository(id, org, 'r');

      await client.teams.addTeam(org, 'r', 'devs');
      await client.teams.checkTeam(org, 'r', 'devs');
      expect(await client.teams.repoListTeams(org, 'r'), isNotEmpty);
      await client.teams.repoDeleteTeam(org, 'r', 'devs');
      expect(await client.teams.listTeamActivityFeeds(id), isList);
      await client.teams.orgDeleteTeam(id);
    });

    test('organization webhooks', () async {
      final h = await client.hooks.orgCreateHook(
        org,
        const CreateHookOption(
          type: 'forgejo',
          config: {'url': 'http://127.0.0.1:1/h', 'content_type': 'json'},
          events: ['push'],
          active: true,
        ),
      );
      expect(await client.hooks.orgListHooks(org), hasLength(1));
      await client.hooks.orgGetHook(org, h.id!);
      await client.hooks.orgEditHook(
        org,
        h.id!,
        const EditHookOption(active: false),
      );
      await client.hooks.orgDeleteHook(org, h.id!);
      expect(await client.activities.orgListActivityFeeds(org), isList);
    });

    test('deletion', () async {
      await client.repos.delete(org, 'r');
      await client.orgs.delete(org);
      await expectApiError(client.orgs.get(org));
    });
  });
}
