# Releasing Argentic for macOS and iOS

The [Release macOS workflow](../.github/workflows/release-macos.yml) builds a single
**Universal app** containing native `arm64` (Apple Silicon) and `x86_64` (Intel)
executables. Both require **macOS 14 Sonoma or later**.

The [Release iOS workflow](../.github/workflows/release-ios.yml) signs an App
Store IPA requiring **iOS 17 or later**, retains it as a workflow artifact and
uploads it to App Store Connect for TestFlight processing. Both workflows accept
stable `vMAJOR.MINOR.PATCH` tags.

Pushing a stable version tag such as **`v0.1.0`** runs tests, builds a Release app,
signs it with Developer ID, submits it to Apple's notarization service, staples
the accepted ticket, checks Gatekeeper, and uploads these files to a **draft**
GitHub Release:

- `Argentic-v0.1.0-macOS-universal.zip`
- `SHA256SUMS.txt`

The workflow never publishes the draft automatically and does not fall back to
an unsigned release if credentials, signing or notarization fail. No Mac App
Store submission is involved.

## One-time Apple setup

1. Activate your **Apple Developer Program** membership and accept any pending
   agreements in your Apple developer account.
2. In Xcode, sign in under **Settings → Accounts**, select the paid team and open
   **Manage Certificates**. Create a **Developer ID Application** certificate.
   This must not be an Apple Development, Apple Distribution, or Developer ID
   Installer certificate. Apple may require the team's Account Holder or an
   appropriately authorized administrator to create it.
3. In **Keychain Access → My Certificates**, find that certificate, including its
   private key, and export it as a password-protected `.p12` file. A certificate
   without its private key cannot sign the app. Keep a secure backup and never
   commit it or its password.
4. Find your ten-character **Team ID** in your Apple developer account's
   membership details.
5. At [account.apple.com](https://account.apple.com/), create an **app-specific
   password** for notarization using the Apple account associated with the team.
   Do not use your normal Apple account password.

The app's current sandbox/file-access entitlements do not need a Developer ID
provisioning profile. Revisit signing if restricted Apple services or additional
entitlements are added later.

For iOS:

1. Create the `com.teq0.argentic` app record in App Store Connect with the same
   team. Complete enough metadata to allow a first build upload.
2. In the Apple Developer Certificates, Identifiers & Profiles portal, create an
   **Apple Distribution** certificate. Export its certificate and private key as
   a password-protected `.p12`.
3. Create an **App Store** provisioning profile for bundle identifier
   `com.teq0.argentic`, using that Apple Distribution certificate, and download
   the `.mobileprovision` file.
4. In App Store Connect, create an API key with permission to upload builds, and
   download its `.p8` key. Record its key ID and issuer ID. Apple only allows the
   private key to be downloaded once.

The iOS profile and distribution certificate are separate from the Developer ID
certificate used for direct macOS distribution.

Saving to Photos uses iOS's add-only Photos permission and does not require an
Apple Developer capability, iCloud container, or profile capability. The
generated Info.plist supplies the required `NSPhotoLibraryAddUsageDescription`;
users are not asked for full read access to their existing Photos library.

## GitHub repository secrets

In **teq0/argentic → Settings → Secrets and variables → Actions → Repository
secrets**, add:

| Secret | Value |
| --- | --- |
| `MACOS_CERTIFICATE_P12_BASE64` | Base64-encoded exported Developer ID Application `.p12`, including its private key. |
| `MACOS_CERTIFICATE_PASSWORD` | The password chosen when exporting the `.p12`. |
| `APPLE_TEAM_ID` | The team ID matching the Developer ID certificate. |
| `APPLE_ID` | The Apple account email used for notarization. |
| `APPLE_APP_SPECIFIC_PASSWORD` | The app-specific password created above. |
| `IOS_CERTIFICATE_P12_BASE64` | Base64-encoded Apple Distribution `.p12`, including its private key. |
| `IOS_CERTIFICATE_PASSWORD` | Password chosen when exporting the iOS distribution `.p12`. |
| `IOS_PROVISIONING_PROFILE_BASE64` | Base64-encoded App Store `.mobileprovision` for `com.teq0.argentic`. |
| `IOS_ASC_KEY_ID` | App Store Connect API key ID. |
| `IOS_ASC_ISSUER_ID` | App Store Connect API issuer ID. |
| `IOS_ASC_API_KEY_P8_BASE64` | Base64-encoded contents of the App Store Connect API `.p8` private key. |

For example, copy the encoded certificate to the clipboard on your Mac:

```sh
base64 -i /path/to/DeveloperIDApplication.p12 | pbcopy
```

Alternatively, send it directly to GitHub CLI without displaying it:

```sh
base64 -i /path/to/DeveloperIDApplication.p12 |
  gh secret set MACOS_CERTIFICATE_P12_BASE64 --repo teq0/argentic
```

Encode the iOS files the same way, replacing the secret and file names:

```sh
base64 -i /path/to/AppleDistribution.p12 |
  gh secret set IOS_CERTIFICATE_P12_BASE64 --repo teq0/argentic
base64 -i /path/to/Argentic-AppStore.mobileprovision |
  gh secret set IOS_PROVISIONING_PROFILE_BASE64 --repo teq0/argentic
base64 -i /path/to/AuthKey_KEYID.p8 |
  gh secret set IOS_ASC_API_KEY_P8_BASE64 --repo teq0/argentic
```

The workflow generates a temporary keychain password itself, imports the signing
identity and notarization credentials into that keychain, and deletes it even
when a step fails. Signing secrets are not passed to the GitHub Release upload
job. Only that final job gets a GitHub token with `contents: write` permission.
Repository/organization policy must allow that workflow permission.

The iOS workflow imports only an Apple Distribution certificate and verifies that
the installed App Store profile belongs to `APPLE_TEAM_ID` and
`com.teq0.argentic`. It never reads Apple account credentials for App Store
Connect; uploads authenticate with the API key. The keychain, imported profile,
certificate and API key are removed when the job finishes.

Only trusted maintainers should be able to create release tags or edit the
workflow and build scripts: tagged source runs with access to signing secrets.
Configure GitHub rulesets for `v*` tags and protect the default branch as
appropriate. Do not run this workflow against unreviewed code.

## Writing release notes

Record each user-visible change in its own Markdown file under
`changes/unreleased/`. This is independent of commit and pull-request titles:
multiple fragments can accompany one commit, and one fragment can cover work
from several commits. Name each file with a category and a unique description,
for example `added-copy-thumbnail.md`, `changed-pause-controls.md`,
`fixed-image-loading.md`, or `removed-old-option.md`. The supported prefixes are
`added-`, `changed-`, `fixed-`, and `removed-`.

Write one change per file as plain Markdown text, without a heading or leading
bullet; the generator adds those. Commit fragments along with the changes they
describe. Create `changes/unreleased/` again if it does not exist.

Before tagging a release, review the fragments, then move the tracked fragments
intended for that release into a directory named for its tag. For example:

```sh
mkdir -p changes/v0.6.0
git mv changes/unreleased/*.md changes/v0.6.0/
mise run release-notes -- v0.6.0
```

Edit the fragments as needed, preview again, and commit the versioned directory
before creating the tag. Leave any changes not intended for this release in
`changes/unreleased/` instead of moving them. Each release needs at least one
nonempty fragment; invalid names and missing or empty fragments stop the macOS
release workflow. The `tag-release` task checks that the generator and versioned
fragments are committed and valid before creating or pushing a tag. The generated
notes include installation information and group changes by category. Versioned
fragments stay in the repository as release history, and changes made after
tagging cannot affect that tag's notes.

The macOS workflow creates the draft using fragments from the exact tagged
source. It does not overwrite notes on an existing draft during a rerun, so
manual draft edits are preserved. For older tags that predate this mechanism,
the workflow uses GitHub-generated notes instead. The iOS/TestFlight workflow
does not publish GitHub Release notes.

## Create v0.1.0

1. Prepare and preview release notes as described above, using the actual
   version in place of `v0.6.0`. Commit and push the intended source, including
   the versioned fragments, release workflow and build
   helper, to GitHub. Make sure the Apple membership and all secrets needed for
   the workflows being released are ready before tagging.
2. From that release commit, create and push the tag:

   ```sh
   mise run tag-release -- v0.1.0
   ```

   This creates an annotated tag at `HEAD` and pushes it to `origin`. If the
   push fails, the local tag remains; push it again or remove it before retrying.

   To remove a tag before publishing a release:

   ```sh
   mise run delete-tag -- v0.1.0
   ```

   This fetches the tag from `origin` if it is not already local, deletes it
   remotely, then deletes it locally. The task refuses to delete a tag that has
   an associated GitHub Release; deleting a tag does not delete a release or
   its assets.

3. Watch **Actions → Release macOS**. The Apple Silicon runner executes a small
   CI-safe package-test subset instead of the full package and app suites.
   Both release workflows install `mise` using its GitHub Action and XcodeGen
   using Homebrew.
   Run `mise run test` and `mise run test-app` on a physical Mac before release.
   The interactive native Spaces test remains opt-in and is not run on CI.
4. Watch **Actions → Release iOS** as well. It runs the CI-safe core test subset,
   archives and validates an IPA, uploads the IPA as an artifact, and sends it to
   App Store Connect. Processing is asynchronous: after Apple accepts the upload,
   the build appears under **TestFlight** when processing finishes.
5. Open **Releases**, edit the generated **draft**, and download/test the ZIP.
   Check the notes, acknowledgements and licensing before public distribution.
   The ZIP contains `Argentic.app`; users unzip it and drag the app to
   **Applications**. Test on both an Apple Silicon Mac and an Intel Mac if
   possible: the workflow verifies both executable slices, but runs tests only
   on the runner's native architecture.
6. Choose **Publish release** when satisfied.

The tag supplies the app's marketing version (`v0.1.0` becomes `0.1.0`). The
macOS build uses the workflow run number. The iOS build uses
`run number × 100 + run attempt` so a rerun receives a new App Store Connect
build number. Future releases use a new stable `vMAJOR.MINOR.PATCH` tag;
prerelease suffixes are not supported by these workflows.

To retry an existing tag, re-run its failed workflow, or choose **Run workflow**
and enter the existing tag. Manual runs check out the tag, not the selected
branch's current source. Successful reruns replace files on an existing draft,
but refuse to modify a published release. Do not publish a draft while a rerun
is in progress, and do not move version tags after distributing them.

## Build locally without Apple credentials

```sh
mise run build-release -- 0.1.0
```

This builds and verifies both architectures at:

```text
app/.build/DerivedData-Release/Build/Products/Release/Argentic.app
```

Without `MACOS_SIGNING_IDENTITY`, this is an **unsigned local preview**, not a
distributable/notarized release. It does not change the Debug build used by
`mise run run`. With an installed Developer ID identity, the build helper also
accepts `MACOS_SIGNING_IDENTITY` (identity name or SHA-1), `APPLE_TEAM_ID`, and an
optional positive `ARGENTIC_BUILD_NUMBER`. The GitHub workflow requires signing
credentials and performs the subsequent notarization/packaging steps.

To create the same signed iOS archive locally, install the Apple Distribution
certificate and App Store provisioning profile, then set:

```sh
export APPLE_TEAM_ID=YOURTEAMID
export IOS_SIGNING_IDENTITY='Apple Distribution'
export IOS_PROVISIONING_PROFILE_SPECIFIER='Argentic App Store'
export ARGENTIC_BUILD_NUMBER=1
mise run build-ios-release -- 0.1.0
```

The archive and exported IPA are written beneath `app/.build/ios-release/`.

## Troubleshooting

- **Missing secret:** configure every secret above; the workflow deliberately
  stops rather than uploading an unsigned app.
- **No matching identity:** re-export the certificate **with its private key**,
  check its expiry and Team ID, and ensure it is the expected **Developer ID
  Application** (macOS) or **Apple Distribution** (iOS) certificate. Import only
  one matching signing identity in the `.p12`.
- **Notarization rejected or timed out:** inspect the notarization step's JSON
  response and submission ID. When available, Apple's rejection log is printed
  there. The workflow waits up to 30 minutes for Apple; initial submissions may
  take longer. Check your developer agreements/account status before retrying.
- **Cannot create the draft:** check GitHub Actions permissions and repository
  policy. A draft is created only after signing, notarization and Gatekeeper
  validation have succeeded.
- **No change fragments found:** the tagged commit must contain nonempty
  `changes/vMAJOR.MINOR.PATCH/*.md` fragments. Preparing them after tagging
  cannot fix a rerun of that tag because the workflow checks out the tag. Prepare
  and commit the fragments, then create a new version tag.
- **iOS profile or bundle mismatch:** recreate the App Store profile for
  `com.teq0.argentic` with the Apple Distribution certificate and the same team.
- **App Store Connect upload rejected:** confirm the API key has upload access,
  that the App Record exists, and that the bundle ID and signing capabilities in
  the profile match the generated archive. Check the `altool` upload output for
  validation details.
- **Xcode image changes:** CI selects Xcode 26.3 on Apple Silicon `macos-15`. Update
  `DEVELOPER_DIR` and the runner label together if GitHub removes that version.
  The app's minimum macOS and iOS versions remain 14.0 and 17.0 respectively,
  regardless of the build host.
