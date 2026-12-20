package core_tests

import "core:testing"
import core "../../src/core"
import plat "../../src/platform"

Mock_Stream :: struct {
	active:      bool,
	handle:      plat.Stream_Handle,
	is_render:   bool,
	is_loopback: bool,
	device_id:   string,
	pid:         u32,
	format:      plat.Audio_Format,
	capture_cb:  plat.Audio_Capture_Proc,
	render_cb:   plat.Audio_Render_Proc,
	user_data:   rawptr,
}

Mock_OS_Redirect :: struct {
	pid:       u32,
	device_id: string,
}

Mock_Backend_State :: struct {
	endpoints:      [8]plat.Audio_Endpoint_Info,
	ep_count:       int,
	sessions:       [8]plat.App_Session_Info,
	sess_count:     int,

	streams:        [16]Mock_Stream,
	next_handle:    u64,

	redirects:      [8]Mock_OS_Redirect,
	redirect_count: int,
}

@(private="file")
mock_make_backend :: proc(st: ^Mock_Backend_State) -> plat.Audio_Backend {
	st.next_handle = 1
	return plat.Audio_Backend{
		ctx = st,
		enumerate_endpoints = proc(ctx: rawptr, out_buf: []plat.Audio_Endpoint_Info) -> int {
			m := cast(^Mock_Backend_State)ctx
			n := min(m.ep_count, len(out_buf))
			for i in 0 ..< n {
				out_buf[i] = m.endpoints[i]
			}
			return n
		},
		enumerate_app_sessions = proc(ctx: rawptr, out_buf: []plat.App_Session_Info) -> int {
			m := cast(^Mock_Backend_State)ctx
			n := min(m.sess_count, len(out_buf))
			for i in 0 ..< n {
				out_buf[i] = m.sessions[i]
			}
			return n
		},
		open_capture_device = proc(ctx: rawptr, device_id: string, cb: plat.Audio_Capture_Proc, user_data: rawptr) -> plat.Stream_Handle {
			m := cast(^Mock_Backend_State)ctx
			for i in 0 ..< len(m.streams) {
				if !m.streams[i].active {
					h := plat.Stream_Handle(m.next_handle)
					m.next_handle += 1
					m.streams[i] = Mock_Stream{
						active     = true,
						handle     = h,
						is_render  = false,
						device_id  = device_id,
						format     = {sample_rate = 44100, channels = 1},
						capture_cb = cb,
						user_data  = user_data,
					}
					return h
				}
			}
			return plat.INVALID_STREAM
		},
		open_process_loopback = proc(ctx: rawptr, pid: u32, cb: plat.Audio_Capture_Proc, user_data: rawptr) -> plat.Stream_Handle {
			m := cast(^Mock_Backend_State)ctx
			for i in 0 ..< len(m.streams) {
				if !m.streams[i].active {
					h := plat.Stream_Handle(m.next_handle)
					m.next_handle += 1
					m.streams[i] = Mock_Stream{
						active      = true,
						handle      = h,
						is_render   = false,
						is_loopback = true,
						pid         = pid,
						format      = {sample_rate = 48000, channels = 2},
						capture_cb  = cb,
						user_data   = user_data,
					}
					return h
				}
			}
			return plat.INVALID_STREAM
		},
		open_render_device = proc(ctx: rawptr, device_id: string, cb: plat.Audio_Render_Proc, user_data: rawptr) -> plat.Stream_Handle {
			m := cast(^Mock_Backend_State)ctx
			for i in 0 ..< len(m.streams) {
				if !m.streams[i].active {
					h := plat.Stream_Handle(m.next_handle)
					m.next_handle += 1
					m.streams[i] = Mock_Stream{
						active    = true,
						handle    = h,
						is_render = true,
						device_id = device_id,
						format    = {sample_rate = 48000, channels = 2},
						render_cb = cb,
						user_data = user_data,
					}
					return h
				}
			}
			return plat.INVALID_STREAM
		},
		close_stream = proc(ctx: rawptr, handle: plat.Stream_Handle) {
			m := cast(^Mock_Backend_State)ctx
			for i in 0 ..< len(m.streams) {
				if m.streams[i].active && m.streams[i].handle == handle {
					m.streams[i].active = false
					return
				}
			}
		},
		get_stream_format = proc(ctx: rawptr, handle: plat.Stream_Handle) -> plat.Audio_Format {
			m := cast(^Mock_Backend_State)ctx
			for i in 0 ..< len(m.streams) {
				if m.streams[i].active && m.streams[i].handle == handle {
					return m.streams[i].format
				}
			}
			return {48000, 2}
		},
		set_app_default_output = proc(ctx: rawptr, pid: u32, device_id: string) -> bool {
			m := cast(^Mock_Backend_State)ctx
			if m.redirect_count < len(m.redirects) {
				m.redirects[m.redirect_count] = {pid = pid, device_id = device_id}
				m.redirect_count += 1
			}
			return true
		},
	}
}

@(test)
test_engine_mic_to_headphones_audio_flow :: proc(t: ^testing.T) {
	mock_state: Mock_Backend_State
	mock_state.endpoints[0] = {kind = .Hardware_Input, format = {44100, 1}, is_active = true}
	mock_state.endpoints[0].id_len = plat.copy_str_to_buf(mock_state.endpoints[0].id[:], "mic-1")
	mock_state.endpoints[0].name_len = plat.copy_str_to_buf(mock_state.endpoints[0].name[:], "USB Mic")

	mock_state.endpoints[1] = {kind = .Hardware_Output, format = {48000, 2}, is_active = true}
	mock_state.endpoints[1].id_len = plat.copy_str_to_buf(mock_state.endpoints[1].id[:], "hp-1")
	mock_state.endpoints[1].name_len = plat.copy_str_to_buf(mock_state.endpoints[1].name[:], "Headphones")
	mock_state.ep_count = 2

	backend := mock_make_backend(&mock_state)

	sb := new(core.Switchboard)
	defer free(sb)
	core.switchboard_init(sb)
	core.sync_from_platform(sb, &backend)

	eng := new(core.Audio_Engine)
	defer free(eng)
	core.engine_init(eng, sb, &backend)
	defer core.engine_shutdown(eng)

	mic := core.find_node_by_name_and_side(sb, "USB Mic", .Source)
	hp  := core.find_node_by_name_and_side(sb, "Headphones", .Destination)
	testing.expect(t, mic != nil && hp != nil, "Both nodes should be discovered")

	_, ok := core.connect_cable(sb, mic.id, hp.id)
	testing.expect(t, ok, "Cable should connect")
	core.engine_sync(eng)

	cap_s, ren_s: ^Mock_Stream
	for i in 0 ..< len(mock_state.streams) {
		s := &mock_state.streams[i]
		if !s.active { continue }
		if s.is_render { ren_s = s } else { cap_s = s }
	}
	testing.expect(t, cap_s != nil && ren_s != nil, "Both capture and render streams should be open")

	in_samples: [441]f32
	for i in 0 ..< len(in_samples) {
		in_samples[i] = 0.6
	}
	cap_s.capture_cb(cap_s.user_data, raw_data(in_samples[:]), 441, cap_s.format)

	out_samples: [480 * 2]f32
	ren_s.render_cb(ren_s.user_data, raw_data(out_samples[:]), 480, ren_s.format)

	testing.expect(t, abs(out_samples[10] - 0.6) < 0.01, "Expected ~0.6 on L channel")
	testing.expect(t, abs(out_samples[11] - 0.6) < 0.01, "Expected ~0.6 on R channel")
}

@(test)
test_engine_silent_chrome_to_obs_and_vlc_to_speakers :: proc(t: ^testing.T) {
	mock_state: Mock_Backend_State
	mock_state.endpoints[0] = {kind = .Hardware_Output, format = {48000, 2}, is_active = true}
	mock_state.endpoints[0].id_len = plat.copy_str_to_buf(mock_state.endpoints[0].id[:], "spk-1")
	mock_state.endpoints[0].name_len = plat.copy_str_to_buf(mock_state.endpoints[0].name[:], "Speakers")

	mock_state.endpoints[1] = {kind = .Hardware_Output, format = {48000, 2}, is_active = true}
	mock_state.endpoints[1].id_len = plat.copy_str_to_buf(mock_state.endpoints[1].id[:], "hp-1")
	mock_state.endpoints[1].name_len = plat.copy_str_to_buf(mock_state.endpoints[1].name[:], "Headphones")

	mock_state.endpoints[2] = {kind = .Virtual_Output, format = {48000, 2}, is_active = true}
	mock_state.endpoints[2].id_len = plat.copy_str_to_buf(mock_state.endpoints[2].id[:], "vbcable-in")
	mock_state.endpoints[2].name_len = plat.copy_str_to_buf(mock_state.endpoints[2].name[:], "VB-Cable (to OBS)")
	mock_state.ep_count = 3

	mock_state.sessions[0] = {pid = 4000, is_active = true}
	mock_state.sessions[0].name_len = plat.copy_str_to_buf(mock_state.sessions[0].name[:], "chrome.exe")

	mock_state.sessions[1] = {pid = 5000, is_active = true}
	mock_state.sessions[1].name_len = plat.copy_str_to_buf(mock_state.sessions[1].name[:], "vlc.exe")
	mock_state.sess_count = 2

	backend := mock_make_backend(&mock_state)

	sb := new(core.Switchboard)
	defer free(sb)
	core.switchboard_init(sb)
	core.sync_from_platform(sb, &backend)

	eng := new(core.Audio_Engine)
	defer free(eng)
	core.engine_init(eng, sb, &backend)
	defer core.engine_shutdown(eng)

	chrome := core.find_node_by_name_and_side(sb, "chrome.exe", .Source)
	vlc    := core.find_node_by_name_and_side(sb, "vlc.exe", .Source)
	spk    := core.find_node_by_name_and_side(sb, "Speakers", .Destination)
	hp     := core.find_node_by_name_and_side(sb, "Headphones", .Destination)
	vb     := core.find_node_by_name_and_side(sb, "VB-Cable (to OBS)", .Destination)

	core.connect_cable(sb, vlc.id, spk.id)
	core.connect_cable(sb, chrome.id, vb.id)
	core.connect_cable(sb, chrome.id, hp.id)
	core.engine_sync(eng)

	vlc_redirected := false
	chrome_redirected_to_vb := false
	for i in 0 ..< mock_state.redirect_count {
		r := mock_state.redirects[i]
		if r.pid == 5000 && r.device_id == "spk-1" {
			vlc_redirected = true
		}
		if r.pid == 4000 && r.device_id == "vbcable-in" {
			chrome_redirected_to_vb = true
		}
	}
	testing.expect(t, vlc_redirected, "VLC should be OS-redirected to Speakers")
	testing.expect(t, chrome_redirected_to_vb, "Chrome should be OS-redirected to silent VB-Cable sink")

	chrome_loopback_open := false
	hp_render_open := false
	for i in 0 ..< len(mock_state.streams) {
		s := &mock_state.streams[i]
		if !s.active { continue }
		if s.is_loopback && s.pid == 4000 { chrome_loopback_open = true }
		if s.is_render && s.device_id == "hp-1" { hp_render_open = true }
	}
	testing.expect(t, chrome_loopback_open, "Process Loopback should open for Chrome fan-out")
	testing.expect(t, hp_render_open, "Render stream should open for Headphones fan-out")
}
