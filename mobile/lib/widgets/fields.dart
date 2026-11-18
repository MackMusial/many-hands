// Form inputs. Every text box in the app goes through AppTextField, so Phase 4
// can add a microphone (voice-to-text) button to all of them in one place.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../util/dates.dart';

class AppTextField extends StatelessWidget {
  const AppTextField({
    super.key,
    required this.controller,
    required this.label,
    this.hint,
    this.helper,
    this.maxLength,
    this.minLines = 1,
    this.maxLines = 1,
    this.keyboardType,
    this.inputFormatters,
    this.validator,
    this.autofillHints,
    this.textInputAction,
    this.onSubmitted,
    this.prefixIcon,
    this.suffix,
    this.capitalization = TextCapitalization.sentences,
    this.obscureText = false,
  });

  final TextEditingController controller;
  final String label;
  final String? hint;
  final String? helper;
  final int? maxLength;
  final int minLines;
  final int maxLines;
  final TextInputType? keyboardType;
  final List<TextInputFormatter>? inputFormatters;
  final String? Function(String?)? validator;
  final Iterable<String>? autofillHints;
  final TextInputAction? textInputAction;
  final ValueChanged<String>? onSubmitted;
  final IconData? prefixIcon;
  final Widget? suffix;
  final TextCapitalization capitalization;
  final bool obscureText;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: TextFormField(
        controller: controller,
        decoration: InputDecoration(
          labelText: label,
          hintText: hint,
          helperText: helper,
          helperMaxLines: 3,
          prefixIcon: prefixIcon == null ? null : Icon(prefixIcon),
          suffixIcon: suffix,
          // Only show the "12/120" counter on long fields, where it's useful.
          counterText: maxLines > 1 ? null : '',
        ),
        maxLength: maxLength,
        minLines: minLines,
        maxLines: maxLines,
        keyboardType: keyboardType ?? (maxLines > 1 ? TextInputType.multiline : TextInputType.text),
        inputFormatters: inputFormatters,
        validator: validator,
        autofillHints: autofillHints,
        textInputAction: textInputAction,
        onFieldSubmitted: onSubmitted,
        textCapitalization: capitalization,
        obscureText: obscureText,
      ),
    );
  }
}

String? requiredText(String? value, String what) => (value ?? '').trim().isEmpty ? 'Enter $what.' : null;

class PasswordField extends StatefulWidget {
  const PasswordField({super.key, required this.controller, this.helper, this.validator, this.newPassword = false});
  final TextEditingController controller;
  final String? helper;
  final String? Function(String?)? validator;
  final bool newPassword;

  @override
  State<PasswordField> createState() => _PasswordFieldState();
}

class _PasswordFieldState extends State<PasswordField> {
  bool _hidden = true;

  @override
  Widget build(BuildContext context) => AppTextField(
        controller: widget.controller,
        label: 'Password',
        helper: widget.helper,
        obscureText: _hidden,
        capitalization: TextCapitalization.none,
        keyboardType: TextInputType.visiblePassword,
        autofillHints: [widget.newPassword ? AutofillHints.newPassword : AutofillHints.password],
        validator: widget.validator,
        suffix: IconButton(
          tooltip: _hidden ? 'Show password' : 'Hide password',
          icon: Icon(_hidden ? Icons.visibility_outlined : Icons.visibility_off_outlined),
          onPressed: () => setState(() => _hidden = !_hidden),
        ),
      );
}

/// Optional due date: shows the chosen day with Change / Clear, or "Add a due date".
class DueDateField extends StatelessWidget {
  const DueDateField({super.key, required this.value, required this.onChanged});
  final String? value;
  final ValueChanged<String?> onChanged;

  Future<void> _pick(BuildContext context) async {
    final now = DateTime.now();
    final initial = value != null ? parseLocal(value!) : now;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(now.year - 2),
      lastDate: DateTime(now.year + 5),
      helpText: 'Due date',
    );
    if (picked != null) onChanged(toIsoDate(picked));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: InputDecorator(
        decoration: const InputDecoration(labelText: 'Due date (optional)', contentPadding: EdgeInsets.fromLTRB(12, 8, 4, 8)),
        child: Row(children: [
          Icon(Icons.event, color: theme.colorScheme.onSurfaceVariant),
          const SizedBox(width: 12),
          Expanded(child: Text(value == null ? 'No due date' : formatDue(value!))),
          TextButton(onPressed: () => _pick(context), child: Text(value == null ? 'Add' : 'Change')),
          if (value != null) TextButton(onPressed: () => onChanged(null), child: const Text('Clear')),
        ]),
      ),
    );
  }
}
