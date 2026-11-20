# Quiet News mobile reader

Today reads the [public current feed](https://quietnews.ai/data/current.json)
when the app opens. The date above the stories is the New York day they cover.
Pull down to refresh. Tap a named source to open it in the system browser.
Android Back returns to the reader.

A valid day with zero stories displays `Today is quiet. Come back tomorrow.`.
The app checks the feed's UTC expiry after each request, while the reader is
open, and when it resumes. At expiry it clears the old text and fetches again.
If loading or validation fails, the reader displays `Error.` and offers Retry.

## Archive and offline reading

Open **Archive** to choose a published date. Android Back returns to the date
list. Tap **Today** to return directly to the current edition.

The reader saves Today and each opened edition in app-private storage. With
no connection, Archive lists saved dates. An expired Today can still be read
under its date. A malformed online response shows an error.

The cache keeps the last 30 distinct dates by save time plus one copy of
Today. Each feed is limited to 512 KiB. Writes use a flushed temporary file
and an atomic rename. Startup clears interrupted writes and trims excess
dates. Cached editions are validated on opening and corrupt files are removed.

## Run on the development PC

In PowerShell, open this project folder and set up the current shell:

```powershell
$kit = Join-Path $env:LOCALAPPDATA 'QuietNewsTools'
$env:ANDROID_HOME = Join-Path $kit 'android-sdk'
$env:JAVA_HOME = Join-Path $kit 'jdk-17.0.21+9'
$env:Path = "$kit\flutter\bin;$env:ANDROID_HOME\platform-tools;$env:Path"
```

Run `flutter pub get` after cloning. Start the emulator with
`flutter emulators --launch Quiet_News_Pixel` or connect an Android phone with
USB debugging enabled. Run `flutter devices`, then `flutter run -d DEVICE_ID`
with the listed Android ID.

## Verification

Run these commands from the project root. Tests use synthetic feed data and a
controlled clock.

```powershell
dart format --output=none --set-exit-if-changed lib test
flutter analyze
flutter test
```

On Android, compare the displayed date and all headlines with the current feed.
Open a named source, check its URL, and press Back. On a quiet day, check the
quiet message and pull down to refresh.

## Android release build

Use `main` for the release. The permanent Android package is
`ai.quietnews.reader`. Build the Android App Bundle with
`flutter build appbundle --release` after setting these process-scoped
environment variables from the publisher's approved secret storage.

| Variable | Value |
| --- | --- |
| `QUIET_NEWS_UPLOAD_KEYSTORE` | Absolute path to the publisher's upload keystore |
| `QUIET_NEWS_UPLOAD_STORE_PASSWORD` | Keystore password |
| `QUIET_NEWS_UPLOAD_KEY_ALIAS` | Alias of the upload key |
| `QUIET_NEWS_UPLOAD_KEY_PASSWORD` | Upload key password |

The optional, Git-ignored `secrets/` folder is for local release files such
as the public upload certificate and password-protected upload keystore.
For passwords, use a password manager or an encrypted vault file in this
folder. Keep a separate recovery backup because Git ignores the folder.

Gradle reads the four variables above. Set the keystore path to wherever
you keep the file and clear the variables after signing. For an unsigned
local inspection build, unset all four variables.

Before uploading to Play, compare the signed bundle's certificate
SHA-256 fingerprint with the upload fingerprint recorded in the
[Android release task](../infra/tasks/Quiet%20News%20Android%20app/SPEC.md).
Google uses its Play App Signing key to sign the APKs delivered to users.

## Maintenance

The separate `quiet-news` repository publishes the public JSON and defines
its schema in `lib/publication.mjs` and `lib/edition.mjs`. The mobile reader
consumes that feed over HTTPS. Changes to the schema need matching Dart
validation and fixture checks. The app version and build number are in
`pubspec.yaml` as `major.minor.patch+build`. Increment the build number for
each distributed build. Daily publications do not change the app version.

The MIT license covers the app code and documentation. The Quiet News mark,
daily news content, and third-party source material are outside that grant.
