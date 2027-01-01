import 'dart:typed_data';

const _alphabet =
    '0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz-_';

/// Reads the pixels of a `sprite` with [levels] shades of grey (4, 8 or 16)
/// as rows of darkness from 0 to 1. Null when [data] makes no sense.
List<List<double>>? decodeSprite(List<String> data,
    {int? width, int? height, int levels = 16, bool packed = false}) {
  if (packed) {
    if (width == null || height == null || width * height > 1 << 20) {
      return null;
    }
    final pixels = inflate(_bytes(data.join()), width * height);
    if (pixels == null) return null;
    return [
      for (var y = 0; y < height; y++)
        [
          for (var x = 0; x < width; x++)
            (pixels[y * width + x] / (levels - 1)).clamp(0.0, 1.0)
        ]
    ];
  }
  final rows = [
    for (final line in data)
      if (line.trim().isNotEmpty) line.trim()
  ];
  if (levels == 16) {
    return [
      for (final row in rows)
        [for (final c in row.split('')) (int.tryParse(c, radix: 16) ?? 0) / 15]
    ];
  }
  // A character holds the pixels of two or three rows, the upper one first.
  final stacked = levels == 8 ? 2 : 3;
  final out = <List<double>>[];
  for (final row in rows) {
    for (var k = stacked - 1; k >= 0; k--) {
      if (height != null && out.length == height) break;
      var weight = 1;
      for (var i = 0; i < k; i++) {
        weight *= levels;
      }
      out.add([
        for (final c in row.split(''))
          (_value(c) ~/ weight) % levels / (levels - 1)
      ]);
    }
  }
  return out;
}

int _value(String c) {
  final i = _alphabet.indexOf(c);
  return i < 0 ? 0 : i;
}

Uint8List _bytes(String text) {
  final out = BytesBuilder();
  for (var i = 0; i < text.length; i += 4) {
    int at(int k) => i + k < text.length ? _value(text[i + k]) : 0;
    final group = at(0) << 18 | at(1) << 12 | at(2) << 6 | at(3);
    out.add([group >> 16, group >> 8 & 255, group & 255]);
  }
  return out.toBytes();
}

/// Unpacks a raw DEFLATE stream (RFC 1951) of at least [size] bytes and
/// returns the first [size] of them. Null when the stream is damaged.
Uint8List? inflate(Uint8List data, int size) {
  try {
    return _Inflater(data, size).run();
  } on FormatException {
    return null;
  }
}

class _Inflater {
  final Uint8List data;
  final int size;
  final Uint8List out;
  var _length = 0;
  var _bit = 0;

  _Inflater(this.data, this.size) : out = Uint8List(size);

  static const _lengthBase = [
    3, 4, 5, 6, 7, 8, 9, 10, 11, 13, 15, 17, 19, 23, 27, 31, 35, 43, 51, 59, //
    67, 83, 99, 115, 131, 163, 195, 227, 258,
  ];
  static const _lengthBits = [
    0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 2, 2, 2, 2, 3, 3, 3, 3, 4, 4, 4, 4, //
    5, 5, 5, 5, 0,
  ];
  static const _distanceBase = [
    1, 2, 3, 4, 5, 7, 9, 13, 17, 25, 33, 49, 65, 97, 129, 193, 257, 385, //
    513, 769, 1025, 1537, 2049, 3073, 4097, 6145, 8193, 12289, 16385, 24577,
  ];
  static const _order = [
    16, 17, 18, 0, 8, 7, 9, 6, 10, 5, 11, 4, 12, 3, 13, 2, 14, 1, 15, //
  ];

  Uint8List run() {
    var last = false;
    while (!last && _length < size) {
      last = _take(1) == 1;
      switch (_take(2)) {
        case 0:
          _bit = (_bit + 7) & ~7;
          final count = _take(16);
          _take(16);
          for (var i = 0; i < count; i++) {
            _put(_take(8));
          }
        case 1:
          _block(
              _Huffman([
                for (var i = 0; i < 288; i++)
                  i < 144
                      ? 8
                      : i < 256
                          ? 9
                          : i < 280
                              ? 7
                              : 8
              ]),
              _Huffman(List.filled(30, 5)));
        case 2:
          final literals = _take(5) + 257;
          final distances = _take(5) + 1;
          final count = _take(4) + 4;
          final order = List.filled(19, 0);
          for (var i = 0; i < count; i++) {
            order[_order[i]] = _take(3);
          }
          final code = _Huffman(order);
          final lengths = <int>[];
          while (lengths.length < literals + distances) {
            final symbol = _symbol(code);
            if (symbol < 16) {
              lengths.add(symbol);
              continue;
            }
            if (symbol == 16 && lengths.isEmpty) {
              throw const FormatException();
            }
            final (value, repeat) = switch (symbol) {
              16 => (lengths.last, 3 + _take(2)),
              17 => (0, 3 + _take(3)),
              _ => (0, 11 + _take(7)),
            };
            lengths.addAll(List.filled(repeat, value));
          }
          _block(_Huffman(lengths.sublist(0, literals)),
              _Huffman(lengths.sublist(literals, literals + distances)));
        default:
          throw const FormatException();
      }
    }
    return out;
  }

  void _block(_Huffman literals, _Huffman distances) {
    while (true) {
      final symbol = _symbol(literals);
      if (symbol == 256) return;
      if (symbol < 256) {
        _put(symbol);
        // The mark at the end of the data may be missing.
        if (_length >= size) return;
        continue;
      }
      if (symbol > 285) throw const FormatException();
      final length =
          _lengthBase[symbol - 257] + _take(_lengthBits[symbol - 257]);
      final d = _symbol(distances);
      if (d > 29) throw const FormatException();
      final back = _distanceBase[d] + _take(d < 4 ? 0 : (d >> 1) - 1);
      if (back > _length) throw const FormatException();
      for (var i = 0; i < length && _length < size; i++) {
        _put(out[_length - back]);
      }
      if (_length >= size) return;
    }
  }

  void _put(int byte) {
    if (_length < size) out[_length++] = byte;
  }

  int _take(int count) {
    var value = 0;
    for (var i = 0; i < count; i++, _bit++) {
      if (_bit >> 3 >= data.length) throw const FormatException();
      value |= (data[_bit >> 3] >> (_bit & 7) & 1) << i;
    }
    return value;
  }

  int _symbol(_Huffman code) {
    var value = 0;
    for (var length = 1; length < 16; length++) {
      value = value << 1 | _take(1);
      final symbol = code.symbols[(length, value)];
      if (symbol != null) return symbol;
    }
    throw const FormatException();
  }
}

/// Canonical Huffman code: symbols by code length and code.
class _Huffman {
  final symbols = <(int, int), int>{};

  _Huffman(List<int> lengths) {
    var code = 0;
    for (var length = 1; length < 16; length++) {
      code <<= 1;
      for (var i = 0; i < lengths.length; i++) {
        if (lengths[i] == length) symbols[(length, code++)] = i;
      }
    }
  }
}
