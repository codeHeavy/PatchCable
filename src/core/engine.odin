package core

import "core:sync"
import plat "../platform"

MAX_ACTIVE_SOURCES :: 32
MAX_ACTIVE_DESTS   :: 32
MAX_ACTIVE_LINKS   :: 64
MIX_TEMP_SAMPLES   :: 4096

Route_Link :: struct {
	active:       bool,
	cable_id:     Cable_ID,
	source_idx:   int,
	dest_idx:     int,
	ring:         Ring_Buffer,
	resampler:    Resampler,
	gain:         f32,
	muted:        bool,
	peak_level:   f32,
}

Source_Stream :: struct {
	active:      bool,
	node_id:     Node_ID,
	kind:        Node_Kind,
	pid:         u32,
	handle:      plat.Stream_Handle,
	format:      plat.Audio_Format,
	peak_level:  f32,
	engine:      ^Audio_Engine,
	self_idx:    int,
}

Dest_Stream :: struct {
	active:      bool,
	node_id:     Node_ID,
	handle:      plat.Stream_Handle,
	format:      plat.Audio_Format,
	peak_level:  f32,
	engine:      ^Audio_Engine,
	self_idx:    int,
}

Audio_Engine :: struct {
	backend:       ^plat.Audio_Backend,
	sb:            ^Switchboard,
	last_version:  u64,

	sources:       [MAX_ACTIVE_SOURCES]Source_Stream,
	dests:         [MAX_ACTIVE_DESTS]Dest_Stream,
	links:         [MAX_ACTIVE_LINKS]Route_Link,

	os_direct_count: int,

	reconciling:   u32,
}

engine_init :: proc(eng: ^Audio_Engine, sb: ^Switchboard, backend: ^plat.Audio_Backend) {
	eng^ = {}
	eng.sb = sb
	eng.backend = backend
	eng.last_version = max(u64)
}

engine_shutdown :: proc(eng: ^Audio_Engine) {
	engine_close_all_streams(eng)
}

@(private="file")
engine_close_all_streams :: proc(eng: ^Audio_Engine) {
	sync.atomic_store_explicit(&eng.reconciling, 1, .Release)
	if eng.backend != nil && eng.backend.close_stream != nil {
		for i in 0 ..< MAX_ACTIVE_SOURCES {
			if eng.sources[i].active && eng.sources[i].handle != plat.INVALID_STREAM {
				eng.backend.close_stream(eng.backend.ctx, eng.sources[i].handle)
			}
			eng.sources[i].active = false
			eng.sources[i].handle = plat.INVALID_STREAM
		}
		for i in 0 ..< MAX_ACTIVE_DESTS {
			if eng.dests[i].active && eng.dests[i].handle != plat.INVALID_STREAM {
				eng.backend.close_stream(eng.backend.ctx, eng.dests[i].handle)
			}
			eng.dests[i].active = false
			eng.dests[i].handle = plat.INVALID_STREAM
		}
	}
	for i in 0 ..< MAX_ACTIVE_LINKS {
		eng.links[i].active = false
	}
	eng.os_direct_count = 0
	sync.atomic_store_explicit(&eng.reconciling, 0, .Release)
}

@(private="file")
on_source_capture :: proc "c" (user_data: rawptr, samples: [^]f32, frame_count: u32, format: plat.Audio_Format) {
	src := cast(^Source_Stream)user_data
	if src == nil || src.engine == nil || frame_count == 0 || format.channels == 0 {
		return
	}
	eng := src.engine
	if sync.atomic_load_explicit(&eng.reconciling, .Acquire) != 0 {
		return
	}

	src.format = format
	sample_count := frame_count * format.channels
	peak := compute_peak(samples[:sample_count])
	src.peak_level = peak

	for i in 0 ..< MAX_ACTIVE_LINKS {
		link := &eng.links[i]
		if link.active && link.source_idx == src.self_idx {
			max_buf := (format.sample_rate / 16) * format.channels
			if max_buf < 1024 {
				max_buf = 1024
			}
			if ring_available_read(&link.ring) > max_buf {
				if ring_available_write(&link.ring) < sample_count {
					continue
				}
			}
			ring_write(&link.ring, samples, sample_count)
		}
	}
}

@(private="file")
on_dest_render :: proc "c" (user_data: rawptr, samples: [^]f32, frame_count: u32, format: plat.Audio_Format) {
	dst := cast(^Dest_Stream)user_data
	if dst == nil || dst.engine == nil || frame_count == 0 || format.channels == 0 {
		return
	}
	sample_count := frame_count * format.channels
	for i in 0 ..< sample_count {
		samples[i] = 0
	}

	eng := dst.engine
	if sync.atomic_load_explicit(&eng.reconciling, .Acquire) != 0 {
		return
	}

	dst.format = format
	temp_buf: [MIX_TEMP_SAMPLES]f32

	for i in 0 ..< MAX_ACTIVE_LINKS {
		link := &eng.links[i]
		if !link.active || link.dest_idx != dst.self_idx {
			continue
		}
		src := &eng.sources[link.source_idx]
		if !src.active {
			continue
		}
		src_fmt := src.format
		if src_fmt.sample_rate == 0 || src_fmt.channels == 0 {
			src_fmt = format
		}

		max_buf := (src_fmt.sample_rate / 12) * src_fmt.channels
		if max_buf < 1024 {
			max_buf = 1024
		}
		ring_trim_backlog(&link.ring, max_buf)

		needed_src_frames: u32
		if src_fmt.sample_rate == format.sample_rate {
			needed_src_frames = frame_count
		} else {
			ratio := f64(src_fmt.sample_rate) / f64(format.sample_rate)
			needed_src_frames = u32(f64(frame_count) * ratio) + 2
		}

		max_temp_frames := u32(MIX_TEMP_SAMPLES) / src_fmt.channels
		if needed_src_frames > max_temp_frames {
			needed_src_frames = max_temp_frames
		}

		avail_samples := ring_available_read(&link.ring)
		avail_frames := avail_samples / src_fmt.channels
		to_read_frames := min(needed_src_frames, avail_frames)
		if to_read_frames == 0 {
			link.peak_level *= 0.85
			continue
		}

		read_samples := ring_read(&link.ring, raw_data(temp_buf[:]), to_read_frames * src_fmt.channels)
		read_frames := read_samples / src_fmt.channels

		_, _, link_peak := mix_add_resampled(
			&link.resampler,
			raw_data(temp_buf[:]),
			read_frames,
			src_fmt,
			samples,
			frame_count,
			format,
			link.gain,
			link.muted,
		)
		link.peak_level = link_peak
	}

	clamp_audio_buffer(samples[:sample_count])
	dst.peak_level = compute_peak(samples[:sample_count])
}

@(private="file")
ensure_source_slot :: proc(eng: ^Audio_Engine, node: ^Node) -> int {
	for i in 0 ..< MAX_ACTIVE_SOURCES {
		if eng.sources[i].active && eng.sources[i].node_id == node.id {
			return i
		}
	}
	for i in 0 ..< MAX_ACTIVE_SOURCES {
		if !eng.sources[i].active {
			s := &eng.sources[i]
			s^ = {}
			s.active = true
			s.node_id = node.id
			s.kind = node.kind
			s.pid = node.pid
			s.format = node.format
			s.engine = eng
			s.self_idx = i
			return i
		}
	}
	return -1
}

@(private="file")
ensure_dest_slot :: proc(eng: ^Audio_Engine, node: ^Node) -> int {
	for i in 0 ..< MAX_ACTIVE_DESTS {
		if eng.dests[i].active && eng.dests[i].node_id == node.id {
			return i
		}
	}
	for i in 0 ..< MAX_ACTIVE_DESTS {
		if !eng.dests[i].active {
			d := &eng.dests[i]
			d^ = {}
			d.active = true
			d.node_id = node.id
			d.format = node.format
			d.engine = eng
			d.self_idx = i
			return i
		}
	}
	return -1
}

engine_sync :: proc(eng: ^Audio_Engine) {
	if eng.sb == nil || eng.backend == nil {
		return
	}

	for i in 0 ..< MAX_ACTIVE_SOURCES {
		if eng.sources[i].active {
			if n := find_node(eng.sb, eng.sources[i].node_id); n != nil {
				n.peak_level = max(n.peak_level * 0.80, eng.sources[i].peak_level)
			}
		}
	}
	for i in 0 ..< MAX_ACTIVE_DESTS {
		if eng.dests[i].active {
			if n := find_node(eng.sb, eng.dests[i].node_id); n != nil {
				n.peak_level = max(n.peak_level * 0.80, eng.dests[i].peak_level)
			}
		}
	}

	if eng.sb.graph_version == eng.last_version {
		return
	}
	eng.last_version = eng.sb.graph_version

	engine_rebuild_routes(eng)
}

engine_rebuild_routes :: proc(eng: ^Audio_Engine) {
	engine_close_all_streams(eng)

	sb := eng.sb
	backend := eng.backend

	app_os_dest_pid:    [MAX_ACTIVE_SOURCES]u32
	app_os_dest_node:   [MAX_ACTIVE_SOURCES]Node_ID
	app_os_count := 0

	sync.atomic_store_explicit(&eng.reconciling, 1, .Release)

	if backend.set_app_default_output != nil {
		for i in 0 ..< MAX_CABLES {
			c := &sb.cables[i]
			if !c.active {
				continue
			}
			src := find_node(sb, c.source_id)
			dst := find_node(sb, c.dest_id)
			if src == nil || dst == nil || src.kind != .App_Output {
				continue
			}

			already := false
			for j in 0 ..< app_os_count {
				if app_os_dest_pid[j] == src.pid {
					already = true
					break
				}
			}
			if !already && app_os_count < MAX_ACTIVE_SOURCES {
				chosen_dst := dst
				for k in 0 ..< MAX_CABLES {
					c2 := &sb.cables[k]
					if c2.active && c2.source_id == src.id {
						d2 := find_node(sb, c2.dest_id)
						if d2 != nil && d2.kind == .Virtual_Output {
							chosen_dst = d2
							break
						}
					}
				}
				if backend.set_app_default_output(backend.ctx, src.pid, node_device_id(chosen_dst)) {
					app_os_dest_pid[app_os_count] = src.pid
					app_os_dest_node[app_os_count] = chosen_dst.id
					app_os_count += 1
					eng.os_direct_count += 1
				}
			}
		}
	}

	link_count := 0
	for i in 0 ..< MAX_CABLES {
		c := &sb.cables[i]
		if !c.active {
			continue
		}
		src := find_node(sb, c.source_id)
		dst := find_node(sb, c.dest_id)
		if src == nil || dst == nil {
			continue
		}

		if src.kind == .App_Output && !c.muted && abs(c.gain - 1.0) < 0.01 {
			os_handled := false
			for j in 0 ..< app_os_count {
				if app_os_dest_pid[j] == src.pid && app_os_dest_node[j] == dst.id {
					os_handled = true
					break
				}
			}
			if os_handled {
				continue
			}
		}

		if link_count >= MAX_ACTIVE_LINKS {
			break
		}
		s_idx := ensure_source_slot(eng, src)
		d_idx := ensure_dest_slot(eng, dst)
		if s_idx < 0 || d_idx < 0 {
			continue
		}

		link := &eng.links[link_count]
		link^ = {}
		link.active = true
		link.cable_id = c.id
		link.source_idx = s_idx
		link.dest_idx = d_idx
		link.gain = c.gain
		link.muted = c.muted
		ring_init(&link.ring)
		resampler_reset(&link.resampler)
		link_count += 1
	}

	sync.atomic_store_explicit(&eng.reconciling, 0, .Release)

	for i in 0 ..< MAX_ACTIVE_DESTS {
		d := &eng.dests[i]
		if !d.active {
			continue
		}
		node := find_node(sb, d.node_id)
		if node != nil && backend.open_render_device != nil {
			d.handle = backend.open_render_device(backend.ctx, node_device_id(node), on_dest_render, d)
			if d.handle != plat.INVALID_STREAM && backend.get_stream_format != nil {
				d.format = backend.get_stream_format(backend.ctx, d.handle)
			}
		}
	}

	for i in 0 ..< MAX_ACTIVE_SOURCES {
		s := &eng.sources[i]
		if !s.active {
			continue
		}
		node := find_node(sb, s.node_id)
		if node == nil {
			continue
		}
		if s.kind == .App_Output {
			if backend.open_process_loopback != nil {
				s.handle = backend.open_process_loopback(backend.ctx, s.pid, on_source_capture, s)
			}
		} else {
			if backend.open_capture_device != nil {
				s.handle = backend.open_capture_device(backend.ctx, node_device_id(node), on_source_capture, s)
			}
		}
		if s.handle != plat.INVALID_STREAM && backend.get_stream_format != nil {
			s.format = backend.get_stream_format(backend.ctx, s.handle)
		}
	}
}
