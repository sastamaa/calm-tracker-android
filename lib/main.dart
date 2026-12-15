import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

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
        scaffoldBackgroundColor: const Color(0xFFF4F6F5),
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF2F6F65),
          surface: Colors.white,
        ),
      ),
      home: const CalmHomeShell(),
    );
  }
}

class StatusItem {
  final String emoji;
  final String title;
  final String message;

  const StatusItem({
    required this.emoji,
    required this.title,
    required this.message,
  });

  Map<String, dynamic> toJson() => {
        'emoji': emoji,
        'title': title,
        'message': message,
      };

  factory StatusItem.fromJson(Map<String, dynamic> json) => StatusItem(
        emoji: (json['emoji'] ?? '🌿').toString(),
        title: (json['title'] ?? 'Статус').toString(),
        message: (json['message'] ?? 'Усе добре').toString(),
      );
}

class TrustedContact {
  final String id;
  final String name;

  const TrustedContact({
    required this.id,
    required this.name,
  });

  TrustedContact copyWith({String? id, String? name}) => TrustedContact(
        id: id ?? this.id,
        name: name ?? this.name,
      );

  Map<String, dynamic> toJson() => {'id': id, 'name': name};

  factory TrustedContact.fromJson(Map<String, dynamic> json) => TrustedContact(
        id: (json['id'] ?? '').toString(),
        name: (json['name'] ?? 'Близька людина').toString(),
      );
}

class InboxEventItem {
  final String id;
  final String type;
  final bool isAlert;
  final String senderName;
  final String title;
  final String message;
  final int createdAt;

  const InboxEventItem({
    required this.id,
    required this.type,
    required this.isAlert,
    required this.senderName,
    required this.title,
    required this.message,
    required this.createdAt,
  });

  factory InboxEventItem.fromJson(Map<String, dynamic> json) => InboxEventItem(
        id: (json['id'] ?? '').toString(),
        type: (json['type'] ?? 'status').toString(),
        isAlert: json['isAlert'] == true || json['type'] == 'silent_sos',
        senderName: (json['senderName'] ?? 'Близька людина').toString(),
        title: (json['title'] ?? 'Подія').toString(),
        message: (json['message'] ?? '').toString(),
        createdAt: (json['createdAt'] as num?)?.toInt() ?? 0,
      );
}

class CalmHomeShell extends StatefulWidget {
  const CalmHomeShell({super.key});

  @override
  State<CalmHomeShell> createState() => _CalmHomeShellState();
}

class _CalmHomeShellState extends State<CalmHomeShell> with WidgetsBindingObserver {
  int _tabIndex = 0;

  // Профіль користувача
  String _deviceId = '';
  String _userName = 'Я';

  // Вкладка 1: Статуси та вхідні
  List<StatusItem> _statuses = const [
    StatusItem(emoji: '🏡', title: 'Я вдома', message: 'Я вже вдома, все добре'),
    StatusItem(emoji: '🌿', title: 'Добрався/лася', message: 'Добрався/лася на місце, усе спокійно'),
    StatusItem(emoji: '🚶‍♀️', title: 'У дорозі', message: 'Вийшов/вийшла, тримаю зв’язок'),
    StatusItem(emoji: '☕️', title: 'Все спокійно', message: 'На зв’язку, усе гаразд'),
  ];
  List<InboxEventItem> _inboxEvents = [];
  String _lastSeenEventId = '';
  bool _sosDialogOpen = false;
  bool _sending = false;
  String _lastBanner = 'Готовий до відправки відміток';

  // Вкладка 2: Таймер прогулянки
  int _selectedMins = 15;
  int _totalSeconds = 15 * 60;
  int _remainingSeconds = 15 * 60;
  bool _timerRunning = false;
  bool _timerExpiredCheck = false;
  Timer? _ticker;
  Timer? _inboxPoller;

  // Вкладка 3: Близькі та 6-значний код
  String? _generatedCode;
  final TextEditingController _joinCodeController = TextEditingController();
  final TextEditingController _nameController = TextEditingController();
  List<TrustedContact> _contacts = [];
  String _linkStatus = '';

  // Вкладка 4: Щоденна звичка
  bool _checkedToday = false;
  String _lastCheckDate = '';
  String _dailyReminderMode = 'Раз на день (ввечері)';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadState().then((_) {
      _pollInbox();
      _syncServerContacts();
    });
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) => _onTick());
    _inboxPoller = Timer.periodic(const Duration(seconds: 6), (_) => _pollInbox());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _ticker?.cancel();
    _inboxPoller?.cancel();
    _joinCodeController.dispose();
    _nameController.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _pollInbox();
      _syncServerContacts();
    }
  }

  String _todayKey() {
    final now = DateTime.now();
    return '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
  }

  Future<void> _loadState() async {
    final prefs = await SharedPreferences.getInstance();

    var devId = prefs.getString('calm_device_id') ?? '';
    if (devId.isEmpty) {
      final randNum = 100000 + Random().nextInt(900000);
      devId = 'dev_$randNum';
      await prefs.setString('calm_device_id', devId);
    }

    final savedName = prefs.getString('calm_user_name') ?? 'Я';
    final rawStatuses = prefs.getString('calm_statuses');
    final rawContacts = prefs.getString('calm_contacts');
    final reminderMode = prefs.getString('calm_reminder_mode') ?? 'Раз на день (ввечері)';
    final lastDate = prefs.getString('calm_last_check_date') ?? '';
    final lastSeenId = prefs.getString('calm_last_seen_event_id') ?? '';

    List<StatusItem> loadedStatuses = _statuses;
    if (rawStatuses != null && rawStatuses.isNotEmpty) {
      try {
        final decoded = jsonDecode(rawStatuses) as List<dynamic>;
        if (decoded.isNotEmpty) {
          loadedStatuses = decoded
              .map((e) => StatusItem.fromJson(Map<String, dynamic>.from(e as Map)))
              .toList();
        }
      } catch (_) {}
    }

    List<TrustedContact> loadedContacts = [];
    if (rawContacts != null && rawContacts.isNotEmpty) {
      try {
        final decoded = jsonDecode(rawContacts) as List<dynamic>;
        loadedContacts = decoded
            .map((e) => TrustedContact.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList();
      } catch (_) {}
    }

    if (!mounted) return;
    setState(() {
      _deviceId = devId;
      _userName = savedName;
      _nameController.text = savedName;
      _statuses = loadedStatuses;
      _contacts = loadedContacts;
      _dailyReminderMode = reminderMode;
      _lastCheckDate = lastDate;
      _checkedToday = lastDate == _todayKey();
      _lastSeenEventId = lastSeenId;
    });
  }

  Future<void> _syncServerContacts() async {
    if (_deviceId.isEmpty) return;
    try {
      final res = await http.get(Uri.parse('$kWorkerUrl/contacts?userId=$_deviceId'));
      if (res.statusCode >= 200 && res.statusCode < 300) {
        final decoded = jsonDecode(res.body);
        if (decoded is Map && decoded['contacts'] is List) {
          final serverList = (decoded['contacts'] as List)
              .map((item) => TrustedContact(
                    id: (item['chatId'] ?? '').toString(),
                    name: (item['name'] ?? 'Близька людина').toString(),
                  ))
              .where((c) => c.id.isNotEmpty)
              .toList();

          if (serverList.isNotEmpty && mounted) {
            // Зберігаємо локальні перейменування, якщо вони вже задані
            final localMap = {for (final c in _contacts) c.id: c.name};
            final merged = serverList.map((c) {
              final localName = localMap[c.id];
              if (localName != null && localName.isNotEmpty && !localName.startsWith('ID ')) {
                return c.copyWith(name: localName);
              }
              return c;
            }).toList();

            setState(() => _contacts = merged);
            await _saveContacts();
          }
        }
      }
    } catch (_) {}
  }

  Future<void> _pollInbox() async {
    if (_deviceId.isEmpty) return;
    try {
      final res = await http.get(Uri.parse('$kWorkerUrl/inbox?userId=$_deviceId'));
      if (res.statusCode < 200 || res.statusCode >= 300) return;

      final decoded = jsonDecode(res.body);
      if (decoded is! Map || decoded['events'] is! List) return;

      final events = (decoded['events'] as List)
          .map((e) => InboxEventItem.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();

      if (!mounted) return;
      setState(() => _inboxEvents = events);

      if (events.isEmpty) return;

      final newest = events.first;
      if (_lastSeenEventId.isEmpty) {
        _lastSeenEventId = newest.id;
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('calm_last_seen_event_id', _lastSeenEventId);
        return;
      }

      if (newest.id != _lastSeenEventId) {
        // Знаходимо нові події від найновішої до останньої обробленої
        final newOnes = <InboxEventItem>[];
        for (final ev in events) {
          if (ev.id == _lastSeenEventId) break;
          newOnes.add(ev);
        }

        _lastSeenEventId = newest.id;
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('calm_last_seen_event_id', _lastSeenEventId);

        final alertEvent = newOnes.firstWhere(
          (e) => e.isAlert || e.type == 'silent_sos',
          orElse: () => newOnes.first,
        );

        if (alertEvent.isAlert || alertEvent.type == 'silent_sos') {
          _openIncomingSosAlert(
            senderName: alertEvent.senderName,
            detailMessage: '${alertEvent.title}: ${alertEvent.message}',
          );
        } else {
          setState(() {
            _lastBanner = 'Від ${alertEvent.senderName}: ${alertEvent.title}';
          });
        }
      }
    } catch (_) {}
  }

  void _openIncomingSosAlert({
    required String senderName,
    required String detailMessage,
  }) {
    if (_sosDialogOpen || !mounted) return;
    _sosDialogOpen = true;
    HapticFeedback.vibrate();

    Navigator.of(context)
        .push(
          MaterialPageRoute(
            fullscreenDialog: true,
            builder: (_) => FullScreenSosPage(
              senderName: senderName,
              subtitle: detailMessage,
              isIncomingAlert: true,
              onSendSos: () async {},
            ),
          ),
        )
        .then((_) {
      _sosDialogOpen = false;
    });
  }

  Future<void> _saveProfileName() async {
    final clean = _nameController.text.trim();
    final finalName = clean.isEmpty ? 'Я' : clean;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('calm_user_name', finalName);
    if (!mounted) return;
    setState(() {
      _userName = finalName;
      _linkStatus = 'Ім’я «$finalName» збережено';
    });
  }

  Future<void> _saveStatuses() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      'calm_statuses',
      jsonEncode(_statuses.map((s) => s.toJson()).toList()),
    );
  }

  Future<void> _saveContacts() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      'calm_contacts',
      jsonEncode(_contacts.map((c) => c.toJson()).toList()),
    );
  }

  Future<void> _dispatchEvent(Map<String, dynamic> payload, String successText) async {
    setState(() {
      _sending = true;
      _lastBanner = 'Надсилаємо...';
    });

    try {
      final body = {
        ...payload,
        'userId': _deviceId,
        'senderName': _userName,
        'targetIds': _contacts.map((c) => c.id).toList(),
      };

      final res = await http.post(
        Uri.parse(kWorkerUrl),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode(body),
      );

      if (!mounted) return;
      if (res.statusCode >= 200 && res.statusCode < 300) {
        setState(() => _lastBanner = successText);
      } else {
        setState(() => _lastBanner = 'Помилка сервера (${res.statusCode})');
      }
    } catch (_) {
      if (!mounted) return;
      setState(() => _lastBanner = 'Немає з’єднання з інтернетом');
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  void _onTick() {
    if (!_timerRunning) return;
    if (_remainingSeconds > 1) {
      setState(() => _remainingSeconds--);
    } else {
      HapticFeedback.vibrate();
      setState(() {
        _remainingSeconds = 0;
        _timerRunning = false;
        _timerExpiredCheck = true;
      });
    }
  }

  void _selectWalkMins(int mins) {
    setState(() {
      _selectedMins = mins;
      _totalSeconds = mins * 60;
      _remainingSeconds = mins * 60;
      _timerRunning = false;
      _timerExpiredCheck = false;
    });
  }

  Future<void> _toggleWalkTimer() async {
    if (_timerRunning) {
      setState(() {
        _timerRunning = false;
        _timerExpiredCheck = false;
        _remainingSeconds = _totalSeconds;
      });
      await _dispatchEvent(
        {'type': 'walk_timer_stop'},
        '🟢 Таймер прогулянки зупинено — усе добре',
      );
    } else {
      final total = _selectedMins * 60;
      final endAt = DateTime.now().add(Duration(seconds: total)).millisecondsSinceEpoch;
      setState(() {
        _totalSeconds = total;
        _remainingSeconds = total;
        _timerRunning = true;
        _timerExpiredCheck = false;
      });
      await _dispatchEvent(
        {
          'type': 'walk_timer_start',
          'durationMinutes': _selectedMins,
          'endAt': endAt,
        },
        '⏱ Запущено прогулянку на $_selectedMins хв',
      );
    }
  }

  Future<void> _confirmSafeAfterTimer() async {
    setState(() {
      _timerExpiredCheck = false;
      _remainingSeconds = _totalSeconds;
    });
    await _dispatchEvent(
      {'type': 'walk_timer_stop'},
      '✅ Підтверджено: я в безпеці',
    );
  }

  Future<void> _sendOverdueAlert() async {
    setState(() {
      _timerExpiredCheck = false;
      _remainingSeconds = _totalSeconds;
    });
    await _dispatchEvent(
      {
        'type': 'walk_timer_overdue',
        'durationMinutes': _selectedMins,
      },
      '⚠️ Надіслано сповіщення, що час прогулянки вийшов',
    );
  }

  Future<void> _generateSixDigitCode() async {
    final code = (100000 + Random().nextInt(900000)).toString();
    final expires = DateTime.now().add(const Duration(minutes: 15));

    setState(() {
      _generatedCode = code;
      _linkStatus = 'Створюємо код запрошення...';
    });

    try {
      await http.post(
        Uri.parse('$kWorkerUrl/invite/create'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'code': code,
          'ownerId': _deviceId,
          'ownerName': _userName,
          'expiresAt': expires.millisecondsSinceEpoch,
        }),
      );
    } catch (_) {}

    if (!mounted) return;
    setState(() {
      _linkStatus = 'Код $code діє 15 хв. Продиктуйте або надішліть його близьким.';
    });
  }

  Future<void> _redeemSixDigitCode() async {
    final code = _joinCodeController.text.replaceAll(RegExp(r'[^0-9]'), '').trim();
    if (code.length != 6) {
      setState(() => _linkStatus = 'Введіть коректний 6-значний код');
      return;
    }

    setState(() => _linkStatus = 'Підключаємо контакт...');

    try {
      final res = await http.post(
        Uri.parse('$kWorkerUrl/invite/redeem'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'code': code,
          'memberId': _deviceId,
          'memberName': _userName,
        }),
      );

      if (res.statusCode >= 200 && res.statusCode < 300) {
        final data = jsonDecode(res.body);
        if (data is Map && data['ownerId'] != null) {
          final partnerId = data['ownerId'].toString();
          final partnerName = (data['ownerName'] ?? 'Близька людина').toString();
          if (partnerId != _deviceId && !_contacts.any((c) => c.id == partnerId)) {
            setState(() => _contacts = [..._contacts, TrustedContact(id: partnerId, name: partnerName)]);
            await _saveContacts();
          }
          _joinCodeController.clear();
          setState(() => _linkStatus = '✅ Підключено: $partnerName');
          return;
        }
      }
    } catch (_) {}

    final fallbackId = 'code_$code';
    if (!_contacts.any((c) => c.id == fallbackId)) {
      setState(() {
        _contacts = [
          ..._contacts,
          TrustedContact(id: fallbackId, name: 'Контакт ($code)'),
        ];
      });
      await _saveContacts();
    }
    _joinCodeController.clear();
    setState(() => _linkStatus = 'Контакт за кодом $code додано до списку');
  }

  Future<void> _renameContact(int index) async {
    final current = _contacts[index];
    final controller = TextEditingController(text: current.name);
    final updatedName = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Як підписати контакт'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(hintText: 'Наприклад: Мама або Тато'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Скасувати'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, controller.text.trim()),
            child: const Text('Зберегти'),
          ),
        ],
      ),
    );

    if (updatedName != null && updatedName.isNotEmpty) {
      setState(() {
        _contacts[index] = current.copyWith(name: updatedName);
      });
      await _saveContacts();
    }
  }

  Future<void> _addCustomStatusDialog() async {
    final titleCtrl = TextEditingController();
    final msgCtrl = TextEditingController();
    final emojiCtrl = TextEditingController(text: '✨');

    final created = await showDialog<StatusItem>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Нова швидка відмітка'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: emojiCtrl,
              decoration: const InputDecoration(labelText: 'Емодзі'),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: titleCtrl,
              decoration: const InputDecoration(labelText: 'Назва (напр. На місці)'),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: msgCtrl,
              decoration: const InputDecoration(labelText: 'Текст повідомлення'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Скасувати'),
          ),
          FilledButton(
            onPressed: () {
              final title = titleCtrl.text.trim();
              final msg = msgCtrl.text.trim();
              if (title.isEmpty) return;
              Navigator.pop(
                ctx,
                StatusItem(
                  emoji: emojiCtrl.text.trim().isEmpty ? '✨' : emojiCtrl.text.trim(),
                  title: title,
                  message: msg.isEmpty ? title : msg,
                ),
              );
            },
            child: const Text('Додати'),
          ),
        ],
      ),
    );

    if (created != null) {
      setState(() => _statuses = [..._statuses, created]);
      await _saveStatuses();
    }
  }

  void _openSosScreen() {
    HapticFeedback.heavyImpact();
    Navigator.of(context).push(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => FullScreenSosPage(
          senderName: _userName,
          subtitle: 'Потрібна термінова увага або зв’язок!',
          isIncomingAlert: false,
          onSendSos: () => _dispatchEvent(
            {'type': 'silent_sos'},
            '🚨 СИГНАЛ SOS НАДІСЛАНО',
          ),
        ),
      ),
    );
  }

  String _formatClock(int seconds) {
    final m = (seconds ~/ 60).toString().padLeft(2, '0');
    final s = (seconds % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      _buildHomeTab(),
      _buildWalkTab(),
      _buildContactsTab(),
      _buildHabitsTab(),
    ];

    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Calm Tracker',
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 20),
            ),
            Text(
              '$_userName • Близьких: ${_contacts.length}',
              style: const TextStyle(fontSize: 12, color: Color(0xFF5C6B66)),
            ),
          ],
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFFB91C1C),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              ),
              onPressed: _openSosScreen,
              icon: const Icon(Icons.sos_rounded, size: 18),
              label: const Text('SOS', style: TextStyle(fontWeight: FontWeight.w800)),
            ),
          ),
        ],
      ),
      body: pages[_tabIndex],
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tabIndex,
        onDestinationSelected: (idx) => setState(() => _tabIndex = idx),
        backgroundColor: Colors.white,
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home_rounded),
            label: 'Головна',
          ),
          NavigationDestination(
            icon: Icon(Icons.timer_outlined),
            selectedIcon: Icon(Icons.timer_rounded),
            label: 'Прогулянка',
          ),
          NavigationDestination(
            icon: Icon(Icons.people_outline),
            selectedIcon: Icon(Icons.people_rounded),
            label: 'Близькі',
          ),
          NavigationDestination(
            icon: Icon(Icons.self_improvement_outlined),
            selectedIcon: Icon(Icons.self_improvement_rounded),
            label: 'Звички',
          ),
        ],
      ),
    );
  }

  Widget _buildHomeTab() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: const Color(0xFFE7F2EE),
            borderRadius: BorderRadius.circular(18),
          ),
          child: Row(
            children: [
              const Icon(Icons.verified_user_rounded, color: Color(0xFF2F6F65)),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  _lastBanner,
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF1F3A34),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text(
              'Швидкі статуси',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
            ),
            TextButton.icon(
              onPressed: _addCustomStatusDialog,
              icon: const Icon(Icons.add, size: 18),
              label: const Text('Свій статус'),
            ),
          ],
        ),
        const SizedBox(height: 8),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: _statuses.length,
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            mainAxisSpacing: 12,
            crossAxisSpacing: 12,
            childAspectRatio: 1.25,
          ),
          itemBuilder: (context, index) {
            final item = _statuses[index];
            return InkWell(
              borderRadius: BorderRadius.circular(20),
              onTap: _sending
                  ? null
                  : () => _dispatchEvent(
                        {
                          'type': 'status',
                          'label': '${item.emoji} ${item.title}',
                          'message': item.message,
                        },
                        '✅ Надіслано: ${item.title}',
                      ),
              child: Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(item.emoji, style: const TextStyle(fontSize: 28)),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item.title,
                          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          item.message,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 12, color: Color(0xFF6B7280)),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          },
        ),
        const SizedBox(height: 18),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text(
              'Останні сигнали від близьких',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
            ),
            IconButton(
              tooltip: 'Оновити зараз',
              onPressed: _pollInbox,
              icon: const Icon(Icons.refresh_rounded),
            ),
          ],
        ),
        const SizedBox(height: 6),
        if (_inboxEvents.isEmpty)
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18)),
            child: const Text(
              'Поки немає вхідних відміток. Коли близькі надішлють статус або SOS, вони з’являться тут.',
              style: TextStyle(color: Color(0xFF6B7280)),
            ),
          )
        else
          ..._inboxEvents.take(6).map((ev) {
            return Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: ev.isAlert ? const Color(0xFFFEF2F2) : Colors.white,
                borderRadius: BorderRadius.circular(18),
                border: ev.isAlert ? Border.all(color: const Color(0xFFEF4444)) : null,
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    ev.isAlert ? Icons.warning_amber_rounded : Icons.notifications_none_rounded,
                    color: ev.isAlert ? const Color(0xFFB91C1C) : const Color(0xFF2F6F65),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Від: ${ev.senderName}',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF4B5563),
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          ev.title,
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            color: ev.isAlert ? const Color(0xFF991B1B) : const Color(0xFF111827),
                          ),
                        ),
                        if (ev.message.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            ev.message,
                            style: const TextStyle(fontSize: 13, color: Color(0xFF374151)),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            );
          }),
      ],
    );
  }

  Widget _buildWalkTab() {
    final progress = _totalSeconds > 0 ? _remainingSeconds / _totalSeconds : 0.0;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(24),
          ),
          child: Column(
            children: [
              const Text(
                'Таймер прогулянки',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 16),
              Wrap(
                spacing: 8,
                children: [15, 30, 60].map((mins) {
                  final selected = _selectedMins == mins;
                  return ChoiceChip(
                    label: Text('$mins хв'),
                    selected: selected,
                    onSelected: (_) => _selectWalkMins(mins),
                  );
                }).toList(),
              ),
              const SizedBox(height: 24),
              SizedBox(
                width: 190,
                height: 190,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    CircularProgressIndicator(
                      value: progress.clamp(0.0, 1.0),
                      strokeWidth: 12,
                      backgroundColor: const Color(0xFFE5ECE9),
                      color: const Color(0xFF2F6F65),
                    ),
                    Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            _formatClock(_remainingSeconds),
                            style: const TextStyle(
                              fontSize: 34,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          Text(
                            _timerRunning
                                ? 'активний'
                                : (_timerExpiredCheck ? 'час вийшов' : 'готовий'),
                            style: const TextStyle(color: Color(0xFF6B7280)),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF2F6F65),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                  onPressed: _sending ? null : _toggleWalkTimer,
                  icon: Icon(_timerRunning ? Icons.check_circle : Icons.play_arrow_rounded),
                  label: Text(
                    _timerRunning ? 'Я в безпеці — зупинити' : 'Почати прогулянку',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ),
              if (_timerExpiredCheck) ...[
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFEF3C7),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: const Color(0xFFF59E0B)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Час прогулянки вийшов — чи все добре?',
                        style: TextStyle(fontWeight: FontWeight.w800, color: Color(0xFF78350F)),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: FilledButton(
                              onPressed: _confirmSafeAfterTimer,
                              child: const Text('Так, я в безпеці'),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: OutlinedButton(
                              onPressed: _sendOverdueAlert,
                              child: const Text('Повідомити близьких'),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildContactsTab() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Ваш профіль',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 4),
              Text(
                'ID пристрою: $_deviceId',
                style: const TextStyle(fontSize: 12, color: Color(0xFF6B7280)),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _nameController,
                      decoration: const InputDecoration(
                        labelText: 'Як підписувати ваші статуси',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed: _saveProfileName,
                    child: const Text('Зберегти'),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'З’єднання за 6-значним кодом',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 8),
              const Text(
                'Створіть код і продиктуйте мамі чи тату — або введіть їхній 6-значний код нижче.',
                style: TextStyle(fontSize: 13, color: Color(0xFF5C6B66)),
              ),
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: _generateSixDigitCode,
                icon: const Icon(Icons.key_rounded),
                label: const Text('Створити 6-значний код'),
              ),
              if (_generatedCode != null) ...[
                const SizedBox(height: 12),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: const Color(0xFFE7F2EE),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Column(
                    children: [
                      const Text('Ваш код запрошення:', style: TextStyle(fontSize: 12)),
                      const SizedBox(height: 4),
                      Text(
                        _generatedCode!,
                        style: const TextStyle(
                          fontSize: 28,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 6,
                          color: Color(0xFF1F3A34),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _joinCodeController,
                      keyboardType: TextInputType.number,
                      maxLength: 6,
                      decoration: const InputDecoration(
                        counterText: '',
                        labelText: 'Ввести код близької людини',
                        hintText: '123456',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed: _redeemSixDigitCode,
                    child: const Text('Додати'),
                  ),
                ],
              ),
              if (_linkStatus.isNotEmpty) ...[
                const SizedBox(height: 10),
                Text(
                  _linkStatus,
                  style: const TextStyle(fontWeight: FontWeight.w600, color: Color(0xFF2F6F65)),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Підключені близькі',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                  ),
                  IconButton(
                    tooltip: 'Оновити список',
                    onPressed: _syncServerContacts,
                    icon: const Icon(Icons.sync_rounded),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              if (_contacts.isEmpty)
                const Text(
                  'Поки немає підключених контактів. Додайте маму або тата за 6-значним кодом.',
                  style: TextStyle(color: Color(0xFF6B7280)),
                )
              else
                ...List.generate(_contacts.length, (i) {
                  final c = _contacts[i];
                  return ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const CircleAvatar(child: Icon(Icons.person_rounded)),
                    title: Text(c.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Text(c.id),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          tooltip: 'Перейменувати',
                          onPressed: () => _renameContact(i),
                          icon: const Icon(Icons.edit_outlined),
                        ),
                        IconButton(
                          tooltip: 'Видалити',
                          onPressed: () async {
                            setState(() => _contacts.removeAt(i));
                            await _saveContacts();
                          },
                          icon: const Icon(Icons.delete_outline),
                        ),
                      ],
                    ),
                  );
                }),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildHabitsTab() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Щоденна відмітка спокою',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 8),
              const Text(
                'Коротка щоденна відмітка для спокою родини без зайвих повідомлень.',
                style: TextStyle(color: Color(0xFF5C6B66)),
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF2F6F65),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                  onPressed: () async {
                    final today = _todayKey();
                    final prefs = await SharedPreferences.getInstance();
                    await prefs.setString('calm_last_check_date', today);
                    setState(() {
                      _lastCheckDate = today;
                      _checkedToday = true;
                    });
                    await _dispatchEvent(
                      {
                        'type': 'status',
                        'label': '🌿 Щоденна відмітка',
                        'message': 'Сьогоднішня відмітка спокою виконана',
                      },
                      '✅ Щоденну відмітку збережено та надіслано',
                    );
                  },
                  icon: Icon(_checkedToday ? Icons.check_circle : Icons.radio_button_unchecked),
                  label: Text(
                    _checkedToday ? 'Відмічено сьогодні ($_lastCheckDate)' : 'Відмітити «Я в нормі сьогодні»',
                  ),
                ),
              ),
              const SizedBox(height: 18),
              const Text(
                'Ритм нагадувань',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                value: _dailyReminderMode,
                decoration: const InputDecoration(border: OutlineInputBorder()),
                items: const [
                  DropdownMenuItem(value: 'Раз на день (ввечері)', child: Text('Раз на день (ввечері)')),
                  DropdownMenuItem(value: 'Вранці та ввечері', child: Text('Вранці та ввечері')),
                  DropdownMenuItem(value: 'Лише вручну', child: Text('Лише вручну')),
                ],
                onChanged: (val) async {
                  if (val == null) return;
                  final prefs = await SharedPreferences.getInstance();
                  await prefs.setString('calm_reminder_mode', val);
                  setState(() => _dailyReminderMode = val);
                },
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class FullScreenSosPage extends StatelessWidget {
  final String senderName;
  final String subtitle;
  final bool isIncomingAlert;
  final Future<void> Function() onSendSos;

  const FullScreenSosPage({
    super.key,
    required this.senderName,
    required this.subtitle,
    required this.isIncomingAlert,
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
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.sos_rounded, color: Colors.white, size: 42),
                  const SizedBox(width: 8),
                  Text(
                    isIncomingAlert ? 'ВХІДНИЙ SOS' : 'ТРИВОГА SOS',
                    style: const TextStyle(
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
                    'Відправник: $senderName',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 22,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    subtitle,
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Color(0xFFFEE2E2), fontSize: 17),
                  ),
                  if (!isIncomingAlert) ...[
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
                          HapticFeedback.vibrate();
                          await onSendSos();
                        },
                        child: const Text(
                          'НАДІСЛАТИ СИГНАЛ SOS',
                          style: TextStyle(fontWeight: FontWeight.w900, fontSize: 15),
                        ),
                      ),
                    ),
                  ],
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
                  child: Text(isIncomingAlert ? 'Підтвердити та закрити' : 'Закрити екран'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
