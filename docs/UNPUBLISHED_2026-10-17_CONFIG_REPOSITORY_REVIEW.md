# Import review: included repository and source URLs

Source-only follow-up to local build 1.0.83+410080; no new APK was compiled.

The import review now includes a branded **Repositories & sources** panel,
separate from the configuration file's download-link chain. It lists recorded
anime/manga extension repositories, web extension repositories, torrent source
manifests and manga/OPDS catalogs. Repository links referenced only by bundled
marketplace extensions or reinstall hints are included too.

Duplicate addresses within each category are removed. Disabled records remain
visible because they are still included in the import. URLs wrap normally on
phone/TV; access query/fragment parameters are hidden. Account-server addresses,
login fields and executable payloads are not exposed. Invalid saved repository
lists do not prevent review. No missing APK-origin repository is guessed.

This panel is shared by Downloader-code, local-file and received Wi-Fi import
reviews. Merely reviewing a link does not fetch it, install an extension, approve
code or change accounts. Existing import approval behavior is unchanged.

Verification: **66 tests passed**, including phone/TV review and import controls,
repository extraction/deduplication, malformed lists, bundled extension sources,
account preservation, restore recovery and localization. Settings/import static
analysis is clean. No installation, upload, publication or update-channel change
was performed.
