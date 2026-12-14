# OBS GIF Recorder

A small OBS Lua script that captures GIFs using buttons or hotkeys. It starts and stops OBS's normal recording, then uses FFmpeg to convert the completed recording into an optimized GIF with a generated color palette.

## Requirements

- OBS Studio with Lua scripting support
- FFmpeg available on `PATH`, or its executable path set in the script properties

## Install

1. In OBS, open **Tools → Scripts**.
2. Select the **Scripts** tab and press **+**.
3. Add `git-recorder.lua` from this folder.
4. Select the script and set the FFmpeg executable. On Windows, use the full path to `ffmpeg.exe` if OBS was already open when FFmpeg was installed or added to `PATH`.
5. Optionally choose an output folder, frame rate, and maximum GIF width.

## Use

Open the script's properties under **Tools → Scripts**, then click **Start GIF recording**. When ready, click **Stop and create GIF**. You can also use the hotkeys below. The result is saved beside the OBS recording by default. Its filename includes the recording name and a timestamp.

To keep only the GIF, enable **Permanently delete original video after GIF creation** in the script's properties. This option is off by default. Deletion bypasses the Recycle Bin.

The script deletes the source video only after FFmpeg succeeds and the GIF file is readable and nonempty. If conversion fails or you stop recording with OBS's normal controls, the video is kept.

### Hotkeys

After adding or reloading the script, open **Settings → Hotkeys** in OBS and search for **GIF Recorder**. All three actions are unbound by default.

- For one-key control, bind **GIF Recorder - Toggle recording**. Press it once to start and again to stop and create the GIF.
- For separate controls, bind **GIF Recorder - Start recording** and **GIF Recorder - Stop and create GIF** to different keys.

Choose keys that do not conflict with OBS's normal recording shortcuts and click **Apply**. OBS saves the bindings with the script. You can mix buttons and hotkeys in the same capture.

### Recording and conversion

Use the script's stop button or its stop or toggle hotkey to create a GIF. Stopping through OBS's normal recording controls ends the capture without creating a GIF.

This script only stops a recording that it started itself. If a recording is already active, it will leave it untouched. OBS recording settings determine the intermediate video format and location. GIF conversion runs after recording stops and can take a while for long or high-resolution captures. Short clips and a smaller maximum width produce much smaller GIF files.

Conversion details and errors are written to the OBS log, available from **Help → Log Files → View Current Log**.
