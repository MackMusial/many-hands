// Port of src/pages/Me.jsx and EditProfile.jsx.
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config.dart';
import '../services/api.dart' as api;
import '../state/auth_state.dart';
import '../state/data_store.dart';
import '../util/dates.dart';
import '../util/phone.dart';
import '../widgets/cards.dart';
import '../widgets/common.dart';
import '../widgets/fields.dart';
import 'admin_screen.dart';
import 'member_profile_screen.dart';

class MeScreen extends StatelessWidget {
  const MeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthState>();
    final data = context.watch<DataStore>();
    final member = auth.member!;
    final myIssues = data.issues.where((i) => i.ownerId == auth.uid).toList();
    // Everything you hold, including finished tasks (Home only shows unfinished ones).
    final myTasks = sortedByDue(data.tasks.where((t) => t.assigneeId == auth.uid && data.hasIssue(t)), (t) => t.dueDate);

    return Scaffold(
      appBar: AppBar(title: const Text('Me')),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 32), children: [
        Center(child: MemberAvatar(id: auth.uid, name: member.name, size: 88)),
        const SizedBox(height: 12),
        Text('Hi, ${firstName(member.name)}.', textAlign: TextAlign.center, style: Theme.of(context).textTheme.headlineSmall),
        const Text('Thanks for pitching in with $communityName.', textAlign: TextAlign.center),
        const SizedBox(height: 12),
        Center(
          child: FilledButton.icon(
            onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const EditProfileScreen())),
            icon: const Icon(Icons.edit_outlined),
            label: const Text('Edit profile'),
          ),
        ),
        const SizedBox(height: 8),
        ContactDetails(member: member, showButtons: false),
        if (auth.isAdmin)
          Card(
            child: ListTile(
              leading: const Icon(Icons.admin_panel_settings_outlined),
              title: const Text('Admin tools'),
              subtitle: const Text('Remove members, edit or delete any issue'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const AdminScreen())),
            ),
          ),
        SectionHeader('My issues', subtitle: plural(myIssues.length, 'issue')),
        if (myIssues.isEmpty)
          const EmptyNote("You haven't started an issue yet. Start one from the Issues tab.")
        else
          for (final i in myIssues) IssueCard(issue: i),
        SectionHeader('My tasks', subtitle: plural(myTasks.length, 'task')),
        if (myTasks.isEmpty)
          const EmptyNote('Nothing on your plate. Check Home for open tasks.')
        else
          for (final t in myTasks) TaskCard(task: t, showHolder: false),
        const SizedBox(height: 16),
        AsyncButton(
          label: 'Log out',
          kind: ButtonKind.outlined,
          icon: Icons.logout,
          expand: true,
          onPressed: () async {
            if (await confirmDialog(context, title: 'Log out of Many Hands?', confirmLabel: 'Log out', cancelLabel: 'Stay', destructive: false)) {
              await auth.logOut();
            }
          },
        ),
      ]),
    );
  }
}

class EditProfileScreen extends StatefulWidget {
  const EditProfileScreen({super.key});

  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  final _formKey = GlobalKey<FormState>();
  late final AuthState _auth = context.read<AuthState>();
  late final _name = TextEditingController(text: _auth.member!.name);
  late final _phone = TextEditingController(text: formatPhone(_auth.member!.phone));

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Edit profile')),
      body: Form(
        key: _formKey,
        child: ListView(padding: const EdgeInsets.all(16), children: [
          const Text('Only you can change these. Other members see them in the directory.'),
          const SizedBox(height: 12),
          AppTextField(
            controller: _name,
            label: 'Name',
            maxLength: 80,
            capitalization: TextCapitalization.words,
            validator: (v) => requiredText(v, 'your name'),
          ),
          AppTextField(
            controller: _phone,
            label: 'Phone',
            hint: phonePlaceholder,
            keyboardType: TextInputType.phone,
            voice: VoiceMode.none,
            inputFormatters: [PhoneInputFormatter()],
            validator: (v) => isValidPhone(v ?? '') ? null : 'Enter a 10-digit phone number.',
          ),
          InputDecorator(
            decoration: const InputDecoration(
              labelText: 'Email',
              helperText: 'Your email is also your login. To change it, use the website.',
              helperMaxLines: 2,
            ),
            child: Text(_auth.member!.email),
          ),
          const SizedBox(height: 16),
          AsyncButton(
            label: 'Save',
            busyLabel: 'Saving…',
            expand: true,
            onPressed: () async {
              if (!_formKey.currentState!.validate()) return;
              await api.updateMember(_auth.uid, name: _name.text.trim(), phone: _phone.text.trim());
              if (context.mounted) {
                showMessage(context, 'Profile saved.');
                Navigator.pop(context);
              }
            },
          ),
        ]),
      ),
    );
  }
}
