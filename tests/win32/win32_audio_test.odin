package win32_tests

import "core:log"
import "core:testing"
import "core:time"
import win32 "core:sys/windows"
import plat "../../src/platform"
import win32_plat "../../src/platform/win32"

@(test)
test_win32_wasapi_init_and_enumerate :: proc(t: ^testing.T) {
	state := new(win32_plat.Win32_Audio_State)
	defer free(state)

	backend := win32_plat.make_win32_audio_backend(state)
	ok := backend.init(backend.ctx)
	testing.expect(t, ok, "Win32 WASAPI audio backend should initialize")
	defer backend.shutdown(backend.ctx)

	endpoints: [plat.MAX_ENDPOINTS]plat.Audio_Endpoint_Info
	ep_count := backend.enumerate_endpoints(backend.ctx, endpoints[:])
	log.infof("Discovered %d Windows audio endpoints", ep_count)
	for i in 0 ..< ep_count {
		ep := &endpoints[i]
		log.infof("  [%v] %s (%d Hz, %d ch, default=%v)",
			ep.kind,
			plat.buf_to_str(ep.name[:], ep.name_len),
			ep.format.sample_rate,
			ep.format.channels,
			ep.is_default,
		)
		testing.expect(t, ep.id_len > 0, "Endpoint ID should be non-empty")
		testing.expect(t, ep.name_len > 0, "Endpoint name should be non-empty")
		testing.expect(t, ep.format.sample_rate > 0, "Endpoint sample rate should be > 0")
	}

	sessions: [plat.MAX_APP_SESSIONS]plat.App_Session_Info
	sess_count := backend.enumerate_app_sessions(backend.ctx, sessions[:])
	log.infof("Discovered %d active Windows app audio sessions", sess_count)
	for i in 0 ..< sess_count {
		s := &sessions[i]
		log.infof("  [PID %d] %s (peak=%.3f)", s.pid, plat.buf_to_str(s.name[:], s.name_len), s.peak_level)
	}
}

@(test)
test_win32_process_loopback_activation :: proc(t: ^testing.T) {
	state := new(win32_plat.Win32_Audio_State)
	defer free(state)

	backend := win32_plat.make_win32_audio_backend(state)
	testing.expect(t, backend.init(backend.ctx), "Backend init failed")
	defer backend.shutdown(backend.ctx)

	my_pid := win32.GetCurrentProcessId()
	cb :: proc "c" (user_data: rawptr, samples: [^]f32, frame_count: u32, format: plat.Audio_Format) {}

	h := backend.open_process_loopback(backend.ctx, my_pid, cb, nil)
	testing.expect(t, h != plat.INVALID_STREAM, "Process Loopback activation should succeed on Windows 11")
	if h != plat.INVALID_STREAM {
		fmt := backend.get_stream_format(backend.ctx, h)
		testing.expect_value(t, fmt.sample_rate, u32(48000))
		testing.expect_value(t, fmt.channels, u32(2))
		time.sleep(30 * time.Millisecond)
		backend.close_stream(backend.ctx, h)
	}
}
