import 'package:alert_me_simple/services/alarm_audio_player.dart';
import 'package:alert_me_simple/utils/responsive_utils.dart';
import 'package:flutter/material.dart';
import 'package:alert_me_simple/screens/fcm.dart';

class AlertScreen extends StatefulWidget {
  const AlertScreen({super.key});

  @override
  State<AlertScreen> createState() => _AlertScreenState();
}

class _AlertScreenState extends State<AlertScreen> {
  final _player = AlarmAudioPlayer();
  AlertMode _selectedMode = AlertMode.forceRing;
  bool _isPlaying = false;

  Future<void> _play() async {
    if (_selectedMode == AlertMode.none) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('NONE mode only sends a notification — use the FCM trigger for that.'),
        ),
      );
      return;
    }
    setState(() => _isPlaying = true);
    await _player.play(
      mode: _selectedMode,
      message: 'Test critical alert',
      incidentId: 'test-${DateTime.now().millisecondsSinceEpoch}',
    );
    // For RING mode the service stops itself; reflect that after a delay
    if (_selectedMode == AlertMode.ring) {
      Future.delayed(const Duration(seconds: 15), () {
        if (mounted) setState(() => _isPlaying = false);
      });
    }
  }

  Future<void> _stop() async {
    await _player.stop();
    if (mounted) setState(() => _isPlaying = false);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    return Scaffold(
      backgroundColor: cs.surface,
      appBar: AppBar(
        title: const Text('Alert Tester'),
        backgroundColor: cs.surfaceContainerHigh,
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.info_outline),
            tooltip: 'FCM Token',
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (context) => const DeviceScreen()),
              );
            },
          ),
        ],
      ),
      body: SafeArea(
        child: Padding(
          padding: EdgeInsets.all(Responsive.padding(context)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ── Mode selector ─────────────────────────────────────────
              Text(
                'Alert Mode',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              SizedBox(height: Responsive.spacing(context) * 0.75),
              ...AlertMode.values.map((mode) => _ModeCard(
                    mode: mode,
                    isSelected: _selectedMode == mode,
                    onTap: () => setState(() => _selectedMode = mode),
                  )),

              const Spacer(),

              // ── Status indicator ──────────────────────────────────────
              if (_isPlaying)
                Container(
                  margin: EdgeInsets.only(bottom: Responsive.spacing(context)),
                  padding: const EdgeInsets.symmetric(
                      horizontal: 16, vertical: 10),
                  decoration: BoxDecoration(
                    color: Colors.red.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.red.shade300),
                  ),
                  child: Row(
                    children: [
                      const _PulsingDot(),
                      SizedBox(width: Responsive.spacing(context) * 0.5),
                      Text(
                        'Alarm active — tap Stop to silence',
                        style: TextStyle(
                          color: Colors.red.shade700,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),

              // ── Play / Stop buttons ───────────────────────────────────
              Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        padding: EdgeInsets.symmetric(
                          vertical: Responsive.spacing(context) * 1.2,
                        ),
                        backgroundColor:
                            _isPlaying ? Colors.grey : cs.primary,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      onPressed: _isPlaying ? null : _play,
                      icon: const Icon(Icons.play_arrow_rounded),
                      label: Text(
                        'Trigger Alert',
                        style: TextStyle(
                          fontSize: Responsive.bodyFontSize(context),
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                  SizedBox(width: Responsive.spacing(context)),
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        padding: EdgeInsets.symmetric(
                          vertical: Responsive.spacing(context) * 1.2,
                        ),
                        side: BorderSide(
                          color: _isPlaying ? Colors.red : cs.outline,
                          width: 2,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      onPressed: _stop,
                      icon: Icon(
                        Icons.stop_circle_outlined,
                        color: _isPlaying ? Colors.red : cs.onSurface,
                      ),
                      label: Text(
                        'Stop',
                        style: TextStyle(
                          fontSize: Responsive.bodyFontSize(context),
                          fontWeight: FontWeight.bold,
                          color: _isPlaying ? Colors.red : cs.onSurface,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── Mode selection card ──────────────────────────────────────────────────────

class _ModeCard extends StatelessWidget {
  const _ModeCard({
    required this.mode,
    required this.isSelected,
    required this.onTap,
  });

  final AlertMode mode;
  final bool isSelected;
  final VoidCallback onTap;

  IconData get _icon => switch (mode) {
        AlertMode.none => Icons.notifications_outlined,
        AlertMode.ring => Icons.alarm,
        AlertMode.forceRing => Icons.crisis_alert_rounded,
      };

  String get _description => switch (mode) {
        AlertMode.none =>
          'Shows a notification. No audio. Use for low-priority events.',
        AlertMode.ring =>
          'Rings the alarm 3 times then stops automatically.',
        AlertMode.forceRing =>
          'Rings continuously until the developer taps Acknowledge.',
      };

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: isSelected
              ? cs.primaryContainer
              : cs.surfaceContainerLow,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: isSelected ? cs.primary : Colors.transparent,
            width: 2,
          ),
        ),
        child: Row(
          children: [
            Icon(
              _icon,
              color: isSelected ? cs.primary : cs.onSurfaceVariant,
              size: 28,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    mode.label,
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: isSelected
                          ? cs.onPrimaryContainer
                          : cs.onSurface,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    _description,
                    style: TextStyle(
                      fontSize: 12,
                      color: isSelected
                          ? cs.onPrimaryContainer.withValues(alpha: 0.8)
                          : cs.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            if (isSelected)
              Icon(Icons.check_circle_rounded, color: cs.primary, size: 20),
          ],
        ),
      ),
    );
  }
}

// ─── Pulsing indicator ────────────────────────────────────────────────────────

class _PulsingDot extends StatefulWidget {
  const _PulsingDot();

  @override
  State<_PulsingDot> createState() => _PulsingDotState();
}

class _PulsingDotState extends State<_PulsingDot>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 700),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
        opacity: _ctrl,
        child: Container(
          width: 10,
          height: 10,
          decoration: const BoxDecoration(
            color: Colors.red,
            shape: BoxShape.circle,
          ),
        ),
      );
}
