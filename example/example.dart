import 'package:forgejo_toolkit/forgejo_toolkit.dart';

/// Starts a throw-away instance and exercises a few API groups.
Future<void> main() async {
  const admin = 'siteadmin';
  final manager = InstanceManager();

  print('Starting Forgejo instance...');
  final instance = await manager.createInstance(
    ForgejoInstanceConfig(adminUsername: admin),
  );
  print('Forgejo running at ${instance.baseUrl}');

  final client = instance.getClient();

  try {
    print('\nCreating user...');
    final user = await client.users.createUser(
      const CreateUserOption(
        username: 'developer',
        email: 'dev@example.com',
        password: 'devpass123',
      ),
    );
    print('Created user: ${user.login}');

    print('\nCreating repository...');
    final repo = await client.repos.createCurrentUserRepo(
      const CreateRepoOption(
        name: 'my-project',
        description: 'Example project',
        autoInit: true,
      ),
    );
    print('Created repository: ${repo.fullName}');

    print('\nCreating label...');
    final label = await client.labels.repoCreateLabel(
      admin,
      'my-project',
      const CreateLabelOption(
        name: 'bug',
        color: '#ff0000',
        description: 'Bug reports',
      ),
    );
    print('Created label: ${label.name}');

    print('\nCreating milestone...');
    final milestone = await client.milestones.createMilestone(
      admin,
      'my-project',
      const CreateMilestoneOption(title: 'v1.0', description: 'First release'),
    );
    print('Created milestone: ${milestone.title}');

    print('\nCreating issue...');
    final issue = await client.issues.createIssue(
      admin,
      'my-project',
      CreateIssueOption(
        title: 'Example issue',
        body: 'This is an example issue created via API',
        labels: [label.id!],
        milestone: milestone.id,
      ),
    );
    print('Created issue #${issue.number}: ${issue.title}');

    print('\nAdding comment to issue...');
    final comment = await client.comments.createComment(
      admin,
      'my-project',
      issue.number!,
      const CreateIssueCommentOption(body: 'This is a comment from the API'),
    );
    print('Added comment: ${comment.body}');

    print('\nListing all issues...');
    final issues = await client.issues.listIssues(admin, 'my-project');
    for (final i in issues) {
      print('  - #${i.number}: ${i.title} [${i.state}]');
    }

    print('\nCreating organization...');
    final org = await client.orgs.create(
      const CreateOrgOption(username: 'myorg', fullName: 'My Organization'),
    );
    print('Created organization: ${org.name}');

    print('\nAdding collaborator...');
    await client.collaborators.addCollaborator(
      admin,
      'my-project',
      'developer',
      const AddCollaboratorOption(permission: 'write'),
    );
    final collaborators = await client.collaborators.listCollaborators(
      admin,
      'my-project',
    );
    for (final c in collaborators) {
      print('  - ${c.login}');
    }

    print('\nClosing issue...');
    await client.issues.editIssue(
      admin,
      'my-project',
      issue.number!,
      const EditIssueOption(state: 'closed'),
    );
    print('Issue closed');

    print('\nExample completed successfully!');
  } finally {
    print('\nCleaning up...');
    client.dispose();
    await instance.dispose();
    print('Done!');
  }
}
