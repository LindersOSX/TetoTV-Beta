import 'package:crypto/crypto.dart';
import 'dart:convert';

/// Local reading anchors, never source URLs, headers, or image capabilities.
class MangaPageBookmark {
  MangaPageBookmark({
    required this.chapterId,
    required this.chapterTitle,
    required this.pageIndex,
    required this.pageCount,
    required this.pageOffset,
  }) {
    if (chapterId.isEmpty ||
        chapterId.length > 256 ||
        chapterTitle.isEmpty ||
        chapterTitle.length > 512 ||
        RegExp(r'[\x00-\x1f]').hasMatch('$chapterId$chapterTitle') ||
        pageCount < 1 ||
        pageCount > 1000 ||
        pageIndex < 0 ||
        pageIndex >= pageCount ||
        !pageOffset.isFinite ||
        pageOffset < 0 ||
        pageOffset > 1) {
      throw const FormatException('Invalid page bookmark.');
    }
  }
  final String chapterId;
  final String chapterTitle;
  final int pageIndex;
  final int pageCount;
  final double pageOffset;
  String get key => '$chapterId:$pageIndex';
  Map<String, Object> toJson() => {
    'chapterId': chapterId,
    'chapterTitle': chapterTitle,
    'pageIndex': pageIndex,
    'pageCount': pageCount,
    'pageOffset': pageOffset,
  };
  static MangaPageBookmark fromJson(Object? value) {
    if (value is! Map ||
        value.length != 5 ||
        value['chapterId'] is! String ||
        value['chapterTitle'] is! String ||
        value['pageIndex'] is! int ||
        value['pageCount'] is! int ||
        value['pageOffset'] is! num) {
      throw const FormatException('Invalid page bookmark.');
    }
    return MangaPageBookmark(
      chapterId: value['chapterId'] as String,
      chapterTitle: value['chapterTitle'] as String,
      pageIndex: value['pageIndex'] as int,
      pageCount: value['pageCount'] as int,
      pageOffset: (value['pageOffset'] as num).toDouble(),
    );
  }
}

String mangaPageBookmarkScope(String sourceId, String entryId) =>
    'page_bookmarks.${sha256.convert(utf8.encode(jsonEncode([sourceId, entryId])))}';

Map<String, dynamic> validateMangaPageBookmarks(Object? value) {
  if (value is! Map ||
      value.length != 3 ||
      value['sourceId'] is! String ||
      value['entryId'] is! String ||
      value['bookmarks'] is! List) {
    throw const FormatException('Invalid page bookmarks.');
  }
  for (final key in ['sourceId', 'entryId']) {
    final id = value[key] as String;
    if (id.isEmpty || id.length > 256 || RegExp(r'[\x00-\x1f]').hasMatch(id)) {
      throw const FormatException('Invalid bookmark identity.');
    }
  }
  final list = value['bookmarks'] as List;
  if (list.length > 200) {
    throw const FormatException('Too many page bookmarks.');
  }
  final keys = <String>{};
  for (final raw in list) {
    if (!keys.add(MangaPageBookmark.fromJson(raw).key)) {
      throw const FormatException('Duplicate page bookmark.');
    }
  }
  if (utf8.encode(jsonEncode(value)).length > 65536) {
    throw const FormatException('Page bookmarks exceed their storage limit.');
  }
  return Map<String, dynamic>.from(value);
}
