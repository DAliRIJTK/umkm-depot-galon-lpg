import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'models.dart';

class Sha256 {
  static const List<int> _k = [
    0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5, 0x3956c25b, 0x59f111f1, 0x923f82a4, 0xab1c5ed5,
    0xd807aa98, 0x12835b01, 0x243185be, 0x550c7dc3, 0x72be5d74, 0x80deb1fe, 0x9bdc06a7, 0xc19bf174,
    0xe49b69c1, 0xefbe4786, 0x0fc19dc6, 0x240ca1cc, 0x2de92c6f, 0x4a7484aa, 0x5cb0a9dc, 0x76f988da,
    0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7, 0xc6e00bf3, 0xd5a79147, 0x06ca6351, 0x14292967,
    0x27b70a85, 0x2e1b2138, 0x4d2c6dfc, 0x53380d13, 0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85,
    0xa2bfe8a1, 0xa81a664b, 0xc24b8b70, 0xc76c51a3, 0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070,
    0x19a4c116, 0x1e376c08, 0x2748774c, 0x34b0bcb5, 0x391c0cb3, 0x4ed8aa4a, 0x5b9cca4f, 0x682e6ff3,
    0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208, 0x90befffa, 0xa4506ceb, 0xbef9a3f7, 0xc67178f2,
  ];

  static const List<int> _initH = [
    0x6a09e667, 0xbb67ae85, 0x3c6ef372, 0xa54ff53a,
    0x510e527f, 0x9b05688c, 0x1f83d9ab, 0x5be0cd19,
  ];

  static Uint8List digest(List<int> input) {
    final bitLen = input.length * 8;
    final padded = BytesBuilder()..add(input)..addByte(0x80);
    while ((padded.length + 8) % 64 != 0) {
      padded.addByte(0);
    }
    final lenBytes = ByteData(8)..setUint64(0, bitLen, Endian.big);
    padded.add(lenBytes.buffer.asUint8List());
    final data = padded.toBytes();

    final h = List<int>.from(_initH);
    final w = Uint32List(64);
    final chunkView = ByteData.sublistView(data);

    for (var offset = 0; offset < data.length; offset += 64) {
      for (var i = 0; i < 16; i++) {
        w[i] = chunkView.getUint32(offset + i * 4, Endian.big);
      }
      for (var i = 16; i < 64; i++) {
        final s0 = _rotr(w[i - 15], 7) ^ _rotr(w[i - 15], 18) ^ (w[i - 15] >>> 3);
        final s1 = _rotr(w[i - 2], 17) ^ _rotr(w[i - 2], 19) ^ (w[i - 2] >>> 10);
        w[i] = (w[i - 16] + s0 + w[i - 7] + s1) & 0xffffffff;
      }

      var a = h[0], b = h[1], c = h[2], d = h[3];
      var e = h[4], f = h[5], g = h[6], hh = h[7];

      for (var i = 0; i < 64; i++) {
        final s1 = _rotr(e, 6) ^ _rotr(e, 11) ^ _rotr(e, 25);
        final ch = (e & f) ^ ((~e) & g);
        final temp1 = (hh + s1 + ch + _k[i] + w[i]) & 0xffffffff;
        final s0 = _rotr(a, 2) ^ _rotr(a, 13) ^ _rotr(a, 22);
        final maj = (a & b) ^ (a & c) ^ (b & c);
        final temp2 = (s0 + maj) & 0xffffffff;

        hh = g;
        g = f;
        f = e;
        e = (d + temp1) & 0xffffffff;
        d = c;
        c = b;
        b = a;
        a = (temp1 + temp2) & 0xffffffff;
      }

      h[0] = (h[0] + a) & 0xffffffff;
      h[1] = (h[1] + b) & 0xffffffff;
      h[2] = (h[2] + c) & 0xffffffff;
      h[3] = (h[3] + d) & 0xffffffff;
      h[4] = (h[4] + e) & 0xffffffff;
      h[5] = (h[5] + f) & 0xffffffff;
      h[6] = (h[6] + g) & 0xffffffff;
      h[7] = (h[7] + hh) & 0xffffffff;
    }

    final out = ByteData(32);
    for (var i = 0; i < 8; i++) {
      out.setUint32(i * 4, h[i], Endian.big);
    }
    return out.buffer.asUint8List();
  }

  static String hexDigest(String text) => bytesToHex(digest(utf8.encode(text)));

  static int _rotr(int x, int n) => ((x >>> n) | (x << (32 - n))) & 0xffffffff;
}

class HmacSha256 {
  static Uint8List compute(List<int> key, List<int> message) {
    const blockSize = 64;
    var normalizedKey = key.length > blockSize ? Sha256.digest(key) : Uint8List.fromList(key);
    final paddedKey = Uint8List(blockSize)..setRange(0, normalizedKey.length, normalizedKey);

    final oKeyPad = Uint8List(blockSize);
    final iKeyPad = Uint8List(blockSize);
    for (var i = 0; i < blockSize; i++) {
      oKeyPad[i] = paddedKey[i] ^ 0x5c;
      iKeyPad[i] = paddedKey[i] ^ 0x36;
    }

    final inner = BytesBuilder()..add(iKeyPad)..add(message);
    final innerHash = Sha256.digest(inner.toBytes());
    final outer = BytesBuilder()..add(oKeyPad)..add(innerHash);
    return Sha256.digest(outer.toBytes());
  }
}

class PinCrypto {
  static const int iterations = 10000;

  static void validatePinFormat(String pin) {
    if (!RegExp(r'^[0-9]{4,8}$').hasMatch(pin)) {
      throw const ValidationException('PIN Admin harus terdiri dari 4–8 digit angka.');
    }
  }

  static String generateSalt({int lengthBytes = 16}) {
    final rng = Random.secure();
    final bytes = Uint8List(lengthBytes);
    for (var i = 0; i < lengthBytes; i++) {
      bytes[i] = rng.nextInt(256);
    }
    return bytesToHex(bytes);
  }

  static PinRecord createPinRecord(String pin, {String? fixedSalt}) {
    validatePinFormat(pin);
    final salt = fixedSalt ?? generateSalt();
    final derived = _pbkdf2(utf8.encode(pin), utf8.encode(salt), iterations);
    return PinRecord(salt: salt, hash: bytesToHex(derived));
  }

  static bool verifyPin(String pin, PinRecord record) {
    if (!RegExp(r'^[0-9]{4,8}$').hasMatch(pin)) return false;
    if (record.salt.isEmpty || record.hash.isEmpty) return false;
    final candidate = bytesToHex(
      _pbkdf2(utf8.encode(pin), utf8.encode(record.salt), iterations),
    );
    return constantTimeEquals(candidate, record.hash);
  }

  static bool constantTimeEquals(String a, String b) {
    final aBytes = utf8.encode(a);
    final bBytes = utf8.encode(b);
    var diff = aBytes.length ^ bBytes.length;
    final maxLen = aBytes.length > bBytes.length ? aBytes.length : bBytes.length;
    for (var i = 0; i < maxLen; i++) {
      final left = i < aBytes.length ? aBytes[i] : 0;
      final right = i < bBytes.length ? bBytes[i] : 0;
      diff |= left ^ right;
    }
    return diff == 0;
  }

  static Uint8List _pbkdf2(List<int> password, List<int> salt, int rounds) {
    final blockInput = BytesBuilder()..add(salt)..add([0, 0, 0, 1]);
    var u = HmacSha256.compute(password, blockInput.toBytes());
    final out = Uint8List.fromList(u);
    for (var i = 1; i < rounds; i++) {
      u = HmacSha256.compute(password, u);
      for (var j = 0; j < out.length; j++) {
        out[j] ^= u[j];
      }
    }
    return out;
  }
}

class PinRateLimiter {
  PinRateLimiter({
    this.maxAttempts = 5,
    this.lockDuration = const Duration(seconds: 60),
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final int maxAttempts;
  final Duration lockDuration;
  final DateTime Function() _clock;

  int _failedAttempts = 0;
  DateTime? _lockedUntil;

  int get failedAttempts => _failedAttempts;

  bool get isLocked {
    final until = _lockedUntil;
    if (until == null) return false;
    if (_clock().isBefore(until)) return true;
    _lockedUntil = null;
    _failedAttempts = 0;
    return false;
  }

  int get remainingLockSeconds {
    final until = _lockedUntil;
    if (until == null) return 0;
    final diff = until.difference(_clock()).inSeconds;
    return diff > 0 ? diff : 0;
  }

  bool attemptVerify(String pin, PinRecord record) {
    if (isLocked) {
      throw AuthException(
        'Terlalu banyak percobaan PIN salah. Tunggu $remainingLockSeconds detik lagi.',
      );
    }
    final ok = PinCrypto.verifyPin(pin, record);
    if (ok) {
      _failedAttempts = 0;
      _lockedUntil = null;
      return true;
    }
    _failedAttempts++;
    if (_failedAttempts >= maxAttempts) {
      _lockedUntil = _clock().add(lockDuration);
    }
    return false;
  }

  void reset() {
    _failedAttempts = 0;
    _lockedUntil = null;
  }
}

String bytesToHex(List<int> bytes) {
  final buffer = StringBuffer();
  for (final byte in bytes) {
    buffer.write(byte.toRadixString(16).padLeft(2, '0'));
  }
  return buffer.toString();
}
