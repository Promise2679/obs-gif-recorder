local obs = obslua
local separator = package.config:sub(1, 1)
local is_windows = separator == "\\"

local ffmpeg_path = "ffmpeg"
local output_directory = ""
local gif_fps = 15
local max_width = 640
local delete_recording = false
local capture_state = "idle"
local windows_ffi

local function log(level, message)
	obs.script_log(level, "GIF Recorder: " .. message)
end

local function quote_argument(value)
	if is_windows then
		-- Double backslashes before embedded quotes and the closing quote.
		local escaped = value:gsub('(\\*)"', '%1%1\\"'):gsub('(\\+)$', '%1%1')
		return '"' .. escaped .. '"'
	end
	return "'" .. value:gsub("'", "'\\''") .. "'"
end

local function windows_wide_string(value)
	local ffi = windows_ffi
	local needed = ffi.C.MultiByteToWideChar(65001, 0, value, #value, nil, 0)
	if needed == 0 then
		return nil
	end
	local buffer = ffi.new("uint16_t[?]", needed + 1)
	if ffi.C.MultiByteToWideChar(65001, 0, value, #value, buffer, needed) == 0 then
		return nil
	end
	return buffer
end

local function run_windows_process(path, command_line)
	local ffi = windows_ffi
	local command_buffer = windows_wide_string(command_line)
	local executable = windows_wide_string(path)
	if command_buffer == nil or executable == nil then
		return false, "could not encode the FFmpeg command as UTF-16"
	end
	local startup = ffi.new("STARTUPINFOW")
	startup.cb = ffi.sizeof(startup)
	local process = ffi.new("PROCESS_INFORMATION")
	local created = ffi.C.CreateProcessW(executable, command_buffer, nil, nil, 0, 0x08000000, nil, nil, startup, process)
	if created == 0 then
		return false, "Windows error " .. tonumber(ffi.C.GetLastError())
	end
	ffi.C.WaitForSingleObject(process.hProcess, 0xFFFFFFFF)
	local exit_code = ffi.new("uint32_t[1]")
	local got_exit_code = ffi.C.GetExitCodeProcess(process.hProcess, exit_code)
	ffi.C.CloseHandle(process.hThread)
	ffi.C.CloseHandle(process.hProcess)
	if got_exit_code == 0 then
		return false, "could not read the FFmpeg exit code"
	end
	return tonumber(exit_code[0]) == 0, "FFmpeg exit code " .. tonumber(exit_code[0])
end

local function run_ffmpeg(arguments)
	local command = {}
	for index, argument in ipairs(arguments) do
		command[index] = quote_argument(argument)
	end
	local command_line = table.concat(command, " ")
	if is_windows then
		return run_windows_process(arguments[1], command_line)
	end
	local result = os.execute(command_line)
	return result == true or result == 0, "FFmpeg process returned " .. tostring(result)
end

local function make_gif_path(recording_path)
	local directory, filename = recording_path:match("^(.*[/\\])(.*)$")
	if output_directory ~= "" then
		directory = output_directory:gsub("[/\\]+$", "") .. separator
	end
	local stem = (filename or recording_path):gsub("%.[^.]+$", "")
	return (directory or "") .. stem .. "-" .. os.date("%Y%m%d-%H%M%S") .. ".gif"
end

local function convert_to_gif(recording_path)
	if not recording_path or recording_path == "" then
		log(obs.LOG_ERROR, "OBS did not report the finished recording path.")
		return
	end
	local gif_path = make_gif_path(recording_path)
	local filter = string.format(
		"fps=%d,scale='min(%d,iw)':-1:flags=lanczos,split[a][b];[a]palettegen=stats_mode=diff[p];[b][p]paletteuse=dither=bayer",
		gif_fps, max_width)
	log(obs.LOG_INFO, "Converting " .. recording_path .. " to " .. gif_path)
	local arguments = { ffmpeg_path, "-y", "-i", recording_path, "-filter_complex", filter }
	if delete_recording then
		-- Fail on decoding errors or zero frames before discarding the source.
		table.insert(arguments, "-xerror")
		table.insert(arguments, "-abort_on")
		table.insert(arguments, "empty_output")
	end
	table.insert(arguments, gif_path)
	local success, result = run_ffmpeg(arguments)
	if not success then
		local hint = " Check the FFmpeg path, input file and output folder."
		if result == "Windows error 2" then
			hint = " OBS could not find FFmpeg. Set its full ffmpeg.exe path in this script's properties."
		end
		log(obs.LOG_ERROR, "FFmpeg conversion failed (" .. result .. ")." .. hint)
		return
	end
	if obs.os_get_file_size(gif_path) <= 0 then
		log(obs.LOG_ERROR, "GIF is missing, unreadable or empty. Kept the recording at " .. recording_path)
		return
	end
	log(obs.LOG_INFO, "GIF created at " .. gif_path)
	if delete_recording then
		if obs.os_unlink(recording_path) == 0 then
			log(obs.LOG_INFO, "Deleted original recording at " .. recording_path)
		else
			log(obs.LOG_WARNING, "Could not delete the original recording at " .. recording_path)
		end
	end
end

local function start_gif_recording()
	if capture_state == "stopping" then
		return false
	end
	if obs.obs_frontend_recording_active() then
		log(obs.LOG_WARNING, "A recording is already active. Stop it before starting a GIF capture.")
		return false
	end
	capture_state = "recording"
	obs.obs_frontend_recording_start()
	log(obs.LOG_INFO, "Recording started. Press Stop and create GIF when finished.")
	return true
end

local function stop_gif_recording()
	if capture_state == "stopping" then
		return false
	end
	if capture_state ~= "recording" or not obs.obs_frontend_recording_active() then
		log(obs.LOG_WARNING, "There is no GIF capture started by this script.")
		return false
	end
	capture_state = "stopping"
	obs.obs_frontend_recording_stop()
	return true
end

local function toggle_gif_recording()
	if capture_state == "idle" then
		start_gif_recording()
	else
		stop_gif_recording()
	end
end

local hotkeys = {
	{ name = "gif_recorder.start", label = "GIF Recorder - Start recording", action = start_gif_recording },
	{ name = "gif_recorder.stop", label = "GIF Recorder - Stop and create GIF", action = stop_gif_recording },
	{ name = "gif_recorder.toggle", label = "GIF Recorder - Toggle recording", action = toggle_gif_recording },
}

local function frontend_event(event)
	if event == obs.OBS_FRONTEND_EVENT_RECORDING_STOPPED then
		local create_gif = capture_state == "stopping"
		capture_state = "idle"
		if create_gif then
			convert_to_gif(obs.obs_frontend_get_last_recording())
		end
	end
end

function script_description()
	return "Record with OBS, then convert the finished recording to an optimized GIF with FFmpeg. Use the buttons below or search for GIF Recorder in Settings > Hotkeys."
end

function script_defaults(settings)
	obs.obs_data_set_default_string(settings, "ffmpeg_path", "ffmpeg")
	obs.obs_data_set_default_string(settings, "output_directory", "")
	obs.obs_data_set_default_int(settings, "gif_fps", 15)
	obs.obs_data_set_default_int(settings, "max_width", 640)
	obs.obs_data_set_default_bool(settings, "delete_recording", false)
end

function script_update(settings)
	ffmpeg_path = obs.obs_data_get_string(settings, "ffmpeg_path")
	output_directory = obs.obs_data_get_string(settings, "output_directory")
	gif_fps = math.max(1, math.min(50, obs.obs_data_get_int(settings, "gif_fps")))
	max_width = math.max(160, math.min(1920, obs.obs_data_get_int(settings, "max_width")))
	delete_recording = obs.obs_data_get_bool(settings, "delete_recording")
end

function script_properties()
	local props = obs.obs_properties_create()
	obs.obs_properties_add_button(props, "start_gif", "Start GIF recording", start_gif_recording)
	obs.obs_properties_add_button(props, "stop_gif", "Stop and create GIF", stop_gif_recording)
	obs.obs_properties_add_path(props, "ffmpeg_path", "FFmpeg executable", obs.OBS_PATH_FILE, "Executable (ffmpeg or ffmpeg.exe)", nil)
	obs.obs_properties_add_path(props, "output_directory", "GIF output folder (empty uses recording folder)", obs.OBS_PATH_DIRECTORY, nil, nil)
	obs.obs_properties_add_int(props, "gif_fps", "GIF frame rate", 1, 50, 1)
	obs.obs_properties_add_int(props, "max_width", "Maximum GIF width in pixels", 160, 1920, 16)
	obs.obs_properties_add_bool(props, "delete_recording", "Permanently delete original video after GIF creation")
	return props
end

function script_load(settings)
	if is_windows then
		local ok, ffi = pcall(require, "ffi")
		if not ok then
			log(obs.LOG_ERROR, "Windows process support could not load LuaJIT FFI.")
			return
		end
		windows_ffi = ffi
		ffi.cdef[[
			typedef unsigned short uint16_t;
			typedef unsigned int uint32_t;
			typedef int BOOL;
			typedef unsigned long DWORD;
			typedef void *HANDLE;
			typedef struct {
				DWORD cb;
				uint16_t *lpReserved;
				uint16_t *lpDesktop;
				uint16_t *lpTitle;
				DWORD dwX, dwY, dwXSize, dwYSize, dwXCountChars, dwYCountChars;
				DWORD dwFillAttribute, dwFlags;
				unsigned short wShowWindow, cbReserved2;
				unsigned char *lpReserved2;
				HANDLE hStdInput, hStdOutput, hStdError;
			} STARTUPINFOW;
			typedef struct {
				HANDLE hProcess;
				HANDLE hThread;
				DWORD dwProcessId;
				DWORD dwThreadId;
			} PROCESS_INFORMATION;
			int __stdcall MultiByteToWideChar(unsigned int, DWORD, const char *, int, uint16_t *, int);
			BOOL __stdcall CreateProcessW(const uint16_t *, uint16_t *, void *, void *, BOOL, DWORD, void *, const uint16_t *, STARTUPINFOW *, PROCESS_INFORMATION *);
			DWORD __stdcall WaitForSingleObject(HANDLE, DWORD);
			BOOL __stdcall GetExitCodeProcess(HANDLE, DWORD *);
			BOOL __stdcall CloseHandle(HANDLE);
			DWORD __stdcall GetLastError(void);
		]]
	end
	obs.obs_frontend_add_event_callback(frontend_event)
	for _, hotkey in ipairs(hotkeys) do
		hotkey.id = obs.obs_hotkey_register_frontend(hotkey.name, hotkey.label, function(pressed)
			if pressed then
				hotkey.action()
			end
		end)
		if hotkey.id ~= obs.OBS_INVALID_HOTKEY_ID then
			local bindings = obs.obs_data_get_array(settings, hotkey.name)
			obs.obs_hotkey_load(hotkey.id, bindings)
			obs.obs_data_array_release(bindings)
		end
	end
end

function script_save(settings)
	for _, hotkey in ipairs(hotkeys) do
		if hotkey.id and hotkey.id ~= obs.OBS_INVALID_HOTKEY_ID then
			local bindings = obs.obs_hotkey_save(hotkey.id)
			obs.obs_data_set_array(settings, hotkey.name, bindings)
			obs.obs_data_array_release(bindings)
		end
	end
end

function script_unload()
	obs.obs_frontend_remove_event_callback(frontend_event)
end
