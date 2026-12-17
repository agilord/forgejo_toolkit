@Timeout(Duration(minutes: 10))
library;

import 'package:forgejo_toolkit/forgejo_toolkit.dart';
import 'package:test/test.dart';

import 'helpers/api_helpers.dart';
import 'helpers/test_instance.dart';

void main() {
  late ForgejoInstance instance;
  late ForgejoClient client;
  const owner = 'forgejo-admin';
  const repo = 'issues-repo';
  late int issue;
  late int other;
  late int comment;

  setUpAll(() async {
    instance = await TestInstanceHelper.createInstance();
    client = TestInstanceHelper.createClient(instance);
    await client.repos.createCurrentUserRepo(
      const CreateRepoOption(name: repo, autoInit: true),
    );
    await client.users.createUser(
      const CreateUserOption(
        username: 'helper',
        email: 'helper@example.com',
        password: 'password123',
      ),
    );
    await client.orgs.create(const CreateOrgOption(username: 'issues-org'));
  });

  tearDownAll(() async {
    try {
      client.dispose();
      await instance.dispose();
    } catch (_) {}
  });

  group('Labels', () {
    late int labelId;

    test('repository labels', () async {
      final label = await client.labels.repoCreateLabel(
        owner,
        repo,
        const CreateLabelOption(name: 'bug', color: '#ff0000'),
      );
      labelId = label.id!;
      expect(label.name, 'bug');
      expect((await client.labels.repoListLabels(owner, repo)).length, 1);
      expect(
        (await client.labels.repoGetLabel(owner, repo, labelId)).name,
        'bug',
      );
      final edited = await client.labels.repoEditLabel(
        owner,
        repo,
        labelId,
        const EditLabelOption(description: 'A bug'),
      );
      expect(edited.description, 'A bug');
    });

    test('organization labels', () async {
      final label = await client.labels.orgCreateLabel(
        'issues-org',
        const CreateLabelOption(name: 'org-label', color: '#00ff00'),
      );
      expect(await client.labels.orgListLabels('issues-org'), isNotEmpty);
      expect(
        (await client.labels.orgGetLabel('issues-org', label.id!)).name,
        'org-label',
      );
      await client.labels.orgEditLabel(
        'issues-org',
        label.id!,
        const EditLabelOption(color: '#0000ff'),
      );
      await client.labels.orgDeleteLabel('issues-org', label.id!);
    });

    test('issue labels', () async {
      final created = await client.issues.createIssue(
        owner,
        repo,
        CreateIssueOption(title: 'Labelled', labels: [labelId]),
      );
      final index = created.number!;
      expect(await client.labels.getLabels(owner, repo, index), hasLength(1));
      final second = await client.labels.repoCreateLabel(
        owner,
        repo,
        const CreateLabelOption(name: 'feature', color: '#00ff00'),
      );
      await client.labels.addLabel(
        owner,
        repo,
        index,
        IssueLabelsOption(labels: [second.id]),
      );
      expect(await client.labels.getLabels(owner, repo, index), hasLength(2));
      await client.labels.removeLabel(
        owner,
        repo,
        index,
        '$labelId',
        const DeleteLabelsOption(),
      );
      expect(await client.labels.getLabels(owner, repo, index), hasLength(1));
      await client.labels.replaceLabels(
        owner,
        repo,
        index,
        IssueLabelsOption(labels: [labelId]),
      );
      await client.labels.clearLabels(
        owner,
        repo,
        index,
        const DeleteLabelsOption(),
      );
      expect(await client.labels.getLabels(owner, repo, index), isEmpty);
      await client.labels.repoDeleteLabel(owner, repo, second.id!);
    });
  });

  group('Milestones', () {
    test('lifecycle', () async {
      final m = await client.milestones.createMilestone(
        owner,
        repo,
        const CreateMilestoneOption(title: 'v1', description: 'First'),
      );
      expect(
        await client.milestones.getMilestonesList(owner, repo),
        isNotEmpty,
      );
      expect(
        (await client.milestones.getMilestone(owner, repo, m.id!)).title,
        'v1',
      );
      final edited = await client.milestones.editMilestone(
        owner,
        repo,
        m.id!,
        const EditMilestoneOption(state: 'closed'),
      );
      expect(edited.state, 'closed');
      await client.milestones.deleteMilestone(owner, repo, m.id!);
    });
  });

  group('Issues', () {
    test('create, get, list, edit', () async {
      final created = await client.issues.createIssue(
        owner,
        repo,
        const CreateIssueOption(title: 'First issue', body: 'Body'),
      );
      issue = created.number!;
      final second = await client.issues.createIssue(
        owner,
        repo,
        const CreateIssueOption(title: 'Second issue'),
      );
      other = second.number!;

      expect(
        (await client.issues.getIssue(owner, repo, issue)).title,
        'First issue',
      );
      expect(
        await client.issues.listIssues(owner, repo),
        hasLength(greaterThanOrEqualTo(2)),
      );
      final edited = await client.issues.editIssue(
        owner,
        repo,
        issue,
        const EditIssueOption(title: 'Edited', assignees: ['helper']),
      );
      expect(edited.title, 'Edited');
      await client.issues.editIssueDeadline(
        owner,
        repo,
        issue,
        EditDeadlineOption(dueDate: DateTime.utc(2030, 1, 1)),
      );
    });

    test('lock and unlock', () async {
      await client.issues.lockIssue(
        owner,
        repo,
        issue,
        const IssueLockOption(reason: 'too heated'),
      );
      await client.issues.unlockIssue(owner, repo, issue);
    });

    test('pin and unpin', () async {
      await attempt(() => client.pin.pinIssue(owner, repo, issue));
      await attempt(() => client.pin.pinIssue(owner, repo, other));
      await attempt(() => client.pin.moveIssuePin(owner, repo, other, 1));
      expect(await client.issues.listPinnedIssues(owner, repo), isList);
      await attempt(() => client.pin.unpinIssue(owner, repo, issue));
      await attempt(() => client.pin.unpinIssue(owner, repo, other));
    });

    test('timeline', () async {
      expect(
        await client.issues.getCommentsAndTimeline(owner, repo, issue),
        isList,
      );
    });

    test('close', () async {
      final closed = await client.issues.editIssue(
        owner,
        repo,
        other,
        const EditIssueOption(state: 'closed'),
      );
      expect(closed.state, 'closed');
      final open = await client.issues.listIssues(owner, repo, state: 'open');
      expect(open.any((i) => i.number == other), isFalse);
    });
  });

  group('Comments and reactions', () {
    test('comment lifecycle', () async {
      final c = await client.comments.createComment(
        owner,
        repo,
        issue,
        const CreateIssueCommentOption(body: 'First comment'),
      );
      comment = c.id!;
      expect(
        await client.comments.getComments(owner, repo, issue),
        hasLength(1),
      );
      expect(await client.comments.getRepoComments(owner, repo), isNotEmpty);
      expect(
        (await client.comments.getComment(owner, repo, comment)).body,
        'First comment',
      );
      final edited = await client.comments.editComment(
        owner,
        repo,
        comment,
        const EditIssueCommentOption(body: 'Edited comment'),
      );
      expect(edited.body, 'Edited comment');
    });

    test('deprecated comment routes', () async {
      final edited = await client.comments.editCommentDeprecated(
        owner,
        repo,
        issue,
        comment,
        const EditIssueCommentOption(body: 'Edited via old route'),
      );
      expect(edited.body, 'Edited via old route');
      final extra = await client.comments.createComment(
        owner,
        repo,
        issue,
        const CreateIssueCommentOption(body: 'to delete'),
      );
      await client.comments.deleteCommentDeprecated(
        owner,
        repo,
        issue,
        extra.id!,
      );
    });

    test('issue reactions', () async {
      await client.reactions.postIssueReaction(
        owner,
        repo,
        issue,
        const EditReactionOption(content: '+1'),
      );
      expect(
        await client.reactions.getIssueReactions(owner, repo, issue),
        isNotEmpty,
      );
      await client.reactions.deleteIssueReaction(
        owner,
        repo,
        issue,
        const EditReactionOption(content: '+1'),
      );
    });

    test('comment reactions', () async {
      await client.comments.postCommentReaction(
        owner,
        repo,
        comment,
        const EditReactionOption(content: 'heart'),
      );
      expect(
        await client.comments.getCommentReactions(owner, repo, comment),
        isNotEmpty,
      );
      await client.comments.deleteCommentReaction(
        owner,
        repo,
        comment,
        const EditReactionOption(content: 'heart'),
      );
    });
  });

  group('Attachments', () {
    test('issue attachments', () async {
      final a = await client.assets.createIssueAttachment(
        owner,
        repo,
        issue,
        attachment: textUpload('note.txt', 'attached text'),
      );
      expect(a.name, 'note.txt');
      expect(a.browserDownloadUrl, isNotEmpty);
      expect(
        await client.assets.listIssueAttachments(owner, repo, issue),
        hasLength(1),
      );
      expect(
        (await client.assets.getIssueAttachment(
          owner,
          repo,
          issue,
          a.id!,
        )).name,
        'note.txt',
      );
      final edited = await client.assets.editIssueAttachment(
        owner,
        repo,
        issue,
        a.id!,
        const EditAttachmentOptions(name: 'renamed.txt'),
      );
      expect(edited.name, 'renamed.txt');
      await client.assets.deleteIssueAttachment(owner, repo, issue, a.id!);
      expect(
        await client.assets.listIssueAttachments(owner, repo, issue),
        isEmpty,
      );
    });

    test('comment attachments', () async {
      final a = await client.comments.createIssueCommentAttachment(
        owner,
        repo,
        comment,
        name: 'custom.txt',
        attachment: textUpload('original.txt'),
      );
      expect(a.name, 'custom.txt');
      expect(
        await client.comments.listIssueCommentAttachments(owner, repo, comment),
        hasLength(1),
      );
      await client.comments.getIssueCommentAttachment(
        owner,
        repo,
        comment,
        a.id!,
      );
      await client.comments.editIssueCommentAttachment(
        owner,
        repo,
        comment,
        a.id!,
        const EditAttachmentOptions(name: 'again.txt'),
      );
      await client.comments.deleteIssueCommentAttachment(
        owner,
        repo,
        comment,
        a.id!,
      );
    });
  });

  group('Time tracking', () {
    test('tracked time', () async {
      await client.times.addTime(
        owner,
        repo,
        issue,
        const AddTimeOption(time: 3600),
      );
      final times = await client.times.issueTrackedTimes(owner, repo, issue);
      expect(times, hasLength(1));
      expect(await client.times.repoTrackedTimes(owner, repo), isNotEmpty);
      expect(await client.times.currentTrackedTimes(), isNotEmpty);
      expect(
        await client.times.userTrackedTimes(owner, repo, owner),
        isNotEmpty,
      );
      await client.times.deleteTime(owner, repo, issue, times.first.id!);
      await client.times.addTime(
        owner,
        repo,
        issue,
        const AddTimeOption(time: 60),
      );
      await client.times.resetTime(owner, repo, issue);
    });

    test('stopwatch', () async {
      await client.stopwatch.startStopWatch(owner, repo, issue);
      expect(await client.users.getStopWatches(), isNotEmpty);
      await client.stopwatch.stopStopWatch(owner, repo, issue);
      await client.stopwatch.startStopWatch(owner, repo, issue);
      await client.stopwatch.deleteStopWatch(owner, repo, issue);
    });
  });

  group('Dependencies and blocks', () {
    test('dependencies', () async {
      await client.dependencies.createIssueDependencies(
        owner,
        repo,
        issue,
        IssueMeta(owner: owner, repo: repo, index: other),
      );
      expect(
        await client.dependencies.listIssueDependencies(owner, repo, issue),
        hasLength(1),
      );
      await client.dependencies.removeIssueDependencies(
        owner,
        repo,
        issue,
        IssueMeta(owner: owner, repo: repo, index: other),
      );
    });

    test('blocks', () async {
      await client.blocks.createIssueBlocking(
        owner,
        repo,
        issue,
        IssueMeta(owner: owner, repo: repo, index: other),
      );
      expect(await client.blocks.listBlocks(owner, repo, issue), hasLength(1));
      await client.blocks.removeIssueBlocking(
        owner,
        repo,
        issue,
        IssueMeta(owner: owner, repo: repo, index: other),
      );
    });
  });

  group('Subscriptions', () {
    test('issue subscriptions', () async {
      await client.subscriptions.addSubscription(owner, repo, issue, 'helper');
      expect(
        await client.subscriptions.subscriptions(owner, repo, issue),
        isNotEmpty,
      );
      await client.subscriptions.checkSubscription(owner, repo, issue);
      await client.subscriptions.deleteSubscription(
        owner,
        repo,
        issue,
        'helper',
      );
    });

    test('repository watching', () async {
      await client.subscription.currentPutSubscription(owner, repo);
      await client.subscription.currentCheckSubscription(owner, repo);
      expect(await client.subscriptions.currentListSubscriptions(), isNotEmpty);
      expect(await client.subscriptions.listSubscriptions(owner), isNotEmpty);
      await client.subscription.currentDeleteSubscription(owner, repo);
    });
  });

  group('Cleanup', () {
    test('delete comment and issue', () async {
      await client.comments.deleteComment(owner, repo, comment);
      await client.issues.delete(owner, repo, other);
      await expectApiError(client.issues.getIssue(owner, repo, other));
    });
  });
}
