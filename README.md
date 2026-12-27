# CameraStack prototype

Universal iPhone + iPad prototype for Night Stack + Enhance.

## What v0.1 does
- Back-camera preview on iPhone and iPad.
- One tap captures 8 photos.
- Frames are blended into a stacked image to reduce noise.
- Enhance applies noise reduction, colour/contrast improvement and sharpening.
- Original / Stacked / Enhanced comparison.
- Save selected result to Photos.

## What v0.1 does not do yet
- No frame alignment yet, so keep the device steady.
- No Core ML AI model yet; enhance is a Core Image pipeline.
- No HDR exposure bracketing yet.

## Build an unsigned IPA without a Mac
1. Create a GitHub repository.
2. Upload this whole `camera-ipa` folder contents to the repository root.
3. Open the repository **Actions** tab.
4. Run **Build unsigned IPA**.
5. Download the `CameraStack-unsigned-ipa` artifact.
6. Install the IPA with SideStore/SideInstaller for testing.

Public App Store release requires an Apple Developer Program account and App Store review.
