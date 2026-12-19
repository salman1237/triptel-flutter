import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_client.dart';
import '../../bootstrap/application/bootstrap_providers.dart';

/// FR-G18: one entry in the in-app inbox (`GET /notifications`, API.md §16):
/// staff announcements and the automatic package alerts.
class AppNotification {
  const AppNotification({
    required this.id,
    required this.kind,
    required this.title,
    required this.body,
    required this.data,
    this.createdAt,
  });

  final String id;

  /// ADMIN, EXPIRY or LOW_DATA.
  final String kind;
  final String title;
  final String body;
  final Map<String, String> data;
  final DateTime? createdAt;

  factory AppNotification.fromJson(Map<String, dynamic> json) =>
      AppNotification(
        id: json['id'] as String,
        kind: (json['kind'] as String?) ?? 'ADMIN',
        title: (json['title'] as String?) ?? '',
        body: (json['body'] as String?) ?? '',
        data: {
          for (final e in ((json['data'] as Map?) ?? const {}).entries)
            '${e.key}': '${e.value}',
        },
        createdAt: DateTime.tryParse('${json['created_at']}')?.toLocal(),
      );
}

abstract class NotificationsApi {
  /// Ties this install's FCM token to the signed-in account.
  Future<void> registerDevice(
      {required String token, required String platform, String? appVersion});

  Future<List<AppNotification>> list();
}

class NotificationsApiImpl implements NotificationsApi {
  NotificationsApiImpl(this._client);

  final ApiClient _client;

  @override
  Future<void> registerDevice(
      {required String token,
      required String platform,
      String? appVersion}) async {
    await _client.post('/notifications/devices', data: {
      'token': token,
      'platform': platform,
      if (appVersion != null) 'app_version': appVersion,
    });
  }

  @override
  Future<List<AppNotification>> list() async {
    final response = await _client.get('/notifications');
    return [
      for (final item in (response as List))
        AppNotification.fromJson(item as Map<String, dynamic>),
    ];
  }
}

final notificationsApiProvider = Provider<NotificationsApi>(
    (ref) => NotificationsApiImpl(ref.watch(apiClientProvider)));
