@Timeout(Duration(minutes: 10))
library;

import 'dart:convert';

import 'package:forgejo_toolkit/forgejo_toolkit.dart';
import 'package:test/test.dart';

import 'helpers/api_helpers.dart';
import 'helpers/test_instance.dart';

String b64(String s) => base64Encode(utf8.encode(s));

void main() {
  late ForgejoInstance instance;
  late ForgejoClient client;
  late ForgejoClient helper;
  const owner = 'forgejo-admin';
  const repo = 'repo-api';
  late String defaultBranch;
  late String headSha;

  setUpAll(() async {
    instance = await TestInstanceHelper.createInstance(
      extraConfig: {
        'security': {'DISABLE_GIT_HOOKS': 'false'},
        'migrations': {
          'ALLOW_LOCALNETWORKS': 'true',
          'ALLOW_UNENCRYPTED': 'true',
        },
      },
    );
    client = TestInstanceHelper.createClient(instance);
    await client.users.createUser(
      const CreateUserOption(
        username: 'helper',
        email: 'helper@example.com',
        password: 'password123',
        mustChangePassword: false,
      ),
    );
    helper = instance.getClient(
      username: 'helper',
      password: 'password123',
      httpClient: TestInstanceHelper.recordingClient(),
    );
    await client.repos.createCurrentUserRepo(
      const CreateRepoOption(name: repo, autoInit: true, readme: 'Default'),
    );
    final branches = await client.branches.listBranches(owner, repo);
    defaultBranch = branches.first.name!;
    headSha = branches.first.commit!.id!;
  });

  tearDownAll(() async {
    try {
      client.dispose();
      helper.dispose();
      await instance.dispose();
    } catch (_) {}
  });

  group('Repositories', () {
    test('read', () async {
      final r = await client.repos.get(owner, repo);
      expect(r.name, repo);
      expect((await client.repos.getByID(r.id!)).fullName, '$owner/$repo');
      expect(await client.repos.userListRepos(owner), isNotEmpty);
      expect(await client.repos.currentListRepos(), isNotEmpty);
      expect((await client.repos.search(q: repo)).data, isNotEmpty);
      expect(await client.repos.searchIssues(), isList);
      expect(
        await client.repos.getLanguages(owner, repo),
        isA<Map<String, int>>(),
      );
      expect(await client.repos.getAssignees(owner, repo), isNotEmpty);
      expect(await client.repos.getReviewers(owner, repo), isList);
      expect(await client.repos.newPinAllowed(owner, repo), isNotNull);
      expect(await client.repos.getIssueConfig(owner, repo), isNotNull);
      await attempt(() => client.repos.validateIssueConfig(owner, repo));
      expect(await client.repos.getIssueTemplates(owner, repo), isList);
      expect(await client.repos.signingKey(owner, repo), isA<String>());
      expect(
        await client.activities.repoListActivityFeeds(owner, repo),
        isList,
      );
    });

    test('edit', () async {
      final r = await client.repos.edit(
        owner,
        repo,
        const EditRepoOption(description: 'Edited', hasWiki: true),
      );
      expect(r.description, 'Edited');
    });

    test('stars, watchers and subscribers', () async {
      await client.starred.currentPutStar(owner, repo);
      await client.starred.currentCheckStarring(owner, repo);
      expect(await client.starred.currentListStarred(), isNotEmpty);
      expect(await client.starred.listStarred(owner), isNotEmpty);
      expect(await client.repos.listStargazers(owner, repo), isNotEmpty);
      expect(await client.repos.listSubscribers(owner, repo), isList);
      await client.starred.currentDeleteStar(owner, repo);
    });

    test('topics', () async {
      await client.topics.addTopic(owner, repo, 'dart');
      await client.topics.updateTopics(
        owner,
        repo,
        const RepoTopicOptions(topics: ['dart', 'forgejo']),
      );
      expect(
        (await client.topics.listTopics(owner, repo)).topics,
        hasLength(2),
      );
      expect(await client.topics.topicSearch(q: 'dart'), isNotNull);
      await client.topics.deleteTopic(owner, repo, 'forgejo');
    });

    test('flags', () async {
      await attempt(() => client.flags.addFlag(owner, repo, 'one'));
      await attempt(
        () => client.flags.replaceAllFlags(
          owner,
          repo,
          const ReplaceFlagsOption(flags: ['one', 'two']),
        ),
      );
      await attempt(() => client.flags.listFlags(owner, repo));
      await attempt(() => client.flags.checkFlag(owner, repo, 'one'));
      await attempt(() => client.flags.deleteFlag(owner, repo, 'one'));
      await attempt(() => client.flags.deleteAllFlags(owner, repo));
    });

    test('avatar', () async {
      await attempt(
        () => client.avatar.repoUpdateAvatar(
          owner,
          repo,
          const UpdateRepoAvatarOption(image: tinyPngBase64),
        ),
      );
      await attempt(() => client.avatar.repoDeleteAvatar(owner, repo));
    });

    test('mirrors and conversion', () async {
      final mirror = await client.repos.migrate(
        MigrateRepoOptions(
          cloneAddr: '${instance.baseUrl}/$owner/$repo.git',
          repoName: 'mirror',
          repoOwner: owner,
          mirror: true,
          service: 'git',
        ),
      );
      expect(mirror.mirror, isTrue);
      await client.repos.mirrorSync(owner, 'mirror');
      await client.repos.convert(owner, 'mirror');
      expect((await client.repos.get(owner, 'mirror')).mirror, isFalse);
    });

    test('push mirrors', () async {
      await client.repos.createCurrentUserRepo(
        const CreateRepoOption(name: 'push-target'),
      );
      final pm = await client.pushMirrors.addPushMirror(
        owner,
        repo,
        CreatePushMirrorOption(
          remoteAddress: '${instance.baseUrl}/$owner/push-target.git',
          remoteUsername: owner,
          remotePassword: 'admin123',
          interval: '8h0m0s',
          syncOnCommit: false,
        ),
      );
      expect(
        await client.pushMirrors.listPushMirrors(owner, repo),
        hasLength(1),
      );
      await client.pushMirrors.getPushMirrorByRemoteName(
        owner,
        repo,
        pm.remoteName!,
      );
      await client.repos.pushMirrorSync(owner, repo);
      await client.pushMirrors.deletePushMirror(owner, repo, pm.remoteName!);
    });
  });

  group('Branches and protection', () {
    test('branch lifecycle', () async {
      final b = await client.branches.createBranch(
        owner,
        repo,
        CreateBranchRepoOption(
          newBranchName: 'topic',
          oldBranchName: defaultBranch,
        ),
      );
      expect(b.name, 'topic');
      expect(
        (await client.branches.getBranch(owner, repo, 'topic')).name,
        'topic',
      );
      await client.branches.updateBranch(
        owner,
        repo,
        'topic',
        const UpdateBranchRepoOption(name: 'topic-renamed'),
      );
      await client.branches.deleteBranch(owner, repo, 'topic-renamed');
    });

    test('branch protection', () async {
      final p = await client.branchProtections.createBranchProtection(
        owner,
        repo,
        CreateBranchProtectionOption(ruleName: defaultBranch),
      );
      expect(p.ruleName, defaultBranch);
      expect(
        await client.branchProtections.listBranchProtection(owner, repo),
        hasLength(1),
      );
      await client.branchProtections.getBranchProtection(
        owner,
        repo,
        defaultBranch,
      );
      await client.branchProtections.editBranchProtection(
        owner,
        repo,
        defaultBranch,
        const EditBranchProtectionOption(enablePush: true),
      );
      await client.branchProtections.deleteBranchProtection(
        owner,
        repo,
        defaultBranch,
      );
    });

    test('tag protection', () async {
      final p = await client.tagProtections.createTagProtection(
        owner,
        repo,
        const CreateTagProtectionOption(
          namePattern: 'v*',
          whitelistUsernames: [owner],
        ),
      );
      expect(
        await client.tagProtections.listTagProtection(owner, repo),
        hasLength(1),
      );
      await client.tagProtections.getTagProtection(owner, repo, p.id!);
      await client.tagProtections.editTagProtection(
        owner,
        repo,
        p.id!,
        const EditTagProtectionOption(namePattern: 'release-*'),
      );
      await client.tagProtections.deleteTagProtection(owner, repo, p.id!);
    });
  });

  group('Contents and git data', () {
    test('contents', () async {
      final created = await client.contents.createFile(
        owner,
        repo,
        'docs/a.txt',
        CreateFileOptions(content: b64('alpha'), message: 'add a'),
      );
      expect(created.content?.path, 'docs/a.txt');
      expect(await client.contents.getContentsList(owner, repo), isNotEmpty);
      final got = await client.contents.getContents(owner, repo, 'docs/a.txt');
      expect(utf8.decode(base64Decode(got.content!)), 'alpha');
      final updated = await client.contents.updateFile(
        owner,
        repo,
        'docs/a.txt',
        UpdateFileOptions(
          content: b64('alpha2'),
          message: 'update a',
          sha: got.sha!,
        ),
      );
      expect(updated.commit, isNotNull);
      await client.contents.changeFiles(
        owner,
        repo,
        ChangeFilesOptions(
          message: 'multi',
          files: [
            ChangeFileOperation(
              operation: 'create',
              path: 'docs/b.txt',
              content: b64('beta'),
            ),
            ChangeFileOperation(
              operation: 'create',
              path: 'docs/c.txt',
              content: b64('gamma'),
            ),
          ],
        ),
      );
      final raw = await client.repos.getRawFile(owner, repo, 'docs/b.txt');
      expect(utf8.decode(raw), 'beta');
      final media = await client.repos.getRawFileOrLFS(
        owner,
        repo,
        'docs/b.txt',
      );
      expect(utf8.decode(media), 'beta');
      await client.contents.createFile(
        owner,
        repo,
        '.editorconfig',
        CreateFileOptions(
          content: b64('root = true\n\n[*]\nindent_style = space\n'),
          message: 'editorconfig',
        ),
      );
      // The route takes a single path segment.
      final editorConfig = await client.repos.getEditorConfig(
        owner,
        repo,
        'README.md',
      );
      expect(editorConfig['indent_style'], 'space');
      final c = await client.contents.getContents(owner, repo, 'docs/c.txt');
      await client.contents.deleteFile(
        owner,
        repo,
        'docs/c.txt',
        DeleteFileOptions(message: 'rm c', sha: c.sha!),
      );
    });

    test('diffpatch', () async {
      await attempt(
        () => client.repos.applyDiffPatch(
          owner,
          repo,
          UpdateFileOptions(
            content: '''
diff --git a/docs/b.txt b/docs/b.txt
--- a/docs/b.txt
+++ b/docs/b.txt
@@ -1 +1 @@
-beta
+beta patched
''',
            message: 'patch',
            sha: headSha,
          ),
        ),
      );
    });

    test('commits and compare', () async {
      final commits = await client.commits.getAllCommits(owner, repo);
      expect(commits.length, greaterThanOrEqualTo(3));
      final latest = commits.first.sha!;
      final single = await client.git.getSingleCommit(owner, repo, latest);
      expect(single.sha, latest);
      expect(
        await client.git.downloadCommitDiffOrPatch(owner, repo, latest, 'diff'),
        isNotEmpty,
      );
      await client.git.downloadCommitDiffOrPatch(owner, repo, latest, 'patch');
      await attempt(
        () => client.commits.getCommitPullRequest(owner, repo, latest),
      );
      final cmp = await client.repos.compareDiff(
        owner,
        repo,
        '$headSha...$latest',
      );
      expect(cmp.totalCommits, greaterThanOrEqualTo(1));
    });

    test('git objects', () async {
      final tree = await client.git.getTree(
        owner,
        repo,
        defaultBranch,
        recursive: true,
      );
      expect(tree.tree, isNotEmpty);
      final blobSha = tree.tree!.firstWhere((e) => e.type == 'blob').sha!;
      expect((await client.git.getBlob(owner, repo, blobSha)).sha, blobSha);
      expect(await client.git.getBlobs(owner, repo, shas: blobSha), isNotEmpty);
      expect(await client.git.listAllGitRefs(owner, repo), isNotEmpty);
      expect(
        await client.git.listGitRefs(owner, repo, 'heads/$defaultBranch'),
        isNotEmpty,
      );
    });

    test('git notes', () async {
      await attempt(
        () => client.git.setNote(
          owner,
          repo,
          headSha,
          const NoteOptions(message: 'a note'),
        ),
      );
      await attempt(() => client.git.getNote(owner, repo, headSha));
      await attempt(() => client.git.removeNote(owner, repo, headSha));
    });

    test('tags and archive', () async {
      final tag = await client.tags.createTag(
        owner,
        repo,
        CreateTagOption(
          tagName: 'v0.1',
          message: 'first',
          target: defaultBranch,
        ),
      );
      expect(tag.name, 'v0.1');
      expect(await client.tags.listTags(owner, repo), isNotEmpty);
      expect((await client.tags.getTag(owner, repo, 'v0.1')).name, 'v0.1');
      await attempt(
        () => client.git.getAnnotatedTag(owner, repo, tag.id ?? headSha),
      );
      await client.repos.getArchive(owner, repo, '$defaultBranch.zip');
      await client.tags.deleteTag(owner, repo, 'v0.1');
    });

    test('commit statuses', () async {
      await client.repos.createStatus(
        owner,
        repo,
        headSha,
        const CreateStatusOption(state: 'success', context: 'ci'),
      );
      expect(
        await client.repos.listStatuses(owner, repo, headSha),
        hasLength(1),
      );
      expect(
        await client.commits.listStatusesByRef(owner, repo, headSha),
        hasLength(1),
      );
      expect(
        (await client.commits.getCombinedStatusByRef(
          owner,
          repo,
          headSha,
        )).state,
        'success',
      );
    });
  });

  group('Keys and hooks', () {
    test('deploy keys', () async {
      final k = await client.keys.createKey(
        owner,
        repo,
        CreateKeyOption(
          title: 'deploy',
          key: (await testSshKeys())[0],
          readOnly: true,
        ),
      );
      expect(await client.keys.repoListKeys(owner, repo), hasLength(1));
      expect((await client.keys.getKey(owner, repo, k.id!)).title, 'deploy');
      await client.keys.deleteKey(owner, repo, k.id!);
    });

    test('git hooks', () async {
      final hooks = await client.hooks.listGitHooks(owner, repo);
      expect(hooks, isNotEmpty);
      await client.hooks.getGitHook(owner, repo, 'pre-receive');
      final edited = await client.hooks.editGitHook(
        owner,
        repo,
        'pre-receive',
        const EditGitHookOption(content: '#!/bin/sh\nexit 0\n'),
      );
      expect(edited.isActive, isTrue);
      await client.hooks.deleteGitHook(owner, repo, 'pre-receive');
    });

    test('hook test delivery', () async {
      final h = await client.hooks.repoCreateHook(
        owner,
        repo,
        const CreateHookOption(
          type: 'forgejo',
          config: {'url': 'http://127.0.0.1:1/hook', 'content_type': 'json'},
          events: ['push'],
          active: true,
        ),
      );
      expect(await client.hooks.repoListHooks(owner, repo), hasLength(1));
      expect(
        (await client.hooks.repoGetHook(owner, repo, h.id!)).type,
        isNotNull,
      );
      final edited = await client.hooks.repoEditHook(
        owner,
        repo,
        h.id!,
        const EditHookOption(active: false),
      );
      expect(edited.active, isFalse);
      await attempt(() => client.hooks.testHook(owner, repo, h.id!));
      await client.hooks.repoDeleteHook(owner, repo, h.id!);
    });
  });

  group('Releases', () {
    test('release and attachments', () async {
      final rel = await client.releases.createRelease(
        owner,
        repo,
        const CreateReleaseOption(tagName: 'v1', name: 'One'),
      );
      expect(
        (await client.releases.getLatestRelease(owner, repo)).tagName,
        'v1',
      );
      expect(
        (await client.releases.getRelease(owner, repo, rel.id!)).id,
        rel.id,
      );
      final a = await client.releases.createReleaseAttachment(
        owner,
        repo,
        rel.id!,
        name: 'bin.txt',
        attachment: textUpload('bin.txt', 'binary'),
      );
      expect(
        await client.releases.listReleaseAttachments(owner, repo, rel.id!),
        hasLength(1),
      );
      await client.releases.getReleaseAttachment(owner, repo, rel.id!, a.id!);
      await client.releases.editReleaseAttachment(
        owner,
        repo,
        rel.id!,
        a.id!,
        const EditAttachmentOptions(name: 'renamed.txt'),
      );
      await client.releases.deleteReleaseAttachment(
        owner,
        repo,
        rel.id!,
        a.id!,
      );
      expect(await client.releases.listReleases(owner, repo), hasLength(1));
      expect(
        (await client.releases.getReleaseByTag(owner, repo, 'v1')).id,
        rel.id,
      );
      final edited = await client.releases.editRelease(
        owner,
        repo,
        rel.id!,
        const EditReleaseOption(name: 'Renamed'),
      );
      expect(edited.name, 'Renamed');
      await client.releases.deleteRelease(owner, repo, rel.id!);
      await client.releases.createRelease(
        owner,
        repo,
        const CreateReleaseOption(tagName: 'v2'),
      );
      await client.releases.deleteReleaseByTag(owner, repo, 'v2');
    });
  });

  group('Collaborators and wiki', () {
    test('permissions', () async {
      await client.collaborators.addCollaborator(
        owner,
        repo,
        'helper',
        const AddCollaboratorOption(permission: 'write'),
      );
      final perm = await client.collaborators.getRepoPermissions(
        owner,
        repo,
        'helper',
      );
      expect(perm.permission, 'write');
      expect(
        await client.collaborators.listCollaborators(owner, repo),
        isNotEmpty,
      );
      await client.collaborators.checkCollaborator(owner, repo, 'helper');
      await client.collaborators.deleteCollaborator(owner, repo, 'helper');
    });

    test('wiki', () async {
      await client.wiki.createWikiPage(
        owner,
        repo,
        CreateWikiPageOptions(
          title: 'Home',
          contentBase64: b64('# Home'),
          message: 'create',
        ),
      );
      expect(await client.wiki.getWikiPages(owner, repo), isNotEmpty);
      expect(
        (await client.wiki.getWikiPage(owner, repo, 'Home')).title,
        'Home',
      );
      await client.wiki.editWikiPage(
        owner,
        repo,
        'Home',
        CreateWikiPageOptions(
          title: 'Home',
          contentBase64: b64('# Home 2'),
          message: 'edit',
        ),
      );
      expect(
        await client.wiki.getWikiPageRevisions(owner, repo, 'Home'),
        isNotNull,
      );
      await client.wiki.deleteWikiPage(owner, repo, 'Home');
    });
  });

  group('Forks, templates and transfers', () {
    test('fork and sync', () async {
      final fork = await helper.repos.createFork(
        owner,
        repo,
        const CreateForkOption(name: 'repo-fork'),
      );
      expect(fork.fork, isTrue);
      expect(await client.repos.listForks(owner, repo), isNotEmpty);

      // New upstream commits make the fork out of date.
      await client.contents.createFile(
        owner,
        repo,
        'upstream.txt',
        CreateFileOptions(content: b64('new'), message: 'upstream change'),
      );
      await helper.syncFork.syncForkDefaultInfo('helper', 'repo-fork');
      await helper.syncFork.syncForkBranchInfo(
        'helper',
        'repo-fork',
        defaultBranch,
      );
      await helper.syncFork.syncForkDefault('helper', 'repo-fork');
      await client.contents.createFile(
        owner,
        repo,
        'upstream2.txt',
        CreateFileOptions(content: b64('new2'), message: 'upstream change 2'),
      );
      await helper.syncFork.syncForkBranch(
        'helper',
        'repo-fork',
        defaultBranch,
      );
    });

    test('generate from template', () async {
      await client.repos.edit(
        owner,
        repo,
        const EditRepoOption(template: true),
      );
      final generated = await client.repos.generateRepo(
        owner,
        repo,
        const GenerateRepoOption(
          owner: owner,
          name: 'from-template',
          gitContent: true,
        ),
      );
      expect(generated.name, 'from-template');
    });

    test('transfer accept and reject', () async {
      // A transfer started by a non-admin owner stays pending until accepted.
      for (final name in ['transfer-accept', 'transfer-reject']) {
        await helper.repos.createCurrentUserRepo(CreateRepoOption(name: name));
        await helper.transfer.transfer(
          'helper',
          name,
          const TransferRepoOption(newOwner: owner),
        );
      }
      await client.transfer.acceptRepoTransfer('helper', 'transfer-accept');
      expect(
        (await client.repos.get(owner, 'transfer-accept')).name,
        'transfer-accept',
      );
      await client.transfer.rejectRepoTransfer('helper', 'transfer-reject');
    });

    test('repository deletion', () async {
      await client.repos.delete(owner, 'from-template');
      await expectApiError(client.repos.get(owner, 'from-template'));
    });
  });
}
