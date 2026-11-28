import 'dart:convert';

import 'crypto_pin.dart';
import 'models.dart';

class WalHashChain {
  static const String genesisPrevHash =
      '0000000000000000000000000000000000000000000000000000000000000000';

  static String canonicalJson(dynamic value) {
    if (value is Map) {
      final sortedKeys = value.keys.map((k) => k.toString()).toList()..sort();
      final parts = <String>[];
      for (final key in sortedKeys) {
        parts.add('${jsonEncode(key)}:${canonicalJson(value[key])}');
      }
      return '{${parts.join(',')}}';
    }
    if (value is List) {
      return '[${value.map(canonicalJson).join(',')}]';
    }
    return jsonEncode(value);
  }

  static String computeEventHash({
    required int seq,
    required String eventId,
    required String eventType,
    required DateTime occurredAt,
    required ActorRole actorRole,
    required Map<String, dynamic> payload,
    required String prevHash,
  }) {
    final canonical = [
      seq.toString(),
      eventId,
      eventType,
      occurredAt.toUtc().toIso8601String(),
      actorRole.code,
      canonicalJson(payload),
      prevHash,
    ].join('|');
    return Sha256.hexDigest(canonical);
  }

  static WalEvent buildEvent({
    required int seq,
    required String eventId,
    required String eventType,
    required DateTime occurredAt,
    required ActorRole actorRole,
    required Map<String, dynamic> payload,
    required String prevHash,
  }) {
    final normalizedTime = occurredAt.toUtc();
    final hash = computeEventHash(
      seq: seq,
      eventId: eventId,
      eventType: eventType,
      occurredAt: normalizedTime,
      actorRole: actorRole,
      payload: payload,
      prevHash: prevHash,
    );
    return WalEvent(
      seq: seq,
      eventId: eventId,
      eventType: eventType,
      occurredAt: normalizedTime,
      actorRole: actorRole,
      payload: payload,
      prevHash: prevHash,
      hash: hash,
    );
  }

  static WalVerificationResult verifyChain(List<WalEvent> events) {
    if (events.isEmpty) {
      return const WalVerificationResult(
        isValid: true,
        totalEvents: 0,
        tailHash: genesisPrevHash,
      );
    }

    var expectedPrev = genesisPrevHash;
    for (var i = 0; i < events.length; i++) {
      final event = events[i];
      final expectedSeq = i + 1;
      if (event.seq != expectedSeq) {
        return WalVerificationResult(
          isValid: false,
          totalEvents: events.length,
          tailHash: expectedPrev,
          brokenAtSeq: event.seq,
          reason: 'Urutan seq putus: diharapkan $expectedSeq tetapi tertulis ${event.seq}.',
        );
      }
      if (event.prevHash != expectedPrev) {
        return WalVerificationResult(
          isValid: false,
          totalEvents: events.length,
          tailHash: expectedPrev,
          brokenAtSeq: event.seq,
          reason: 'Rantai prevHash tidak cocok pada seq #${event.seq}.',
        );
      }
      final recomputed = computeEventHash(
        seq: event.seq,
        eventId: event.eventId,
        eventType: event.eventType,
        occurredAt: event.occurredAt,
        actorRole: event.actorRole,
        payload: event.payload,
        prevHash: event.prevHash,
      );
      if (recomputed != event.hash) {
        return WalVerificationResult(
          isValid: false,
          totalEvents: events.length,
          tailHash: expectedPrev,
          brokenAtSeq: event.seq,
          reason: 'Isi event seq #${event.seq} berubah (hash SHA-256 tidak cocok).',
        );
      }
      expectedPrev = event.hash;
    }

    return WalVerificationResult(
      isValid: true,
      totalEvents: events.length,
      tailHash: expectedPrev,
    );
  }
}
