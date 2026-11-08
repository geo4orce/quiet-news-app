# Quiet News mobile reader

Read the README before changes. Keep Flutter reader work here. The separate
`quiet-news` repository owns publishing, the static site, and the public JSON
contract. The task spec in the infra repository tracks Android device review.

- Use synthetic fixtures for tests and an injected clock for expiry. A malformed
  or expired current response shows `Error.`. A valid empty day alone shows
  `Today is quiet. Come back tomorrow.`.
- Keep stories expanded, preserve accessible headings and text scaling, and
  open named HTTPS sources in the system browser.
- Run the README formatting check, Flutter analysis, and Flutter tests before
  handoff. Verify live reader changes against the public JSON on Android.
- Keep the temporary app identifier until publisher ownership is confirmed.
  Store enrollment and release signing belong to the platform release tasks.
