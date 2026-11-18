// Port of src/pages/MemberProfile.jsx: someone's details, contact buttons,
// and what they're working on. (Private messages aren't part of the mobile app.)
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../config.dart';
import '../models.dart';
import '../state/auth_state.dart';
import '../state/data_store.dart';
import '../util/dates.dart';
import '../util/phone.dart';
import '../widgets/cards.dart';
import '../widgets/common.dart';

class MemberProfileScreen extends StatelessWidget {
  const MemberProfileScreen({super.key, required this.memberId});
  final String memberId;

  @override
  Widget build(BuildContext context) {
    final data = context.watch<DataStore>();
    final uid = context.read<AuthState>().uid;
    final member = data.memberById[memberId];
    if (member == null) {
      return const GoneScreen(title: "We can't find that member.", message: 'They may have left or been removed.');
    }
    final first = firstName(member.name);
    final isMe = member.id == uid;
    final theirIssues = data.issues.where((i) => i.ownerId == member.id).toList();
    final theirTasks = sortedByDue(data.tasks.where((t) => t.assigneeId == member.id && data.hasIssue(t)), (t) => t.dueDate);

    return Scaffold(
      appBar: AppBar(title: Text(member.name)),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 32), children: [
        Center(child: MemberAvatar(id: member.id, name: member.name, size: 88)),
        const SizedBox(height: 12),
        Text(member.name, textAlign: TextAlign.center, style: Theme.of(context).textTheme.headlineSmall),
        Text('Member of $communityName', textAlign: TextAlign.center),
        const SizedBox(height: 8),
        if (!isMe) LockNote('Only $first can edit this profile. You can still comment on their tasks.'),
        const SizedBox(height: 8),
        ContactDetails(member: member, showButtons: !isMe),
        SectionHeader(isMe ? 'Your issues' : "$first's issues"),
        if (theirIssues.isEmpty) const EmptyNote('No issues yet.') else for (final i in theirIssues) IssueCard(issue: i),
        SectionHeader(isMe ? 'Your tasks' : "$first's tasks", subtitle: plural(theirTasks.length, 'task')),
        if (theirTasks.isEmpty) const EmptyNote('No tasks yet.') else for (final t in theirTasks) TaskCard(task: t, showHolder: false),
      ]),
    );
  }
}

/// Name, email and phone, plus Call / Email buttons that open the phone's apps.
class ContactDetails extends StatelessWidget {
  const ContactDetails({super.key, required this.member, this.showButtons = true});
  final Member member;
  final bool showButtons;

  Future<void> _open(BuildContext context, Uri uri) async {
    // url_launcher hands the tel: or mailto: link to Android/iOS.
    final ok = await launchUrl(uri);
    if (!ok && context.mounted) showMessage(context, "This device can't open that.");
  }

  @override
  Widget build(BuildContext context) {
    final hasPhone = phoneDigits(member.phone).length == 10;
    final hasEmail = member.email.trim().isNotEmpty;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Card(
        child: Column(children: [
          ListTile(leading: const Icon(Icons.person_outline), title: const Text('Name'), subtitle: Text(member.name)),
          ListTile(
            leading: const Icon(Icons.email_outlined),
            title: const Text('Email'),
            subtitle: Text(hasEmail ? member.email : 'Not provided'),
          ),
          ListTile(
            leading: const Icon(Icons.phone_outlined),
            title: const Text('Phone'),
            subtitle: Text(member.phone.isEmpty ? 'Not provided' : displayPhone(member.phone)),
          ),
        ]),
      ),
      if (showButtons && (hasPhone || hasEmail))
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Row(children: [
            if (hasPhone)
              Expanded(
                child: FilledButton.tonalIcon(
                  onPressed: () => _open(context, phoneUri(member.phone)),
                  icon: const Icon(Icons.call),
                  label: const Text('Call'),
                ),
              ),
            if (hasPhone && hasEmail) const SizedBox(width: 8),
            if (hasEmail)
              Expanded(
                child: FilledButton.tonalIcon(
                  onPressed: () => _open(context, Uri(scheme: 'mailto', path: member.email.trim())),
                  icon: const Icon(Icons.email),
                  label: const Text('Email'),
                ),
              ),
          ]),
        ),
    ]);
  }
}
