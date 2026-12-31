import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:anime_tv/features/aniyomi/data/aniyomi_repository_parser.dart';
import 'package:anime_tv/features/aniyomi/domain/aniyomi_repository_models.dart';

/// Catalog data only: decoding never fetches a delegated index or executes APKs.
/// Wire schemas: aniyomiorg/extensions-lib v17, index/index.proto, and
/// mihonapp/mihon NetworkExtensionStore.kt (manga sources use field 8, not 9).
/// Both compressed and inflated input, fields and messages are independently
/// bounded. IDs remain signed int64 decimal strings, never floating point.
AniyomiRepositoryDocument parseAniyomiRepositoryBytes(
  Uint8List input, {
  required Uri repositoryUri,
  required AniyomiMediaKind kind,
  bool detectMediaKind = false,
}) {
  if (input.length > AniyomiRepositoryLimits.maxPayloadBytes) _limit();
  var bytes = input;
  if (bytes.length >= 2 && bytes[0] == 0x1f && bytes[1] == 0x8b) {
    final output = _InflatedCatalog();
    try {
      final decoder = gzip.decoder.startChunkedConversion(output);
      // Small input chunks also limit how much output a decoder produces before
      // the sink gets an opportunity to reject a decompression bomb.
      for (var offset = 0; offset < bytes.length; offset += 512) {
        decoder.add(
          Uint8List.sublistView(
            bytes,
            offset,
            (offset + 512).clamp(0, bytes.length),
          ),
        );
      }
      decoder.close();
      bytes = output.bytes.takeBytes();
    } on AniyomiRepositoryParseException {
      rethrow;
    } catch (_) {
      _invalid();
    }
  }
  final first = bytes
      .where((b) => !const [9, 10, 13, 32].contains(b))
      .firstOrNull;
  // A Protobuf field tag/length can look like JSON whitespace followed by an
  // opening bracket in the repository name. Only treat it as JSON if the
  // bounded JSON parser actually accepts it; never fall back after a security
  // or limit rejection.
  if (first == 0x5b || first == 0x7b) {
    try {
      return parseAniyomiRepository(
        utf8.decode(bytes),
        repositoryUri: repositoryUri,
        kind: kind,
        detectMediaKind: detectMediaKind,
      );
    } on AniyomiRepositoryParseException catch (error) {
      if (error.code != AniyomiRepositoryParseError.invalidDocument) rethrow;
    } on FormatException {
      // A binary catalog may contain non-UTF8 bytes in length/int64 fields.
    }
  }
  late String payload;
  try {
    payload = jsonEncode(_WireBudget(kind).message(bytes, _index));
  } on AniyomiRepositoryParseException {
    rethrow;
  } catch (_) {
    _invalid();
  }
  final result = parseAniyomiRepository(
    payload,
    repositoryUri: repositoryUri,
    kind: kind,
    detectMediaKind: detectMediaKind,
  );
  return AniyomiRepositoryDocument(
    kind: result.kind,
    repositoryUri: result.repositoryUri,
    format: AniyomiRepositoryFormat.protobufStore,
    metadata: result.metadata,
    extensions: result.extensions,
  );
}

final class _InflatedCatalog implements Sink<List<int>> {
  final bytes = BytesBuilder(copy: false);
  var length = 0;
  @override
  void add(List<int> data) {
    length += data.length;
    if (length > AniyomiRepositoryLimits.maxPayloadBytes) _limit();
    bytes.add(data);
  }

  @override
  void close() {}
}

enum _Type { text, int64, boolean, warning, message }

final class _Field {
  const _Field(this.name, this.type, {this.schema, this.repeated = false});
  final String name;
  final _Type type;
  final Map<int, _Field>? schema;
  final bool repeated;
}

const _source = {
  1: _Field('id', _Type.int64),
  2: _Field('name', _Type.text),
  3: _Field('language', _Type.text),
  4: _Field('homeUrl', _Type.text),
  5: _Field('mirrorUrls', _Type.text, repeated: true),
  6: _Field('message', _Type.text),
};
const _resources = {
  1: _Field('apkUrl', _Type.text),
  2: _Field('iconUrl', _Type.text),
};
const _extension = {
  1: _Field('name', _Type.text),
  2: _Field('packageName', _Type.text),
  3: _Field('resources', _Type.message, schema: _resources),
  4: _Field('extensionLib', _Type.text),
  5: _Field('versionCode', _Type.int64),
  6: _Field('versionName', _Type.text),
  7: _Field('contentWarning', _Type.warning),
  8: _Field('isTorrent', _Type.boolean),
  9: _Field('sources', _Type.message, schema: _source, repeated: true),
};
const _mangaSource = {
  1: _Field('id', _Type.int64),
  2: _Field('name', _Type.text),
  3: _Field('language', _Type.text),
  4: _Field('homeUrl', _Type.text),
  5: _Field('mirrorUrls', _Type.text, repeated: true),
  7: _Field('message', _Type.text),
};
const _mangaExtension = {
  1: _Field('name', _Type.text),
  2: _Field('packageName', _Type.text),
  3: _Field('resources', _Type.message, schema: _resources),
  4: _Field('extensionLib', _Type.text),
  5: _Field('versionCode', _Type.int64),
  6: _Field('versionName', _Type.text),
  7: _Field('contentWarning', _Type.warning),
  8: _Field('sources', _Type.message, schema: _mangaSource, repeated: true),
};
const _extensionList = {
  1: _Field('extensions', _Type.message, schema: _extension, repeated: true),
};
const _contact = {
  1: _Field('website', _Type.text),
  2: _Field('discord', _Type.text),
};
const _index = {
  1: _Field('name', _Type.text),
  2: _Field('badgeLabel', _Type.text),
  3: _Field('signingKey', _Type.text),
  4: _Field('contact', _Type.message, schema: _contact),
  101: _Field('extensionList', _Type.message, schema: _extensionList),
  102: _Field('extensionListUrl', _Type.text),
};

final class _WireBudget {
  _WireBudget(this.fallbackKind);
  final AniyomiMediaKind fallbackKind;
  var fields = 0;
  Map<String, Object?> message(Uint8List bytes, Map<int, _Field> schema) {
    if (identical(schema, _extension)) schema = _extensionSchema(bytes);
    final reader = _WireReader(bytes);
    final result = <String, Object?>{
      for (final field in schema.values)
        if (field.repeated) field.name: <Object?>[],
      if (identical(schema, _extension) || identical(schema, _mangaExtension))
        'contentWarning': 'CONTENT_WARNING_UNSPECIFIED',
    };
    final seen = <int>{};
    while (!reader.done) {
      if (++fields > AniyomiRepositoryLimits.maxNodes) _limit();
      final key = reader.varint();
      if (key == BigInt.zero || key > BigInt.from(0xffffffff)) _invalid();
      final number = (key >> 3).toInt();
      final wire = (key & BigInt.from(7)).toInt();
      if (number == 0) _invalid();
      final field = schema[number];
      if (field == null) {
        reader.skip(wire);
        continue;
      }
      if (!field.repeated && !seen.add(number)) _invalid();
      final lengthDelimited =
          field.type == _Type.text || field.type == _Type.message;
      if (wire != (lengthDelimited ? 2 : 0)) _invalid();
      final Object? value;
      if (lengthDelimited) {
        final content = reader.block();
        if (field.type == _Type.text) {
          if (content.length > AniyomiRepositoryLimits.maxStringLength * 4) {
            _limit();
          }
          value = utf8.decode(content);
        } else {
          value = message(content, field.schema!);
        }
      } else {
        final raw = reader.varint();
        switch (field.type) {
          case _Type.int64:
            value = (raw.isValidInt ? raw : raw - (BigInt.one << 64))
                .toString();
          case _Type.boolean:
            if (raw > BigInt.one) _invalid();
            value = raw == BigInt.one;
          case _Type.warning:
            if (raw > BigInt.from(3)) _invalid();
            value = const [
              'CONTENT_WARNING_UNSPECIFIED',
              'CONTENT_WARNING_SAFE',
              'CONTENT_WARNING_MIXED',
              'CONTENT_WARNING_NSFW',
            ][raw.toInt()];
          default:
            _invalid();
        }
      }
      if (field.repeated) {
        final list = result[field.name] as List<Object?>;
        final limit = field.name == 'extensions'
            ? AniyomiRepositoryLimits.maxExtensions
            : field.name == 'sources'
            ? AniyomiRepositoryLimits.maxSourcesPerExtension
            : 32;
        if (list.length >= limit) _limit();
        list.add(value);
      } else {
        result[field.name] = value;
      }
    }
    return result;
  }

  // Infer the wire schema from its discriminating field, not the menu choice.
  // The JSON layer then independently verifies namespace/API media kind.
  // Do not retry a failed parse using looser validation.
  Map<int, _Field> _extensionSchema(Uint8List bytes) {
    final reader = _WireReader(bytes);
    AniyomiMediaKind? detected;
    AniyomiMediaKind? apiKind;
    while (!reader.done) {
      if (++fields > AniyomiRepositoryLimits.maxNodes) _limit();
      final key = reader.varint();
      if (key == BigInt.zero || key > BigInt.from(0xffffffff)) _invalid();
      final number = (key >> 3).toInt();
      final wire = (key & BigInt.from(7)).toInt();
      if (number == 0) _invalid();
      if (number == 4 && wire == 2) {
        final apiBytes = reader.block();
        if (apiBytes.length > AniyomiRepositoryLimits.maxStringLength * 4) {
          _limit();
        }
        final api = utf8.decode(apiBytes);
        if (RegExp(r'^1\.[0-9]+$').hasMatch(api)) {
          apiKind = AniyomiMediaKind.manga;
        } else if (RegExp(r'^[0-9]+$').hasMatch(api)) {
          apiKind = AniyomiMediaKind.anime;
        }
        continue;
      }
      if (number == 8) {
        final candidate = switch (wire) {
          2 => AniyomiMediaKind.manga,
          0 => AniyomiMediaKind.anime,
          _ => _invalid(),
        };
        if (detected != null && detected != candidate) _invalid();
        detected = candidate;
      }
      reader.skip(wire);
    }
    if (apiKind != null && detected != null && apiKind != detected) _invalid();
    return (apiKind ?? detected ?? fallbackKind) == AniyomiMediaKind.manga
        ? _mangaExtension
        : _extension;
  }
}

final class _WireReader {
  _WireReader(this.bytes);
  final Uint8List bytes;
  var offset = 0;
  bool get done => offset == bytes.length;
  BigInt varint() {
    var value = BigInt.zero;
    for (var index = 0; index < 10; index++) {
      if (done) _invalid();
      final byte = bytes[offset++];
      if (index == 9 && byte > 1) _invalid();
      value |= BigInt.from(byte & 0x7f) << (index * 7);
      if (byte < 0x80) return value;
    }
    _invalid();
  }

  Uint8List block() {
    final length = varint();
    if (length > BigInt.from(bytes.length - offset)) _invalid();
    final end = offset + length.toInt();
    final result = Uint8List.sublistView(bytes, offset, end);
    offset = end;
    return result;
  }

  void skip(int wire) {
    switch (wire) {
      case 0:
        varint();
      case 2:
        block();
      case 1:
        advance(8);
      case 5:
        advance(4);
      default:
        _invalid(); // Groups are not part of this proto3 schema.
    }
  }

  void advance(int count) {
    if (offset + count > bytes.length) _invalid();
    offset += count;
  }
}

Never _limit() => throw const AniyomiRepositoryParseException(
  AniyomiRepositoryParseError.limitExceeded,
  'Aniyomi catalog exceeds its size or complexity limit.',
);
Never _invalid() => throw const AniyomiRepositoryParseException(
  AniyomiRepositoryParseError.invalidDocument,
  'The Aniyomi catalog is malformed or uses an unsupported wire schema.',
);
