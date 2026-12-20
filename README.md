# LoopLine
LoopLine is a native iOS and iPadOS knitting companion app built with Swift/SwiftUI.
It helps knitters keep pattern projects organized, track their progress, and read instructions comfortably while knitting.

## Features
- Create projects from pasted text, PDFs, or images
- Track rows, repeats, and stitches
- Add project notes
- Read pattern content in a focused reading mode
- Support for iPhone, iPad, dark mode, and German localization

## Tech Stack
- SwiftUI
- SwiftData
-  XCTest

## Status
LoopLine is currently active and available in AppStore. 

## License

Copyright © 2026 Dominik de Jesus Moreira. All rights reserved.

This repository is published for portfolio and code-review purposes only.
No license is granted to copy, modify, distribute, or use this source code
without prior written permission. See [LICENSE.md](LICENSE.md).

## iCloud project sync

The app uses the private CloudKit database in `iCloud.com.DominikMoreira.LoopLine`.
In the Apple Developer account, associate this container with the LoopLine
App ID and refresh the development and distribution signing profiles.

To initialize or extend the development schema, run a Debug build on a signed-in
iPhone or iPad with iOS 26 or later. Add `-initializeCloudKitSchema` to the Run
scheme's launch arguments for one launch, then remove it. Verify the record types
in the CloudKit Console before deploying. This uses a temporary local store and
runs only in Debug builds.

Verify create, edit and delete on two devices signed into the same Apple Account.
Include text, PDF and ordered multi-image projects, with markups and recorded time.
Repeat with an offline edit, then reconnect. Verify local use with iCloud signed
out, subsequent sync after sign-in, and convergence after editing the same field
on both devices. Test an upgrade from the currently released version with existing
projects and non-default reading settings.

Deploy the verified development schema to production in CloudKit Console and
repeat the two-device check with a distribution-signed build. Production record
types and fields can only be extended. Review the App Store privacy answers
against Apple's current collection definition before submitting the build.
