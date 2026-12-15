import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

const String kWorkerUrl = 'https://calm-tracker-api.sashastamarga.workers.dev';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const CalmTrackerApp());
}

class CalmTrackerApp extends StatelessWidget {
  const CalmTrackerApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Calm Tracker',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        scaffoldBackgroundColor: const Color(0xFFF6F7F9),
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF2F6F65),
          surface: Colors.white,
        ),
      ),
      home: const HomeScreen(),
    );
  }
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final TextEditingController _userIdController = TextEditingController();
  final TextEditingController _nameController = TextEditingController();
  bool _sending = false;
  String _lastStatus = 'Готовий до роботи';

  Future<void> _sendEvent(Map<String, dynamic> payload, String feedback) async {
    final userId = _userIdController.text.trim();
    if (userId.isEmpty) {
      setState(() => _lastStatus = 'Вкажи свій Telegram ID зверху');
      return;
    }

    setState(() {
      _sending = true;
      _lastStatus = 'Надсилаємо...';
    });

    try {
      final body = {
        ...payload,
        'userId': userId,
        if (_nameController.text.trim().isNotEmpty)
          'senderName': _nameController.text.trim(),
      };

      final res = await http.post(
        Uri.parse(kWorkerUrl),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode(body),
      );

      if (res.statusCode >= 200 && res.statusCode < 300) {
        setState(() => _lastStatus = feedback);
      } else {
        setState(() => _lastStatus = 'Помилка сервера (${res.statusCode})');
      }
    } catch (_) {
      setState(() => _lastStatus = 'Немає з’єднання з мережею');
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  void _openFullScreenSos() {
    HapticFeedback.heavyImpact();
    Navigator.of(context).push(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => SosAlertScreen(
          senderLabel: _nameController.text.trim().isNotEmpty
              ? _nameController.text.trim()
              : (_userIdController.text.trim().isNotEmpty
                  ? 'ID ${_userIdController.text.trim()}'
                  : 'Близька людина'),
          onSendSos: () => _sendEvent(
            {'type': 'silent_sos'},
            '🚨 Сигнал SOS надіслано',
          ),
        ),
      ),
    );
  }

  @override
  void dispose() {
    _userIdController.dispose();
    _nameController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Calm Tracker',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
        backgroundColor: Colors.transparent,
        elevation: 0,
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Профіль відправника',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _userIdController,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Твій Telegram ID',
                    hintText: 'Наприклад: 123456789',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _nameController,
                  decoration: const InputDecoration(
                    labelText: 'Як підписувати (необов’язково)',
                    hintText: 'Наприклад: Саша або Мама',
                    border: OutlineInputBorder(),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Швидкі відмітки',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed: _sending
                      ? null
                      : () => _sendEvent(
                            {
                              'type': 'status',
                              'label': '🏡 Я вдома',
                              'message': 'Я вже вдома, все добре',
                            },
                            '✅ Надіслано: Я вдома',
                          ),
                  icon: const Icon(Icons.home_rounded),
                  label: const Text('Я вдома'),
                ),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  onPressed: _sending
                      ? null
                      : () => _sendEvent(
                            {
                              'type': 'status',
                              'label': '🌿 Добрався/лася',
                              'message': 'Добрався/лася на місце, усе спокійно',
                            },
                            '✅ Надіслано: Добрався/лася',
                          ),
                  icon: const Icon(Icons.check_circle_outline),
                  label: const Text('Добрався/лася'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFB91C1C),
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 18),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
              ),
            ),
            onPressed: _openFullScreenSos,
            icon: const Icon(Icons.warning_amber_rounded, size: 28),
            label: const Text(
              'ПОВНОЕКРАННИЙ СИГНАЛ SOS',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
            ),
          ),
          const SizedBox(height: 14),
          Text(
            'Статус: $_lastStatus',
            textAlign: TextAlign.center,
            style: const TextStyle(color: Color(0xFF4B5563), fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }
}

class SosAlertScreen extends StatelessWidget {
  final String senderLabel;
  final Future<void> Function() onSendSos;

  const SosAlertScreen({
    super.key,
    required this.senderLabel,
    required this.onSendSos,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF991B1B),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.sos_rounded, color: Colors.white, size: 42),
                  SizedBox(width: 8),
                  Text(
                    'ТРИВОГА SOS',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 28,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 1.5,
                    ),
                  ),
                ],
              ),
              Column(
                children: [
                  const Icon(
                    Icons.notifications_active_rounded,
                    color: Colors.amberAccent,
                    size: 96,
                  ),
                  const SizedBox(height: 20),
                  Text(
                    'Відправник: $senderLabel',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 22,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 10),
                  const Text(
                    'Потрібна термінова увага або зв’язок!',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Color(0xFFFEE2E2),
                      fontSize: 17,
                    ),
                  ),
                  const SizedBox(height: 28),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: Colors.white,
                        foregroundColor: const Color(0xFF991B1B),
                        padding: const EdgeInsets.symmetric(vertical: 18),
                      ),
                      onPressed: () async {
                        await onSendSos();
                      },
                      child: const Text(
                        'ПІДТВЕРДИТИ ТА НАДІСЛАТИ SOS',
                        style: TextStyle(fontWeight: FontWeight.w900, fontSize: 15),
                      ),
                    ),
                  ),
                ],
              ),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.white,
                    side: const BorderSide(color: Colors.white70),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Закрити екран'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
