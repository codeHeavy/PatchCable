package win32_tests

import "core:strings"
import "core:testing"
import win32_plat "../../src/platform/win32"

@(test)
test_crash_report_formatting :: proc(t: ^testing.T) {
	testing.expect_value(t, win32_plat.exception_code_name(0xC0000005), "EXCEPTION_ACCESS_VIOLATION")
	testing.expect_value(t, win32_plat.exception_code_name(0xC00000FD), "EXCEPTION_STACK_OVERFLOW")

	report := win32_plat.format_crash_report(
		0xC0000005,
		0x00007FF612345678,
		0x00007FF612345678,
		0x000000A00010FF00,
		0x000000A00010FF80,
		"[INFO ] Patched Chrome -> VB-Cable\n",
		context.temp_allocator,
	)

	testing.expect(t, strings.contains(report, "EXCEPTION_ACCESS_VIOLATION"), "Report should name exception")
	testing.expect(t, strings.contains(report, "0x00007FF612345678"), "Report should include faulting address/RIP")
	testing.expect(t, strings.contains(report, "Patched Chrome -> VB-Cable"), "Report should include recent log tail")
}
