package win32_platform

import "base:runtime"
import "core:fmt"
import "core:os"
import "core:time"
import win32 "core:sys/windows"
import plat "../"

foreign import kernel32_crash "system:kernel32.lib"

EXCEPTION_RECORD :: struct {
	ExceptionCode:    win32.DWORD,
	ExceptionFlags:   win32.DWORD,
	ExceptionRecord:  ^EXCEPTION_RECORD,
	ExceptionAddress: rawptr,
	NumberParameters: win32.DWORD,
	ExceptionInformation: [15]uintptr,
}

CONTEXT_X64 :: struct #align(16) {
	_pad0:  [0x78]u8,
	Rax:    u64,
	Rcx:    u64,
	Rdx:    u64,
	Rbx:    u64,
	Rsp:    u64,
	Rbp:    u64,
	Rsi:    u64,
	Rdi:    u64,
	R8:     u64,
	R9:     u64,
	R10:    u64,
	R11:    u64,
	R12:    u64,
	R13:    u64,
	R14:    u64,
	R15:    u64,
	Rip:    u64,
}

EXCEPTION_POINTERS :: struct {
	ExceptionRecord: ^EXCEPTION_RECORD,
	ContextRecord:   ^CONTEXT_X64,
}

LPTOP_LEVEL_EXCEPTION_FILTER :: #type proc "system" (ExceptionInfo: ^EXCEPTION_POINTERS) -> win32.LONG

@(default_calling_convention="system")
foreign kernel32_crash {
	SetUnhandledExceptionFilter :: proc(lpTopLevelExceptionFilter: LPTOP_LEVEL_EXCEPTION_FILTER) -> LPTOP_LEVEL_EXCEPTION_FILTER ---
}

MINIDUMP_EXCEPTION_INFORMATION :: struct #packed {
	ThreadId:          win32.DWORD,
	ExceptionPointers: ^EXCEPTION_POINTERS,
	ClientPointers:    win32.BOOL,
}

MiniDumpWriteDump_Proc :: #type proc "system" (
	hProcess:       win32.HANDLE,
	ProcessId:      win32.DWORD,
	hFile:          win32.HANDLE,
	DumpType:       win32.DWORD,
	ExceptionParam: ^MINIDUMP_EXCEPTION_INFORMATION,
	UserStreamParam: rawptr,
	CallbackParam:  rawptr,
) -> win32.BOOL

exception_code_name :: proc(code: u32) -> string {
	switch code {
	case 0xC0000005: return "EXCEPTION_ACCESS_VIOLATION"
	case 0xC00000FD: return "EXCEPTION_STACK_OVERFLOW"
	case 0xC0000094: return "EXCEPTION_INT_DIVIDE_BY_ZERO"
	case 0xC000001D: return "EXCEPTION_ILLEGAL_INSTRUCTION"
	case 0x80000003: return "EXCEPTION_BREAKPOINT"
	case 0xC000008C: return "EXCEPTION_ARRAY_BOUNDS_EXCEEDED"
	case 0xC0000096: return "EXCEPTION_PRIV_INSTRUCTION"
	}
	return "UNKNOWN_EXCEPTION"
}

format_crash_report :: proc(
	code: u32,
	addr: uintptr,
	rip, rsp, rbp: u64,
	recent_log: string,
	allocator := context.allocator,
) -> string {
	now := time.now()
	y, mon, d := time.date(now)
	h, m, s := time.clock_from_time(now)

	return fmt.aprintf(
		"=== PatchCable Crash Report ===\n" +
		"Timestamp:  %04d-%02d-%02d %02d:%02d:%02d\n" +
		"Exception:  0x%08X (%s)\n" +
		"Address:    0x%016X\n" +
		"Registers:  RIP=0x%016X  RSP=0x%016X  RBP=0x%016X\n" +
		"\n--- Recent Log Tail ---\n%s\n",
		y, int(mon), d, h, m, s,
		code, exception_code_name(code),
		addr,
		rip, rsp, rbp,
		len(recent_log) > 0 ? recent_log : "(no log entries)",
		allocator = allocator,
	)
}

@(private="file")
write_minidump :: proc(path: string, info: ^EXCEPTION_POINTERS) {
	dbghelp := win32.LoadLibraryW(win32.L("dbghelp.dll"))
	if dbghelp == nil {
		return
	}
	defer win32.FreeLibrary(dbghelp)

	fn_ptr := win32.GetProcAddress(dbghelp, "MiniDumpWriteDump")
	if fn_ptr == nil {
		return
	}
	write_dump := cast(MiniDumpWriteDump_Proc)fn_ptr

	wpath := win32.utf8_to_wstring(path, context.temp_allocator)
	hfile := win32.CreateFileW(
		wpath,
		win32.GENERIC_WRITE,
		0,
		nil,
		win32.CREATE_ALWAYS,
		win32.FILE_ATTRIBUTE_NORMAL,
		nil,
	)
	if hfile == win32.INVALID_HANDLE_VALUE {
		return
	}
	defer win32.CloseHandle(hfile)

	mei := MINIDUMP_EXCEPTION_INFORMATION{
		ThreadId          = win32.GetCurrentThreadId(),
		ExceptionPointers = info,
		ClientPointers    = false,
	}
	MiniDumpWithDataSegs :: win32.DWORD(0x00000001)
	write_dump(win32.GetCurrentProcess(), win32.GetCurrentProcessId(), hfile, MiniDumpWithDataSegs, &mei, nil, nil)
}

@(private="file")
g_crash_logs_dir:     [256]u8
@(private="file")
g_crash_logs_dir_len: int

@(private="file")
unhandled_exception_filter :: proc "system" (info: ^EXCEPTION_POINTERS) -> win32.LONG {
	context = runtime.default_context()
	logs_dir := g_crash_logs_dir_len > 0 ? plat.buf_to_str(g_crash_logs_dir[:], g_crash_logs_dir_len) : "logs"
	_ = os.make_directory(logs_dir)

	now := time.now()
	y, mon, d := time.date(now)
	h, m, s := time.clock_from_time(now)

	code: u32 = 0
	addr: uintptr = 0
	rip, rsp, rbp: u64 = 0, 0, 0
	if info != nil && info.ExceptionRecord != nil {
		code = info.ExceptionRecord.ExceptionCode
		addr = uintptr(info.ExceptionRecord.ExceptionAddress)
	}
	if info != nil && info.ContextRecord != nil {
		rip = info.ContextRecord.Rip
		rsp = info.ContextRecord.Rsp
		rbp = info.ContextRecord.Rbp
	}

	tail_buf: [8192]u8
	tail_len := plat.log_copy_recent_tail(tail_buf[:])
	tail_str := string(tail_buf[:tail_len])

	txt_path := fmt.tprintf("%s\\crash_%04d%02d%02d_%02d%02d%02d.txt", logs_dir, y, int(mon), d, h, m, s)
	dmp_path := fmt.tprintf("%s\\crash_%04d%02d%02d_%02d%02d%02d.dmp", logs_dir, y, int(mon), d, h, m, s)

	report := format_crash_report(code, addr, rip, rsp, rbp, tail_str, context.temp_allocator)
	_ = os.write_entire_file(txt_path, transmute([]u8)report)
	write_minidump(dmp_path, info)

	EXCEPTION_EXECUTE_HANDLER :: win32.LONG(1)
	return EXCEPTION_EXECUTE_HANDLER
}

win32_install_crash_handler :: proc(logs_dir: string = "logs") {
	g_crash_logs_dir_len = plat.copy_str_to_buf(g_crash_logs_dir[:], logs_dir)
	SetUnhandledExceptionFilter(unhandled_exception_filter)
	plat.log_info("Win32 unhandled exception & minidump crash handler installed")
}
