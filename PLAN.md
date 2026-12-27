# Camera IPA Plan — Night Stack + AI Enhance

Idea date: 2026-12-28

## Core idea
One click captures multiple photos, aligns and merges them for a cleaner low-light/HDR result, then optionally applies AI enhancement. The goal is a real computational-photography improvement, not fake AI detail added to a moon or face.

## Product modes

### 1. Night Stack
- Capture 8–15 frames in one click.
- Use bracketed exposures when useful for HDR.
- Reject very blurry frames.
- Align frames to reduce hand-shake ghosting.
- Merge/stack frames to reduce noise.
- Tone-map shadows/highlights.
- Show before/after slider.
- Save final image to Photos.

### 2. AI Enhance
- Denoise.
- Sharpen real detail.
- Improve colour, contrast and skin-tone balance.
- Optional 2x upscale.
- Strength slider: Natural / Balanced / Strong.
- Always keep the original available.

## MVP scope
- SwiftUI camera screen.
- Back camera preview, tap-to-focus, exposure control.
- Night Stack capture and merge.
- Basic enhance pipeline using Core Image/Metal.
- Before/after comparison.
- Save to Photos.
- Works first on the user's iPad A16 for testing, then iPhone models.

## Technical route
- Swift + SwiftUI.
- AVFoundation `AVCapturePhotoOutput` and bracketed capture for multi-frame capture.
- Core Image / Metal for alignment support, blending, tone mapping and sharpening.
- Vision/Core ML later for on-device denoise/upscale models.
- Cloud AI only if on-device quality is not enough; cloud adds server cost, upload delay and privacy questions.

## Build and install route
- No Mac required for the first prototype if using GitHub Actions macOS runners to build an unsigned IPA.
- Install/test through SideStore/SideInstaller on the user's iPad.
- Public release later needs Apple Developer Program and App Store review; sideloading is only for testing.

## Limits to be honest about
- A third-party app cannot use Apple's Photonic Engine/Deep Fusion pipeline directly.
- Stacking cannot create real optical zoom detail that the lens never captured.
- Moving subjects can ghost unless blurry/moving frames are rejected.
- AI enhancement must be labelled honestly; do not paste fake moon texture or invent facial detail.

## Phases
1. Camera prototype: preview, focus, single capture, save.
2. Burst/bracket capture: capture sequence and show frames.
3. Merge v1: align + average/blend + tone map.
4. Enhance v1: denoise/sharpen/colour controls.
5. AI model test: compare on-device Core ML enhance vs current pipeline.
6. Polish: icon, name, onboarding, before/after sharing, TestFlight/App Store plan.

## First decision needed
Choose the first test target: iPad A16 prototype first, or design directly for iPhone and test later on an iPhone.
