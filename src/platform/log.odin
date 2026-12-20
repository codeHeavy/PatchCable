package platform

import "core:fmt"
import "core:os"
import "core:sync"
import "core:time"

Log_Level :: enum u8 {
	Info,
	Warn,
	Error,
}

LOG_TAIL_LINES    :: 64
LOG_LINE_CAPACITY :: 256

Log_Ring_Line :: struct {
	buf: [LOG_LINE_CAPACITY]u8,
	len: int,
}

Logger_State :: struct {
	mu:          sync.Mutex,
	initialized: bool,
	log_path:    [256]u8,
	log_path_len: int,

	tail:        [LOG_TAIL_LINES]Log_Ring_Line,
	tail_head:   int,
	tail_count:  int,
}

@(private="file")
g_logger: Logger_State

log_init :: proc(path: string = "logs/patchcable.log") -> bool {
	sync.mutex_lock(&g_logger.mu)
	defer sync.mutex_unlock(&g_logger.mu)

	_ = os.make_directory("logs")
	g_logger.log_path_len = copy_str_to_buf(g_logger.log_path[:], path)
	g_logger.tail_head = 0
	g_logger.tail_count = 0
	g_logger.initialized = true

	banner := "\n==================== PatchCable Session Start ====================\n"
	append_line_locked(banner)
	return true
}

log_shutdown :: proc() {
	sync.mutex_lock(&g_logger.mu)
	defer sync.mutex_unlock(&g_logger.mu)
	if g_logger.initialized {
		append_line_locked("==================== PatchCable Session End ======================\n")
		g_logger.initialized = false
	}
}

@(private="file")
level_tag :: proc(lvl: Log_Level) -> string {
	switch lvl {
	case .Info:  return "INFO "
	case .Warn:  return "WARN "
	case .Error: return "ERROR"
	}
	return "INFO "
}

@(private="file")
append_line_locked :: proc(line: string) {
	slot := &g_logger.tail[g_logger.tail_head]
	slot.len = copy_str_to_buf(slot.buf[:], line)
	g_logger.tail_head = (g_logger.tail_head + 1) % LOG_TAIL_LINES
	if g_logger.tail_count < LOG_TAIL_LINES {
		g_logger.tail_count += 1
	}

	if g_logger.log_path_len == 0 {
		return
	}
	path := buf_to_str(g_logger.log_path[:], g_logger.log_path_len)
	f, err := os.open(path, {.Write, .Create, .Append})
	if err != nil {
		return
	}
	defer os.close(f)
	_, _ = os.write(f, transmute([]u8)line)
}

log_write :: proc(level: Log_Level, format_str: string, args: ..any) {
	now := time.now()
	y, mon, d := time.date(now)
	h, m, s := time.clock_from_time(now)

	msg := fmt.tprintf(format_str, ..args)
	line := fmt.tprintf("[%04d-%02d-%02d %02d:%02d:%02d] [%s] %s\n", y, int(mon), d, h, m, s, level_tag(level), msg)

	sync.mutex_lock(&g_logger.mu)
	defer sync.mutex_unlock(&g_logger.mu)
	append_line_locked(line)
}

log_info :: proc(format_str: string, args: ..any) {
	log_write(.Info, format_str, ..args)
}

log_warn :: proc(format_str: string, args: ..any) {
	log_write(.Warn, format_str, ..args)
}

log_error :: proc(format_str: string, args: ..any) {
	log_write(.Error, format_str, ..args)
}

log_copy_recent_tail :: proc(out_buf: []u8) -> int {
	written := 0
	count := g_logger.tail_count
	if count == 0 || len(out_buf) == 0 {
		return 0
	}
	start := (g_logger.tail_head - count + LOG_TAIL_LINES) % LOG_TAIL_LINES
	for i in 0 ..< count {
		slot := &g_logger.tail[(start + i) % LOG_TAIL_LINES]
		if written + slot.len > len(out_buf) {
			break
		}
		for k in 0 ..< slot.len {
			out_buf[written + k] = slot.buf[k]
		}
		written += slot.len
	}
	return written
}
