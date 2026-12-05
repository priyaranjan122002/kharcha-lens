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
