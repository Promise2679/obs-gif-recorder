# OBS GIF Recorder

A small OBS Lua script that adds two controls for capturing a GIF. It starts and stops OBS's normal recording, then uses FFmpeg to convert the completed recording into an optimized GIF with a generated color palette.

## Requirements

- OBS Studio with Lua scripting support
- FFmpeg available on `PATH`, or its executable path set in the script properties

## Install

1. In OBS, open **Tools → Scripts**.
2. Select the **Scripts** tab and press **+**.
3. Add `gif-recorder.lua` from this folder.
4. Select the script and set the FFmpeg executable. On Windows, use the full path to `ffmpeg.exe` if OBS was already open when FFmpeg was installed or added to `PATH`.
5. Optionally choose an output folder, frame rate, and maximum GIF width.

## Use

Open the script's properties under **Tools → Scripts**, then click **Start GIF recording**. When ready, click **Stop and create GIF**. The result is saved beside the OBS recording by default. Its filename includes the recording name and a timestamp.

This script only stops a recording that it started itself. If a recording is already active, it will leave it untouched. OBS recording settings determine the intermediate video format and location. GIF conversion runs after recording stops and can take a while for long or high-resolution captures. Short clips and a smaller maximum width produce much smaller GIF files.

Conversion details and errors are written to the OBS log, available from **Help → Log Files → View Current Log**.
