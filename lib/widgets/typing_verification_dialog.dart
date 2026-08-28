import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';

enum StyleRank {
  f('F', Color(0xFF757575), 0.0, 0.00),
  d('D', Color(0xFF8D6E63), 0.0, 0.15),
  c('C', Color(0xFF1976D2), 0.0, 0.30),
  b('B', Color(0xFF388E3C), 0.0, 0.50),
  a('A', Color(0xFFFBC02D), 0.0, 0.70),
  s('S', Color(0xFFF57C00), 0.8, 0.85),
  ss('SS', Color(0xFFE65100), 1.4, 0.95),
  sss('SSS', Color(0xFFD50000), 2.2, 1.0);

  final String label;
  final Color color;
  final double shakeIntensity;
  final double mercyChance;

  const StyleRank(
      this.label,
      this.color,
      this.shakeIntensity,
      this.mercyChance,
      );
}

class VerificationResult {
  final bool isCommitted;
  final bool isMercyTriggered;
  final StyleRank rank;
  final String verifiedSubstring;

  const VerificationResult({
    required this.isCommitted,
    required this.isMercyTriggered,
    required this.rank,
    required this.verifiedSubstring,
  });
}

class TypingVerificationDialog extends StatefulWidget {
  final String targetText;

  const TypingVerificationDialog({super.key, required this.targetText});

  @override
  State<TypingVerificationDialog> createState() =>
      _TypingVerificationDialogState();
}

class _TypingVerificationDialogState extends State<TypingVerificationDialog>
    with TickerProviderStateMixin {
  final TextEditingController _inputController = TextEditingController();
  final FocusNode _inputFocusNode = FocusNode();

  late final double _totalTime;
  late final ValueNotifier<double> _remainingTimeNotifier;
  Timer? _countdownTimer;
  Timer? _comboDecayTimer;

  String _currentInput = "";
  int _comboStreak = 0;
  double _meterEnergy = 1.0;
  int _idleMilliseconds = 0;
  StyleRank _currentRank = StyleRank.f;

  late final AnimationController _popController;
  late final Animation<double> _popScale;
  late final AnimationController _sparkController;
  late final AnimationController _glowPulseController;

  final Random _random = Random();

  @override
  void initState() {
    super.initState();
    _totalTime = 5.0 + (1.0 * widget.targetText.length);
    _remainingTimeNotifier = ValueNotifier<double>(_totalTime);

    _popController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 100),
    );
    _popScale = Tween<double>(begin: 1.0, end: 1.25).animate(
      CurvedAnimation(parent: _popController, curve: Curves.easeOutQuad),
    );

    _sparkController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 40),
    )..repeat();

    _glowPulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 800),
    )..repeat(reverse: true);

    _startCountdownTimer();
    _startMeterDecayLoop();
  }

  void _startCountdownTimer() {
    const tickMs = 33;
    _countdownTimer =
        Timer.periodic(const Duration(milliseconds: tickMs), (timer) {
          final updated = _remainingTimeNotifier.value - (tickMs / 1000.0);
          if (updated <= 0) {
            _countdownTimer?.cancel();
            _handleFailureOrMercy();
          } else {
            _remainingTimeNotifier.value = updated;
          }
        });
  }

  void _startMeterDecayLoop() {
    const decayTickMs = 25;
    _comboDecayTimer =
        Timer.periodic(const Duration(milliseconds: decayTickMs), (timer) {
          if (!mounted) return;
          setState(() {
            _idleMilliseconds += decayTickMs;
            final idleSeconds = _idleMilliseconds / 1000.0;
            final decayStep = 0.032 * exp(idleSeconds * 2.8);

            if (_meterEnergy > 0) {
              _meterEnergy = (_meterEnergy - decayStep).clamp(0.0, 1.0);
            } else if (_comboStreak > 0) {
              _comboStreak = (_comboStreak - 2).clamp(0, 1000);
              _updateRank();
              _meterEnergy = 0.35;
              _idleMilliseconds = (_idleMilliseconds * 0.7).toInt();
            }
          });
        });
  }

  void _updateRank() {
    if (_comboStreak >= 30) {
      _currentRank = StyleRank.sss;
    } else if (_comboStreak >= 22) {
      _currentRank = StyleRank.ss;
    } else if (_comboStreak >= 16) {
      _currentRank = StyleRank.s;
    } else if (_comboStreak >= 11) {
      _currentRank = StyleRank.a;
    } else if (_comboStreak >= 7) {
      _currentRank = StyleRank.b;
    } else if (_comboStreak >= 4) {
      _currentRank = StyleRank.c;
    } else if (_comboStreak >= 2) {
      _currentRank = StyleRank.d;
    } else {
      _currentRank = StyleRank.f;
    }
  }

  void _handleFailureOrMercy() {
    _countdownTimer?.cancel();
    _comboDecayTimer?.cancel();

    final roll = _random.nextDouble();
    // Mercy is active if RNG passes AND at least one character was typed
    final bool isSavedByMercy =
        _currentInput.isNotEmpty && (roll < _currentRank.mercyChance);

    if (mounted) {
      Navigator.of(context).pop(
        VerificationResult(
          isCommitted: isSavedByMercy,
          isMercyTriggered: isSavedByMercy,
          rank: _currentRank,
          verifiedSubstring: isSavedByMercy ? _currentInput : '',
        ),
      );
    }
  }

  void _onInputChanged(String value) {
    if (!widget.targetText.startsWith(value)) {
      _handleFailureOrMercy();
      return;
    }

    setState(() {
      if (value.length > _currentInput.length) {
        _comboStreak += (value.length - _currentInput.length);
        _meterEnergy = 1.0;
        _idleMilliseconds = 0;
        _updateRank();
        _popController.forward(from: 0.0);
      }
      _currentInput = value;
    });

    if (value == widget.targetText) {
      _countdownTimer?.cancel();
      _comboDecayTimer?.cancel();
      Navigator.of(context).pop(
        VerificationResult(
          isCommitted: true,
          isMercyTriggered: false,
          rank: _currentRank,
          verifiedSubstring: widget.targetText,
        ),
      );
    }
  }

  @override
  void dispose() {
    _countdownTimer?.cancel();
    _comboDecayTimer?.cancel();
    _remainingTimeNotifier.dispose();
    _popController.dispose();
    _sparkController.dispose();
    _glowPulseController.dispose();
    _inputController.dispose();
    _inputFocusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: Color(0xFFD0D7DE), width: 1.2),
      ),
      child: Container(
        width: 620,
        padding: const EdgeInsets.all(22.0),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildHeader(),
            const SizedBox(height: 10),
            _buildRemainingTimeProgress(),
            const SizedBox(height: 16),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    children: [
                      _buildTargetPreview(),
                      const SizedBox(height: 12),
                      _buildVerificationField(),
                    ],
                  ),
                ),
                const SizedBox(width: 14),
                _buildSideComboPanel(),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Row(
          children: [
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: const Color(0xFFFFF3E0),
                borderRadius: BorderRadius.circular(6),
              ),
              child: const Icon(Icons.shield_outlined,
                  color: Color(0xFFE65100), size: 18),
            ),
            const SizedBox(width: 8),
            Text(
              'TYPE VERIFICATION (${widget.targetText.length} CHARS)',
              style: const TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 13,
                color: Color(0xFF202124),
                letterSpacing: 0.5,
              ),
            ),
          ],
        ),
        ValueListenableBuilder<double>(
          valueListenable: _remainingTimeNotifier,
          builder: (context, remaining, _) {
            final isUrgent = (remaining / _totalTime) < 0.3;
            return Text(
              '${remaining.toStringAsFixed(1)}s',
              style: TextStyle(
                fontFamily: 'monospace',
                fontWeight: FontWeight.w700,
                fontSize: 15,
                color: isUrgent ? const Color(0xFFD32F2F) : const Color(0xFF5F6368),
              ),
            );
          },
        ),
      ],
    );
  }

  Widget _buildRemainingTimeProgress() {
    return ValueListenableBuilder<double>(
      valueListenable: _remainingTimeNotifier,
      builder: (context, remaining, _) {
        final progress = (remaining / _totalTime).clamp(0.0, 1.0);
        final isUrgent = progress < 0.3;

        return ClipRRect(
          borderRadius: BorderRadius.circular(3),
          child: LinearProgressIndicator(
            value: progress,
            minHeight: 4,
            backgroundColor: const Color(0xFFF1F3F4),
            valueColor: AlwaysStoppedAnimation<Color>(
              isUrgent ? const Color(0xFFD32F2F) : const Color(0xFFE65100),
            ),
          ),
        );
      },
    );
  }

  Widget _buildSideComboPanel() {
    final intensity = _currentRank.shakeIntensity;

    return AnimatedBuilder(
      animation: Listenable.merge([
        _sparkController,
        _popController,
        _glowPulseController,
      ]),
      builder: (context, child) {
        final double offsetX = intensity > 0
            ? (_random.nextDouble() * 2 - 1) * intensity
            : 0.0;
        final double offsetY = intensity > 0
            ? (_random.nextDouble() * 2 - 1) * (intensity * 0.7)
            : 0.0;

        final glowFactor = _glowPulseController.value;
        final bool isHighRank = _comboStreak >= 16;

        final List<Shadow> letterGlow = isHighRank
            ? [
          Shadow(
            color: _currentRank.color.withOpacity(0.85),
            blurRadius: 4.0 + (3.0 * glowFactor),
          ),
          Shadow(
            color: _currentRank.color.withOpacity(0.65 * glowFactor + 0.2),
            blurRadius: 12.0 + (8.0 * glowFactor),
          ),
          Shadow(
            color: _currentRank.color.withOpacity(0.35 * glowFactor),
            blurRadius: 22.0 + (10.0 * glowFactor),
          ),
        ]
            : [
          Shadow(
            color: _currentRank.color.withOpacity(0.3),
            blurRadius: 4.0,
          )
        ];

        return Transform.translate(
          offset: Offset(offsetX, offsetY),
          child: Container(
            width: 112,
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
            decoration: BoxDecoration(
              color: const Color(0xFFFAFAFA),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: const Color(0xFFE0E0E0),
                width: 1.0,
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'RANK',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                    color: Colors.grey.shade600,
                    letterSpacing: 1.0,
                  ),
                ),
                Transform.scale(
                  scale: _popScale.value,
                  child: Text(
                    _currentRank.label,
                    style: TextStyle(
                      fontSize: 30,
                      fontWeight: FontWeight.w900,
                      color: _currentRank.color,
                      fontFamily: 'monospace',
                      shadows: letterGlow,
                    ),
                  ),
                ),
                Transform.scale(
                  scale: _popScale.value,
                  child: Text(
                    '${_comboStreak}x',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: _currentRank.color,
                      fontFamily: 'monospace',
                      shadows: isHighRank
                          ? [
                        Shadow(
                          color: _currentRank.color.withOpacity(0.7 * glowFactor),
                          blurRadius: 6.0,
                        ),
                      ]
                          : null,
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: _currentRank.color.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    '${(_currentRank.mercyChance * 100).toInt()}% SAVE',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                      color: _currentRank.color,
                      fontFamily: 'monospace',
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                CustomPaint(
                  size: const Size(84, 24),
                  painter: SparkingFusePainter(
                    energy: _meterEnergy,
                    rankColor: _currentRank.color,
                    random: _random,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildTargetPreview() {
    return Container(
      constraints: const BoxConstraints(minHeight: 80, maxHeight: 120),
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFF8F9FA),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFFD0D7DE)),
      ),
      child: SingleChildScrollView(
        child: RichText(
          text: TextSpan(
            style: const TextStyle(
              fontFamily: 'monospace',
              fontSize: 14,
              height: 1.4,
            ),
            children: List.generate(widget.targetText.length, (index) {
              final isTyped = index < _currentInput.length;
              final isNext = index == _currentInput.length;

              Color color = const Color(0xFF9AA0A6);
              Color? bgColor;

              if (isTyped) {
                color = const Color(0xFFE65100);
              } else if (isNext) {
                color = const Color(0xFF202124);
                bgColor = const Color(0xFFFFE0B2);
              }

              return TextSpan(
                text: widget.targetText[index],
                style: TextStyle(
                  color: color,
                  backgroundColor: bgColor,
                  fontWeight:
                  isTyped || isNext ? FontWeight.bold : FontWeight.normal,
                ),
              );
            }),
          ),
        ),
      ),
    );
  }

  Widget _buildVerificationField() {
    return TextField(
      controller: _inputController,
      focusNode: _inputFocusNode,
      autofocus: true,
      autocorrect: false,
      enableSuggestions: false,
      keyboardType: TextInputType.visiblePassword,
      style: const TextStyle(
        fontFamily: 'monospace',
        color: Color(0xFF202124),
        fontSize: 14,
      ),
      decoration: InputDecoration(
        filled: true,
        fillColor: const Color(0xFFF1F3F4),
        hintText: 'Retype above to verify...',
        hintStyle: const TextStyle(color: Color(0xFF9AA0A6), fontSize: 12),
        contentPadding:
        const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(color: Color(0xFFE65100), width: 1.8),
        ),
      ),
      onChanged: _onInputChanged,
    );
  }
}

class SparkingFusePainter extends CustomPainter {
  final double energy;
  final Color rankColor;
  final Random random;

  SparkingFusePainter({
    required this.energy,
    required this.rankColor,
    required this.random,
  });

  @override
  void paint(Canvas canvas, Size size) {
    const barHeight = 6.0;
    final barY = size.height / 2 - barHeight / 2;

    final trackPaint = Paint()
      ..color = const Color(0xFFE5E7EB)
      ..style = PaintingStyle.fill;
    final trackRRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(0, barY, size.width, barHeight),
      const Radius.circular(3),
    );
    canvas.drawRRect(trackRRect, trackPaint);

    if (energy <= 0) return;

    final fillWidth = size.width * energy;

    final fillPaint = Paint()
      ..shader = LinearGradient(
        colors: [rankColor.withOpacity(0.5), rankColor],
      ).createShader(Rect.fromLTWH(0, barY, fillWidth, barHeight))
      ..style = PaintingStyle.fill;

    final fillRRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(0, barY, fillWidth, barHeight),
      const Radius.circular(3),
    );
    canvas.drawRRect(fillRRect, fillPaint);

    final sparkHeadX = fillWidth;
    final sparkHeadY = size.height / 2;

    final coreGlowPaint = Paint()
      ..color = const Color(0xFFFFE082).withOpacity(0.9)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4);
    canvas.drawCircle(Offset(sparkHeadX, sparkHeadY), 4.5, coreGlowPaint);

    final sparkPaint = Paint()..style = PaintingStyle.fill;

    for (int i = 0; i < 6; i++) {
      final double distance = random.nextDouble() * 11 + 3;
      final double angle = (random.nextDouble() * pi) - (pi / 2);
      final double px = sparkHeadX + cos(angle) * distance;
      final double py = sparkHeadY + sin(angle) * distance;
      final double sparkSize = random.nextDouble() * 1.8 + 0.6;

      sparkPaint.color = i % 2 == 0
          ? const Color(0xFFFFEB3B).withOpacity(random.nextDouble() * 0.8 + 0.2)
          : const Color(0xFFFF3D00).withOpacity(random.nextDouble() * 0.8 + 0.2);

      canvas.drawCircle(Offset(px, py), sparkSize, sparkPaint);
    }
  }

  @override
  bool shouldRepaint(covariant SparkingFusePainter oldDelegate) => true;
}