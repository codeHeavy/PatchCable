package platform_tests

import "core:os"
import "core:strings"
import "core:testing"
import "core:thread"
import plat "../../src/platform"

@(test)
test_logger_file_and_tail :: proc(t: ^testing.T) {
	test_path := "logs/test_logger.log"
	_ = os.remove(test_path)
	defer _ = os.remove(test_path)

	testing.expect(t, plat.log_init(test_path), "Logger init should succeed")
	defer plat.log_shutdown()

	plat.log_info("Booting switchboard with %d nodes", 13)
	plat.log_warn("Virtual bus missing")
	plat.log_error("WASAPI HRESULT=0x%08X", u32(0x88890004))

	tail_buf: [2048]u8
	tail_len := plat.log_copy_recent_tail(tail_buf[:])
	tail := string(tail_buf[:tail_len])
	testing.expect(t, strings.contains(tail, "Booting switchboard with 13 nodes"), "Tail should contain INFO line")
	testing.expect(t, strings.contains(tail, "[WARN ] Virtual bus missing"), "Tail should contain WARN line")
	testing.expect(t, strings.contains(tail, "[ERROR] WASAPI HRESULT=0x88890004"), "Tail should contain ERROR line")

	data, err := os.read_entire_file(test_path, context.temp_allocator)
	testing.expect(t, err == nil, "Log file should exist on disk")
	content := string(data)
	testing.expect(t, strings.contains(content, "WASAPI HRESULT=0x88890004"), "Log file should contain error entry")

	t1 := thread.create_and_start(proc() {
		for i in 0 ..< 25 {
			plat.log_info("Worker A message %d", i)
		}
	})
	t2 := thread.create_and_start(proc() {
		for i in 0 ..< 25 {
			plat.log_info("Worker B message %d", i)
		}
	})
	thread.join(t1)
	thread.join(t2)
	thread.destroy(t1)
	thread.destroy(t2)

	tail_buf2: [8192]u8
	n := plat.log_copy_recent_tail(tail_buf2[:])
	testing.expect(t, n > 0, "Concurrent log tail should be populated")
}
