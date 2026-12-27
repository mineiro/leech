# Security

Report problems privately through [GitHub](https://github.com/mineiro/leech/security/advisories/new), not in a public issue. Only the latest release gets fixes.

Worth reporting: `leech` writing or deleting anything without `--delete`, deleting without asking or with less asking than the README describes, deleting anything other than the folders it showed, following a link or crossing to another disk while deleting, deleting a folder that changed since it was shown, a printed command that touches more than the folder shown, or a folder name that changes what a command does.

To check a download came from this repository's release workflow, run `gh attestation verify FILE -R mineiro/leech`. The app is also signed with Developer ID team `Q6KH6YC652` and notarized by Apple: `codesign -dv --verbose=2 Leech.app` shows the team, and `spctl --assess --verbose Leech.app` says `Notarized Developer ID`.
