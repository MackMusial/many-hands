// Port of src/lib/phone.js. US numbers are always stored as (555) 123-4567,
// because firestore.rules only accepts that exact shape.
import 'package:flutter/services.dart';

const phonePlaceholder = '(555) 123-4567';

/// Up to 10 digits. Drops a leading 1 (country code): US area codes never start with 1.
String phoneDigits(String value) {
  var d = value.replaceAll(RegExp(r'\D'), '');
  if (d.startsWith('1')) d = d.substring(1);
  return d.length > 10 ? d.substring(0, 10) : d;
}

/// Formats as the user types, so partial input looks right too: (555, (555) 12, (555) 123-4.
String formatPhone(String value) {
  final d = phoneDigits(value);
  if (d.isEmpty) return '';
  if (d.length <= 3) return '($d';
  if (d.length <= 6) return '(${d.substring(0, 3)}) ${d.substring(3)}';
  return '(${d.substring(0, 3)}) ${d.substring(3, 6)}-${d.substring(6)}';
}

bool isValidPhone(String value) => RegExp(r'^\(\d{3}\) \d{3}-\d{4}$').hasMatch(value);

/// For display: older entries saved before formatting get cleaned up if they have 10 digits.
String displayPhone(String value) => phoneDigits(value).length == 10 ? formatPhone(value) : value;

/// tel: link for the phone app.
Uri phoneUri(String value) {
  final d = phoneDigits(value);
  return Uri(scheme: 'tel', path: d.length == 10 ? '+1$d' : value);
}

/// Reformats the text field on every keystroke and keeps the cursor at the end.
class PhoneInputFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    // Backspacing over a ")" or "-" would re-add it instantly, so drop a digit instead.
    var raw = newValue.text;
    final deleting = newValue.text.length < oldValue.text.length;
    if (deleting && phoneDigits(raw) == phoneDigits(oldValue.text)) {
      final d = phoneDigits(raw);
      raw = d.isEmpty ? '' : d.substring(0, d.length - 1);
    }
    final text = formatPhone(raw);
    return TextEditingValue(text: text, selection: TextSelection.collapsed(offset: text.length));
  }
}
