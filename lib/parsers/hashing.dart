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

String _bytesToHex(List<int> bytes) {
  final buffer = StringBuffer();
  for (final byte in bytes) {
    buffer.write((byte & 0xFF).toRadixString(16).padLeft(2, '0'));
  }
  return buffer.toString();
}

Uint8List _padSha256(List<int> bytes) {
  final originalBitLength = bytes.length * 8;
  final paddedLength = ((bytes.length + 8) ~/ 64 + 1) * 64;
  final padded = Uint8List(paddedLength);
  padded.setRange(0, bytes.length, bytes);
  padded[bytes.length] = 0x80;
  for (var i = 0; i < 8; i++) {
    padded[paddedLength - 1 - i] = (originalBitLength >>> (8 * i)) & 0xFF;
  }
  return padded;
}

void _compressSha256Block(Uint8List padded, int offset, Uint32List state) {
  final w = Uint32List(64);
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
  var a = state[0], b = state[1], c = state[2], d = state[3];
  var e = state[4], f = state[5], g = state[6], h = state[7];
  for (var i = 0; i < 64; i++) {
    final s1 = _rightRotate(e, 6) ^ _rightRotate(e, 11) ^ _rightRotate(e, 25);
    final ch = (e & f) ^ ((~e & 0xFFFFFFFF) & g);
    final temp1 = (h + s1 + ch + _sha256K[i] + w[i]) & 0xFFFFFFFF;
    final s0 = _rightRotate(a, 2) ^ _rightRotate(a, 13) ^ _rightRotate(a, 22);
    final maj = (a & b) ^ (a & c) ^ (b & c);
    final temp2 = (s0 + maj) & 0xFFFFFFFF;
    h = g; g = f; f = e;
    e = (d + temp1) & 0xFFFFFFFF;
    d = c; c = b; b = a;
    a = (temp1 + temp2) & 0xFFFFFFFF;
  }
  state[0] = (state[0] + a) & 0xFFFFFFFF;
  state[1] = (state[1] + b) & 0xFFFFFFFF;
  state[2] = (state[2] + c) & 0xFFFFFFFF;
  state[3] = (state[3] + d) & 0xFFFFFFFF;
  state[4] = (state[4] + e) & 0xFFFFFFFF;
  state[5] = (state[5] + f) & 0xFFFFFFFF;
  state[6] = (state[6] + g) & 0xFFFFFFFF;
  state[7] = (state[7] + h) & 0xFFFFFFFF;
}

/// Computes raw 32-byte SHA-256 digest of [input] bytes.
Uint8List sha256Bytes(List<int> input) {
  final padded = _padSha256(input);
  final state = Uint32List.fromList(const <int>[
    0x6a09e667, 0xbb67ae85, 0x3c6ef372, 0xa54ff53a,
    0x510e527f, 0x9b05688c, 0x1f83d9ab, 0x5be0cd19,
  ]);
  for (var offset = 0; offset < padded.length; offset += 64) {
    _compressSha256Block(padded, offset, state);
  }
  final out = Uint8List(32);
  for (var i = 0; i < 8; i++) {
    final word = state[i];
    out[i * 4] = (word >> 24) & 0xFF;
    out[i * 4 + 1] = (word >> 16) & 0xFF;
    out[i * 4 + 2] = (word >> 8) & 0xFF;
    out[i * 4 + 3] = word & 0xFF;
  }
  return out;
}

/// Computes lowercase hex SHA-256 digest of UTF-8 encoded [input].
String sha256Hex(String input) => _bytesToHex(sha256Bytes(utf8.encode(input)));

/// Computes HMAC-SHA256 digest of [message] using [key].
Uint8List hmacSha256(List<int> key, List<int> message) {
  const blockSize = 64;
  final normalizedKey = key.length > blockSize ? sha256Bytes(key) : key;
  final paddedKey = Uint8List(blockSize)..setRange(0, normalizedKey.length, normalizedKey);
  final oKeyPad = Uint8List(blockSize);
  final iKeyPad = Uint8List(blockSize);
  for (var i = 0; i < blockSize; i++) {
    oKeyPad[i] = paddedKey[i] ^ 0x5c;
    iKeyPad[i] = paddedKey[i] ^ 0x36;
  }
  final inner = sha256Bytes(<int>[...iKeyPad, ...message]);
  return sha256Bytes(<int>[...oKeyPad, ...inner]);
}

Uint8List _pbkdf2Block(
  List<int> passwordBytes,
  List<int> saltBytes,
  int iterations,
  int blockIndex,
) {
  final initialMsg = <int>[
    ...saltBytes,
    (blockIndex >> 24) & 0xFF,
    (blockIndex >> 16) & 0xFF,
    (blockIndex >> 8) & 0xFF,
    blockIndex & 0xFF,
  ];
  var u = hmacSha256(passwordBytes, initialMsg);
  final result = Uint8List.fromList(u);
  for (var i = 1; i < iterations; i++) {
    u = hmacSha256(passwordBytes, u);
    for (var j = 0; j < result.length; j++) {
      result[j] ^= u[j];
    }
  }
  return result;
}

/// Derives a 256-bit hex key using PBKDF2-HMAC-SHA256.
String pbkdf2HmacSha256(String secret, String salt, {int iterations = 10000}) {
  if (iterations <= 0) {
    throw ArgumentError.value(iterations, 'iterations', 'Must be > 0');
  }
  final block = _pbkdf2Block(
    utf8.encode(secret),
    utf8.encode(salt),
    iterations,
    1,
  );
  return _bytesToHex(block);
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

/// Hashes [secret] with [salt] using PBKDF2-HMAC-SHA256 (`pbkdf2$10000$<hex>`).
String hashSecretWithSalt(String secret, String salt) {
  final derived = pbkdf2HmacSha256(secret, salt, iterations: 10000);
  return 'pbkdf2\$10000\$$derived';
}

/// Verifies [secret] and [salt] against [storedHash] in constant time.
///
/// Supports both `pbkdf2$<iter>$<hex>` and legacy single-round `sha256Hex`.
bool verifySecretWithSalt(String secret, String salt, String storedHash) {
  if (storedHash.startsWith('pbkdf2\$')) {
    final parts = storedHash.split('\$');
    if (parts.length != 3) return false;
    final iterations = int.tryParse(parts[1]);
    if (iterations == null || iterations <= 0 || parts[2].isEmpty) {
      return false;
    }
    final derived = pbkdf2HmacSha256(secret, salt, iterations: iterations);
    return constantTimeEquals(derived, parts[2]);
  }
  if (storedHash.length != 64) return false;
  final expectedDigest = sha256Hex('$salt:$secret');
  return constantTimeEquals(expectedDigest, storedHash);
}

/// Verifies [secret] against a stored `salt:hash` value in constant time.
bool verifySaltedSecret(String secret, String storedValue) {
  final parts = storedValue.split(':');
  if (parts.length != 2 || parts[0].isEmpty || parts[1].isEmpty) {
    return false;
  }
  return verifySecretWithSalt(secret, parts[0], parts[1]);
}
