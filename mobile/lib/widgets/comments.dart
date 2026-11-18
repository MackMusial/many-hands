// Comments on a task, or the Discussion on an issue (port of TaskPanel's
// Comments and IssueComments.jsx). Unlike members/issues/tasks, comments are
// loaded per parent with a query, so only the comments you're looking at load.
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models.dart';
import '../services/api.dart' as api;
import '../state/auth_state.dart';
import '../state/data_store.dart';
import 'common.dart';
import 'fields.dart';

class CommentsSection extends StatefulWidget {
  const CommentsSection({super.key, required this.kind, required this.parentId});
  final api.CommentKind kind;
  final String parentId;

  @override
  State<CommentsSection> createState() => _CommentsSectionState();
}

class _CommentsSectionState extends State<CommentsSection> {
  // Created once in initState, not in build(): building a new stream on every
  // rebuild would cancel and restart the Firestore listener each time.
  late final Stream<List<Comment>> _comments;
  final _draft = TextEditingController();
  final _formKey = GlobalKey<FormState>();

  @override
  void initState() {
    super.initState();
    _comments = FirebaseFirestore.instance
        .collection(widget.kind.collection)
        .where(widget.kind.parentField, isEqualTo: widget.parentId)
        .snapshots()
        .map((s) {
      final list = s.docs.map(Comment.fromDoc).toList();
      // Oldest first; a comment still waiting for its server time goes last.
      final far = DateTime(9999);
      list.sort((a, b) => (a.created ?? far).compareTo(b.created ?? far));
      return list;
    });
  }

  @override
  void dispose() {
    _draft.dispose();
    super.dispose();
  }

  Future<void> _post() async {
    if (!_formKey.currentState!.validate()) return;
    final uid = context.read<AuthState>().uid;
    await api.addComment(widget.kind, widget.parentId, uid, _draft.text.trim());
    _draft.clear();
    if (mounted) FocusScope.of(context).unfocus();
  }

  @override
  Widget build(BuildContext context) {
    final isIssue = widget.kind == api.CommentKind.issue;
    final theme = Theme.of(context);
    return StreamBuilder<List<Comment>>(
      stream: _comments,
      builder: (context, snap) {
        final comments = snap.data ?? const <Comment>[];
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SectionHeader(
            isIssue ? 'Discussion' : 'Comments',
            subtitle: isIssue
                ? 'Talk about this issue as a whole. For a single task, comment on the task.'
                : 'Everyone can comment. Only the author can edit or delete a comment.',
            trailing: Text(plural(comments.length, 'comment'), style: TextStyle(color: theme.colorScheme.onSurfaceVariant)),
          ),
          if (snap.hasError) const EmptyNote("Comments couldn't load.")
          else if (!snap.hasData) const Padding(padding: EdgeInsets.all(12), child: LinearProgressIndicator())
          else if (comments.isEmpty) const EmptyNote('No comments yet. Start the conversation.')
          else ...comments.map((c) => _CommentTile(comment: c, kind: widget.kind)),
          const SizedBox(height: 8),
          Form(
            key: _formKey,
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(
                child: AppTextField(
                  controller: _draft,
                  label: isIssue ? 'Add to the discussion' : 'Add a comment',
                  maxLength: 2000,
                  minLines: 1,
                  maxLines: 4,
                  validator: (v) => requiredText(v, 'a comment'),
                ),
              ),
              const SizedBox(width: 8),
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: AsyncButton(label: 'Post', busyLabel: '…', onPressed: _post),
              ),
            ]),
          ),
        ]);
      },
    );
  }
}

class _CommentTile extends StatelessWidget {
  const _CommentTile({required this.comment, required this.kind});
  final Comment comment;
  final api.CommentKind kind;

  Future<void> _edit(BuildContext context) async {
    final controller = TextEditingController(text: comment.text);
    final text = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Edit comment'),
        content: AppTextField(controller: controller, label: 'Comment', maxLength: 2000, minLines: 1, maxLines: 6),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(context, controller.text.trim()), child: const Text('Save')),
        ],
      ),
    );
    if (text == null || text.isEmpty || text == comment.text) return;
    try {
      await api.updateComment(kind, comment.id, text);
    } catch (e) {
      if (context.mounted) showError(context, e);
    }
  }

  Future<void> _delete(BuildContext context, {required bool asAdmin, required String name}) async {
    final ok = await confirmDialog(context, title: asAdmin ? "Delete $name's comment as an admin?" : 'Delete this comment?');
    if (!ok) return;
    try {
      await api.deleteComment(kind, comment.id);
    } catch (e) {
      if (context.mounted) showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthState>();
    final data = context.watch<DataStore>();
    final theme = Theme.of(context);
    final mine = comment.authorId == auth.uid;
    // Admins can delete issue discussion comments, but not task comments (see firestore.rules).
    final adminDelete = !mine && auth.isAdmin && kind == api.CommentKind.issue;
    final name = data.nameOf(comment.authorId);
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 4, 12),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(padding: const EdgeInsets.only(top: 4), child: MemberAvatar(id: comment.authorId, name: name, size: 34)),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const SizedBox(height: 4),
              Text(mine ? '$name (you)' : name, style: const TextStyle(fontWeight: FontWeight.w600)),
              Text(formatWhen(comment.created), style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
              const SizedBox(height: 6),
              Text(comment.text),
            ]),
          ),
          if (mine || adminDelete)
            PopupMenuButton<String>(
              tooltip: 'Comment options',
              onSelected: (choice) => choice == 'edit' ? _edit(context) : _delete(context, asAdmin: adminDelete, name: name),
              itemBuilder: (_) => [
                if (mine) const PopupMenuItem(value: 'edit', child: Text('Edit')),
                const PopupMenuItem(value: 'delete', child: Text('Delete')),
              ],
            ),
        ]),
      ),
    );
  }
}
