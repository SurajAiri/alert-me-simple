import 'package:alert_me_simple/services/notification_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class DeviceScreen extends StatefulWidget {
  const DeviceScreen({super.key});

  @override
  State<DeviceScreen> createState() => _DeviceScreenState();
}

class _DeviceScreenState extends State<DeviceScreen> {
  String fcmToken = "Fetching...";
  bool isLoading = true;

  @override
  void initState() {
    super.initState();
    _fetchToken();
  }

  Future<void> _fetchToken() async {
    setState(() {
      isLoading = true;
    });
    try {
      final token = await NotificationService.getDeviceToken();
      setState(() {
        fcmToken = token;
        isLoading = false;
      });
    } catch (e) {
      setState(() {
        fcmToken = "Error fetching token";
        isLoading = false;
      });
    }
  }

  Future<void> _copyToClipboard() async {
    if (fcmToken != "Fetching..." && fcmToken != "Error fetching token") {
      await Clipboard.setData(ClipboardData(text: fcmToken));
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('FCM Token copied to clipboard')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    return Scaffold(
      backgroundColor: cs.surface,
      appBar: AppBar(
        title: const Text('Device Info'),
        backgroundColor: cs.surfaceContainerHigh,
        elevation: 0,
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Icon(
                Icons.perm_device_information_rounded,
                size: 80,
                color: cs.primary,
              ),
              const SizedBox(height: 24),
              Text(
                'FCM Token',
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: cs.onSurface,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: cs.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: cs.outlineVariant),
                ),
                child: isLoading
                    ? const Center(child: CircularProgressIndicator())
                    : SelectableText(
                        fcmToken,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: cs.onSurfaceVariant,
                        ),
                        textAlign: TextAlign.center,
                      ),
              ),
              const SizedBox(height: 24),
              FilledButton.icon(
                onPressed: (isLoading || fcmToken == "Error fetching token")
                    ? null
                    : _copyToClipboard,
                icon: const Icon(Icons.copy),
                label: const Text('Copy Token'),
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              OutlinedButton.icon(
                onPressed: isLoading ? null : _fetchToken,
                icon: const Icon(Icons.refresh),
                label: const Text('Refresh Token'),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
