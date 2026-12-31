/// General catalog versions, not the tracks in a particular stream. "Dub"
/// refers to English. Absence from a catalog is not proof a dub does not exist.
enum AnimeAudioAvailability { sub, dub, subAndDub }

class AnimeDubCatalog {
  AnimeDubCatalog({
    required Set<int> dubbedIds,
    Set<int> uncertainIds = const {},
  }) : dubbedIds = Set.unmodifiable(dubbedIds),
       uncertainIds = Set.unmodifiable(uncertainIds);

  final Set<int> dubbedIds;
  final Set<int> uncertainIds;

  AnimeAudioAvailability? availability({
    required int? malId,
    required bool hasJapaneseVoiceCast,
    String? countryOfOrigin,
  }) {
    // Original Japanese production remains evidence when cast data is absent.
    // This describes the anime, never the audio tracks of a particular stream.
    final japaneseVersion =
        hasJapaneseVoiceCast || countryOfOrigin?.trim().toUpperCase() == 'JP';
    if (malId == null || malId <= 0) return null;
    if (dubbedIds.contains(malId)) {
      return japaneseVersion
          ? AnimeAudioAvailability.subAndDub
          : AnimeAudioAvailability.dub;
    }
    // A single-source/partial report cannot establish either a complete dub
    // or a sub-only classification. Keep that uncertainty off the poster.
    if (uncertainIds.contains(malId)) return null;
    return japaneseVersion ? AnimeAudioAvailability.sub : null;
  }
}
