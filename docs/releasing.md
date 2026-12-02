# Releasing Separatit

This is the checklist maintainers follow for a release. Contributors don't need it.

## 1. Prepare

1. Update the version in `app/Info.plist` (`CFBundleShortVersionString`, and increment `CFBundleVersion`) and in `windows/Separatit/Separatit.csproj` (`<Version>`).
2. Move the `Unreleased` entries in [CHANGELOG.md](../CHANGELOG.md) under the new version and date.
3. Merge to `main` and make sure the macOS and Windows workflows pass.

## 2. Tag and draft the release

```sh
git tag v0.2.0
git push origin v0.2.0
gh release create v0.2.0 --draft --title "Separatit 0.2.0" --notes-file notes.md
```

Pushing the tag starts the Windows workflow. When it finishes, it uploads `Separatit-<version>-Windows-x64-beta.zip` to the draft release. The upload needs the draft to exist, so create it right after pushing the tag. To rebuild the Windows package for an existing draft, run the Windows workflow manually with `release_tag`.

## 3. Sign and notarize the macOS build

You need these in the login keychain:

- a Developer ID Application identity
- a Developer ID Installer identity
- `notarytool` credentials

Store the credentials once:

```sh
xcrun notarytool store-credentials Separatit
```

The password is read interactively in the terminal. Then run:

```sh
STEM_MIXER_SIGN_IDENTITY='Developer ID Application: …' \
SEPARATIT_INSTALLER_IDENTITY='Developer ID Installer: …' \
scripts/notarize.sh
```

The script runs in this order:

1. Signs and notarizes the virtual audio driver package.
2. Embeds that package in the app, which uses the Hardened Runtime.
3. Signs and notarizes the DMG, and writes the stapled file and its SHA-256 to `dist/`.

Notarization logs are kept in `build/notarization/`. Use `SEPARATIT_NOTARY_PROFILE` to pick a different keychain profile. Before the rename, the profile was called `Seperatit`. If that is the one you saved, set `SEPARATIT_NOTARY_PROFILE=Seperatit` or store the credentials again under the new name. [Apple's notarization workflow](https://developer.apple.com/documentation/security/customizing-the-notarization-workflow/)

## 4. Publish

1. Upload `Separatit-<version>-macOS-arm64-notarized.dmg` to the draft release.
2. Check the release notes. State that Windows is a beta that needs a discrete GPU, and include the SHA-256 of each asset.
3. Publish the release.
