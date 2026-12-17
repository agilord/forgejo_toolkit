import 'dart:convert';

import 'package:forgejo_toolkit/forgejo_toolkit.dart';

/// Uploading, listing and deleting issue attachments.
Future<void> main() async {
  const admin = 'siteadmin';
  final instance = await InstanceManager().createInstance(
    ForgejoInstanceConfig(adminUsername: admin),
  );
  final client = instance.getClient();

  try {
    await client.repos.createCurrentUserRepo(
      const CreateRepoOption(name: 'files', autoInit: true),
    );
    final issue = await client.issues.createIssue(
      admin,
      'files',
      const CreateIssueOption(title: 'Report with attachment'),
    );

    // Upload a file to the issue.
    final attachment = await client.assets.createIssueAttachment(
      admin,
      'files',
      issue.number!,
      attachment: ForgejoUpload(
        utf8.encode('log output'),
        filename: 'build.log',
      ),
    );
    print('Uploaded ${attachment.name} (${attachment.size} bytes)');

    // Reference it from a comment.
    await client.comments.createComment(
      admin,
      'files',
      issue.number!,
      CreateIssueCommentOption(
        body: '[${attachment.name}](${attachment.browserDownloadUrl})',
      ),
    );

    for (final a in await client.assets.listIssueAttachments(
      admin,
      'files',
      issue.number!,
    )) {
      print('- ${a.name} (${a.downloadCount} downloads)');
    }

    await client.assets.deleteIssueAttachment(
      admin,
      'files',
      issue.number!,
      attachment.id!,
    );
  } finally {
    client.dispose();
    await instance.dispose();
  }
}
