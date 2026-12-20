package platform_tests

import "core:strings"
import "core:testing"
import plat "../../src/platform"

@(test)
test_fixed_string_helpers :: proc(t: ^testing.T) {
	buf: [16]u8

	n := plat.copy_str_to_buf(buf[:], "Headphones")
	testing.expect_value(t, n, 10)
	testing.expect_value(t, plat.buf_to_str(buf[:], n), "Headphones")

	n2 := plat.copy_str_to_buf(buf[:], "A very long audio device name that overflows")
	testing.expect_value(t, n2, 16)
	testing.expect_value(t, plat.buf_to_str(buf[:], n2), "A very long audi")

	testing.expect_value(t, plat.buf_to_str(buf[:], 999), "A very long audi")
	testing.expect_value(t, plat.buf_to_str(buf[:], -5), "")
}

@(test)
test_app_data_dir :: proc(t: ^testing.T) {
	dir := plat.get_app_data_dir("PatchCable", context.temp_allocator)
	testing.expect(t, len(dir) > 0, "App data dir should not be empty")
	testing.expect(t, strings.has_suffix(dir, "PatchCable"), "App data dir should end with PatchCable")
}
