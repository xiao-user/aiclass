import 'dart:async';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/widgets.dart';
import 'package:record/record.dart';

import '../../../design_system/design_system.dart';
import '../../../l10n/l10n.dart';
import '../data/voice_transcription.dart';

enum _Phase {
  preparing,
  recording,
  transcribing,
  permissionDenied,
  recordingFailed,
  interrupted,
  noSpeech,
  transcriptionFailed,
}

class VoiceInputDialog extends StatefulWidget {
  const VoiceInputDialog({
    super.key,
    required this.createRecorder,
    required this.transcription,
  });

  final AudioRecorder Function() createRecorder;
  final VoiceTranscription transcription;

  @override
  State<VoiceInputDialog> createState() => _VoiceInputDialogState();
}

class _VoiceInputDialogState extends State<VoiceInputDialog>
    with WidgetsBindingObserver {
  final _pcm = BytesBuilder(copy: false);
  final _drained = Completer<void>();
  final _upload = CancelToken();
  AudioRecorder? _recorder;
  StreamSubscription<Uint8List>? _chunks;
  StreamSubscription<RecordState>? _states;
  Timer? _limit;
  Uint8List? _retryAudio;
  var _phase = _Phase.preparing;
  var _closed = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_start());
  }

  Future<void> _start() async {
    try {
      final recorder = _recorder = widget.createRecorder();
      final granted = await recorder.hasPermission();
      if (_closed || _phase != _Phase.preparing) return;
      if (!granted) {
        _fail(_Phase.permissionDenied);
        return;
      }
      _states = recorder.onStateChanged().listen((state) {
        if (state != RecordState.record) _recordingInterrupted();
      }, onError: (Object error) => _recordingInterrupted());
      final stream = await recorder.startStream(
        const RecordConfig(
          encoder: AudioEncoder.pcm16bits,
          sampleRate: VoiceTranscription.sampleRate,
          numChannels: 1,
        ),
      );
      if (_closed || _phase != _Phase.preparing) return;
      setState(() => _phase = _Phase.recording);
      _chunks = stream.listen(
        _addChunk,
        onError: (Object error) => _recordingInterrupted(),
        onDone: () {
          _completeDrain();
          _recordingInterrupted();
        },
      );
      _limit = Timer(VoiceTranscription.maxDuration, _finish);
    } catch (_) {
      if (_phase == _Phase.preparing) _fail(_Phase.recordingFailed);
    }
  }

  void _addChunk(Uint8List bytes) {
    final remaining = VoiceTranscription.maxPcmBytes - _pcm.length;
    if (remaining <= 0) return;
    _pcm.add(
      bytes.length <= remaining
          ? bytes
          : Uint8List.sublistView(bytes, 0, remaining),
    );
    if (_pcm.length == VoiceTranscription.maxPcmBytes) unawaited(_finish());
  }

  Future<void> _finish() async {
    final recorder = _recorder;
    if (_closed || _phase != _Phase.recording || recorder == null) return;
    setState(() => _phase = _Phase.transcribing);
    _limit?.cancel();
    try {
      await recorder.stop();
      await _drained.future.timeout(const Duration(seconds: 2));
    } catch (_) {
      if (_phase == _Phase.transcribing) _fail(_Phase.recordingFailed);
      return;
    }
    if (_closed || _phase != _Phase.transcribing) return;
    final audio = _pcm.takeBytes();
    unawaited(_releaseRecorder());
    if (audio.length < 2) {
      _fail(_Phase.noSpeech);
      return;
    }
    await _transcribe(Uint8List.sublistView(audio, 0, audio.length & ~1));
  }

  Future<void> _transcribe(Uint8List audio) async {
    try {
      final text = await widget.transcription.transcribe(audio, _upload);
      if (!mounted || _closed || _phase != _Phase.transcribing) return;
      if (text.isEmpty) {
        _fail(_Phase.noSpeech);
        return;
      }
      _close();
      Navigator.of(context).pop(text);
    } catch (_) {
      if (_closed || _phase != _Phase.transcribing) return;
      setState(() {
        _retryAudio = audio;
        _phase = _Phase.transcriptionFailed;
      });
    }
  }

  void _retry(Uint8List audio) {
    if (_closed || _phase != _Phase.transcriptionFailed) return;
    setState(() {
      _retryAudio = null;
      _phase = _Phase.transcribing;
    });
    unawaited(_transcribe(audio));
  }

  void _completeDrain() {
    if (!_drained.isCompleted) _drained.complete();
  }

  void _recordingInterrupted() {
    if (_phase == _Phase.preparing || _phase == _Phase.recording) {
      _fail(_Phase.interrupted);
    }
  }

  void _fail(_Phase phase) {
    if (_closed) return;
    setState(() => _phase = phase);
    _pcm.clear();
    _retryAudio = null;
    _limit?.cancel();
    unawaited(_releaseRecorder());
  }

  Future<void> _releaseRecorder() async {
    final recorder = _recorder;
    _recorder = null;
    if (recorder == null) return;
    _completeDrain();
    await _chunks?.cancel();
    await _states?.cancel();
    try {
      await recorder.dispose();
    } on Exception {
      // A native recorder can already be gone after an interruption.
    }
  }

  void _close() {
    if (_closed) return;
    _closed = true;
    _upload.cancel();
    _pcm.clear();
    _retryAudio = null;
    _limit?.cancel();
    unawaited(_releaseRecorder());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if ((state == AppLifecycleState.inactive && _phase == _Phase.recording) ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      _upload.cancel();
      _fail(_Phase.interrupted);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final audio = _retryAudio;
    return PopScope<String>(
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) _close();
      },
      child: AppDialog(
        title: l10n.askVoiceInput,
        message: switch (_phase) {
          _Phase.preparing => l10n.askVoicePreparing,
          _Phase.recording => l10n.askVoiceRecording,
          _Phase.transcribing => l10n.askVoiceTranscribing,
          _Phase.permissionDenied => l10n.askVoicePermission,
          _Phase.recordingFailed => l10n.askVoiceRecordingFailed,
          _Phase.interrupted => l10n.askVoiceInterrupted,
          _Phase.noSpeech => l10n.askVoiceNoSpeech,
          _Phase.transcriptionFailed => l10n.askVoiceTranscriptionFailed,
        },
        actions: [
          AppButton.secondary(
            label: l10n.commonCancel,
            onPressed: () {
              _close();
              Navigator.of(context).pop();
            },
          ),
          if (_phase == _Phase.recording)
            AppButton.primary(label: l10n.askVoiceFinish, onPressed: _finish),
          if (_phase == _Phase.transcriptionFailed && audio != null)
            AppButton.primary(
              label: l10n.commonRetry,
              onPressed: () => _retry(audio),
            ),
        ],
      ),
    );
  }
}
