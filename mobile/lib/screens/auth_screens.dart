// Port of src/pages/Auth.jsx plus the "removed" screen from App.jsx.
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config.dart';
import '../state/auth_state.dart';
import '../util/errors.dart';
import '../util/phone.dart';
import '../widgets/common.dart';
import '../widgets/fields.dart';

/// Centered, scrollable, max 440 px wide: looks right on phones and tablets.
class _AuthLayout extends StatelessWidget {
  const _AuthLayout({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 440),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
              ),
            ),
          ),
        ),
      );
}

class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key});

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _phone = TextEditingController();
  final _password = TextEditingController();
  bool _login = true;
  bool _busy = false;
  String? _notice;

  @override
  void dispose() {
    for (final c in [_name, _email, _phone, _password]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() => _notice = null);
    if (!_formKey.currentState!.validate()) return;
    final auth = context.read<AuthState>();
    setState(() => _busy = true);
    try {
      if (_login) {
        await auth.logIn(_email.text.trim(), _password.text);
      } else {
        await auth.signUp(
          name: _name.text.trim(),
          phone: _phone.text.trim(),
          email: _email.text.trim(),
          password: _password.text,
        );
      }
      // Success: AuthState notices the new user and the gate swaps this screen out.
    } catch (e) {
      if (!mounted) return;
      showError(context, e);
      // Mirrors the web app: offer "Log in instead" when the email is taken.
      if (isAuthError(e, 'email-already-in-use')) setState(() => _login = true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _forgot() async {
    final email = _email.text.trim();
    if (email.isEmpty) {
      showMessage(context, 'Enter your email above first, and we can send you a reset link.');
      return;
    }
    try {
      await context.read<AuthState>().resetPassword(email);
      setState(() => _notice = 'If $email has an account, a reset link is on its way.');
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return _AuthLayout(children: [
      const Center(child: AppLogo()),
      const SizedBox(height: 16),
      Text(_login ? 'Welcome back.' : 'Join Many Hands.',
          textAlign: TextAlign.center, style: theme.textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w700)),
      Text(communityName, textAlign: TextAlign.center, style: TextStyle(color: theme.colorScheme.onSurfaceVariant)),
      const SizedBox(height: 20),
      SegmentedButton<bool>(
        segments: const [
          ButtonSegment(value: true, label: Text('Log in')),
          ButtonSegment(value: false, label: Text('Sign up')),
        ],
        selected: {_login},
        onSelectionChanged: (s) => setState(() {
          _login = s.first;
          _notice = null;
        }),
      ),
      const SizedBox(height: 12),
      // AutofillGroup lets the phone's password manager fill and save logins.
      AutofillGroup(
        child: Form(
          key: _formKey,
          child: Column(children: [
            if (!_login)
              AppTextField(
                controller: _name,
                label: 'Your name',
                maxLength: 80,
                capitalization: TextCapitalization.words,
                autofillHints: const [AutofillHints.name],
                validator: (v) => requiredText(v, 'your name'),
              ),
            AppTextField(
              controller: _email,
              label: 'Email',
              maxLength: 254,
              keyboardType: TextInputType.emailAddress,
              voice: VoiceMode.none,
              capitalization: TextCapitalization.none,
              autofillHints: const [AutofillHints.email],
              validator: (v) => (v ?? '').contains('@') ? null : 'Enter your email address.',
            ),
            if (!_login)
              AppTextField(
                controller: _phone,
                label: 'Phone',
                hint: phonePlaceholder,
                keyboardType: TextInputType.phone,
                voice: VoiceMode.none,
                inputFormatters: [PhoneInputFormatter()],
                autofillHints: const [AutofillHints.telephoneNumberNational],
                validator: (v) => isValidPhone(v ?? '') ? null : 'Enter a 10-digit phone number.',
              ),
            PasswordField(
              controller: _password,
              newPassword: !_login,
              helper: _login ? null : 'At least 8 characters.',
              validator: (v) {
                if ((v ?? '').isEmpty) return 'Enter your password.';
                if (!_login && v!.length < 8) return 'Use at least 8 characters.';
                return null;
              },
            ),
          ]),
        ),
      ),
      if (_notice != null)
        Padding(padding: const EdgeInsets.only(top: 8), child: Text(_notice!, textAlign: TextAlign.center)),
      const SizedBox(height: 12),
      FilledButton(
        onPressed: _busy ? null : _submit,
        child: Text(_busy ? 'One moment…' : (_login ? 'Log in' : 'Create account')),
      ),
      const SizedBox(height: 8),
      if (_login)
        TextButton(onPressed: _forgot, child: const Text('Forgot your password?'))
      else
        Text('Other members will see your name, email and phone. Only you can change them.',
            textAlign: TextAlign.center, style: TextStyle(color: theme.colorScheme.onSurfaceVariant)),
    ]);
  }
}

/// Safety net: the login worked, but the profile wasn't saved at sign-up.
class FinishProfileScreen extends StatefulWidget {
  const FinishProfileScreen({super.key});

  @override
  State<FinishProfileScreen> createState() => _FinishProfileScreenState();
}

class _FinishProfileScreenState extends State<FinishProfileScreen> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _phone = TextEditingController();

  @override
  Widget build(BuildContext context) {
    final auth = context.read<AuthState>();
    return _AuthLayout(children: [
      Text('Almost there.', style: Theme.of(context).textTheme.headlineMedium),
      const Text('Add your name and phone to finish setting up your profile.'),
      const SizedBox(height: 12),
      Form(
        key: _formKey,
        child: Column(children: [
          AppTextField(
            controller: _name,
            label: 'Your name',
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
        ]),
      ),
      const SizedBox(height: 12),
      AsyncButton(
        label: 'Save',
        busyLabel: 'Saving…',
        onPressed: () async {
          if (!_formKey.currentState!.validate()) return;
          await auth.finishProfile(name: _name.text.trim(), phone: _phone.text.trim());
        },
      ),
      TextButton(onPressed: auth.logOut, child: const Text('Log out')),
    ]);
  }
}

class RemovedScreen extends StatelessWidget {
  const RemovedScreen({super.key});

  @override
  Widget build(BuildContext context) => _AuthLayout(children: [
        const Center(child: AppLogo()),
        const SizedBox(height: 16),
        Text("You've been removed.", textAlign: TextAlign.center, style: Theme.of(context).textTheme.headlineMedium),
        const SizedBox(height: 8),
        const Text(
          'An admin removed this account from the community. If you think this is a mistake, contact one of the organizers.',
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 16),
        FilledButton(onPressed: context.read<AuthState>().logOut, child: const Text('Log out')),
      ]);
}
