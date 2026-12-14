# QuickCS 0.2.11 for Windower 4

QuickCS accelerates supported FFXI cutscenes without uncapping FPS. Automatic 6x is enabled by default, including in background windows. It pauses acceleration at recognized menus and keeps known transport events at normal speed. Not every scene will play six times faster.

## Install or upgrade

1. Extract the quickcs folder into Windower4/addons. Keep both DLLs in quickcs/libs.
2. On a fresh install, run //lua load quickcs in Windower. To upgrade a running 0.2.10 QuickCS client, use //lua reload quickcs. The main timing DLL is unchanged in 0.2.11.
3. Do not run QuickCS alongside FastCS, QuickCutscene/CutsceneTempo, or similar timing tools such as XIris TrueFPS. If switching from a different timing addon, unload it and start a fresh client. This ZIP does not change autoloads.

## What's new

Breaking the Ice (Traiffeaux, Kamihr Drifts): QuickCS can recover two verified empty-dialogue stalls in the trade cutscene (event 26). It leaves Traiffeaux's initial conversation alone and lets the game finish the quest normally. Live validation on the supported build confirmed both recoveries, the fuzzy earmuffs, and Fragmenting. This is not a general fix for black screens, hard freezes, or disconnects.

## Commands

- //qcs status : show version, speed mode, and counters.
- //qcs auto : enable auto 6x, including background playback.
- //qcs 2 or //qcs 6 : request a speed for the current scene; add bg for background playback.
- //qcs off : restore normal speed and disable automatic acceleration and recovery for this session.
- //qcs trace on or //qcs trace off : toggle diagnostic output in local chat. Trace is off by default and is not needed for recovery.

## Files and compatibility

Requires Windower 4 and a supported 32-bit FFXI build. The native code checks supported game data before applying changes. If a future update is unsupported, leave QuickCS off until a compatible release is available.

- libs/_quickcs.dll : cutscene timing.
- libs/_qcsice011.dll : event-specific Breaking the Ice recovery.
- src : native source and build commands. From an x86 Visual Studio Native Tools prompt with a Windows SDK, run src/build.cmd to rebuild both DLLs.
- TrueFPS-LICENSE : attribution and license for portions adapted from SQLCommit's TrueFPS.

No optional FPS-unlock DLL, logs, personal configuration, or autoload scripts are included.
