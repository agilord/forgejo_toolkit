import 'package:args/command_runner.dart';

import 'issue/add_label_command.dart';
import 'issue/clear_labels_command.dart';
import 'issue/close_command.dart';
import 'issue/comment_command.dart';
import 'issue/create_command.dart';
import 'issue/get_command.dart';
import 'issue/list_command.dart';
import 'issue/remove_label_command.dart';

/// Issue management commands
class IssueCommand extends Command<int> {
  @override
  final name = 'issue';

  @override
  final description = 'Manage issues';

  IssueCommand() {
    addSubcommand(IssueCreateCommand());
    addSubcommand(IssueListCommand());
    addSubcommand(IssueGetCommand());
    addSubcommand(IssueCloseCommand());
    addSubcommand(IssueCommentCommand());
    addSubcommand(IssueAddLabelCommand());
    addSubcommand(IssueRemoveLabelCommand());
    addSubcommand(IssueClearLabelsCommand());
  }
}
