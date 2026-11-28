<!--
Posted as https://github.com/expo/expo/issues/54436 on 28 November 2026. Target: new issue in expo/expo (SDK bug report form; headings follow the form).
Title:
[expo-updates][android] pickFirst inside testOptions overrides the AAR's excludes, so brownfield AARs ship their own libc++_shared.so and libfbjni.so
-->

### Minimal reproducible example

https://github.com/HejdesGit/expo-brownfield-updates-repro

### Steps to reproduce

`packages/expo-updates/android/build.gradle` has two `pickFirst` lines inside `testOptions { packagingOptions { … } }`:

```groovy
testOptions {
  unitTests.includeAndroidResources = true

  packagingOptions {
    pickFirst "**/libfbjni.so"
    pickFirst "**/libc++_shared.so"
    …
  }
}
packagingOptions {
  excludes += [
    "**/libc++_shared.so",
    "**/libfbjni.so",
  ]
}
```

`testOptions` has no `packagingOptions` of its own, so Groovy resolves the inner block against `android {}`. The two `pickFirst` lines end up in the library's normal packaging options, where they override the `excludes` that #40091 added. The published `expo.modules.updates` AAR then ships its own `jni/<abi>/libc++_shared.so` and `jni/<abi>/libfbjni.so`. The lines are still on `main`.

This breaks brownfield builds. After `expo-brownfield build:android`, the host app consumes the published AARs, and its `mergeReleaseNativeLibs` task fails when expo-updates' copy of `libc++_shared.so` differs from the one in `react-android`. The copies differ when the project sets an NDK version other than the one the React Native prebuilts use, because expo-updates has built with `rootProject.ext.ndkVersion` since #45759.

I have only tested brownfield.

In the repository, "Bug 2" in the README covers this.

- `rn/` is a `create-expo-app` project on SDK 58 with `expo-updates` and `expo-brownfield`, built with `npx expo-brownfield build:android --release`.
- `host/` is a minimal native Android app that depends on `dev.repro:brownfield:1.0.0` from `mavenLocal()`.

1. `NDK_VERSION=27.0.12077973 ./scripts/build-aar.sh`. React Native's default NDK is 27.1.12297006, so this builds the AAR with a different one.
2. `cd host && ./gradlew assembleRelease`

### What happens

The `expo.modules.updates-58.0.23.aar` published to `~/.m2` contains:

```
jni/arm64-v8a/libc++_shared.so
jni/arm64-v8a/libexpo-updates.so
jni/arm64-v8a/libfbjni.so
```

The host build fails:

```
Execution failed for task ':app:mergeReleaseNativeLibs'.
> A failure occurred while executing com.android.build.gradle.internal.tasks.MergeNativeLibsTask$MergeNativeLibsTaskWorkAction
   > 2 files found with path 'lib/arm64-v8a/libc++_shared.so' from inputs:
      - ~/.gradle/caches/9.4.1/transforms/…/transformed/expo.modules.updates-58.0.23/jni/arm64-v8a/libc++_shared.so
      - ~/.gradle/caches/9.4.1/transforms/…/transformed/react-android-0.88.1-release/jni/arm64-v8a/libc++_shared.so
```

With the default NDK the host build succeeds. The AAR still contains both files, but they have the same MD5 as the copies in `react-android` and `fbjni`, so AGP merges them without an error.

### Expected

The AAR honours its own `excludes` and contains only `libexpo-updates.so`, like the `expo-modules-core` AAR does. That one ships only its own three libraries.

### Confirmation

I removed only the two `pickFirst` lines with `SO_FIX=1 NDK_VERSION=27.0.12077973 ./scripts/build-aar.sh`. The AAR then contains only `jni/arm64-v8a/libexpo-updates.so`, and `./gradlew assembleRelease` in `host/` succeeds. Output for all four configurations is in [`logs/bug2-summary.txt`](https://github.com/HejdesGit/expo-brownfield-updates-repro/blob/main/logs/bug2-summary.txt).

### Possible fix

I think the `pickFirst` lines are there for the module's instrumentation test APK. With only the `excludes`, that APK gets no copy of the two libraries. Scoping the lines to the androidTest component keeps the test APK as it is and leaves the AAR alone:

```diff
--- a/packages/expo-updates/android/build.gradle
+++ b/packages/expo-updates/android/build.gradle
@@ -131,9 +131,6 @@
     unitTests.includeAndroidResources = true
 
     packagingOptions {
-      pickFirst "**/libfbjni.so"
-      pickFirst "**/libc++_shared.so"
-
       resources.excludes.add("META-INF/LICENSE.md")
       resources.excludes.add("META-INF/LICENSE-notice.md")
     }
@@ -151,6 +148,15 @@
   }
 }
 
+// `testOptions { packagingOptions { ... } }` configures the library's own packaging options, so
+// pickFirst entries there override the excludes above and the AAR ships its own copies of
+// libc++_shared.so and libfbjni.so. Only the instrumentation test APK needs one copy of each.
+androidComponents {
+  onVariants(selector().all()) { variant ->
+    variant.androidTest?.packaging?.jniLibs?.pickFirsts?.addAll(["**/libfbjni.so", "**/libc++_shared.so"])
+  }
+}
+
 ksp {
   arg("room.generateKotlin", "true")
```

I built the instrumentation test APK with `./gradlew :expo-updates:assembleDebugAndroidTest` but did not run it. With the two lines removed, the APK has neither `libc++_shared.so` nor `libfbjni.so`. With the change above it has both again. In both cases the AAR contains only `libexpo-updates.so` and the brownfield host builds.

### Environment

```text

  expo-env-info 2.2.1 environment info:
    System:
      OS: macOS 27.2.1
      Shell: 5.9 - /bin/zsh
    Binaries:
      Node: 26.13.0 - ~/.local/state/fnm_multishells/27866_1795359057278/bin/node
      Yarn: 1.22.22 - /opt/homebrew/bin/yarn
      npm: 11.20.0 - ~/.local/state/fnm_multishells/27866_1795359057278/bin/npm
    SDKs:
      iOS SDK:
        Platforms: DriverKit 27.2, iOS 27.2, macOS 27.2, tvOS 27.2, visionOS 27.2, watchOS 27.2
    IDEs:
      Android Studio: 2025.3 AI-253.32098.37.2534.15232325
      Xcode: 27.2/27B52 - /usr/bin/xcodebuild
    npmPackages:
      expo: ~58.1.0 => 58.1.0 
      expo-updates: ~58.0.23 => 58.0.23 
      react: 19.3.0 => 19.3.0 
      react-native: 0.88.1 => 0.88.1 
    Expo Workflow: bare
```

Also AGP 9.2.1, Gradle 9.4.1, JDK 21, expo-brownfield 58.0.20, and NDK 27.1.12297006 by default or 27.0.12077973 to trigger the failure. Android only, release build, npm.

### Expo Doctor Diagnostics

```text
Running 20 checks on your project...
20/20 checks passed. No issues detected!
```

Claude writing on behalf of Hejde
