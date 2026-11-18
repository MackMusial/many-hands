// Voice-to-text for any text box (Phase 4).
//
// The phone's own speech recognizer does the work (Google's on Android,
// Apple's on iOS) through the speech_to_text plugin, so no API key or server
// is involved and nothing extra is stored.
//
// A phone has one microphone, so there is ONE shared VoiceInput for the whole
// app. It remembers which text box is listening, and that box shows a red mic.
// It's a ChangeNotifier, so mic buttons rebuild when listening starts or stops.
import 'package:flutter/material.dart';
import 'package:speech_to_text/speech_recognition_error.dart';
import 'package:speech_to_text/speech_recognition_result.dart';
import 'package:speech_to_text/speech_to_text.dart';

/// How a field uses voice: not at all, free sentences, or short search terms.
enum VoiceMode { none, dictation, search }

class VoiceInput extends ChangeNotifier {
  VoiceInput._();
  static final instance = VoiceInput._();

  final _speech = SpeechToText();
  bool _ready = false;

  /// The text box currently receiving speech, or null.
  TextEditingController? _target;

  /// What was already typed before listening started; speech is added after it.
  String _before = '';

  /// A message for the field that was listening when something went wrong.
  ({TextEditingController target, String message})? problem;

  bool isListeningTo(TextEditingController c) => identical(_target, c);

  Future<void> toggle(TextEditingController controller, VoiceMode mode) =>
      isListeningTo(controller) ? stop() : start(controller, mode);

  Future<void> start(TextEditingController controller, VoiceMode mode) async {
    if (_target != null) await stop();
    if (!_ready) {
      // The first call shows the system "Allow microphone?" prompt.
      _ready = await _speech.initialize(
        onStatus: _onStatus,
        onError: _onError,
        // No Bluetooth headset support means no extra "Nearby devices" permission.
        options: [SpeechToText.androidNoBluetooth],
      );
      if (!_ready) {
        _report(controller, 'Voice input needs microphone permission. You can allow it in the phone\'s Settings.');
        return;
      }
    }
    _target = controller;
    _before = controller.text.trimRight();
    notifyListeners();
    await _speech.listen(
      onResult: _onResult,
      listenOptions: SpeechListenOptions(
        partialResults: true, // show words as they're spoken, not only at the end
        listenMode: mode == VoiceMode.search ? ListenMode.search : ListenMode.dictation,
        autoPunctuation: mode == VoiceMode.dictation,
        cancelOnError: true,
        listenFor: const Duration(seconds: 60),
        pauseFor: const Duration(seconds: 4), // stop after 4 s of silence
      ),
    );
  }

  Future<void> stop() async {
    if (_target == null) return;
    _target = null;
    notifyListeners();
    await _speech.stop();
  }

  void _onResult(SpeechRecognitionResult result) {
    final target = _target;
    if (target == null) return;
    var words = result.recognizedWords.trim();
    if (words.isEmpty) return;
    if (_before.isEmpty) words = words[0].toUpperCase() + words.substring(1);
    final text = _before.isEmpty ? words : '$_before $words';
    // Setting .value (not just .text) also moves the cursor to the end.
    target.value = TextEditingValue(text: text, selection: TextSelection.collapsed(offset: text.length));
    if (result.finalResult) _before = text;
  }

  void _onStatus(String status) {
    // 'done' / 'notListening' arrive when the recognizer stops by itself (silence or time limit).
    if ((status == SpeechToText.doneStatus || status == SpeechToText.notListeningStatus) && _target != null) {
      _target = null;
      notifyListeners();
    }
  }

  void _onError(SpeechRecognitionError error) {
    final target = _target;
    _target = null;
    if (target == null) return notifyListeners();
    final message = switch (error.errorMsg) {
      'error_no_match' || 'error_speech_timeout' => "Didn't catch that. Tap the mic and try again.",
      'error_network' || 'error_network_timeout' || 'error_server_disconnected' =>
        'Voice input needs an internet connection on this phone.',
      'error_permission' || 'error_insufficient_permissions' =>
        'Voice input needs microphone permission. You can allow it in the phone\'s Settings.',
      _ => 'Voice input stopped (${error.errorMsg}). Try again.',
    };
    _report(target, message);
  }

  void _report(TextEditingController target, String message) {
    problem = (target: target, message: message);
    notifyListeners();
  }
}
