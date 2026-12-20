package main

import "core:fmt"
import "core:os"
import "core:path/filepath"
import "core:time"
import "core:mem/virtual"
import plat "platform"
import win32_plat "platform/win32"
import core "core"

main :: proc() {
	perm_arena: virtual.Arena
	if err := virtual.arena_init_growing(&perm_arena, 16 * 1024 * 1024); err != nil {
		return
	}
	defer virtual.arena_destroy(&perm_arena)
	perm_alloc := virtual.arena_allocator(&perm_arena)

	app_dir: string
	when ODIN_DEBUG {
		app_dir = filepath.dir(os.args[0])
		if len(app_dir) == 0 {
			app_dir = "."
		}
	} else {
		app_dir = plat.get_app_data_dir("PatchCable", perm_alloc)
	}
	logs_dir, _    := filepath.join({app_dir, "logs"}, perm_alloc)
	log_path, _    := filepath.join({logs_dir, "patchcable.log"}, perm_alloc)
	preset_path, _ := filepath.join({app_dir, "patchcable.preset"}, perm_alloc)
	_ = os.make_directory(app_dir)
	_ = os.make_directory(logs_dir)

	plat.log_init(log_path)
	defer plat.log_shutdown()
	win32_plat.win32_install_crash_handler(logs_dir)

	sb         := new(core.Switchboard, perm_alloc)
	engine     := new(core.Audio_Engine, perm_alloc)
	ui         := new(core.UI_State, perm_alloc)
	win_audio  := new(win32_plat.Win32_Audio_State, perm_alloc)
	win_window := new(win32_plat.Win32_Window, perm_alloc)

	backend := win32_plat.make_win32_audio_backend(win_audio)
	if !backend.init(backend.ctx) {
		plat.log_error("Failed to initialize Win32 WASAPI audio backend")
		return
	}
	defer backend.shutdown(backend.ctx)

	if !win32_plat.win32_window_create(win_window, "PatchCable", 1180, 720) {
		plat.log_error("Failed to create Win32 window")
		return
	}
	defer win32_plat.win32_window_destroy(win_window)

	core.switchboard_init(sb)
	core.sync_from_platform(sb, &backend)
	core.engine_init(engine, sb, &backend)
	defer core.engine_shutdown(engine)

	plat.log_info("PatchCable ready (%d audio nodes discovered)", sb.node_count)

	if data, err := os.read_entire_file(preset_path, context.temp_allocator); err == nil {
		restored := core.deserialize_preset(sb, string(data))
		if restored > 0 {
			core.ui_set_status(ui, fmt.tprintf("Loaded %d cable(s) from patchcable.preset", restored))
			plat.log_info("Auto-loaded %d cable(s) from %s", restored, preset_path)
		}
	}

	last_refresh := time.now()

	for win_window.running {
		free_all(context.temp_allocator)
		frame_start := time.now()

		input := win32_plat.win32_window_poll_input(win_window)
		if !win_window.running {
			break
		}

		if time.since(last_refresh) >= 1500 * time.Millisecond {
			core.sync_from_platform(sb, &backend)
			last_refresh = time.now()
		}

		if !win_window.in_tray {
			fb := win32_plat.win32_window_framebuffer(win_window)
			action := core.ui_update_and_render(ui, sb, &fb, &input)

			#partial switch action {
			case .Refresh_Devices:
				core.sync_from_platform(sb, &backend)
				last_refresh = time.now()
				core.ui_set_status(ui, fmt.tprintf("Refreshed: %d audio nodes active", sb.node_count))
				plat.log_info("Manual refresh: %d audio nodes", sb.node_count)

			case .Save_Preset:
				text := core.serialize_preset(sb, context.temp_allocator)
				if err := os.write_entire_file(preset_path, transmute([]u8)text); err == nil {
					core.ui_set_status(ui, fmt.tprintf("Saved %d cable(s) to patchcable.preset", sb.cable_count))
					plat.log_info("Saved %d cable(s) to %s", sb.cable_count, preset_path)
				} else {
					core.ui_set_status(ui, "Failed to save preset")
					plat.log_error("Failed to save preset to %s: %v", preset_path, err)
				}

			case .Load_Preset:
				if data, err := os.read_entire_file(preset_path, context.temp_allocator); err == nil {
					restored := core.deserialize_preset(sb, string(data))
					core.ui_set_status(ui, fmt.tprintf("Loaded %d cable(s) from patchcable.preset", restored))
					plat.log_info("Loaded %d cable(s) from %s", restored, preset_path)
				} else {
					core.ui_set_status(ui, "No saved preset found")
				}

			case .Clear_Cables:
				for i in 0 ..< core.MAX_CABLES {
					sb.cables[i].active = false
				}
				sb.cable_count = 0
				sb.graph_version += 1
				core.ui_set_status(ui, "Cleared all cables")
				plat.log_info("Cleared all cables")

			case .Minimize_To_Tray:
				win32_plat.win32_window_minimize_to_tray(win_window)
			}

			win32_plat.win32_window_present(win_window)
		}

		core.engine_sync(engine)

		elapsed := time.since(frame_start)
		target := win_window.in_tray ? (50 * time.Millisecond) : (16 * time.Millisecond)
		if elapsed < target {
			time.sleep(target - elapsed)
		}
	}
}
