// Port of src/lib/forms.js + the "Discard changes?" prompt.
// PopScope intercepts the back button / back gesture while the form is dirty.
import 'package:flutter/material.dart';

import '../widgets/common.dart';

/// Compares values the way forms save them: trimmed text, and null == ''.
bool hasUnsavedChanges(Map<String, Object?> initial, Map<String, Object?> current) {
  String norm(Object? v) => v == null ? '' : v.toString().trim();
  final keys = {...initial.keys, ...current.keys};
  return keys.any((k) => norm(initial[k]) != norm(current[k]));
}

class UnsavedChangesGuard extends StatelessWidget {
  const UnsavedChangesGuard({super.key, required this.dirty, required this.child});
  final bool dirty;
  final Widget child;

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: !dirty,
        onPopInvokedWithResult: (didPop, _) async {
          if (didPop) return;
          final discard = await confirmDialog(
            context,
            title: 'Discard changes?',
            confirmLabel: 'Discard',
            cancelLabel: 'Keep editing',
          );
          if (discard && context.mounted) Navigator.pop(context);
        },
        child: child,
      );
}
