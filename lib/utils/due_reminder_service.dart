import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workmanager/workmanager.dart';

import '../db_helper.dart';
import '../pages/customers_page.dart';

/// Top-level background entry point required by WorkManager.
/// Runs even when the app is completely closed.
@pragma('vm:entry-point')
void dueReminderCallbackDispatcher() {
  Workmanager().executeTask((taskName, inputData) async {
    WidgetsFlutterBinding.ensureInitialized();
    try {
      await DueReminderService.initNotificationsOnly();
      await DueReminderService.checkAndNotifyHighDues();
      return true;
    } catch (e) {
      debugPrint('Background due reminder error: $e');
      return false;
    } finally {
      try {
        // Schedule tomorrow's check at the exact target time so it never drifts
        await DueReminderService.scheduleDailyAtConfiguredTime(
          forceTomorrow: true,
        );
      } catch (e) {
        debugPrint('Reschedule due reminder error: $e');
      }
    }
  });
}

class _OverdueEntry {
  final String name;
  final double dueAmount;
  final int inactiveDays;

  _OverdueEntry({
    required this.name,
    required this.dueAmount,
    required this.inactiveDays,
  });
}

class DueReminderService {
  // === CUSTOMIZE THESE SETTINGS AS NEEDED ===
  static const int inactiveDaysThreshold = 7; // 7+ days with no activity
  static const double minDueThreshold = 1000.0; // Minimum due (Rs.) to alert
  static const int defaultNotifyHour = 10; // 24-hour format (10 = 10:00 AM, 18 = 6:00 PM)
  static const int defaultNotifyMinute = 0; // Minute (0–59)
  // ==========================================

  static const String _oldPeriodicTaskUniqueName = 'daily_high_due_reminder_task';
  static const String _dailyTaskUniqueName = 'daily_specific_time_due_reminder';
  static const String _taskName = 'checkHighDueCustomers';
  static const String _channelId = 'high_due_reminders';
  static const String _channelName = 'Pending Due Reminders';
  static const String _lastNotifiedKey = 'last_due_reminder_date';
  static const String _notifyHourKey = 'due_reminder_hour';
  static const String _notifyMinuteKey = 'due_reminder_minute';
  static const String _openOverduePayload = 'open_overdue_customers';

  static final FlutterLocalNotificationsPlugin _notifications =
  FlutterLocalNotificationsPlugin();
  static GlobalKey<NavigatorState>? _navigatorKey;
  static bool _pendingOpenOverdueList = false;

  /// Call ONCE inside main() after WidgetsFlutterBinding.ensureInitialized()
  static Future<void> initialize({
    GlobalKey<NavigatorState>? navigatorKey,
  }) async {
    _navigatorKey = navigatorKey;

    await initNotificationsOnly(onTapPayload: _handleNotificationTap);

    // Ask notification permission on Android 13+
    await _notifications
    .resolvePlatformSpecificImplementation<
    AndroidFlutterLocalNotificationsPlugin>()
    ?.requestNotificationsPermission();

    // Initialize WorkManager for background execution when app is closed
    await Workmanager().initialize(
      dueReminderCallbackDispatcher,
      isInDebugMode: false,
    );

    // Cleanly remove the old 12-hour repeating task if it was previously scheduled
    await Workmanager().cancelByUniqueName(_oldPeriodicTaskUniqueName);

    // Schedule the next run at the specific configured time
    await scheduleDailyAtConfiguredTime();

    // Handle tap if the app was launched from a closed state via notification
    final launchDetails = await _notifications.getNotificationAppLaunchDetails();
    if (launchDetails?.didNotificationLaunchApp == true &&
      launchDetails?.notificationResponse?.payload == _openOverduePayload) {
      _pendingOpenOverdueList = true;
      }
  }

  /// Schedules a one-off WorkManager task targeting the exact hour & minute.
  /// When it fires, the background dispatcher reschedules it for tomorrow.
  static Future<void> scheduleDailyAtConfiguredTime({
    bool forceTomorrow = false,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final int hour = prefs.getInt(_notifyHourKey) ?? defaultNotifyHour;
    final int minute = prefs.getInt(_notifyMinuteKey) ?? defaultNotifyMinute;

    final now = DateTime.now();
    final todayKey = DateFormat('yyyy-MM-dd').format(now);
    final bool alreadySentToday = prefs.getString(_lastNotifiedKey) == todayKey;

    DateTime nextRun = DateTime(now.year, now.month, now.day, hour, minute);
    if (forceTomorrow || alreadySentToday || !nextRun.isAfter(now)) {
      nextRun = DateTime(now.year, now.month, now.day + 1, hour, minute);
    }

    final Duration delay = nextRun.difference(now);

    await Workmanager().registerOneOffTask(
      _dailyTaskUniqueName,
      _taskName,
      initialDelay: delay,
      existingWorkPolicy: ExistingWorkPolicy.replace,
    );
  }

  /// Optional helper if you later want to let the owner pick the time from Settings UI
  static Future<void> setReminderTime(int hour, int minute) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_notifyHourKey, hour);
    await prefs.setInt(_notifyMinuteKey, minute);
    await scheduleDailyAtConfiguredTime();
  }

  /// Call inside MainScreen's addPostFrameCallback so SplashScreen doesn't
  /// replace CustomersPage during a cold-start launch from the notification.
  static void openPendingIfNeeded() {
    if (_pendingOpenOverdueList && _navigatorKey?.currentState != null) {
      _pendingOpenOverdueList = false;
      _openOverdueInCustomersPage();
    }
  }

  /// Safe to call from both foreground and background isolates
  static Future<void> initNotificationsOnly({
    void Function(String? payload)? onTapPayload,
  }) async {
    const androidSettings = AndroidInitializationSettings('@mipmap/ic_launcher');
    const initSettings = InitializationSettings(android: androidSettings);

    await _notifications.initialize(
      initSettings,
      onDidReceiveNotificationResponse: (NotificationResponse response) {
        if (onTapPayload != null) {
          onTapPayload(response.payload);
        }
      },
    );
  }

  /// Sends ONE summary notification (never 100 individual alerts).
  /// Pass `forceTest: true` to test immediately without waiting for tomorrow.
  static Future<void> checkAndNotifyHighDues({bool forceTest = false}) async {
    final prefs = await SharedPreferences.getInstance();
    final todayKey = DateFormat('yyyy-MM-dd').format(DateTime.now());

    // Prevent notifying multiple times on the same day
    if (!forceTest && prefs.getString(_lastNotifiedKey) == todayKey) {
      return;
    }

    final customers = await DBHelper.getCustomers();
    final dbClient = await DBHelper.db;
    final txns = await dbClient.query(
      'transactions',
      columns: ['customerId', 'date'],
    );

    // Build latest transaction date map in one query
    final Map<int, DateTime> lastTxnDates = {};
    for (final txn in txns) {
      final int? cId = txn['customerId'] as int?;
      if (cId == null) continue;

      final dt = parseFlexibleDate(txn['date']?.toString() ?? '');
      if (dt != null &&
        (!lastTxnDates.containsKey(cId) || dt.isAfter(lastTxnDates[cId]!))) {
        lastTxnDates[cId] = dt;
        }
    }

    final now = DateTime.now();
    final List<_OverdueEntry> overdueList = [];

    for (final c in customers) {
      if (c.id == null) continue;

      final double due = double.tryParse(c.due.toString().trim()) ?? 0.0;
      if (due < minDueThreshold) continue;

      DateTime? latestActivity = parseFlexibleDate(c.createdAt.toString());
      final DateTime? lastTxn = lastTxnDates[c.id];
      if (lastTxn != null &&
        (latestActivity == null || lastTxn.isAfter(latestActivity))) {
        latestActivity = lastTxn;
        }

        if (latestActivity == null) continue;

        final int inactiveDays = now.difference(latestActivity).inDays;
      if (inactiveDays >= inactiveDaysThreshold) {
        overdueList.add(
          _OverdueEntry(
            name: c.name.toString(),
            dueAmount: due,
            inactiveDays: inactiveDays,
          ),
        );
      }
    }

    if (overdueList.isEmpty) return;

    // Sort highest due first
    overdueList.sort((a, b) => b.dueAmount.compareTo(a.dueAmount));

    final double totalPending =
    overdueList.fold(0.0, (sum, item) => sum + item.dueAmount);

    final settings = await DBHelper.getAppSettings();
    final savedShop = settings['shopName']?.toString().trim() ?? '';
    final shopName = savedShop.isNotEmpty ? savedShop : 'Asha Grill House';

    final top = overdueList.first;
    final moneyFormat = NumberFormat('#,##,##0.##', 'en_IN');
    final totalText = moneyFormat.format(totalPending);
    final topDueText = moneyFormat.format(top.dueAmount);

    final String title = overdueList.length == 1
    ? '⚠️ Pending Due: ${top.name} (₹$topDueText)'
    : '⚠️ ${overdueList.length} Customers Overdue • ₹$totalText';

    final String shortBody = overdueList.length == 1
    ? '${top.inactiveDays} days inactive. Tap to view & contact.'
    : 'Top due: ${top.name} (₹$topDueText, ${top.inactiveDays}d ago). Tap to see all.';

    final topLines = overdueList.take(5).map((item) {
      final amt = moneyFormat.format(item.dueAmount);
      return '• ${item.name}: ₹$amt (${item.inactiveDays}d ago)';
    }).join('\n');

    final String expandedBody = overdueList.length > 5
    ? '$topLines\n+ ${overdueList.length - 5} more pending.\nTap to view overdue customers.'
    : '$topLines\nTap to view & contact them.';

    final androidDetails = AndroidNotificationDetails(
      _channelId,
      _channelName,
      channelDescription:
      'Daily summary alert for customers with high pending dues and 7+ days of inactivity',
      importance: Importance.high,
      priority: Priority.high,
      styleInformation: BigTextStyleInformation(
        expandedBody,
        contentTitle: title,
        summaryText: shopName,
      ),
    );

    // Fixed ID 7001 ensures only ONE notification is shown/updated
    await _notifications.show(
      7001,
      title,
      shortBody,
      NotificationDetails(android: androidDetails),
      payload: _openOverduePayload,
    );

    if (!forceTest) {
      await prefs.setString(_lastNotifiedKey, todayKey);
    }
  }

  /// Shared date parser used by both DueReminderService and CustomersPage
  static DateTime? parseFlexibleDate(String raw) {
    final text = raw.trim();
    if (text.isEmpty) return null;

    final iso = DateTime.tryParse(text);
    if (iso != null) return iso;

    const formats = [
      'd-M-yyyy HH:mm:ss',
      'd-M-yyyy HH:mm',
      'd-M-yyyy H:m',
      'dd-MM-yyyy HH:mm',
      'd-M-yyyy',
      'dd-MM-yyyy',
      'd/M/yyyy',
      'dd/MM/yyyy',
      'yyyy-MM-dd HH:mm',
      'yyyy-MM-dd',
      'dd MMM yyyy, hh:mm a',
      'dd MMM yyyy',
    ];

    for (final pattern in formats) {
      try {
        return DateFormat(pattern).parse(text);
      } catch (_) {}
    }
    return null;
  }

  static void _handleNotificationTap(String? payload) {
    if (payload == _openOverduePayload) {
      _openOverdueInCustomersPage();
    }
  }

  static void _openOverdueInCustomersPage() {
    _navigatorKey?.currentState?.push(
      MaterialPageRoute(
        builder: (_) => const CustomersPage(initialSortType: 'overdue'),
      ),
    );
  }
}
