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
  late ForgejoClient reviewer;
  const owner = 'forgejo-admin';
  const repo = 'pulls-repo';
  late String base;
  late int pr;

  setUpAll(() async {
    instance = await TestInstanceHelper.createInstance();
    client = TestInstanceHelper.createClient(instance);
    await client.users.createUser(
      const CreateUserOption(
        username: 'reviewer',
        email: 'reviewer@example.com',
        password: 'password123',
        mustChangePassword: false,
      ),
    );
    reviewer = instance.getClient(
      username: 'reviewer',
      password: 'password123',
      httpClient: TestInstanceHelper.recordingClient(),
    );
    await client.repos.createCurrentUserRepo(
      const CreateRepoOption(name: repo, autoInit: true),
    );
    await client.collaborators.addCollaborator(
      owner,
      repo,
      'reviewer',
      const AddCollaboratorOption(permission: 'write'),
    );
    base = (await client.branches.listBranches(owner, repo)).first.name!;
    await client.branches.createBranch(
      owner,
      repo,
      CreateBranchRepoOption(newBranchName: 'feature', oldBranchName: base),
    );
    await client.contents.createFile(
      owner,
      repo,
      'feature.txt',
      CreateFileOptions(
        content: b64('line one\nline two\n'),
        message: 'add feature',
        branch: 'feature',
      ),
    );
  });

  tearDownAll(() async {
    try {
      client.dispose();
      reviewer.dispose();
      await instance.dispose();
    } catch (_) {}
  });

  group('Pull request', () {
    test('create and read', () async {
      final created = await client.pulls.createPullRequest(
        owner,
        repo,
        CreatePullRequestOption(
          title: 'Add feature',
          body: 'Please review',
          head: 'feature',
          base: base,
        ),
      );
      pr = created.number!;
      expect(created.state, 'open');
      expect(
        (await client.pulls.getPullRequest(owner, repo, pr)).title,
        'Add feature',
      );
      expect(
        (await client.pulls.getPullRequestByBaseHead(
          owner,
          repo,
          base,
          'feature',
        )).number,
        pr,
      );
      expect(await client.pulls.listPullRequests(owner, repo), hasLength(1));
      expect(await client.pulls.listPinnedPullRequests(owner, repo), isList);
      expect(
        await client.pulls.getPullRequestCommits(owner, repo, pr),
        isNotEmpty,
      );
      final files = await client.pulls.getPullRequestFiles(owner, repo, pr);
      expect(files.single.filename, 'feature.txt');
      expect(
        await client.pulls.downloadPullDiffOrPatch(owner, repo, pr, 'diff'),
        contains('feature.txt'),
      );
      expect(
        await client.pulls.downloadPullDiffOrPatch(owner, repo, pr, 'patch'),
        contains('feature.txt'),
      );
      await attempt(() => client.pulls.pullRequestIsMerged(owner, repo, pr));
    });

    test('edit', () async {
      final edited = await client.pulls.editPullRequest(
        owner,
        repo,
        pr,
        const EditPullRequestOption(title: 'Add the feature'),
      );
      expect(edited.title, 'Add the feature');
    });

    test('review requests', () async {
      await client.pulls.createPullReviewRequests(
        owner,
        repo,
        pr,
        const PullReviewRequestOptions(reviewers: ['reviewer']),
      );
      await client.pulls.deletePullReviewRequests(
        owner,
        repo,
        pr,
        const PullReviewRequestOptions(reviewers: ['reviewer']),
      );
    });
  });

  group('Reviews', () {
    late int pending;

    test('review with inline comments', () async {
      final r = await reviewer.pulls.createPullReview(
        owner,
        repo,
        pr,
        const CreatePullReviewOptions(
          body: 'Some thoughts',
          event: 'COMMENT',
          comments: [
            CreatePullReviewComment(
              path: 'feature.txt',
              body: 'Why?',
              newPosition: 1,
            ),
          ],
        ),
      );
      expect(r.body, 'Some thoughts');
      expect(await client.pulls.listPullReviews(owner, repo, pr), isNotEmpty);
      expect(
        (await client.pulls.getPullReview(owner, repo, pr, r.id!)).id,
        r.id,
      );
      final comments = await client.pulls.getPullReviewComments(
        owner,
        repo,
        pr,
        r.id!,
      );
      expect(comments, isNotEmpty);
      await client.pulls.getPullReviewComment(
        owner,
        repo,
        pr,
        r.id!,
        comments.first.id!,
      );
    });

    test('pending review, comment and submit', () async {
      final r = await reviewer.pulls.createPullReview(
        owner,
        repo,
        pr,
        const CreatePullReviewOptions(body: 'draft'),
      );
      pending = r.id!;
      final c = await reviewer.pulls.createPullReviewComment(
        owner,
        repo,
        pr,
        pending,
        const CreatePullReviewComment(
          path: 'feature.txt',
          body: 'Nit',
          newPosition: 2,
        ),
      );
      await reviewer.pulls.deletePullReviewComment(
        owner,
        repo,
        pr,
        pending,
        c.id!,
      );
      final submitted = await reviewer.pulls.submitPullReview(
        owner,
        repo,
        pr,
        pending,
        const SubmitPullReviewOptions(
          body: 'Needs work',
          event: 'REQUEST_CHANGES',
        ),
      );
      expect(submitted.state, 'REQUEST_CHANGES');
    });

    test('dismiss, undismiss and delete', () async {
      await client.pulls.dismissPullReview(
        owner,
        repo,
        pr,
        pending,
        const DismissPullReviewOptions(message: 'addressed'),
      );
      await attempt(
        () => client.pulls.unDismissPullReview(owner, repo, pr, pending),
      );
      await attempt(
        () => client.pulls.deletePullReview(owner, repo, pr, pending),
      );
    });
  });

  group('Scheduled merge', () {
    test('schedule and cancel auto-merge', () async {
      await client.branches.createBranch(
        owner,
        repo,
        CreateBranchRepoOption(newBranchName: 'auto', oldBranchName: base),
      );
      await client.contents.createFile(
        owner,
        repo,
        'auto.txt',
        CreateFileOptions(
          content: b64('auto'),
          message: 'auto',
          branch: 'auto',
        ),
      );
      final auto = await client.pulls.createPullRequest(
        owner,
        repo,
        CreatePullRequestOption(title: 'Auto', head: 'auto', base: base),
      );
      await client.repos.createStatus(
        owner,
        repo,
        auto.head!.sha!,
        const CreateStatusOption(state: 'pending', context: 'ci'),
      );
      await client.pulls.mergePullRequest(
        owner,
        repo,
        auto.number!,
        const MergePullRequestOption(
          do_: 'merge',
          mergeWhenChecksSucceed: true,
        ),
      );
      await client.pulls.cancelScheduledAutoMerge(owner, repo, auto.number!);
    });
  });

  group('Merging', () {
    test('update, auto-merge and merge', () async {
      await attempt(
        () => client.pulls.updatePullRequest(owner, repo, pr, style: 'merge'),
      );
      await attempt(
        () => client.pulls.cancelScheduledAutoMerge(owner, repo, pr),
      );
      await client.pulls.mergePullRequest(
        owner,
        repo,
        pr,
        const MergePullRequestOption(do_: 'merge', forceMerge: true),
      );
      await client.pulls.pullRequestIsMerged(owner, repo, pr);
      final merged = await client.pulls.getPullRequest(owner, repo, pr);
      expect(merged.merged, isTrue);
      final byCommit = await client.commits.getCommitPullRequest(
        owner,
        repo,
        merged.mergeCommitSha!,
      );
      expect(byCommit.number, pr);
    });
  });
}
