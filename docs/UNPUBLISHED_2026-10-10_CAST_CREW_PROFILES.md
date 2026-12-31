# Cast & crew browsing — local, unpublished

Implemented in the working source on 2026-10-10. App version remains
1.0.82 (410062). Compiled into a signed local owner-test APK on 2026-10-10;
see [build verification](LOCAL_APK_1.0.82_CAST_CREW_2026-10-10.md).
Nothing was published. The preceding artwork/profile-fix APK remains unchanged
and does not include these Cast & crew features.

## Follow-up: empty collections

Owner testing found empty studio, staff, and actor collections in the initial
Cast & crew APK. The exact full queries reproduced HTTP 500 from AniList;
smaller diagnostic queries had succeeded and did not exercise the failing
nested resolver. Adding `originalVoiceCast: characters { edges { voiceActors } }`
inside a Studio/Staff media connection triggered the failure. Removing that
optional card metadata made the otherwise identical requests succeed. The
normal show-details cast query is unchanged.

The app now uses shallow collection metadata while retaining cover art,
titles, pagination, anime/adult filtering, and separate voice/production
credits. Query cache keys include the query, so the corrected request does not
reuse a previous response under the old query key. Regression tests guard
against reintroducing the nested resolver. An opt-in live test exercises the
actual app client, rather than smaller hand-written queries: White Fox pages
1/2, Takuya Satou, Hiroshi Hamasaki, and J. Michael Tatum all returned AniList
anime; first pages included Steins;Gate.

The initial `TetoTV-v1.0.82-cast-crew-universal.apk` is preserved but does not
contain this follow-up fix. Use the corrected Cast & crew/navigation-fix build.
Its artifact and verification are recorded in
[the corrected build checkpoint](LOCAL_APK_1.0.82_CAST_CREW_NAVIGATION_FIX_2026-10-10.md).

## Behavior

- Studio selections open their main animation productions in the regular anime
  poster grid. Titles open the normal show details screen.
- Staff and voice-actor selections combine production and voice-acting anime
  credits. Duplicate shows are removed; manga and adult titles are excluded.
- Character portraits/names open a dedicated profile, independently of the
  English voice-actor button below them. This also works without a listed actor.
- Profiles show a portrait, name, short biography, and available age, gender,
  birthday, and blood type. Absent fields are omitted rather than invented.
  Catalog-marked spoilers stay hidden until explicitly revealed. Markup and
  links render as inert text, not embedded web content.
- Long biographies use the existing remote-readable synopsis panel.
- Studio/staff collections have a remote-focusable Load more action. A failed
  later page preserves existing shows and retries the same page.
- Credits use the shared theme and responsive padding. Remote traversal scrolls
  through cast rows into staff; returning from a profile restores its exact
  originating selection. Repeated activation cannot stack duplicate routes.
- New app-authored labels have Spanish, Portuguese, French, Hindi, and German
  translations. Character names and biography metadata are not machine-translated.

## Verification

- 282 tests passed across 16 files. Includes character parsing, spoiler handling,
  identity validation, voice-only credits, pagination/deduplication/retry,
  route activation and return focus, below-fold remote traversal, long biography
  reading, mobile/TV layouts, localization, catalog outages/cache/fallbacks,
  franchise browsing, and existing show-details regressions.
- The older catalog grid test harness was missing its app provider wrapper;
  restored that wrapper without changing its existing assertions or grid code.
- Visual screenshots reviewed with the shared TetoTV dark theme at TV and phone
  sizes, including the portrait-failure placeholder.
- Read-only live AniList checks confirmed Spike Spiegel's profile fields and
  Sunrise studio paging. Mary Elizabeth McGlynn returned both production and
  voice credits, with further voice-credit pages available.
- No physical TV or phone installation was performed.

Local results: `build/cast-crew-regression-tests.log`,
`build/cast-crew-analysis.log`, and `build/catalog-credits-visuals/`.

API field definitions checked against the official
[Character reference](https://anilist.gitbook.io/anilist-apiv2-docs/docs/reference/object/character)
and [Staff reference](https://anilist.gitbook.io/anilist-apiv2-docs/docs/reference/object/staff).
In particular, production credits (`staffMedia`) and voiced shows
(`characterMedia`) are distinct connections; both are now queried.
