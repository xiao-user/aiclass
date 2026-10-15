import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/config/app_config.dart';
import '../../core/error/app_exception.dart';
import '../../core/network/api_client.dart';
import '../../core/network/gateway_endpoint.dart';
import '../../core/storage/secure_store.dart';
import '../../core/utils/ids.dart';
import 'profile_repository.dart';

/// Keys are capabilities, not profile IDs. All operations share one serialized store.
class LearningScopeStore {
  LearningScopeStore(this.store);
  final SecureStore store;
  Future<void> _pending = Future.value();
  static const _storageKey = 'learning_scope_v1';

  Future<T> _update<T>(T Function(Map<String, dynamic>) change) {
    final result = _pending.then((_) async {
      final raw = await store.read(_storageKey);
      final data = raw == null
          ? <String, dynamic>{}
          : jsonDecode(raw) as Map<String, dynamic>;
      final before = jsonEncode(data);
      final value = change(data);
      final after = jsonEncode(data);
      if (before != after) await store.write(_storageKey, after);
      return value;
    });
    _pending = result.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    return result;
  }

  Future<String> key(String binding) => _update((data) {
    final entry = Map<String, dynamic>.from(data[binding] as Map? ?? {});
    final key = entry['key'] as String? ?? newId();
    entry['key'] = key;
    data[binding] = entry;
    return key;
  });

  Future<void> rotate(String binding) => _update((data) {
    final entry = Map<String, dynamic>.from(data[binding] as Map? ?? {});
    final key = entry.remove('key');
    final pending = List<String>.from(entry['pending'] as List? ?? []);
    if (key != null && !pending.contains(key)) pending.add(key as String);
    entry['pending'] = pending;
    data[binding] = entry;
  });

  Future<List<String>> pending(String binding) => _update(
    (data) =>
        List<String>.from((data[binding] as Map?)?['pending'] as List? ?? []),
  );

  Future<void> acknowledged(String binding, String key) => _update((data) {
    final entry = Map<String, dynamic>.from(data[binding] as Map? ?? {});
    entry['pending'] = List<String>.from(entry['pending'] as List? ?? [])
      ..remove(key);
    data[binding] = entry;
  });
}

class LearningMemoryAccess {
  LearningMemoryAccess({
    required this.store,
    required this.dio,
    required String baseUrl,
    required String? token,
    required String profileId,
    this.remoteEnabled = true,
  }) : binding = sha256
           .convert(utf8.encode(jsonEncode([baseUrl, token, profileId])))
           .toString();

  final LearningScopeStore store;
  final Dio dio;
  final String binding;
  final bool remoteEnabled;
  Future<void>? _flushing;

  Future<Map<String, dynamic>> headers() async {
    try {
      final key = await store.key(binding);
      // Deletion retries never add an extra network round-trip to starting a tutor.
      unawaited(flushPending());
      return {'X-Learning-Key': key};
    } on Object catch (error) {
      throw AppException.from(error);
    }
  }

  Future<void> forget() async {
    await store.rotate(binding);
    if (!remoteEnabled) return;
    final flushing = _flushing;
    if (flushing == null) {
      unawaited(flushPending());
    } else {
      unawaited(flushing.then((_) => flushPending()));
    }
  }

  Future<void> flushPending() =>
      _flushing ??= _flush().whenComplete(() => _flushing = null);

  Future<void> _flush() async {
    if (!remoteEnabled) return;
    try {
      for (final key in await store.pending(binding)) {
        await dio.delete<void>(
          '/v1/learning/memory',
          options: Options(
            headers: {'X-Learning-Key': key},
            sendTimeout: const Duration(seconds: 5),
            receiveTimeout: const Duration(seconds: 5),
          ),
        );
        await store.acknowledged(binding, key);
      }
    } on Object {
      // Retain deletion intent durably. New requests already use a different scope.
    }
  }
}

final learningScopeStoreProvider = Provider<LearningScopeStore>(
  (ref) => LearningScopeStore(ref.watch(secureStoreProvider)),
);

final learningMemoryAccessProvider = Provider<LearningMemoryAccess?>((ref) {
  final remoteEnabled = ref.watch(serviceModeProvider) == ServiceMode.remote;
  final profile = ref.watch(currentProfileProvider);
  if (profile == null) return null;
  final endpoint = ref.watch(gatewayEndpointProvider);
  return LearningMemoryAccess(
    store: ref.watch(learningScopeStoreProvider),
    dio: ref.watch(dioProvider),
    baseUrl: endpoint.baseUrl,
    token: endpoint.token,
    profileId: profile.id,
    remoteEnabled: remoteEnabled,
  );
});
