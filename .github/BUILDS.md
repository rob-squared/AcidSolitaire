# Building on GitHub

**Try a build:** Actions tab > *Build all platforms* > *Run workflow*. Files appear at the bottom of the run's page.

**Make a release:** raise the version numbers in each project, commit, then:

    git tag v1.2
    git push origin v1.2

When every platform has built, a **draft** release appears under Releases. Check it, then press Publish.
The tag only names the release; it doesn't change the version inside each app. Those are in:
- `android/app/build.gradle.kts`: `versionName`, and raise `versionCode`
- Xcode target > General: Version and Build (iPhone, iPad, Mac)
- `windows/AcidSolitaire.csproj`: `<Version>` (also used by the MSI and Store package)
- `linux/build-deb.sh`: `VERSION`
- `web/js/ui.js` and `linux/app/js/ui.js`: the About line; `web/sw.js`: `VERSION`

| Platform | On the release | Only on the run's page |
| --- | --- | --- |
| Web | `AcidSolitaire-Web.zip` | |
| Linux | `AcidSolitaire-Linux.deb` | |
| Windows | `AcidSolitaire-Windows-x64.msi` and `-arm64.msi` installers, plus the same as `.zip` | Microsoft Store `.msixbundle` |
| Android | `AcidSolitaire-Android.apk`, once signing is set up | Test APK until then |
| Mac | `AcidSolitaire-Mac.zip`, once signing is set up | Test build until then |
| iPhone, iPad | | Build check only; upload from Xcode |

## Turning on signing

Add these under Settings > Secrets and variables > Actions. Never commit the files themselves.
To turn a file into text for a `BASE64` secret on a Mac: `base64 -i FILE | pbcopy`

**Android**
- `ANDROID_KEYSTORE_BASE64`: your `.jks` file
- `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD`

With Play App Signing, Google signs the Play version with a different key, so players can't update
between the GitHub APK and the Play version without uninstalling first.

**Mac** (needs the paid Apple Developer Program)
- `MAC_CERT_P12_BASE64`: your *Developer ID Application* certificate, exported from Keychain Access as `.p12`
- `MAC_CERT_PASSWORD`: the password you gave that export
- `APPLE_API_KEY_P8_BASE64`, `APPLE_API_KEY_ID`, `APPLE_API_ISSUER_ID`: a team key from
  App Store Connect > Users and Access > Integrations
