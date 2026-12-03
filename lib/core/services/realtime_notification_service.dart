import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../../main.dart';
import '../constants/api_constants.dart';
import '../network/api_client.dart';
import '../utils/notification_sound_helper.dart';
import '../widgets/app_toast.dart';

/// Real-Time Notification Coordinator for Attendify.
///
/// Features:
/// 1. Lifecycle-aware polling (checks every 4 seconds in foreground, pauses when backgrounded).
/// 2. Instant broadcast notification delivery to active screens without requiring manual refresh.
/// 3. Immediate sound trigger for sound-eligible notifications using [NotificationSoundHelper].
/// 4. Sound deduplication preventing repeat chimes for identical notification IDs.
/// 5. Global [unreadCount] ValueNotifier reacting instantly across all dashboard bells.
/// 6. In-app banner alert via [AppToast] for immediate foreground visual confirmation.
class RealtimeNotificationService with WidgetsBindingObserver {
  static final RealtimeNotificationService _instance = RealtimeNotificationService._internal();
  factory RealtimeNotificationService() => _instance;
  RealtimeNotificationService._internal() {
    ApiClient().addSessionClearedListener(_handleSessionCleared);
  }

  /// Reactive unread notification counter for app-wide UI badges.
  final ValueNotifier<int> unreadCount = ValueNotifier<int>(0);

  /// Broadcast stream emitting incoming notifications as they arrive in real-time.
  final StreamController<Map<String, dynamic>> _notificationStream =
      StreamController<Map<String, dynamic>>.broadcast();

  Stream<Map<String, dynamic>> get onNotificationReceived => _notificationStream.stream;

  Timer? _pollTimer;
  int _lastKnownId = 0;
  bool _isInitialSeeded = false;
  bool _isInitialized = false;
  bool _isSyncing = false;
  bool _pendingSync = false;
  bool _pendingInitialSync = false;
  int _sessionEpoch = 0;
  int _mutationEpoch = 0;
  String? _activeToken;
  Duration pollInterval = const Duration(seconds: 4);

  bool get isInitialSeeded => _isInitialSeeded;
  int get lastKnownId => _lastKnownId;
  int get mutationEpoch => _mutationEpoch;

  void _handleSessionCleared() {
    stop();
  }

  /// Visible for testing to reset state between test cases.
  @visibleForTesting
  void resetState({
    int lastKnownId = 0,
    int initialUnreadCount = 0,
    bool? isInitialSeeded,
  }) {
    _pollTimer?.cancel();
    _pollTimer = null;
    _sessionEpoch++;
    _mutationEpoch++;
    _lastKnownId = lastKnownId;
    _isInitialSeeded = isInitialSeeded ?? (lastKnownId > 0);
    unreadCount.value = max(0, initialUnreadCount);
    _isSyncing = false;
    _pendingSync = false;
    _pendingInitialSync = false;
    _activeToken = null;
    _isInitialized = false;
  }

  /// Initialize real-time notification synchronization upon app launch or login.
  void initialize() {
    if (_isInitialized) return;
    _isInitialized = true;

    try {
      WidgetsBinding.instance.addObserver(this);
    } catch (_) {}
    _startTimer();
    syncNotifications(isInitial: true);
  }

  void _startTimer() {
    _pollTimer?.cancel();
    _pollTimer = Timer.periodic(pollInterval, (_) => syncNotifications());
  }

  void _stopTimer() {
    _pollTimer?.cancel();
    _pollTimer = null;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _startTimer();
      syncNotifications();
    } else if (state == AppLifecycleState.paused || state == AppLifecycleState.detached) {
      _stopTimer();
    }
  }

  /// Synchronize notifications with the backend.
  /// On initial load, seeds the latest notification ID and initial unread count.
  /// On subsequent checks, queries for newly created notifications arriving after [_lastKnownId].
  Future<void> syncNotifications({bool isInitial = false}) async {
    var requestSessionEpoch = _sessionEpoch;
    var requestMutationEpoch = _mutationEpoch;

    if (_isSyncing) {
      _pendingSync = true;
      if (isInitial) _pendingInitialSync = true;
      return;
    }

    final token = await ApiClient().getToken();
    if (requestSessionEpoch != _sessionEpoch) {
      return;
    }
    if (token == null || token.isEmpty) {
      if (_isInitialSeeded || _lastKnownId > 0 || unreadCount.value != 0 || _activeToken != null) {
        _sessionEpoch++;
        _isInitialSeeded = false;
        _lastKnownId = 0;
        _activeToken = null;
        _pendingSync = false;
        _pendingInitialSync = false;
        unreadCount.value = 0;
      }
      return;
    }

    // Account switch detection: if token changed without stop(), wipe previous account state immediately.
    if (_activeToken != null && _activeToken != token) {
      _sessionEpoch++;
      _mutationEpoch++;
      requestSessionEpoch = _sessionEpoch;
      requestMutationEpoch = _mutationEpoch;
      _isInitialSeeded = false;
      _lastKnownId = 0;
      unreadCount.value = 0;
      isInitial = true;
    }
    _activeToken = token;

    if (_isSyncing) {
      _pendingSync = true;
      if (isInitial) _pendingInitialSync = true;
      return;
    }

    _isSyncing = true;
    try {
      if (!_isInitialSeeded || (isInitial && _lastKnownId == 0)) {
        // Initial sync: fetch latest page to establish the high-watermark ID
        final response = await ApiClient().get('${ApiConstants.notifications}?per_page=10');
        if (requestSessionEpoch != _sessionEpoch) return;

        if (response.success && response.data is List) {
          final List list = response.data as List;
          int maxId = 0;
          int localUnread = 0;
          for (final item in list) {
            if (item is Map) {
              final id = (item['id'] as num?)?.toInt() ?? 0;
              if (id > maxId) maxId = id;
              if (item['is_read'] != true && item['is_read'] != 1) {
                localUnread++;
              }
            }
          }
          final serverLatestId = (response.rawBody?['latest_id'] as num?)?.toInt();
          _lastKnownId = serverLatestId ?? maxId;
          _isInitialSeeded = true;

          if (requestMutationEpoch == _mutationEpoch) {
            final count = (response.rawBody?['unread_count'] as num?)?.toInt();
            unreadCount.value = max(0, count ?? localUnread);
          }
        }
      } else {
        // Incremental sync: only ask for notifications newer than _lastKnownId
        final endpoint = _lastKnownId > 0
            ? '${ApiConstants.notifications}?after_id=$_lastKnownId&per_page=10'
            : '${ApiConstants.notifications}?after_id=0&per_page=10';
        final response = await ApiClient().get(endpoint);
        if (requestSessionEpoch != _sessionEpoch) return;

        if (response.success && response.data is List) {
          final List list = response.data as List;
          final List<Map<String, dynamic>> newItems = [];

          for (final item in list) {
            if (item is Map) {
              final mapItem = Map<String, dynamic>.from(item);
              final int notifId = (mapItem['id'] as num?)?.toInt() ?? 0;
              if (notifId > _lastKnownId) {
                newItems.add(mapItem);
              }
            }
          }

          if (newItems.isNotEmpty) {
            // Sort ascending so notifications are processed chronologically
            newItems.sort((a, b) =>
                ((a['id'] as num?)?.toInt() ?? 0).compareTo((b['id'] as num?)?.toInt() ?? 0));

            for (final item in newItems) {
              final int notifId = (item['id'] as num?)?.toInt() ?? 0;
              if (notifId > _lastKnownId) {
                _lastKnownId = notifId;
              }

              // Extract sound details
              final type = item['notification_type'] as String?;
              final payload = item['payload'];
              String? sound;
              if (payload is Map) {
                sound = payload['sound'] as String?;
              } else if (payload is String && payload.isNotEmpty) {
                try {
                  final decoded = jsonDecode(payload);
                  if (decoded is Map) sound = decoded['sound'] as String?;
                } catch (_) {}
              }

              // 1. Play notification sound immediately upon arrival
              NotificationSoundHelper.playIfSoundEnabled(
                notificationId: notifId,
                soundName: sound,
                notificationType: type,
              );

              // 2. Emit to active listeners (e.g. NotificationsScreen)
              _notificationStream.add(item);

              // 3. Show in-app banner toast if app context is available
              _showForegroundToast(item);
            }

            if (requestMutationEpoch == _mutationEpoch) {
              final serverUnread = (response.rawBody?['unread_count'] as num?)?.toInt();
              if (serverUnread != null) {
                unreadCount.value = max(0, serverUnread);
              } else {
                unreadCount.value += newItems.length;
              }
            }
          } else {
            final serverLatestId = (response.rawBody?['latest_id'] as num?)?.toInt();
            final serverUnread = (response.rawBody?['unread_count'] as num?)?.toInt();
            if (serverLatestId == 0 && (serverUnread == null || serverUnread == 0)) {
              _lastKnownId = 0;
            }
            if (requestMutationEpoch == _mutationEpoch &&
                serverUnread != null &&
                serverUnread != unreadCount.value) {
              unreadCount.value = max(0, serverUnread);
            }
          }
        }
      }
    } catch (e) {
      debugPrint('RealtimeNotificationService sync error: $e');
    } finally {
      if (_sessionEpoch == requestSessionEpoch) {
        _isSyncing = false;
      }
    }

    if (_sessionEpoch == requestSessionEpoch && _pendingSync) {
      final rerunInitial = _pendingInitialSync;
      _pendingSync = false;
      _pendingInitialSync = false;
      await syncNotifications(isInitial: rerunInitial);
    } else if (_sessionEpoch == requestSessionEpoch) {
      _pendingSync = false;
      _pendingInitialSync = false;
    }
  }

  /// Show a non-intrusive in-app banner toast when an announcement arrives in foreground.
  void _showForegroundToast(Map<String, dynamic> notification) {
    try {
      final context = navigatorKey.currentContext;
      if (context == null || !context.mounted) return;

      final title = notification['title']?.toString() ?? 'New Announcement';
      final message = notification['message']?.toString() ?? '';
      final snippet = message.length > 80 ? '${message.substring(0, 80)}…' : message;

      AppToast.info(context, '$title: $snippet');
    } catch (_) {
      // Gracefully ignore toast errors during test execution or transitions
    }
  }

  /// Manually update unread count (e.g. after marking notifications read in NotificationsScreen).
  void updateUnreadCount(int count) {
    _mutationEpoch++;
    unreadCount.value = max(0, count);
  }

  /// Register FCM Device Token with the backend.
  Future<bool> registerDeviceToken(String fcmToken, [String? platform]) async {
    final effectivePlatform = platform ?? (kIsWeb ? 'web' : 'android');
    try {
      final response = await ApiClient().post(ApiConstants.deviceTokens, {
        'fcm_token': fcmToken,
        'platform': effectivePlatform,
      });
      return response.success;
    } catch (e) {
      debugPrint('Error registering device token: $e');
      return false;
    }
  }

  /// Deregister FCM Device Token upon user logout.
  Future<bool> deregisterDeviceToken(String fcmToken) async {
    try {
      final response = await ApiClient().delete(ApiConstants.deviceTokens, body: {
        'fcm_token': fcmToken,
      });
      return response.success;
    } catch (e) {
      debugPrint('Error deregistering device token: $e');
      return false;
    }
  }

  /// Stop polling and tear down state upon logout.
  void stop() {
    _stopTimer();
    _sessionEpoch++;
    _mutationEpoch++;
    _isSyncing = false;
    _isInitialSeeded = false;
    _lastKnownId = 0;
    _activeToken = null;
    _pendingSync = false;
    _pendingInitialSync = false;
    unreadCount.value = 0;
    _isInitialized = false;
    try {
      WidgetsBinding.instance.removeObserver(this);
    } catch (_) {}
  }
}
