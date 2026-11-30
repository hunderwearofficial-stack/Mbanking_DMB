import 'dart:async';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../data/repositories/auth_repository.dart';

/// Fire-and-forget menu visit analytics tracker (self-hosted backend).
class MenuAnalytics {
  MenuAnalytics._();

  static void track(BuildContext context, String menuKey, String menuLabel) {
    try {
      final apiClient = context.read<AuthRepository>().apiClient;
      unawaited(
        apiClient
            .post(
              '/api/v1/analytics/menu-visit',
              data: {'menu_key': menuKey, 'menu_label': menuLabel},
            )
            .catchError((_) => null),
      );
    } catch (_) {
      // Never block UI navigation if provider is unavailable or offline.
    }
  }
}
