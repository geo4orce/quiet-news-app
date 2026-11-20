# Quiet News mobile reader

Read the README before changes. Keep Flutter reader work here. The separate
`quiet-news` repository owns publishing, the static site, and the public JSON
contract.

- Use synthetic fixtures for tests and an injected clock for expiry. A malformed
  or expired current response shows `Error.`. A valid empty day alone shows
  `Today is quiet. Come back tomorrow.`.
- Keep stories expanded, preserve accessible headings and text scaling, and
  open named HTTPS sources in the system browser.
- Run the README formatting check, Flutter analysis, and Flutter tests before
  handoff. Verify live reader changes against the public JSON on Android.
- Use `ai.quietnews.reader` for every Android update to the existing Play listing.
  Follow the [Android release build instructions](README.md#android-release-build)
  for signing. The [Android release task](../infra/tasks/Quiet%20News%20Android%20app/SPEC.md)
  tracks Play submissions and the public upload certificate fingerprint.
