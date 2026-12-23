// PREVIEW-ONLY infrastructure. NOT part of the shipped app.
//
// This file provides the "fake backend" used by preview mode so the ERP can be
// driven with sample data WITHOUT a server, WITHOUT a database and — most
// importantly — WITHOUT ever contacting the live API at api.anasbinmalik.org.
//
// It is imported only by lib/dev/main_preview.dart. lib/main.dart must NEVER
// import anything under lib/dev/.
import 'dart:convert';

import 'package:abm_madrasa/core/network/dio_client.dart' show apiBaseUrl;
import 'package:abm_madrasa/core/network/session_store.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

/// A canned HTTP response produced from in-memory data (never from the network).
class OfflineResponse {
  const OfflineResponse(this.statusCode, this.body);

  /// HTTP status code the fake backend should report.
  final int statusCode;

  /// The JSON-encodable body (Map, List, or null).
  final Object? body;
}

/// A [Dio] [HttpClientAdapter] that answers EVERY request from in-memory data.
///
/// It contains no [HttpClient], no socket, no `dart:io`/`dart:html` networking
/// of any kind — so by construction it is impossible for a request routed
/// through it to reach the network. As a visible, belt-and-suspenders guard it
/// also refuses (loudly) any request whose host is the live API, even though
/// the second `API_BASE_URL=http://127.0.0.1:9/api` lock means that can never
/// happen in practice.
class OfflineHttpAdapter implements HttpClientAdapter {
  OfflineHttpAdapter(this._resolve);

  final OfflineResponse Function(RequestOptions options) _resolve;

  /// Every request this adapter has served, for the no-network proof.
  final List<String> requestLog = <String>[];

  static const Map<String, List<String>> _jsonHeaders = {
    Headers.contentTypeHeader: ['application/json; charset=utf-8'],
  };

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final method = options.method.toUpperCase();
    final path = options.path.split('?').first;
    final host = options.uri.host;

    // Tripwire: this can never fire (the adapter does no IO and the base URL is
    // the loopback discard port), but if the host is ever the live API we make
    // it unmistakable in the logs and still return without touching the network.
    if (host.contains('anasbinmalik.org')) {
      final line = '🚨 [PREVIEW] BLOCKED live-API request: $method ${options.uri}';
      debugPrint(line);
      requestLog.add('BLOCKED $method ${options.uri}');
      return ResponseBody.fromString(
        jsonEncode({'error': 'preview-blocked-live-api'}),
        503,
        headers: _jsonHeaders,
      );
    }

    final res = _resolve(options);
    final tag = res.statusCode >= 200 && res.statusCode < 300
        ? 'served'
        : 'stub(${res.statusCode})';
    debugPrint('[PREVIEW-NET] $method $path -> $tag (in-memory, host=$host)');
    requestLog.add('$method $path -> ${res.statusCode}');

    final text = res.body == null ? '' : jsonEncode(res.body);
    return ResponseBody.fromString(text, res.statusCode, headers: _jsonHeaders);
  }

  @override
  void close({bool force = false}) {
    // Nothing to close — there is no underlying client.
  }
}

/// Builds the [Dio] used in preview mode: the real base URL (which, under the
/// second lock, is the loopback discard port) plus the offline adapter. The
/// adapter intercepts before any socket is opened, so the base URL host is
/// never actually dialled.
Dio buildOfflineDio(OfflineResponse Function(RequestOptions options) resolve) {
  final dio = Dio(BaseOptions(baseUrl: apiBaseUrl));
  dio.httpClientAdapter = OfflineHttpAdapter(resolve);
  return dio;
}

/// An in-memory [SessionStore] so preview mode can boot "already signed in" as
/// a chosen role WITHOUT writing to (or reading from) the device's real
/// SharedPreferences — so a real login on this device is left completely
/// untouched.
class InMemorySessionStore extends SessionStore {
  InMemorySessionStore({String? token, String? userJson})
      : _token = token,
        _userJson = userJson;

  String? _token;
  String? _userJson;

  @override
  Future<String?> readToken() async => _token;

  @override
  Future<void> saveToken(String token) async {
    _token = token;
  }

  @override
  Future<String?> readUser() async => _userJson;

  @override
  Future<void> saveUser(String userJson) async {
    _userJson = userJson;
  }

  @override
  Future<void> clear() async {
    _token = null;
    _userJson = null;
  }
}
