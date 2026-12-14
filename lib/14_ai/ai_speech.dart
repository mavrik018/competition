/// Text-to-speech behind a small interface (device engine via `flutter_tts`
/// + a fake), and a [SpeakButton] that reads text aloud and stops on a
/// second tap. Pairs with speech-to-text in `13_smart_features/
/// voice_input.dart` for a full voice assistant (listen → AI → speak).
///
/// Uses the OS voices: no API key, no cost, works offline on most devices.
///
/// ```dart
/// final tts = ref.read(textToSpeechProvider);
/// await tts.speak(reply, language: 'en-US');
///
/// SpeakButton(text: message.text, tts: ref.read(textToSpeechProvider));
/// ```
///
/// **Platform setup.** Android 11+: add to AndroidManifest.xml inside
/// `<manifest>`:
/// `<queries><intent><action android:name="android.intent.action.TTS_SERVICE"/></intent></queries>`.
/// iOS/web/Windows: nothing.
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_tts/flutter_tts.dart';

abstract interface class TextToSpeech {
  /// Speaks [text]; completes when speech finishes (or is stopped). Blank
  /// text is ignored. Throws [StateError] when the engine fails.
  Future<void> speak(String text, {String? language, double rate = 0.5});

  Future<void> stop();
}

/// The OS speech engine. Device-only: not exercised by unit tests.
class DeviceTextToSpeech implements TextToSpeech {
  DeviceTextToSpeech([FlutterTts? tts]) : _tts = tts ?? FlutterTts();

  final FlutterTts _tts;
  bool _configured = false;

  @override
  Future<void> speak(String text, {String? language, double rate = 0.5}) async {
    final clean = text.trim();
    if (clean.isEmpty) return;
    if (!_configured) {
      await _tts.awaitSpeakCompletion(true);
      _configured = true;
    }
    if (language != null) await _tts.setLanguage(language);
    await _tts.setSpeechRate(rate);
    final result = await _tts.speak(clean);
    if (result != 1) throw StateError('Text-to-speech is not available');
  }

  @override
  Future<void> stop() async {
    await _tts.stop();
  }
}

/// A test/demo double that records what it was asked to say. **Not
/// production functionality** — nothing is spoken.
class FakeTextToSpeech implements TextToSpeech {
  FakeTextToSpeech({this.duration = const Duration(milliseconds: 300)});

  final Duration duration;
  final spoken = <String>[];
  Completer<void>? _current;

  @override
  Future<void> speak(String text, {String? language, double rate = 0.5}) async {
    if (text.trim().isEmpty) return;
    spoken.add(text.trim());
    final done = _current = Completer<void>();
    unawaited(
      Future<void>.delayed(duration).then((_) {
        if (!done.isCompleted) done.complete();
      }),
    );
    return done.future;
  }

  @override
  Future<void> stop() async {
    final current = _current;
    if (current != null && !current.isCompleted) current.complete();
  }
}

final textToSpeechProvider = Provider<TextToSpeech>(
  (ref) => DeviceTextToSpeech(),
);

/// A speaker icon that reads [text] aloud; tapping again stops it.
class SpeakButton extends StatefulWidget {
  const SpeakButton({
    super.key,
    required this.text,
    required this.tts,
    this.language,
    this.rate = 0.5,
  });

  final String text;
  final TextToSpeech tts;
  final String? language;
  final double rate;

  @override
  State<SpeakButton> createState() => _SpeakButtonState();
}

class _SpeakButtonState extends State<SpeakButton> {
  bool _speaking = false;

  Future<void> _toggle() async {
    if (_speaking) {
      await widget.tts.stop();
      if (mounted) setState(() => _speaking = false);
      return;
    }
    setState(() => _speaking = true);
    try {
      await widget.tts.speak(
        widget.text,
        language: widget.language,
        rate: widget.rate,
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          const SnackBar(content: Text('Speech is not available on this device.')),
        );
      }
    } finally {
      if (mounted) setState(() => _speaking = false);
    }
  }

  @override
  void dispose() {
    if (_speaking) unawaited(widget.tts.stop());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: _speaking ? 'Stop reading' : 'Read aloud',
    onPressed: widget.text.trim().isEmpty ? null : _toggle,
    icon: Icon(_speaking ? Icons.stop_circle_outlined : Icons.volume_up_outlined),
  );
}
