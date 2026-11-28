<!--
Posted on 28 November 2026 as https://github.com/expo/expo/issues/53933#issuecomment-7236603121
No @-mentions.
-->

I ran both open PRs for this, #50943 and #53934, in an `expo-brownfield` setup: a release AAR inside a plain Kotlin host app, with expo 58.1.0, expo-updates 58.0.23 and react-native 0.88.1 on an Android 17 emulator. Same scenario as here, a downloaded update that throws at module scope.

Whether they helped depended on one thing: if the startup update check was still running when the update crashed.

| | check finished before the crash | check still running (server delayed 800 ms) | no network at the crash |
|---|---|---|---|
| unpatched | 0 / 2 | 0 / 2 | |
| #50943 | 0 / 6 | 6 / 6 | |
| #53934 | 0 / 6 | 6 / 6 | 0 / 4 |

Each cell is view back in the same process / runs.

When the check has finished, or fails at once because there is no network, error recovery falls back 10 to 50 ms after the crash. React Native has not run the first instance's `ReactInstanceEventListener`s by then, and that callback (`onDidCreateReactInstance`) is where expo-updates stores the Activity. So `RelaunchProcedure` is created without an Activity and neither PR has one to recreate. Log lines I added to each PR:

```
#50943  restart(): hostWasDestroyed=false activity=null lifecycleState=BEFORE_CREATE
#53934  after reload: activity=null
```

When the check is still running, error recovery waits for it. The fallback comes about 0.7 s after the crash, the Activity is there, and both PRs recreate it and render the earlier update.

I only tested brownfield, so I don't know if a regular app gets the same ordering. I found this by accident. My first runs used a local server that answered in about 20 ms, and #50943 worked in 1 of 14. Two weeks later the emulator's route to the server was slow and the same build worked every time.

Repro with scripts and logcat for every run: https://github.com/HejdesGit/expo-brownfield-updates-repro#what-decides-the-outcome-when-error-recovery-falls-back

Restarting the surface from expo-brownfield's `ReactNativeViewFactory` brought the view back in all three columns (14 of 14) without recreating the Activity. That code is in the repo, but it depends on React Native internals, so I'm treating it as a local workaround for now.
