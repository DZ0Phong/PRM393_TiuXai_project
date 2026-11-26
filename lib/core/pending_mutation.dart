import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';

class PendingMutationNotSavedException implements Exception {
  final String message;
  const PendingMutationNotSavedException(this.message);

  @override
  String toString() => message;
}

class PendingMutationStore {
  static final Map<String, Future<void>> _writes = {};
  static final Map<String, (String, Future<void>)> _sends = {};

  String key(String uid) => 'pending_mutation_v1_$uid';

  Future<T> _serialized<T>(String storageKey, Future<T> Function() action) {
    final previous = _writes[storageKey] ?? Future<void>.value();
    final result = previous.then((_) => action());
    final settled = result.then<void>((_) {}, onError: (Object _) {});
    _writes[storageKey] = settled;
    settled.then((_) {
      if (identical(_writes[storageKey], settled)) _writes.remove(storageKey);
    });
    return result;
  }

  Future<Map<String, dynamic>?> load(String uid) async {
    final storageKey = key(uid);
    await _writes[storageKey];
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    final value = prefs.getString(storageKey);
    return value == null
        ? null
        : Map<String, dynamic>.from(jsonDecode(value) as Map);
  }

  Future<void> save(String uid, Map<String, dynamic> value) =>
      _serialized(key(uid), () async {
        final prefs = await SharedPreferences.getInstance();
        await prefs.reload();
        if (prefs.getString(key(uid)) != null) {
          throw StateError(
            'Có thao tác chờ chưa xác nhận; không ghi đè requestId',
          );
        }
        if (!await prefs.setString(key(uid), jsonEncode(value))) {
          throw StateError('Không lưu được thao tác chờ; chưa gửi lên server');
        }
      });

  // The optional ID keeps older callers compatible; round mutations always supply it.
  Future<bool> clear(String uid, {String? requestId}) => _serialized(
    key(uid),
    () async {
      final prefs = await SharedPreferences.getInstance();
      await prefs.reload();
      final stored = prefs.getString(key(uid));
      if (stored == null) return false;
      if (requestId != null) {
        final operation = Map<String, dynamic>.from(jsonDecode(stored) as Map);
        if ((operation['data'] as Map?)?['requestId'] != requestId) {
          return false;
        }
      }
      if (!await prefs.remove(key(uid))) {
        throw StateError(
          'Không xóa được thao tác chờ; thử lại cùng requestId vẫn an toàn',
        );
      }
      return true;
    },
  );

  Future<void> sendSaved(
    String uid,
    Map<String, dynamic> operation,
    Future<void> Function() send,
  ) {
    final requestId = (operation['data'] as Map?)?['requestId'];
    if (requestId is! String || requestId.isEmpty) {
      return Future.error(StateError('Thao tác chờ thiếu requestId'));
    }
    final storageKey = key(uid);
    final active = _sends[storageKey];
    if (active != null) {
      if (active.$1 != requestId) {
        return Future.error(StateError('Thao tác chờ khác đang được gửi'));
      }
      return active.$2;
    }
    final result = () async {
      final stored = await load(uid);
      if ((stored?['data'] as Map?)?['requestId'] != requestId) {
        throw StateError('Thao tác chờ chưa được lưu hoặc đã thay đổi');
      }
      await send();
    }();
    _sends[storageKey] = (requestId, result);
    result.then<void>(
      (_) {
        if (identical(_sends[storageKey]?.$2, result)) {
          _sends.remove(storageKey);
        }
      },
      onError: (Object _) {
        if (identical(_sends[storageKey]?.$2, result)) {
          _sends.remove(storageKey);
        }
      },
    );
    return result;
  }
}
