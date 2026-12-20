package platform_tests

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
