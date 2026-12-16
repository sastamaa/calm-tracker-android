import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

const String kWorkerUrl = 'https://calm-tracker-api.sashastamarga.workers.dev';

final FlutterLocalNotificationsPlugin flutterLocalNotificationsPlugin =
    FlutterLocalNotificationsPlugin();

Future<void> initLocalNotifications() async {
  const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
  const initSettings = InitializationSettings(android: androidInit);
  await flutterLocalNotificationsPlugin.initialize(initSettings);

  final androidImpl = flutterLocalNotificationsPlugin
      .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
  await androidImpl?.requestNotificationsPermission();
  await androidImpl?.requestFullScreenIntentPermission();
}

Future<void> showSystemNotification({
  required int id,
  required String title,
  required String body,
  required bool isSos,
}) async {
  final androidDetails = AndroidNotificationDetails(
    isSos ? 'calm_sos_channel' : 'calm_status_channel',
    isSos ? 'Тривожні сигнали SOS' : 'Статуси та нагадування близьких',
    channelDescription: isSos
        ? 'Термінові повноекранні сповіщення SOS'
        : 'Повідомлення, прогулянки та щоденні перевірки',
    importance: Importance.max,
    priority: isSos ? Priority.max : Priority.high,
    playSound: true,
    enableVibration: true,
    fullScreenIntent: isSos,
    category: isSos ? AndroidNotificationCategory.alarm : AndroidNotificationCategory.message,
  );

  await flutterLocalNotificationsPlugin.show(
    id,
    title,
    body,
    NotificationDetails(android: androidDetails),
  );
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initLocalNotifications();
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

class SentHistoryItem {
  final String id;
  final String emoji;
  final String title;
  final String sentMessage;
  final int sentAt;
  final bool isAlert;

  const SentHistoryItem({
    required this.id,
    required this.emoji,
    required this.title,
    required this.sentMessage,
    required this.sentAt,
    this.isAlert = false,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'emoji': emoji,
        'title': title,
        'sentMessage': sentMessage,
        'sentAt': sentAt,
        'isAlert': isAlert,
      };

  factory SentHistoryItem.fromJson(Map<String, dynamic> json) => SentHistoryItem(
        id: (json['id'] ?? '').toString(),
        emoji: (json['emoji'] ?? '✓').toString(),
        title: (json['title'] ?? 'Статус').toString(),
        sentMessage: (json['sentMessage'] ?? '').toString(),
        sentAt: (json['sentAt'] as num?)?.toInt() ?? 0,
        isAlert: json['isAlert'] == true,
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
  final String senderId;
  final String senderName;
  final String title;
  final String message;
  final int createdAt;

  const InboxEventItem({
    required this.id,
    required this.type,
    required this.isAlert,
    required this.senderId,
    required this.senderName,
    required this.title,
    required this.message,
    required this.createdAt,
  });

  factory InboxEventItem.fromJson(Map<String, dynamic> json) => InboxEventItem(
        id: (json['id'] ?? '').toString(),
        type: (json['type'] ?? 'status').toString(),
        isAlert: json['isAlert'] == true || json['type'] == 'silent_sos',
        senderId: (json['senderId'] ?? '').toString(),
        senderName: (json['senderName'] ?? 'Близька людина').toString(),
        title: (json['title'] ?? 'Повідомлення').toString(),
        message: (json['message'] ?? '').toString(),
        createdAt: (json['createdAt'] as num?)?.toInt() ?? 0,
      );
}

class CustomCheckQuestion {
  final String id;
  final String emoji;
  final String question;
  final List<String> options;
  final String? lastAnswer;
  final String? lastAnsweredDate;

  const CustomCheckQuestion({
    required this.id,
    required this.emoji,
    required this.question,
    required this.options,
    this.lastAnswer,
    this.lastAnsweredDate,
  });

  CustomCheckQuestion copyWith({
    String? id,
    String? emoji,
    String? question,
    List<String>? options,
    String? lastAnswer,
    String? lastAnsweredDate,
  }) =>
      CustomCheckQuestion(
        id: id ?? this.id,
        emoji: emoji ?? this.emoji,
        question: question ?? this.question,
        options: options ?? this.options,
        lastAnswer: lastAnswer ?? this.lastAnswer,
        lastAnsweredDate: lastAnsweredDate ?? this.lastAnsweredDate,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'emoji': emoji,
        'question': question,
        'options': options,
        'lastAnswer': lastAnswer,
        'lastAnsweredDate': lastAnsweredDate,
      };

  factory CustomCheckQuestion.fromJson(Map<String, dynamic> json) {
    final rawOpts = json['options'];
    final opts = rawOpts is List
        ? rawOpts.map((e) => e.toString().trim()).where((e) => e.isNotEmpty).toList()
        : <String>[];
    return CustomCheckQuestion(
      id: (json['id'] ?? '').toString(),
      emoji: (json['emoji'] ?? '🌿').toString(),
      question: (json['question'] ?? 'Як справи сьогодні?').toString(),
      options: opts.isEmpty ? ['Так, усе добре', 'Потрібна увага'] : opts,
      lastAnswer: json['lastAnswer']?.toString(),
      lastAnsweredDate: json['lastAnsweredDate']?.toString(),
    );
  }
}

class QuestionEditorResult {
  final bool delete;
  final String emoji;
  final String question;
  final List<String> options;

  QuestionEditorResult({
    this.delete = false,
    this.emoji = '💬',
    this.question = '',
    this.options = const [],
  });
}

class CalmHomeShell extends StatefulWidget {
  const CalmHomeShell({super.key});

  @override
  State<CalmHomeShell> createState() => _CalmHomeShellState();
}

class _CalmHomeShellState extends State<CalmHomeShell> with WidgetsBindingObserver {
  // Нижня навігація: 0 - Головна, 1 - Прогулянка, 2 - Звички, 3 - Мій профіль
  int _tabIndex = 0;

  // Внутрішній перемикач у вкладці "Мій профіль": 0 - Близькі, 1 - Відновити, 2 - ПРО і безпека
  int _profileSectionIndex = 0;

  // Профіль користувача
  String _deviceId = '';
  String _userName = '';

  // Стан ПРО-функцій і каркасів налаштувань
  bool _isProActive = false;
  bool _disguiseDesignEnabled = false;
  bool _geolocationEnabled = false;

  // Вкладка 1: Статуси, вхідні та історія власних відправок
  List<StatusItem> _statuses = const [
    StatusItem(emoji: '🏡', title: 'Я вдома', message: 'Я вже вдома, все добре'),
    StatusItem(emoji: '🌿', title: 'На місці', message: 'Добрався/лася на місце, усе спокійно'),
    StatusItem(emoji: '🚶‍♀️', title: 'У дорозі', message: 'Вийшов/вийшла, тримаю зв’язок'),
    StatusItem(emoji: '☕️', title: 'Все ок', message: 'На зв’язку, усе гаразд'),
  ];
  List<InboxEventItem> _inboxEvents = [];
  List<SentHistoryItem> _sentHistory = [];
  String _lastSeenEventId = '';
  bool _sosDialogOpen = false;
  bool _sending = false;
  String _lastBanner = 'Натисніть статус, щоб надіслати близьким';
  bool _bannerIsSuccess = false;

  // Вкладка 2: Таймер прогулянки
  static const List<int> _walkPresetMinutes = [15, 30, 60, 120];
  int _selectedMins = 15;
  int _totalSeconds = 15 * 60;
  int _remainingSeconds = 15 * 60;
  bool _timerRunning = false;
  bool _timerExpiredCheck = false;
  bool _awaitingReturnConfirm = false;
  Timer? _ticker;
  Timer? _inboxPoller;

  // Вкладка 3: Звички та нагадування
  int _remindersPerDay = 2;
  List<String> _reminderTimes = ['11:00', '20:00', '22:00'];
  String _lastTriggeredSlotKey = '';
  List<CustomCheckQuestion> _questions = const [
    CustomCheckQuestion(
      id: 'q_default_1',
      emoji: '🌿',
      question: 'Як ви почуваєтесь та чи все спокійно?',
      options: ['Так, усе добре', 'Втомлена, відпочиваю', 'Потрібен зв’язок'],
    ),
    CustomCheckQuestion(
      id: 'q_default_2',
      emoji: '🏡',
      question: 'Чи встигли пообідати / відпочити?',
      options: ['Так, усе в нормі', 'Ще ні, скоро буду'],
    ),
  ];

  // Вкладка 4: Мій профіль (Близькі, Відновити, ПРО)
  String? _generatedCode;
  final TextEditingController _joinCodeController = TextEditingController();
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _restoreCodeController = TextEditingController();
  List<TrustedContact> _contacts = [];
  String _linkStatus = '';
  String? _backupCode;
  String _backupStatus = '';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadState().then((_) {
      _pollInbox();
      _syncServerContacts();
    });
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) => _onTick());
    _inboxPoller = Timer.periodic(const Duration(seconds: 10), (_) => _pollInbox());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _ticker?.cancel();
    _inboxPoller?.cancel();
    _joinCodeController.dispose();
    _nameController.dispose();
    _restoreCodeController.dispose();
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

  String _formatTimestamp(int epochMillis) {
    if (epochMillis <= 0) return '';
    final dt = DateTime.fromMillisecondsSinceEpoch(epochMillis);
    final now = DateTime.now();
    final hh = dt.hour.toString().padLeft(2, '0');
    final mm = dt.minute.toString().padLeft(2, '0');
    final isToday = dt.year == now.year && dt.month == now.month && dt.day == now.day;
    if (isToday) {
      return 'сьогодні о $hh:$mm';
    }
    final dd = dt.day.toString().padLeft(2, '0');
    final mo = dt.month.toString().padLeft(2, '0');
    return '$dd.$mo о $hh:$mm';
  }

  String _formatMinutesLabel(int mins) {
    if (mins == 60) return '1 година';
    if (mins == 120) return '2 години';
    return '$mins хв';
  }

  String _effectiveSenderName() {
    final trimmed = _userName.trim();
    if (trimmed.isNotEmpty && trimmed != 'Я') return trimmed;
    return _deviceId.isNotEmpty ? 'Користувач $_deviceId' : 'Близька людина';
  }

  String _resolveContactDisplayName(String senderId, String rawSenderName) {
    if (senderId.isNotEmpty) {
      for (final c in _contacts) {
        if (c.id == senderId && c.name.trim().isNotEmpty && c.name.trim() != 'Я') {
          return c.name.trim();
        }
      }
    }
    final clean = rawSenderName.trim();
    if (clean.isNotEmpty && clean != 'Я') return clean;
    return senderId.isNotEmpty ? 'Контакт ($senderId)' : 'Близька людина';
  }

  void _showSnack(String text, {bool isAlert = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            text,
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          backgroundColor: isAlert ? const Color(0xFF991B1B) : const Color(0xFF1F3A34),
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 3),
        ),
      );
  }

  Future<void> _loadState() async {
    final prefs = await SharedPreferences.getInstance();

    var devId = prefs.getString('calm_device_id') ?? '';
    if (devId.isEmpty) {
      final randNum = 100000 + Random().nextInt(900000);
      devId = 'dev_$randNum';
      await prefs.setString('calm_device_id', devId);
    }

    final savedName = prefs.getString('calm_user_name') ?? '';
    final savedBackupCode = prefs.getString('calm_backup_code');
    final savedPro = prefs.getBool('calm_is_pro') ?? false;
    final savedDisguise = prefs.getBool('calm_disguise_design') ?? false;
    final savedGeo = prefs.getBool('calm_geolocation_enabled') ?? false;

    final rawStatuses = prefs.getString('calm_statuses');
    final rawSentHistory = prefs.getString('calm_sent_history');
    final rawContacts = prefs.getString('calm_contacts');
    final rawQuestions = prefs.getString('calm_custom_questions');
    final perDay = prefs.getInt('calm_reminders_per_day') ?? 2;
    final rawTimes = prefs.getString('calm_reminder_times');
    final lastSeenId = prefs.getString('calm_last_seen_event_id') ?? '';
    final lastSlot = prefs.getString('calm_last_triggered_slot') ?? '';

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

    List<SentHistoryItem> loadedHistory = [];
    if (rawSentHistory != null && rawSentHistory.isNotEmpty) {
      try {
        final decoded = jsonDecode(rawSentHistory) as List<dynamic>;
        loadedHistory = decoded
            .map((e) => SentHistoryItem.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList();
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

    List<CustomCheckQuestion> loadedQuestions = _questions;
    if (rawQuestions != null && rawQuestions.isNotEmpty) {
      try {
        final decoded = jsonDecode(rawQuestions) as List<dynamic>;
        if (decoded.isNotEmpty) {
          loadedQuestions = decoded
              .map((e) => CustomCheckQuestion.fromJson(Map<String, dynamic>.from(e as Map)))
              .toList();
        }
      } catch (_) {}
    }

    List<String> loadedTimes = List<String>.from(_reminderTimes);
    if (rawTimes != null && rawTimes.isNotEmpty) {
      try {
        final decoded = jsonDecode(rawTimes) as List<dynamic>;
        if (decoded.length >= 3) {
          loadedTimes = decoded.take(3).map((e) => e.toString()).toList();
        }
      } catch (_) {}
    }

    if (!mounted) return;
    setState(() {
      _deviceId = devId;
      _userName = savedName;
      _nameController.text = savedName;
      _backupCode = savedBackupCode;
      _isProActive = savedPro;
      _disguiseDesignEnabled = savedDisguise;
      _geolocationEnabled = savedGeo;
      _statuses = loadedStatuses;
      _sentHistory = loadedHistory;
      _contacts = loadedContacts;
      _questions = loadedQuestions;
      _remindersPerDay = perDay.clamp(1, 3);
      _reminderTimes = loadedTimes;
      _lastSeenEventId = lastSeenId;
      _lastTriggeredSlotKey = lastSlot;
    });
  }

  Future<void> _saveSentHistory() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      'calm_sent_history',
      jsonEncode(_sentHistory.take(25).map((h) => h.toJson()).toList()),
    );
  }

  Future<void> _recordSentHistory({
    required String emoji,
    required String title,
    required String sentMessage,
    bool isAlert = false,
  }) async {
    final item = SentHistoryItem(
      id: 'sent_${DateTime.now().millisecondsSinceEpoch}',
      emoji: emoji,
      title: title,
      sentMessage: sentMessage,
      sentAt: DateTime.now().millisecondsSinceEpoch,
      isAlert: isAlert,
    );
    if (!mounted) return;
    setState(() {
      _sentHistory = [item, ..._sentHistory].take(25).toList();
    });
    await _saveSentHistory();
  }

  Future<void> _clearSentHistory() async {
    setState(() => _sentHistory = []);
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('calm_sent_history');
    _showSnack('Історію відправок очищено');
  }

  Future<void> _saveQuestions() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      'calm_custom_questions',
      jsonEncode(_questions.map((q) => q.toJson()).toList()),
    );
  }

  Future<void> _saveScheduleSettings() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('calm_reminders_per_day', _remindersPerDay);
    await prefs.setString('calm_reminder_times', jsonEncode(_reminderTimes));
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
            final localMap = {for (final c in _contacts) c.id: c.name};
            final merged = serverList.map((c) {
              final localName = localMap[c.id];
              if (localName != null &&
                  localName.isNotEmpty &&
                  localName != 'Я' &&
                  !localName.startsWith('ID ')) {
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
        final newOnes = <InboxEventItem>[];
        for (final ev in events) {
          if (ev.id == _lastSeenEventId) break;
          newOnes.add(ev);
        }

        _lastSeenEventId = newest.id;
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('calm_last_seen_event_id', _lastSeenEventId);

        for (final ev in newOnes.reversed) {
          final senderLabel = _resolveContactDisplayName(ev.senderId, ev.senderName);
          final isSos = ev.isAlert || ev.type == 'silent_sos';
          final primaryText = ev.message.isNotEmpty ? ev.message : ev.title;

          await showSystemNotification(
            id: ev.id.hashCode,
            title: isSos ? '🚨 SOS від: $senderLabel' : 'Від $senderLabel',
            body: primaryText,
            isSos: isSos,
          );
        }

        final alertEvent = newOnes.firstWhere(
          (e) => e.isAlert || e.type == 'silent_sos',
          orElse: () => newOnes.first,
        );

        final resolvedSender =
            _resolveContactDisplayName(alertEvent.senderId, alertEvent.senderName);
        final resolvedText =
            alertEvent.message.isNotEmpty ? alertEvent.message : alertEvent.title;

        if (alertEvent.isAlert || alertEvent.type == 'silent_sos') {
          _openIncomingSosAlert(
            senderName: resolvedSender,
            detailMessage: resolvedText,
          );
        } else {
          setState(() {
            _lastBanner = 'Від $resolvedSender: $resolvedText';
            _bannerIsSuccess = true;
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
              onSendSos: () async => true,
            ),
          ),
        )
        .then((_) {
      _sosDialogOpen = false;
    });
  }

  Future<void> _saveProfileName() async {
    final clean = _nameController.text.trim();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('calm_user_name', clean);
    if (!mounted) return;
    setState(() {
      _userName = clean;
      _linkStatus = clean.isEmpty ? 'Ім’я очищено' : 'Ім’я «$clean» збережено';
    });
    _showSnack('Ім’я профілю збережено');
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

  Future<bool> _dispatchEvent(
    Map<String, dynamic> payload,
    String successText, {
    String? historyEmoji,
    String? historyTitle,
    String? historyMessage,
    bool historyIsAlert = false,
  }) async {
    setState(() {
      _sending = true;
      _bannerIsSuccess = false;
      _lastBanner = 'Надсилаємо повідомлення...';
    });

    try {
      final body = {
        ...payload,
        'userId': _deviceId,
        'senderName': _effectiveSenderName(),
        'targetIds': _contacts.map((c) => c.id).toList(),
      };

      final res = await http.post(
        Uri.parse(kWorkerUrl),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode(body),
      );

      if (!mounted) return false;
      if (res.statusCode >= 200 && res.statusCode < 300) {
        setState(() {
          _lastBanner = successText;
          _bannerIsSuccess = true;
        });
        _showSnack(successText);
        if (historyTitle != null) {
          await _recordSentHistory(
            emoji: historyEmoji ?? '✓',
            title: historyTitle,
            sentMessage: historyMessage ?? '',
            isAlert: historyIsAlert,
          );
        }
        return true;
      } else {
        setState(() {
          _lastBanner = 'Помилка сервера (${res.statusCode})';
          _bannerIsSuccess = false;
        });
        _showSnack('Помилка відправки (${res.statusCode})', isAlert: true);
        return false;
      }
    } catch (_) {
      if (!mounted) return false;
      setState(() {
        _lastBanner = 'Немає з’єднання з інтернетом';
        _bannerIsSuccess = false;
      });
      _showSnack('Немає з’єднання з інтернетом', isAlert: true);
      return false;
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  void _onTick() {
    _checkScheduledReminders();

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
      showSystemNotification(
        id: 9001,
        title: '⏱ Час прогулянки вийшов',
        body: 'Відкрийте Calm Tracker, щоб підтвердити повернення додому.',
        isSos: false,
      );
    }
  }

  Future<void> _checkScheduledReminders() async {
    if (_questions.isEmpty || _remindersPerDay <= 0) return;
    final now = DateTime.now();
    final hh = now.hour.toString().padLeft(2, '0');
    final mm = now.minute.toString().padLeft(2, '0');
    final currentHm = '$hh:$mm';

    final activeSlots = _reminderTimes.take(_remindersPerDay).toList();
    final slotIndex = activeSlots.indexOf(currentHm);
    if (slotIndex == -1) return;

    final slotKey = '${_todayKey()}_$currentHm';
    if (slotKey == _lastTriggeredSlotKey) return;

    _lastTriggeredSlotKey = slotKey;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('calm_last_triggered_slot', slotKey);

    final firstQ = _questions.first;
    await showSystemNotification(
      id: 9100 + slotIndex,
      title: '${firstQ.emoji} Нагадування ($currentHm)',
      body: firstQ.question,
      isSos: false,
    );
  }

  void _selectWalkMins(int mins) {
    setState(() {
      _selectedMins = mins;
      _totalSeconds = mins * 60;
      _remainingSeconds = mins * 60;
      _timerRunning = false;
      _timerExpiredCheck = false;
      _awaitingReturnConfirm = false;
    });
  }

  Future<void> _toggleWalkTimer() async {
    if (_timerRunning) {
      setState(() {
        _timerRunning = false;
        _timerExpiredCheck = false;
        _awaitingReturnConfirm = false;
        _remainingSeconds = _totalSeconds;
      });
      await _dispatchEvent(
        {'type': 'walk_timer_stop'},
        '✓ Повідомлення відправлено: прогулянку завершено',
        historyEmoji: '✅',
        historyTitle: 'Прогулянку завершено',
        historyMessage: 'Усе спокійно, на зв’язку',
      );
    } else {
      final total = _selectedMins * 60;
      final endAt = DateTime.now().add(Duration(seconds: total)).millisecondsSinceEpoch;
      final label = _formatMinutesLabel(_selectedMins);
      setState(() {
        _totalSeconds = total;
        _remainingSeconds = total;
        _timerRunning = true;
        _timerExpiredCheck = false;
        _awaitingReturnConfirm = false;
      });
      await _dispatchEvent(
        {
          'type': 'walk_timer_start',
          'durationMinutes': _selectedMins,
          'endAt': endAt,
        },
        '✓ Повідомлення відправлено: прогулянка на $label',
        historyEmoji: '🚶‍♀️',
        historyTitle: 'Прогулянка ($label)',
        historyMessage: 'Таймер прогулянки запущено на $label',
      );
    }
  }

  Future<void> _confirmReturnedHome() async {
    setState(() {
      _timerExpiredCheck = false;
      _awaitingReturnConfirm = false;
      _remainingSeconds = _totalSeconds;
    });
    await _dispatchEvent(
      {
        'type': 'walk_timer_stop',
        'message': 'Добрався/лася додому, усе спокійно',
      },
      '✓ Повідомлення відправлено: я вдома, усе добре',
      historyEmoji: '🏡',
      historyTitle: 'Повернення додому',
      historyMessage: 'Добрався/лася додому, усе спокійно',
    );
  }

  Future<void> _markNotHomeYet() async {
    setState(() {
      _timerExpiredCheck = false;
      _awaitingReturnConfirm = true;
      _remainingSeconds = _totalSeconds;
    });
    await _dispatchEvent(
      {
        'type': 'walk_timer_overdue',
        'durationMinutes': _selectedMins,
        'message': 'Час прогулянки вийшов — людина ще не підтвердила повернення додому',
      },
      '✓ Відправлено сповіщення близьким: ще не вдома',
      historyEmoji: '⏱',
      historyTitle: 'Ще не вдома',
      historyMessage: 'Час прогулянки вийшов — ще не вдома',
      historyIsAlert: true,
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
          'ownerName': _effectiveSenderName(),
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
          'memberName': _effectiveSenderName(),
        }),
      );

      if (res.statusCode >= 200 && res.statusCode < 300) {
        final data = jsonDecode(res.body);
        if (data is Map && data['ownerId'] != null) {
          final partnerId = data['ownerId'].toString();
          final rawPartnerName = (data['ownerName'] ?? '').toString().trim();
          final partnerName = (rawPartnerName.isEmpty || rawPartnerName == 'Я')
              ? 'Контакт ($partnerId)'
              : rawPartnerName;
          if (partnerId != _deviceId && !_contacts.any((c) => c.id == partnerId)) {
            setState(() => _contacts = [..._contacts, TrustedContact(id: partnerId, name: partnerName)]);
            await _saveContacts();
          }
          _joinCodeController.clear();
          setState(() => _linkStatus = '✅ Підключено: $partnerName (можете перейменувати нижче)');
          return;
        }
      }
    } catch (_) {}

    setState(() => _linkStatus = 'Код не знайдено або термін його дії вийшов');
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

      try {
        await http.post(
          Uri.parse('$kWorkerUrl/contacts/rename'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({
            'userId': _deviceId,
            'chatId': current.id,
            'name': updatedName,
          }),
        );
      } catch (_) {}

      _showSnack('Контакт підписано як «$updatedName»');
    }
  }

  Future<void> _createBackupCode() async {
    if (_deviceId.isEmpty) return;
    setState(() => _backupStatus = 'Зберігаємо резервний код...');

    try {
      final res = await http.post(
        Uri.parse('$kWorkerUrl/backup/create'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'userId': _deviceId,
          'userName': _userName.trim(),
          'contacts': _contacts.map((c) => c.toJson()).toList(),
        }),
      );

      if (res.statusCode >= 200 && res.statusCode < 300) {
        final decoded = jsonDecode(res.body);
        if (decoded is Map && decoded['backupCode'] != null) {
          final code = decoded['backupCode'].toString().trim();
          final prefs = await SharedPreferences.getInstance();
          await prefs.setString('calm_backup_code', code);

          if (!mounted) return;
          setState(() {
            _backupCode = code;
            _backupStatus =
                'Збережіть цей код — за ним можна відновити профіль і контакти на іншому телефоні.';
          });
          _showSnack('Код відновлення готовий');
          return;
        }
      }
    } catch (_) {}

    if (!mounted) return;
    setState(() => _backupStatus = 'Не вдалося створити код. Перевірте з’єднання.');
  }

  Future<void> _restoreFromBackupCode() async {
    final code = _restoreCodeController.text.trim().toUpperCase();
    if (code.isEmpty) {
      setState(() => _backupStatus = 'Введіть код відновлення');
      return;
    }

    setState(() => _backupStatus = 'Відновлюємо профіль та контакти...');

    try {
      final res = await http.post(
        Uri.parse('$kWorkerUrl/backup/restore'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'backupCode': code}),
      );

      if (res.statusCode >= 200 && res.statusCode < 300) {
        final decoded = jsonDecode(res.body);
        if (decoded is Map && decoded['userId'] != null) {
          final restoredId = decoded['userId'].toString().trim();
          final restoredName = (decoded['userName'] ?? '').toString().trim();
          final rawContacts = decoded['contacts'];

          final restoredContacts = <TrustedContact>[];
          if (rawContacts is List) {
            for (final item in rawContacts) {
              if (item is Map) {
                final id = (item['chatId'] ?? item['id'] ?? '').toString().trim();
                final name = (item['name'] ?? 'Близька людина').toString().trim();
                if (id.isNotEmpty) {
                  restoredContacts.add(TrustedContact(id: id, name: name));
                }
              }
            }
          }

          final prefs = await SharedPreferences.getInstance();
          await prefs.setString('calm_device_id', restoredId);
          await prefs.setString('calm_backup_code', code);
          if (restoredName.isNotEmpty) {
            await prefs.setString('calm_user_name', restoredName);
          }

          if (!mounted) return;
          setState(() {
            _deviceId = restoredId;
            _backupCode = code;
            if (restoredName.isNotEmpty) {
              _userName = restoredName;
              _nameController.text = restoredName;
            }
            if (restoredContacts.isNotEmpty) {
              _contacts = restoredContacts;
            }
            _lastSeenEventId = '';
            _backupStatus = '✅ Профіль відновлено! Контактів: ${_contacts.length}';
          });

          await _saveContacts();
          _restoreCodeController.clear();
          await _syncServerContacts();
          await _pollInbox();
          _showSnack('Профіль і контакти відновлено');
          return;
        }
      }
    } catch (_) {}

    if (!mounted) return;
    setState(() => _backupStatus = 'Код не знайдено або сталася помилка з’єднання');
  }

  Future<void> _toggleDisguiseDesign(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('calm_disguise_design', value);
    if (!mounted) return;
    setState(() => _disguiseDesignEnabled = value);
    _showSnack(
      value
          ? 'Режим конспірації увімкнено (каркас збережено)'
          : 'Стандартний вигляд увімкнено',
    );
  }

  Future<void> _toggleGeolocation(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('calm_geolocation_enabled', value);
    if (!mounted) return;
    setState(() => _geolocationEnabled = value);
    _showSnack(
      value
          ? 'Геолокацію підготовлено до роботи (каркас)'
          : 'Геолокацію вимкнено',
    );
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
              decoration: const InputDecoration(labelText: 'Будь-який смайлик / емодзі'),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: titleCtrl,
              decoration: const InputDecoration(labelText: 'Назва на картці (видна тільки вам)'),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: msgCtrl,
              decoration: const InputDecoration(
                labelText: 'Текст повідомлення (прийде близьким)',
              ),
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
      _showSnack('Статус «${created.title}» додано');
    }
  }

  Future<void> _editOrDeleteStatusDialog(int index) async {
    final item = _statuses[index];
    final emojiCtrl = TextEditingController(text: item.emoji);
    final titleCtrl = TextEditingController(text: item.title);
    final msgCtrl = TextEditingController(text: item.message);

    final action = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Змінити статус'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: emojiCtrl,
              decoration: const InputDecoration(labelText: 'Будь-який смайлик / емодзі'),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: titleCtrl,
              decoration: const InputDecoration(labelText: 'Назва на картці (видна тільки вам)'),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: msgCtrl,
              decoration: const InputDecoration(
                labelText: 'Текст повідомлення (прийде близьким)',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            style: TextButton.styleFrom(foregroundColor: const Color(0xFFB91C1C)),
            onPressed: () => Navigator.pop(ctx, 'delete'),
            child: const Text('Видалити'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, 'cancel'),
            child: const Text('Скасувати'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, 'save'),
            child: const Text('Зберегти'),
          ),
        ],
      ),
    );

    if (action == 'delete') {
      setState(() {
        final copy = [..._statuses];
        copy.removeAt(index);
        _statuses = copy;
      });
      await _saveStatuses();
      _showSnack('Статус видалено');
    } else if (action == 'save') {
      final newTitle = titleCtrl.text.trim();
      if (newTitle.isEmpty) return;
      final newEmoji = emojiCtrl.text.trim().isEmpty ? '✨' : emojiCtrl.text.trim();
      final newMsg = msgCtrl.text.trim().isEmpty ? newTitle : msgCtrl.text.trim();
      setState(() {
        final copy = [..._statuses];
        copy[index] = StatusItem(emoji: newEmoji, title: newTitle, message: newMsg);
        _statuses = copy;
      });
      await _saveStatuses();
      _showSnack('Зміни збережено');
    }
  }

  Future<void> _openQuestionEditorDialog({CustomCheckQuestion? existing}) async {
    final emojiCtrl = TextEditingController(text: existing?.emoji ?? '💬');
    final questionCtrl = TextEditingController(text: existing?.question ?? '');
    final optionsCtrl = TextEditingController(
      text: (existing?.options ?? ['Так, усе добре', 'Потрібна увага']).join(', '),
    );

    final result = await showDialog<QuestionEditorResult>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(existing == null ? 'Нове запитання та відповіді' : 'Змінити запитання'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: emojiCtrl,
                decoration: const InputDecoration(labelText: 'Будь-який смайлик (напр. 🌸 або 🩺)'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: questionCtrl,
                decoration: const InputDecoration(
                  labelText: 'Запитання',
                  hintText: 'Наприклад: Як ти почуваєшся сьогодні?',
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: optionsCtrl,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: 'Варіанти відповідей (через кому)',
                  hintText: 'Так, усе добре, Втомився/лася, Потрібна допомога',
                ),
              ),
            ],
          ),
        ),
        actions: [
          if (existing != null)
            TextButton(
              style: TextButton.styleFrom(foregroundColor: const Color(0xFFB91C1C)),
              onPressed: () => Navigator.pop(ctx, QuestionEditorResult(delete: true)),
              child: const Text('Видалити'),
            ),
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Скасувати'),
          ),
          FilledButton(
            onPressed: () {
              final qText = questionCtrl.text.trim();
              if (qText.isEmpty) return;
              final parsedOpts = optionsCtrl.text
                  .split(',')
                  .map((s) => s.trim())
                  .where((s) => s.isNotEmpty)
                  .toList();
              Navigator.pop(
                ctx,
                QuestionEditorResult(
                  delete: false,
                  emoji: emojiCtrl.text.trim().isEmpty ? '💬' : emojiCtrl.text.trim(),
                  question: qText,
                  options: parsedOpts.isEmpty ? ['Так, усе добре'] : parsedOpts,
                ),
              );
            },
            child: const Text('Зберегти'),
          ),
        ],
      ),
    );

    if (result == null) return;

    if (result.delete && existing != null) {
      setState(() {
        _questions = _questions.where((q) => q.id != existing.id).toList();
      });
      await _saveQuestions();
      _showSnack('Запитання видалено');
      return;
    }

    setState(() {
      if (existing == null) {
        _questions = [
          ..._questions,
          CustomCheckQuestion(
            id: 'q_${DateTime.now().millisecondsSinceEpoch}',
            emoji: result.emoji,
            question: result.question,
            options: result.options,
          ),
        ];
      } else {
        _questions = _questions
            .map((q) => q.id == existing.id
                ? q.copyWith(
                    emoji: result.emoji,
                    question: result.question,
                    options: result.options,
                  )
                : q)
            .toList();
      }
    });
    await _saveQuestions();
    _showSnack('Запитання та варіанти відповідей збережено');
  }

  Future<void> _answerQuestion(CustomCheckQuestion q, String chosenAnswer) async {
    final today = _todayKey();
    setState(() {
      _questions = _questions
          .map((item) => item.id == q.id
              ? item.copyWith(lastAnswer: chosenAnswer, lastAnsweredDate: today)
              : item)
          .toList();
    });
    await _saveQuestions();

    await _dispatchEvent(
      {
        'type': 'status',
        'label': 'Повідомлення',
        'message': chosenAnswer,
      },
      '✓ Відповідь «$chosenAnswer» відправлено близьким',
      historyEmoji: q.emoji,
      historyTitle: q.question,
      historyMessage: chosenAnswer,
    );
  }

  Future<void> _pickReminderTime(int slotIndex) async {
    final parts = _reminderTimes[slotIndex].split(':');
    final initialHour = int.tryParse(parts[0]) ?? 12;
    final initialMinute = int.tryParse(parts.length > 1 ? parts[1] : '0') ?? 0;

    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: initialHour, minute: initialMinute),
      helpText: 'Оберіть час нагадування #${slotIndex + 1}',
    );

    if (picked == null) return;
    final formatted =
        '${picked.hour.toString().padLeft(2, '0')}:${picked.minute.toString().padLeft(2, '0')}';

    setState(() {
      final updated = List<String>.from(_reminderTimes);
      updated[slotIndex] = formatted;
      _reminderTimes = updated;
    });
    await _saveScheduleSettings();
    _showSnack('Час нагадування #${slotIndex + 1} змінено на $formatted');
  }

  void _openSosScreen() {
    HapticFeedback.heavyImpact();
    Navigator.of(context).push(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => FullScreenSosPage(
          senderName: _effectiveSenderName(),
          subtitle: 'Натисніть кнопку нижче, щоб терміново сповістити близьких.',
          isIncomingAlert: false,
          onSendSos: () => _dispatchEvent(
            {'type': 'silent_sos'},
            '🚨 СИГНАЛ SOS ВІДПРАВЛЕНО БЛИЗЬКИМ',
            historyEmoji: '🚨',
            historyTitle: 'СИГНАЛ SOS',
            historyMessage: 'Потрібна термінова увага та зв’язок',
            historyIsAlert: true,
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
      _buildHabitsTab(),
      _buildMyProfileTab(),
    ];

    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _disguiseDesignEnabled ? 'Щоденник звичок' : 'Calm Tracker',
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 20),
            ),
            Text(
              '${_effectiveSenderName()} • Близьких: ${_contacts.length}',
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
            icon: Icon(Icons.self_improvement_outlined),
            selectedIcon: Icon(Icons.self_improvement_rounded),
            label: 'Звички',
          ),
          NavigationDestination(
            icon: Icon(Icons.person_outline_rounded),
            selectedIcon: Icon(Icons.person_rounded),
            label: 'Мій профіль',
          ),
        ],
      ),
    );
  }

  Widget _buildHomeTab() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        AnimatedContainer(
          duration: const Duration(milliseconds: 250),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          decoration: BoxDecoration(
            color: _bannerIsSuccess ? const Color(0xFFD1FAE5) : const Color(0xFFE7F2EE),
            borderRadius: BorderRadius.circular(16),
            border: _bannerIsSuccess ? Border.all(color: const Color(0xFF10B981)) : null,
          ),
          child: Row(
            children: [
              Icon(
                _bannerIsSuccess ? Icons.check_circle_rounded : Icons.verified_user_rounded,
                size: 20,
                color: _bannerIsSuccess ? const Color(0xFF047857) : const Color(0xFF2F6F65),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  _lastBanner,
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                    color: _bannerIsSuccess ? const Color(0xFF065F46) : const Color(0xFF1F3A34),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text(
              'Швидкі статуси',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
            ),
            TextButton.icon(
              onPressed: _addCustomStatusDialog,
              icon: const Icon(Icons.add, size: 18),
              label: const Text('Свій статус'),
            ),
          ],
        ),
        const SizedBox(height: 6),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: _statuses.length,
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            mainAxisSpacing: 8,
            crossAxisSpacing: 8,
            childAspectRatio: 2.35,
          ),
          itemBuilder: (context, index) {
            final item = _statuses[index];
            return InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: _sending
                  ? null
                  : () => _dispatchEvent(
                        {
                          'type': 'status',
                          'label': 'Повідомлення',
                          'message': item.message,
                        },
                        '✓ Відправлено (${item.title})',
                        historyEmoji: item.emoji,
                        historyTitle: item.title,
                        historyMessage: item.message,
                      ),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Row(
                  children: [
                    Text(item.emoji, style: const TextStyle(fontSize: 22)),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        item.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 14,
                          height: 1.15,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Змінити або видалити',
                      visualDensity: VisualDensity.compact,
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                      icon: const Icon(
                        Icons.edit_outlined,
                        size: 16,
                        color: Color(0xFF9CA3AF),
                      ),
                      onPressed: () => _editOrDeleteStatusDialog(index),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
        const SizedBox(height: 16),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text(
              'Останні сигнали від близьких',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
            ),
            IconButton(
              tooltip: 'Оновити зараз',
              onPressed: _pollInbox,
              icon: const Icon(Icons.refresh_rounded, size: 20),
            ),
          ],
        ),
        const SizedBox(height: 4),
        if (_inboxEvents.isEmpty)
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16)),
            child: const Text(
              'Поки немає вхідних відміток. Коли близькі надішлють повідомлення або SOS, вони з’являться тут.',
              style: TextStyle(color: Color(0xFF6B7280), fontSize: 13),
            ),
          )
        else
          ..._inboxEvents.take(10).map((ev) {
            final senderDisplay = _resolveContactDisplayName(ev.senderId, ev.senderName);
            final displayBody = ev.message.isNotEmpty ? ev.message : ev.title;
            final timeStr = _formatTimestamp(ev.createdAt);

            return Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.all(13),
              decoration: BoxDecoration(
                color: ev.isAlert ? const Color(0xFFFEF2F2) : Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: ev.isAlert ? Border.all(color: const Color(0xFFEF4444)) : null,
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    ev.isAlert ? Icons.warning_amber_rounded : Icons.chat_bubble_outline_rounded,
                    size: 20,
                    color: ev.isAlert ? const Color(0xFFB91C1C) : const Color(0xFF2F6F65),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Text(
                                'Від: $senderDisplay',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w800,
                                  color: ev.isAlert
                                      ? const Color(0xFFB91C1C)
                                      : const Color(0xFF2F6F65),
                                ),
                              ),
                            ),
                            if (timeStr.isNotEmpty)
                              Text(
                                timeStr,
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: Color(0xFF6B7280),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          displayBody,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: ev.isAlert ? const Color(0xFF991B1B) : const Color(0xFF111827),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            );
          }),
        const SizedBox(height: 16),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text(
              'Історія моїх відправок',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
            ),
            if (_sentHistory.isNotEmpty)
              TextButton(
                onPressed: _clearSentHistory,
                child: const Text('Очистити', style: TextStyle(fontSize: 12)),
              ),
          ],
        ),
        const SizedBox(height: 4),
        if (_sentHistory.isEmpty)
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16)),
            child: const Text(
              'Тут зберігатиметься ваш журнал відправлених статусів і час відправки.',
              style: TextStyle(color: Color(0xFF6B7280), fontSize: 13),
            ),
          )
        else
          ..._sentHistory.take(8).map((item) {
            final timeStr = _formatTimestamp(item.sentAt);
            return Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
              decoration: BoxDecoration(
                color: item.isAlert ? const Color(0xFFFEF2F2) : Colors.white,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                children: [
                  Text(item.emoji, style: const TextStyle(fontSize: 18)),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      item.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                        color: item.isAlert ? const Color(0xFF991B1B) : const Color(0xFF1F2937),
                      ),
                    ),
                  ),
                  if (timeStr.isNotEmpty)
                    Text(
                      timeStr,
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF6B7280),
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
              const SizedBox(height: 14),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                alignment: WrapAlignment.center,
                children: _walkPresetMinutes.map((mins) {
                  final selected = _selectedMins == mins;
                  return ChoiceChip(
                    label: Text(_formatMinutesLabel(mins)),
                    selected: selected,
                    onSelected: (_) => _selectWalkMins(mins),
                  );
                }).toList(),
              ),
              const SizedBox(height: 22),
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
                                : (_awaitingReturnConfirm
                                    ? 'чекає підтвердження'
                                    : (_timerExpiredCheck ? 'час вийшов' : 'готовий')),
                            style: const TextStyle(color: Color(0xFF6B7280)),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 22),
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
                    _timerRunning ? 'Я вдома — завершити прогулянку' : 'Пішов/пішла гуляти',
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
                        'Час вийшов: чи все добре та чи ви вже вдома?',
                        style: TextStyle(fontWeight: FontWeight.w800, color: Color(0xFF78350F)),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: FilledButton(
                              onPressed: _confirmReturnedHome,
                              child: const Text('Так, я вдома'),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: OutlinedButton(
                              style: OutlinedButton.styleFrom(
                                foregroundColor: const Color(0xFF991B1B),
                                side: const BorderSide(color: Color(0xFF991B1B)),
                              ),
                              onPressed: _markNotHomeYet,
                              child: const Text('Ні, ще не вдома'),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
              if (_awaitingReturnConfirm) ...[
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFEF2F2),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: const Color(0xFFEF4444)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Повідомлено близьким: людина ще не повернулася додому.',
                        style: TextStyle(fontWeight: FontWeight.w800, color: Color(0xFF991B1B)),
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        'Натисніть «Я вдома», коли повернетеся, або відкрийте SOS, якщо потрібна термінова допомога.',
                        style: TextStyle(fontSize: 13, color: Color(0xFF7F1D1D)),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: FilledButton(
                              style: FilledButton.styleFrom(backgroundColor: const Color(0xFF2F6F65)),
                              onPressed: _confirmReturnedHome,
                              child: const Text('Я вдома'),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: FilledButton(
                              style: FilledButton.styleFrom(backgroundColor: const Color(0xFFB91C1C)),
                              onPressed: _openSosScreen,
                              child: const Text('Терміновий SOS'),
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

  Widget _buildHabitsTab() {
    final today = _todayKey();

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Розклад нагадувань за день',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 6),
              const Text(
                'Оберіть скільки разів на день питати та вкажіть точний час, щоб нагадування не турбували вночі чи вранці.',
                style: TextStyle(fontSize: 13, color: Color(0xFF5C6B66)),
              ),
              const SizedBox(height: 14),
              const Text(
                'Скільки разів на день:',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: [1, 2, 3].map((count) {
                  final selected = _remindersPerDay == count;
                  return ChoiceChip(
                    label: Text('$count ${_countWord(count)}'),
                    selected: selected,
                    onSelected: (_) async {
                      setState(() => _remindersPerDay = count);
                      await _saveScheduleSettings();
                      _showSnack('Встановлено $count ${_countWord(count)} на день');
                    },
                  );
                }).toList(),
              ),
              const SizedBox(height: 14),
              const Text(
                'Точний час спрацювання:',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              ...List.generate(_remindersPerDay, (idx) {
                return Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      alignment: Alignment.centerLeft,
                    ),
                    onPressed: () => _pickReminderTime(idx),
                    icon: const Icon(Icons.access_time_rounded),
                    label: Text(
                      'Нагадування #${idx + 1}: о ${_reminderTimes[idx]}  (змінити час)',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                );
              }),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text(
              'Запитання та варіанти відповідей',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
            ),
            FilledButton.icon(
              onPressed: () => _openQuestionEditorDialog(),
              icon: const Icon(Icons.add, size: 18),
              label: const Text('Додати'),
            ),
          ],
        ),
        const SizedBox(height: 8),
        ..._questions.map((q) {
          final answeredToday = q.lastAnsweredDate == today && q.lastAnswer != null;
          return Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(q.emoji, style: const TextStyle(fontSize: 26)),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            q.question,
                            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                          ),
                          if (answeredToday) ...[
                            const SizedBox(height: 4),
                            Text(
                              'Сьогодні обрано: ${q.lastAnswer}',
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: Color(0xFF2F6F65),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Змінити запитання або видалити',
                      onPressed: () => _openQuestionEditorDialog(existing: q),
                      icon: const Icon(Icons.edit_outlined, size: 20),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: q.options.map((opt) {
                    final isPickedToday = answeredToday && q.lastAnswer == opt;
                    return FilledButton.tonal(
                      style: FilledButton.styleFrom(
                        backgroundColor:
                            isPickedToday ? const Color(0xFFD1FAE5) : const Color(0xFFF0F4F2),
                        foregroundColor: const Color(0xFF1F3A34),
                      ),
                      onPressed: _sending ? null : () => _answerQuestion(q, opt),
                      child: Text(
                        opt,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    );
                  }).toList(),
                ),
              ],
            ),
          );
        }),
      ],
    );
  }

  Widget _buildMyProfileTab() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        // 1. Шапка профілю + індикатор ПРО-статусу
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
                    'Мій профіль',
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: _isProActive ? const Color(0xFFD1FAE5) : const Color(0xFFF3F4F6),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      _isProActive ? 'ПРО АКТИВНИЙ' : 'БАЗОВИЙ ПЛАН',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: _isProActive ? const Color(0xFF065F46) : const Color(0xFF4B5563),
                      ),
                    ),
                  ),
                ],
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
                        labelText: 'Ваше ім’я (напр. Саша або Мама)',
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
        const SizedBox(height: 12),

        // 2. Перемикач вкладок усередині профілю: Близькі / Відновити / ПРО і захист
        SegmentedButton<int>(
          segments: const [
            ButtonSegment<int>(
              value: 0,
              icon: Icon(Icons.people_outline, size: 18),
              label: Text('Близькі'),
            ),
            ButtonSegment<int>(
              value: 1,
              icon: Icon(Icons.restore_rounded, size: 18),
              label: Text('Відновити'),
            ),
            ButtonSegment<int>(
              value: 2,
              icon: Icon(Icons.workspace_premium_outlined, size: 18),
              label: Text('ПРО'),
            ),
          ],
          selected: {_profileSectionIndex},
          onSelectionChanged: (selection) {
            setState(() => _profileSectionIndex = selection.first);
          },
        ),
        const SizedBox(height: 12),

        // 3. Вміст обраної підвкладки
        if (_profileSectionIndex == 0) ...[
          _buildInviteAndContactsSection(),
        ] else if (_profileSectionIndex == 1) ...[
          _buildRestoreProfileSection(),
        ] else ...[
          _buildProAndPrivacySection(),
        ],
      ],
    );
  }

  Widget _buildInviteAndContactsSection() {
    return Column(
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Запросити близьких людей',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 6),
              const Text(
                'Створіть 6-значний код для близької людини або введіть її код нижче.',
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
        const SizedBox(height: 12),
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
              const SizedBox(height: 6),
              if (_contacts.isEmpty)
                const Text(
                  'Поки немає підключених контактів. Додайте маму, тата чи друга за 6-значним кодом.',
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

  Widget _buildRestoreProfileSection() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Відновити усе на новому телефоні',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 6),
          const Text(
            'Без акаунтів і паролів: отримайте резервний код на поточному пристрої та введіть його на новому, щоб перенести контакти і профіль.',
            style: TextStyle(fontSize: 13, color: Color(0xFF5C6B66)),
          ),
          const SizedBox(height: 12),
          FilledButton.tonalIcon(
            onPressed: _createBackupCode,
            icon: const Icon(Icons.vpn_key_outlined),
            label: Text(_backupCode == null ? 'Отримати код відновлення' : 'Оновити резервний код'),
          ),
          if (_backupCode != null) ...[
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFF0F4F2),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: SelectableText(
                      _backupCode!,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 1.5,
                        color: Color(0xFF1F3A34),
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Скопіювати код',
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: _backupCode!));
                      _showSnack('Код відновлення скопійовано');
                    },
                    icon: const Icon(Icons.copy_rounded),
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
                  controller: _restoreCodeController,
                  textCapitalization: TextCapitalization.characters,
                  decoration: const InputDecoration(
                    labelText: 'Ввести код відновлення',
                    hintText: 'CALM-123456-ABC',
                    border: OutlineInputBorder(),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton(
                onPressed: _restoreFromBackupCode,
                child: const Text('Відновити'),
              ),
            ],
          ),
          if (_backupStatus.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              _backupStatus,
              style: const TextStyle(fontWeight: FontWeight.w600, color: Color(0xFF2F6F65)),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildProAndPrivacySection() {
    return Column(
      children: [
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
                    'Статус ПРО-версії',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                  ),
                  Icon(
                    _isProActive ? Icons.verified_rounded : Icons.lock_outline_rounded,
                    color: _isProActive ? const Color(0xFF047857) : const Color(0xFF6B7280),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                _isProActive
                    ? 'У вас активна ПРО-версія: доступні розширені налаштування приватності та додаткові можливості.'
                    : 'Зараз використовується базовий план. Тут відображатиметься ваш статус ПРО-доступу.',
                style: const TextStyle(fontSize: 13, color: Color(0xFF5C6B66)),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Додаткові функції (каркас)',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 8),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                secondary: const Icon(Icons.visibility_off_outlined),
                title: const Text(
                  'Дизайн для конспірації',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: const Text(
                  'Маскує заголовок додатка під нейтральний «Щоденник звичок» (далі додамо зміну тем і підписів).',
                  style: TextStyle(fontSize: 12),
                ),
                value: _disguiseDesignEnabled,
                onChanged: _toggleDisguiseDesign,
              ),
              const Divider(height: 16),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                secondary: const Icon(Icons.location_on_outlined),
                title: const Text(
                  'Геолокація при тривозі',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: const Text(
                  'Дозволити передачу координат у сигналі SOS або при затримці з прогулянки (каркас під підключення GPS).',
                  style: TextStyle(fontSize: 12),
                ),
                value: _geolocationEnabled,
                onChanged: _toggleGeolocation,
              ),
            ],
          ),
        ),
      ],
    );
  }

  String _countWord(int n) {
    if (n == 1) return 'раз';
    return 'рази';
  }
}

class FullScreenSosPage extends StatefulWidget {
  final String senderName;
  final String subtitle;
  final bool isIncomingAlert;
  final Future<bool> Function() onSendSos;

  const FullScreenSosPage({
    super.key,
    required this.senderName,
    required this.subtitle,
    required this.isIncomingAlert,
    required this.onSendSos,
  });

  @override
  State<FullScreenSosPage> createState() => _FullScreenSosPageState();
}

class _FullScreenSosPageState extends State<FullScreenSosPage> {
  bool _sending = false;
  bool _sentSuccess = false;
  String _feedbackText = '';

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
                    widget.isIncomingAlert ? 'ВХІДНИЙ SOS' : 'ТРИВОГА SOS',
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
                  Icon(
                    _sentSuccess
                        ? Icons.check_circle_rounded
                        : Icons.notifications_active_rounded,
                    color: _sentSuccess ? const Color(0xFF6EE7B7) : Colors.amberAccent,
                    size: 96,
                  ),
                  const SizedBox(height: 20),
                  Text(
                    'Відправник: ${widget.senderName}',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 22,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    widget.subtitle,
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Color(0xFFFEE2E2), fontSize: 17),
                  ),
                  if (!widget.isIncomingAlert) ...[
                    const SizedBox(height: 28),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor:
                              _sentSuccess ? const Color(0xFF10B981) : Colors.white,
                          foregroundColor:
                              _sentSuccess ? Colors.white : const Color(0xFF991B1B),
                          padding: const EdgeInsets.symmetric(vertical: 18),
                        ),
                        onPressed: _sending
                            ? null
                            : () async {
                                HapticFeedback.vibrate();
                                setState(() {
                                  _sending = true;
                                  _feedbackText = 'Відправляємо сигнал SOS...';
                                });
                                final ok = await widget.onSendSos();
                                if (!mounted) return;
                                setState(() {
                                  _sending = false;
                                  _sentSuccess = ok;
                                  _feedbackText = ok
                                      ? '✓ Сигнал SOS успішно відправлено близьким!'
                                      : 'Помилка відправки — перевірте інтернет';
                                });
                              },
                        child: Text(
                          _sending
                              ? 'ВІДПРАВЛЯЄМО...'
                              : (_sentSuccess
                                  ? '✓ СИГНАЛ SOS ВІДПРАВЛЕНО'
                                  : 'НАДІСЛАТИ СИГНАЛ SOS'),
                          style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15),
                        ),
                      ),
                    ),
                    if (_feedbackText.isNotEmpty) ...[
                      const SizedBox(height: 14),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.black26,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Text(
                          _feedbackText,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w800,
                            fontSize: 15,
                          ),
                        ),
                      ),
                    ],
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
                  child: Text(
                    widget.isIncomingAlert ? 'Підтвердити та закрити' : 'Закрити екран',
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
