// PREVIEW ENTRYPOINT — run the ERP with sample data, no server, no live API.
//
//   flutter run -t lib/dev/main_preview.dart \
//     --dart-define=PREVIEW_ROLE=Teacher \
//     --dart-define=API_BASE_URL=http://127.0.0.1:9/api
//
// PREVIEW_ROLE picks which user to boot as (Teacher, Parent, Student,
// Head Master, Treasurer, Super Admin, IT Admin, Principal, Staff).
//
// Safety: this starts the SAME app (ABMMadrasaApp) with Riverpod overrides only
// — it changes no app logic. Two independent locks keep it off the network:
//   1. dioProvider is replaced with an adapter that answers every request from
//      in-memory fixtures and opens no socket;
//   2. API_BASE_URL points at the loopback discard port (127.0.0.1:9).
// connectivityProvider is forced "online" (its real version probes the live
// API), and the session store is in-memory (a real login on this device is
// untouched). lib/main.dart must NEVER import anything under lib/dev/.
import 'dart:convert';

import 'package:abm_madrasa/core/network/connectivity_provider.dart';
import 'package:abm_madrasa/core/network/dio_client.dart';
import 'package:abm_madrasa/core/network/session_store.dart';
import 'package:abm_madrasa/main.dart' show ABMMadrasaApp;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'preview_backend.dart';
import 'preview_fixtures.dart';
import 'preview_users.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();

  const rawRole = String.fromEnvironment('PREVIEW_ROLE', defaultValue: 'Teacher');
  final role = resolvePreviewRole(rawRole);
  final user = previewUserFor(role);

  debugPrint('================ ABM ERP — PREVIEW MODE ================');
  debugPrint('  Role         : $role   (PREVIEW_ROLE="$rawRole")');
  debugPrint('  API_BASE_URL : $apiBaseUrl');
  debugPrint('  Server/DB    : NONE — every request served from in-memory data');
  debugPrint('  Live API     : never contacted');
  debugPrint('========================================================');

  final offlineDio = buildOfflineDio(
    (options) => resolvePreviewRequest(options, currentUser: user),
  );

  runApp(
    ProviderScope(
      overrides: [
        // 1) All Dio traffic goes through the offline, no-socket adapter.
        dioProvider.overrideWithValue(offlineDio),
        // 2) Always "online" without probing the live backend.
        connectivityProvider.overrideWithValue(const AsyncValue<bool>.data(true)),
        // 3) In-memory session, pre-seeded so the app boots as the chosen role.
        sessionStoreProvider.overrideWithValue(
          InMemorySessionStore(
            token: 'preview-token-$role',
            userJson: jsonEncode(user),
          ),
        ),
      ],
      child: const ABMMadrasaApp(),
    ),
  );
}
