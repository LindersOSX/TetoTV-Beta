import 'package:anime_tv/features/catalog/domain/anime_summary.dart';

/// Public AniList character metadata; never used as a media/tracker identity.
class CatalogCharacterDetails {
  const CatalogCharacterDetails({
    required this.id,
    required this.name,
    this.nativeName,
    this.imageUrl,
    this.description = '',
    this.age,
    this.gender,
    this.birthMonth,
    this.birthDay,
    this.bloodType,
  });

  final int id;
  final String name;
  final String? nativeName;
  final String? imageUrl;
  final String description;
  final String? age;
  final String? gender;
  final int? birthMonth;
  final int? birthDay;
  final String? bloodType;

  bool get hasSpoilers => description.contains('~!');

  String biography({bool showSpoilers = false}) =>
      plainCharacterBiography(description, showSpoilers: showSpoilers);
}

/// Render catalog prose as inert text. AniList marks spoilers with ~! ... !~.
/// An unfinished spoiler is hidden too, rather than leaking the rest of a bio.
String plainCharacterBiography(String value, {bool showSpoilers = false}) {
  var text = value;
  if (!showSpoilers) {
    text = text.replaceAll(RegExp(r'~![\s\S]*?(?:!~|$)'), '');
  } else {
    text = text.replaceAll('~!', '').replaceAll('!~', '');
  }
  return text
      .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n')
      .replaceAll(RegExp(r'<[^>]+>'), '')
      .replaceAllMapped(RegExp(r'!?\[([^\]]*)\]\([^)]*\)'), (m) => m[1]!)
      .replaceAll(RegExp(r'\*\*|__'), '')
      .replaceAll('&quot;', '"')
      .replaceAll('&#039;', "'")
      .replaceAll('&amp;', '&')
      .replaceAll('&nbsp;', ' ')
      .replaceAll(RegExp(r'\n[ \t]*\n(?:[ \t]*\n)+'), '\n\n')
      .trim();
}

class CatalogCreditsPage {
  const CatalogCreditsPage({required this.items, this.hasNextPage = false});

  final List<AnimeSummary> items;
  final bool hasNextPage;
}
