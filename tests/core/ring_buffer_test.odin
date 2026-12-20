package core_tests

import "core:testing"
import "core:thread"
import core "../../src/core"

@(test)
test_ring_buffer_basic_and_wraparound :: proc(t: ^testing.T) {
	rb: core.Ring_Buffer
	core.ring_init(&rb)

	testing.expect_value(t, core.ring_available_read(&rb), u32(0))
	testing.expect_value(t, core.ring_available_write(&rb), u32(core.RING_BUFFER_CAPACITY))

	write_buf: [512]f32
	read_buf:  [512]f32

	seq_w: u32 = 0
	seq_r: u32 = 0
	for _ in 0 ..< 100 {
		for i in 0 ..< 512 {
			write_buf[i] = f32(seq_w)
			seq_w += 1
		}
		w := core.ring_write(&rb, raw_data(write_buf[:]), 512)
		testing.expect_value(t, w, u32(512))

		r := core.ring_read(&rb, raw_data(read_buf[:]), 512)
		testing.expect_value(t, r, u32(512))

		for i in 0 ..< 512 {
			testing.expect_value(t, read_buf[i], f32(seq_r))
			seq_r += 1
		}
	}
	testing.expect_value(t, core.ring_available_read(&rb), u32(0))
}

@(test)
test_ring_buffer_full_and_trim :: proc(t: ^testing.T) {
	rb: core.Ring_Buffer
	core.ring_init(&rb)

	chunk: [4096]f32
	for i in 0 ..< len(chunk) {
		chunk[i] = f32(i)
	}

	for _ in 0 ..< 4 {
		w := core.ring_write(&rb, raw_data(chunk[:]), 4096)
		testing.expect_value(t, w, u32(4096))
	}
	overflow := core.ring_write(&rb, raw_data(chunk[:]), 128)
	testing.expect_value(t, overflow, u32(0))

	dropped := core.ring_trim_backlog(&rb, 1024)
	testing.expect_value(t, dropped, u32(core.RING_BUFFER_CAPACITY - 1024))
	testing.expect_value(t, core.ring_available_read(&rb), u32(1024))
}

@(test)
test_ring_buffer_spsc_concurrent_stress :: proc(t: ^testing.T) {
	Stress_Ctx :: struct {
		rb:    ^core.Ring_Buffer,
		total: u32,
	}

	rb: core.Ring_Buffer
	core.ring_init(&rb)

	TOTAL :: u32(100_000)
	ctx := Stress_Ctx{rb = &rb, total = TOTAL}

	producer := thread.create_and_start_with_poly_data(&ctx, proc(c: ^Stress_Ctx) {
		buf: [128]f32
		sent: u32 = 0
		for sent < c.total {
			n := min(u32(128), c.total - sent)
			for i in 0 ..< n {
				buf[i] = f32(sent + i)
			}
			for {
				w := core.ring_write(c.rb, raw_data(buf[:]), n)
				if w > 0 {
					sent += w
					break
				}
				thread.yield()
			}
		}
	})
	defer thread.destroy(producer)

	out: [128]f32
	received: u32 = 0
	mismatches := 0
	for received < TOTAL {
		r := core.ring_read(&rb, raw_data(out[:]), 128)
		if r == 0 {
			thread.yield()
			continue
		}
		for i in 0 ..< r {
			if out[i] != f32(received + i) {
				mismatches += 1
			}
		}
		received += r
	}

	thread.join(producer)
	testing.expect_value(t, mismatches, 0)
	testing.expect_value(t, received, TOTAL)
}
