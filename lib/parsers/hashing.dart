import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

const List<int> _md5ShiftAmounts = <int>[
  7, 12, 17, 22, 7, 12, 17, 22, 7, 12, 17, 22, 7, 12, 17, 22,
  5, 9, 14, 20, 5, 9, 14, 20, 5, 9, 14, 20, 5, 9, 14, 20,
  4, 11, 16, 23, 4, 11, 16, 23, 4, 11, 16, 23, 4, 11, 16, 23,
  6, 10, 15, 21, 6, 10, 15, 21, 6, 10, 15, 21, 6, 10, 15, 21,
];

final List<int> _md5K = List<int>.generate(
  64,
  (i) => (math.sin(i + 1).abs() * 4294967296.0).toInt() & 0xFFFFFFFF,
  growable: false,
);

String md5Hex(String input) {
  final bytes = _md5(Uint8List.fromList(utf8.encode(input)));
  final buffer = StringBuffer();
  for (final byte in bytes) {
    buffer.write((byte & 0xFF).toRadixString(16).padLeft(2, '0'));
  }
  return buffer.toString();
}

Uint8List _md5(Uint8List input) {
  final originalBitLength = input.length * 8;
  final paddedLength = ((input.length + 8) ~/ 64 + 1) * 64;
  final padded = Uint8List(paddedLength);

  padded.setRange(0, input.length, input);
  padded[input.length] = 0x80;
  for (var i = 0; i < 8; i++) {
    padded[paddedLength - 8 + i] = (originalBitLength >> (8 * i)) & 0xFF;
  }

  var a0 = 0x67452301;
  var b0 = 0xefcdab89;
  var c0 = 0x98badcfe;
  var d0 = 0x10325476;

  final words = Uint32List(16);
  var offset = 0;
  while (offset < padded.length) {
    for (var i = 0; i < 16; i++) {
      final index = offset + (i * 4);
      words[i] = (padded[index] & 0xFF) |
          ((padded[index + 1] & 0xFF) << 8) |
          ((padded[index + 2] & 0xFF) << 16) |
          ((padded[index + 3] & 0xFF) << 24);
    }

    var a = a0;
    var b = b0;
    var c = c0;
    var d = d0;

    for (var i = 0; i < 64; i++) {
      int f;
      int g;
      if (i < 16) {
        f = ((b & c) | ((~b & 0xFFFFFFFF) & d)) & 0xFFFFFFFF;
        g = i;
      } else if (i < 32) {
        f = ((d & b) | ((~d & 0xFFFFFFFF) & c)) & 0xFFFFFFFF;
        g = (5 * i + 1) % 16;
      } else if (i < 48) {
        f = (b ^ c ^ d) & 0xFFFFFFFF;
        g = (3 * i + 5) % 16;
      } else {
        f = (c ^ (b | (~d & 0xFFFFFFFF))) & 0xFFFFFFFF;
        g = (7 * i) % 16;
      }

      final temp = d;
      d = c;
      c = b;
      final sum = (a + f + _md5K[i] + words[g]) & 0xFFFFFFFF;
      b = (b + _leftRotate(sum, _md5ShiftAmounts[i])) & 0xFFFFFFFF;
      a = temp;
    }

    a0 = (a0 + a) & 0xFFFFFFFF;
    b0 = (b0 + b) & 0xFFFFFFFF;
    c0 = (c0 + c) & 0xFFFFFFFF;
    d0 = (d0 + d) & 0xFFFFFFFF;
    offset += 64;
  }

  return Uint8List.fromList(<int>[
    a0 & 0xFF,
    (a0 >> 8) & 0xFF,
    (a0 >> 16) & 0xFF,
    (a0 >> 24) & 0xFF,
    b0 & 0xFF,
    (b0 >> 8) & 0xFF,
    (b0 >> 16) & 0xFF,
    (b0 >> 24) & 0xFF,
    c0 & 0xFF,
    (c0 >> 8) & 0xFF,
    (c0 >> 16) & 0xFF,
    (c0 >> 24) & 0xFF,
    d0 & 0xFF,
    (d0 >> 8) & 0xFF,
    (d0 >> 16) & 0xFF,
    (d0 >> 24) & 0xFF,
  ]);
}

int _leftRotate(int value, int amount) {
  final v = value & 0xFFFFFFFF;
  return ((v << amount) | (v >> (32 - amount))) & 0xFFFFFFFF;
}

int _rightRotate(int value, int amount) {
  final v = value & 0xFFFFFFFF;
  return ((v >>> amount) | (v << (32 - amount))) & 0xFFFFFFFF;
}

const List<int> _sha256K = <int>[
  0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5, 0x3956c25b, 0x59f111f1,
  0x923f82a4, 0xab1c5ed5, 0xd807aa98, 0x12835b01, 0x243185be, 0x550c7dc3,
  0x72be5d74, 0x80deb1fe, 0x9bdc06a7, 0xc19bf174, 0xe49b69c1, 0xefbe4786,
  0x0fc19dc6, 0x240ca1cc, 0x2de92c6f, 0x4a7484aa, 0x5cb0a9dc, 0x76f988da,
  0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7, 0xc6e00bf3, 0xd5a79147,
  0x06ca6351, 0x14292967, 0x27b70a85, 0x2e1b2138, 0x4d2c6dfc, 0x53380d13,
  0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85, 0xa2bfe8a1, 0xa81a664b,
  0xc24b8b70, 0xc76c51a3, 0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070,
  0x19a4c116, 0x1e376c08, 0x2748774c, 0x34b0bcb5, 0x391c0cb3, 0x4ed8aa4a,
  0x5b9cca4f, 0x682e6ff3, 0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208,
  0x90befffa, 0xa4506ceb, 0xbef9a3f7, 0xc67178f2,
];

/// Computes lowercase hex SHA-256 digest of UTF-8 encoded [input].
String sha256Hex(String input) {
  final bytes = Uint8List.fromList(utf8.encode(input));
  final originalBitLength = bytes.length * 8;
  final paddedLength = ((bytes.length + 8) ~/ 64 + 1) * 64;
  final padded = Uint8List(paddedLength);
  padded.setRange(0, bytes.length, bytes);
  padded[bytes.length] = 0x80;

  for (var i = 0; i < 8; i++) {
    padded[paddedLength - 1 - i] = (originalBitLength >>> (8 * i)) & 0xFF;
  }

  var h0 = 0x6a09e667;
  var h1 = 0xbb67ae85;
  var h2 = 0x3c6ef372;
  var h3 = 0xa54ff53a;
  var h4 = 0x510e527f;
  var h5 = 0x9b05688c;
  var h6 = 0x1f83d9ab;
  var h7 = 0x5be0cd19;

  final w = Uint32List(64);
  for (var offset = 0; offset < padded.length; offset += 64) {
    for (var i = 0; i < 16; i++) {
      final idx = offset + (i * 4);
      w[i] = ((padded[idx] & 0xFF) << 24) |
          ((padded[idx + 1] & 0xFF) << 16) |
          ((padded[idx + 2] & 0xFF) << 8) |
          (padded[idx + 3] & 0xFF);
    }
    for (var i = 16; i < 64; i++) {
      final s0 = _rightRotate(w[i - 15], 7) ^
          _rightRotate(w[i - 15], 18) ^
          (w[i - 15] >>> 3);
      final s1 = _rightRotate(w[i - 2], 17) ^
          _rightRotate(w[i - 2], 19) ^
          (w[i - 2] >>> 10);
      w[i] = (w[i - 16] + s0 + w[i - 7] + s1) & 0xFFFFFFFF;
    }

    var a = h0;
    var b = h1;
    var c = h2;
    var d = h3;
    var e = h4;
    var f = h5;
    var g = h6;
    var h = h7;

    for (var i = 0; i < 64; i++) {
      final s1 = _rightRotate(e, 6) ^ _rightRotate(e, 11) ^ _rightRotate(e, 25);
      final ch = (e & f) ^ ((~e & 0xFFFFFFFF) & g);
      final temp1 = (h + s1 + ch + _sha256K[i] + w[i]) & 0xFFFFFFFF;
      final s0 = _rightRotate(a, 2) ^ _rightRotate(a, 13) ^ _rightRotate(a, 22);
      final maj = (a & b) ^ (a & c) ^ (b & c);
      final temp2 = (s0 + maj) & 0xFFFFFFFF;

      h = g;
      g = f;
      f = e;
      e = (d + temp1) & 0xFFFFFFFF;
      d = c;
      c = b;
      b = a;
      a = (temp1 + temp2) & 0xFFFFFFFF;
    }

    h0 = (h0 + a) & 0xFFFFFFFF;
    h1 = (h1 + b) & 0xFFFFFFFF;
    h2 = (h2 + c) & 0xFFFFFFFF;
    h3 = (h3 + d) & 0xFFFFFFFF;
    h4 = (h4 + e) & 0xFFFFFFFF;
    h5 = (h5 + f) & 0xFFFFFFFF;
    h6 = (h6 + g) & 0xFFFFFFFF;
    h7 = (h7 + h) & 0xFFFFFFFF;
  }

  final words = <int>[h0, h1, h2, h3, h4, h5, h6, h7];
  final buffer = StringBuffer();
  for (final word in words) {
    buffer.write((word & 0xFFFFFFFF).toRadixString(16).padLeft(8, '0'));
  }
  return buffer.toString();
}

final math.Random _secureRandom = math.Random.secure();

/// Generates a cryptographically random hex salt of [byteLength] bytes.
String generateSaltHex([int byteLength = 16]) {
  final buffer = StringBuffer();
  for (var i = 0; i < byteLength; i++) {
    buffer.write(_secureRandom.nextInt(256).toRadixString(16).padLeft(2, '0'));
  }
  return buffer.toString();
}

/// Constant-time string comparison to prevent timing side-channel leaks.
bool constantTimeEquals(String a, String b) {
  final aUnits = a.codeUnits;
  final bUnits = b.codeUnits;
  var diff = aUnits.length ^ bUnits.length;
  final maxLen = math.max(aUnits.length, bUnits.length);
  for (var i = 0; i < maxLen; i++) {
    final ca = i < aUnits.length ? aUnits[i] : 0;
    final cb = i < bUnits.length ? bUnits[i] : 0;
    diff |= ca ^ cb;
  }
  return diff == 0;
}

/// Hashes [secret] with a random (or provided) salt and returns `salt:sha256`.
String hashSecretWithSalt(String secret, {String? saltHex}) {
  final salt = saltHex ?? generateSaltHex();
  final digest = sha256Hex('$salt:$secret');
  return '$salt:$digest';
}

/// Verifies [secret] against a stored `salt:sha256` value in constant time.
bool verifySaltedSecret(String secret, String storedValue) {
  final parts = storedValue.split(':');
  if (parts.length != 2 || parts[0].isEmpty || parts[1].isEmpty) {
    return false;
  }
  final expectedDigest = sha256Hex('${parts[0]}:$secret');
  return constantTimeEquals(expectedDigest, parts[1]);
}
