// Form inputs. Every text box in the app goes through AppTextField, which is how
// one change gave all of them a microphone (voice-to-text) button.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/voice.dart';
import '../util/dates.dart';
import 'common.dart';

export '../services/voice.dart' show VoiceMode;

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
    this.voice = VoiceMode.dictation,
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

  /// Voice input mode. Turn it off (VoiceMode.none) for passwords, emails and phone numbers.
  final VoiceMode voice;

  /// maxLength only stops typing; speech is inserted by code, so check length here too.
  String? _validate(String? value) {
    final max = maxLength;
    if (max != null && (value ?? '').length > max) return 'Keep it to $max characters or fewer.';
    return validator?.call(value);
  }

  @override
  Widget build(BuildContext context) {
    final useVoice = voice != VoiceMode.none && !obscureText;
    // ListenableBuilder rebuilds just this field when listening starts/stops,
    // so the helper text can say "Listening…".
    return ListenableBuilder(
      listenable: VoiceInput.instance,
      builder: (context, _) {
        final listening = useVoice && VoiceInput.instance.isListeningTo(controller);
        final suffixes = [?suffix, if (useVoice) MicButton(controller: controller, mode: voice)];
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: TextFormField(
            controller: controller,
            decoration: InputDecoration(
              labelText: label,
              hintText: listening ? 'Speak now…' : hint,
              helperText: listening ? 'Listening… tap the red mic when you\'re done.' : helper,
              helperMaxLines: 3,
              prefixIcon: prefixIcon == null ? null : Icon(prefixIcon),
              suffixIcon: suffixes.isEmpty
                  ? null
                  : (suffixes.length == 1 ? suffixes.single : Row(mainAxisSize: MainAxisSize.min, children: suffixes)),
              // Only show the "12/120" counter on long fields, where it's useful.
              counterText: maxLines > 1 ? null : '',
            ),
            maxLength: maxLength,
            minLines: minLines,
            maxLines: maxLines,
            keyboardType: keyboardType ?? (maxLines > 1 ? TextInputType.multiline : TextInputType.text),
            inputFormatters: inputFormatters,
            validator: _validate,
            autofillHints: autofillHints,
            textInputAction: textInputAction,
            onFieldSubmitted: onSubmitted,
            textCapitalization: capitalization,
            obscureText: obscureText,
          ),
        );
      },
    );
  }
}

/// The mic button inside a text box. Tap to talk, tap again to stop.
/// Red and filled while listening, so it's obvious the phone is recording.
class MicButton extends StatefulWidget {
  const MicButton({super.key, required this.controller, this.mode = VoiceMode.dictation});
  final TextEditingController controller;
  final VoiceMode mode;

  @override
  State<MicButton> createState() => _MicButtonState();
}

class _MicButtonState extends State<MicButton> {
  final _voice = VoiceInput.instance;

  @override
  void initState() {
    super.initState();
    _voice.addListener(_showProblem);
  }

  // Errors arrive later, from the recognizer, so the button listens for them.
  void _showProblem() {
    final problem = _voice.problem;
    if (problem != null && identical(problem.target, widget.controller) && mounted) {
      _voice.problem = null;
      showMessage(context, problem.message);
    }
  }

  @override
  void dispose() {
    _voice.removeListener(_showProblem);
    // Leaving the screen while talking: stop, so the mic doesn't stay on.
    if (_voice.isListeningTo(widget.controller)) _voice.stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final listening = _voice.isListeningTo(widget.controller);
    final scheme = Theme.of(context).colorScheme;
    return IconButton(
      tooltip: listening ? 'Stop listening' : 'Speak instead of typing',
      onPressed: () {
        // Hide the keyboard so the field is visible while speaking.
        if (!listening) FocusScope.of(context).unfocus();
        _voice.toggle(widget.controller, widget.mode);
      },
      icon: Icon(listening ? Icons.mic : Icons.mic_none),
      style: listening ? IconButton.styleFrom(backgroundColor: scheme.error, foregroundColor: scheme.onError) : null,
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
        voice: VoiceMode.none,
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
