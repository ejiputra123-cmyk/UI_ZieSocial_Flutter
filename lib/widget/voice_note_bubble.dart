import 'dart:async';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:ziesocial/core/app_colors.dart';
import 'package:ziesocial/core/voice_note_service.dart';

class VoiceNoteBubble extends StatefulWidget {
  final int messageId;
  final String audioUrl;
  final int? durationSeconds;
  final bool isMe;

  const VoiceNoteBubble({
    super.key,
    required this.messageId,
    required this.audioUrl,
    this.durationSeconds,
    required this.isMe,
  });

  @override
  State<VoiceNoteBubble> createState() => _VoiceNoteBubbleState();
}

class _VoiceNoteBubbleState extends State<VoiceNoteBubble> {
  final AudioPlayer _player = AudioPlayer();

  bool _isPlaying = false;
  bool _isBuffering = false;
  bool _hasSource = false;
  Duration _position = Duration.zero;
  late Duration _totalDuration;
  double _playbackRate = 1.0;

  StreamSubscription<PlayerState>? _stateSub;
  StreamSubscription<Duration>? _positionSub;
  StreamSubscription<Duration>? _durationSub;
  StreamSubscription<void>? _completeSub;

  String get _playbackKey => 'vn_${widget.messageId}_${widget.audioUrl}';

  @override
  void initState() {
    super.initState();
    _totalDuration = Duration(seconds: widget.durationSeconds ?? 0);

    _stateSub = _player.onPlayerStateChanged.listen((state) {
      if (!mounted) return;
      setState(() {
        _isPlaying = state == PlayerState.playing;
        if (state == PlayerState.completed) {
          _hasSource = false;
        }
        if (state == PlayerState.playing ||
            state == PlayerState.paused ||
            state == PlayerState.stopped ||
            state == PlayerState.completed) {
          _isBuffering = false;
        }
      });
    });

    _positionSub = _player.onPositionChanged.listen((pos) {
      if (!mounted) return;
      setState(() => _position = pos);
    });

    _durationSub = _player.onDurationChanged.listen((dur) {
      if (!mounted || dur.inMilliseconds <= 0) return;
      setState(() => _totalDuration = dur);
    });

    _completeSub = _player.onPlayerComplete.listen((_) {
      if (!mounted) return;
      VoiceNotePlaybackCoordinator.instance.release(_playbackKey);
      setState(() {
        _isPlaying = false;
        _isBuffering = false;
        _hasSource = false;
        _position = Duration.zero;
      });
    });
  }

  void _pauseFromCoordinator() {
    if (_isPlaying) {
      _player.pause();
    }
  }

  Future<void> _togglePlayPause() async {
    try {
      if (_isPlaying) {
        await _player.pause();
        VoiceNotePlaybackCoordinator.instance.release(_playbackKey);
        return;
      }

      VoiceNotePlaybackCoordinator.instance.requestPlayback(
        _playbackKey,
        _pauseFromCoordinator,
      );

      setState(() => _isBuffering = true);
      final needsFreshPlay =
          !_hasSource ||
          _player.state == PlayerState.completed ||
          _player.state == PlayerState.stopped;

      if (needsFreshPlay) {
        await _player.play(UrlSource(widget.audioUrl));
        _hasSource = true;
      } else {
        await _player.resume();
      }

      if (_playbackRate != 1.0) {
        await _player.setPlaybackRate(_playbackRate);
      }

      if (mounted && _isBuffering) {
        setState(() => _isBuffering = false);
      }
    } catch (_) {
      VoiceNotePlaybackCoordinator.instance.release(_playbackKey);
      if (!mounted) return;
      setState(() {
        _isPlaying = false;
        _isBuffering = false;
        _hasSource = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Gagal memutar pesan suara.')),
      );
    }
  }

  Future<void> _cyclePlaybackRate() async {
    final nextRate = switch (_playbackRate) {
      1.0 => 1.5,
      1.5 => 2.0,
      _ => 1.0,
    };
    setState(() => _playbackRate = nextRate);
    if (_hasSource && _isPlaying) {
      try {
        await _player.setPlaybackRate(nextRate);
      } catch (_) {}
    }
  }

  Future<void> _seekTo(double valueMs) async {
    final target = Duration(milliseconds: valueMs.round());
    setState(() => _position = target);
    if (_hasSource) {
      try {
        await _player.seek(target);
      } catch (_) {}
    }
  }

  String _formatRateLabel(double rate) {
    if (rate == 1.0) return '1x';
    if (rate == 1.5) return '1.5x';
    return '2x';
  }

  @override
  void dispose() {
    VoiceNotePlaybackCoordinator.instance.release(_playbackKey);
    _stateSub?.cancel();
    _positionSub?.cancel();
    _durationSub?.cancel();
    _completeSub?.cancel();
    _player.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final maxMs = _totalDuration.inMilliseconds > 0
        ? _totalDuration.inMilliseconds.toDouble()
        : 1000.0;
    final currentMs = _position.inMilliseconds
        .toDouble()
        .clamp(0.0, maxMs)
        .toDouble();

    final Color buttonBg = widget.isMe
        ? Colors.white.withValues(alpha: 0.22)
        : const Color(0xFFEEF2FF);
    final Color iconColor = widget.isMe ? Colors.white : AppColors.primary;
    final Color primaryTextColor = widget.isMe
        ? Colors.white
        : const Color(0xFF1F2937);
    final Color secondaryTextColor = widget.isMe
        ? Colors.white.withValues(alpha: 0.85)
        : AppColors.secondary;
    final Color activeTrackColor = widget.isMe
        ? Colors.white
        : AppColors.primary;
    final Color inactiveTrackColor = widget.isMe
        ? Colors.white.withValues(alpha: 0.35)
        : const Color(0xFFD1D5DB);

    return SizedBox(
      width: 236,
      child: Row(
        children: [
          Semantics(
            button: true,
            label: _isPlaying ? 'Jeda pesan suara' : 'Putar pesan suara',
            child: Material(
              color: buttonBg,
              shape: const CircleBorder(),
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: _isBuffering ? null : _togglePlayPause,
                child: SizedBox(
                  width: 48,
                  height: 48,
                  child: Center(
                    child: _isBuffering
                        ? SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: iconColor,
                            ),
                          )
                        : Icon(
                            _isPlaying
                                ? Icons.pause_rounded
                                : Icons.play_arrow_rounded,
                            size: 26,
                            color: iconColor,
                          ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                SliderTheme(
                  data: SliderTheme.of(context).copyWith(
                    trackHeight: 3,
                    thumbShape: const RoundSliderThumbShape(
                      enabledThumbRadius: 6,
                    ),
                    overlayShape: const RoundSliderOverlayShape(
                      overlayRadius: 12,
                    ),
                    activeTrackColor: activeTrackColor,
                    inactiveTrackColor: inactiveTrackColor,
                    thumbColor: activeTrackColor,
                    overlayColor: activeTrackColor.withValues(alpha: 0.16),
                  ),
                  child: Slider(
                    value: currentMs,
                    min: 0.0,
                    max: maxMs,
                    onChanged: _hasSource ? _seekTo : null,
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        '${formatAudioDurationFromDuration(_position)} / ${formatAudioDurationFromDuration(_totalDuration)}',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                          color: secondaryTextColor,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                      Semantics(
                        button: true,
                        label:
                            'Kecepatan putar ${_formatRateLabel(_playbackRate)}',
                        child: GestureDetector(
                          onTap: _cyclePlaybackRate,
                          behavior: HitTestBehavior.opaque,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: widget.isMe
                                  ? Colors.white.withValues(alpha: 0.18)
                                  : const Color(0xFFF3F4F6),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              _formatRateLabel(_playbackRate),
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: primaryTextColor,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
