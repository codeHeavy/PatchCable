package core

import "core:fmt"
import "core:strconv"
import "core:strings"
import plat "../platform"

MAX_NODES  :: 128
MAX_CABLES :: 256

Node_ID  :: distinct u32
Cable_ID :: distinct u32

INVALID_NODE  :: Node_ID(0)
INVALID_CABLE :: Cable_ID(0)

Node_Kind :: enum u8 {
	Hardware_Input,
	App_Output,
	Virtual_Input,
	Hardware_Output,
	Virtual_Output,
}

Node_Side :: enum u8 {
	Source,
	Destination,
}

node_kind_side :: proc(kind: Node_Kind) -> Node_Side {
	switch kind {
	case .Hardware_Input, .App_Output, .Virtual_Input:
		return .Source
	case .Hardware_Output, .Virtual_Output:
		return .Destination
	}
	return .Source
}

Node :: struct {
	id:          Node_ID,
	kind:        Node_Kind,
	side:        Node_Side,

	device_id:     [plat.MAX_ID_LEN]u8,
	device_id_len: int,
	name:          [plat.MAX_NAME_LEN]u8,
	name_len:      int,
	pid:           u32,

	format:      plat.Audio_Format,
	peak_level:  f32,
	muted:       bool,
	is_default:  bool,
	alive:       bool,
	present:     bool,
}

Cable :: struct {
	id:          Cable_ID,
	source_id:   Node_ID,
	dest_id:     Node_ID,
	gain:        f32,
	muted:       bool,
	color_index: u8,
	active:      bool,
}

Switchboard :: struct {
	nodes:         [MAX_NODES]Node,
	node_count:    int,
	next_node_id:  u32,

	cables:        [MAX_CABLES]Cable,
	cable_count:   int,
	next_cable_id: u32,
	next_color:    u8,

	graph_version: u64,
}

switchboard_init :: proc(sb: ^Switchboard) {
	sb^ = {}
	sb.next_node_id = 1
	sb.next_cable_id = 1
}

node_name :: proc(n: ^Node) -> string {
	return plat.buf_to_str(n.name[:], n.name_len)
}

node_device_id :: proc(n: ^Node) -> string {
	return plat.buf_to_str(n.device_id[:], n.device_id_len)
}

find_node :: proc(sb: ^Switchboard, id: Node_ID) -> ^Node {
	if id == INVALID_NODE {
		return nil
	}
	for i in 0 ..< MAX_NODES {
		if sb.nodes[i].present && sb.nodes[i].id == id {
			return &sb.nodes[i]
		}
	}
	return nil
}

find_node_by_device_id :: proc(sb: ^Switchboard, device_id: string, kind: Node_Kind) -> ^Node {
	for i in 0 ..< MAX_NODES {
		n := &sb.nodes[i]
		if n.present && n.kind == kind && node_device_id(n) == device_id {
			return n
		}
	}
	return nil
}

find_node_by_pid :: proc(sb: ^Switchboard, pid: u32) -> ^Node {
	if pid == 0 {
		return nil
	}
	for i in 0 ..< MAX_NODES {
		n := &sb.nodes[i]
		if n.present && n.kind == .App_Output && n.pid == pid {
			return n
		}
	}
	return nil
}

find_node_by_name_and_side :: proc(sb: ^Switchboard, name: string, side: Node_Side) -> ^Node {
	for i in 0 ..< MAX_NODES {
		n := &sb.nodes[i]
		if n.present && n.alive && n.side == side && node_name(n) == name {
			return n
		}
	}
	return nil
}

find_virtual_sink_node :: proc(sb: ^Switchboard) -> ^Node {
	for i in 0 ..< MAX_NODES {
		n := &sb.nodes[i]
		if n.present && n.alive && n.kind == .Virtual_Output {
			return n
		}
	}
	return nil
}

upsert_endpoint_node :: proc(sb: ^Switchboard, info: ^plat.Audio_Endpoint_Info) -> Node_ID {
	kind: Node_Kind
	switch info.kind {
	case .Hardware_Input:  kind = .Hardware_Input
	case .Hardware_Output: kind = .Hardware_Output
	case .Virtual_Input:   kind = .Virtual_Input
	case .Virtual_Output:  kind = .Virtual_Output
	}

	dev_id := plat.buf_to_str(info.id[:], info.id_len)
	existing := find_node_by_device_id(sb, dev_id, kind)
	if existing != nil {
		existing.name_len = plat.copy_str_to_buf(existing.name[:], plat.buf_to_str(info.name[:], info.name_len))
		existing.format = info.format
		existing.is_default = info.is_default
		existing.alive = info.is_active
		return existing.id
	}

	for i in 0 ..< MAX_NODES {
		if !sb.nodes[i].present {
			n := &sb.nodes[i]
			n^ = {}
			n.id = Node_ID(sb.next_node_id)
			sb.next_node_id += 1
			n.kind = kind
			n.side = node_kind_side(kind)
			n.device_id_len = plat.copy_str_to_buf(n.device_id[:], dev_id)
			n.name_len = plat.copy_str_to_buf(n.name[:], plat.buf_to_str(info.name[:], info.name_len))
			n.format = info.format
			n.is_default = info.is_default
			n.alive = info.is_active
			n.present = true
			sb.node_count += 1
			sb.graph_version += 1
			return n.id
		}
	}
	return INVALID_NODE
}

upsert_app_node :: proc(sb: ^Switchboard, info: ^plat.App_Session_Info) -> Node_ID {
	existing := find_node_by_pid(sb, info.pid)
	if existing != nil {
		existing.name_len = plat.copy_str_to_buf(existing.name[:], plat.buf_to_str(info.name[:], info.name_len))
		existing.device_id_len = plat.copy_str_to_buf(existing.device_id[:], plat.buf_to_str(info.endpoint_id[:], info.endpoint_id_len))
		existing.peak_level = max(existing.peak_level * 0.7, info.peak_level)
		existing.alive = info.is_active
		return existing.id
	}

	for i in 0 ..< MAX_NODES {
		if !sb.nodes[i].present {
			n := &sb.nodes[i]
			n^ = {}
			n.id = Node_ID(sb.next_node_id)
			sb.next_node_id += 1
			n.kind = .App_Output
			n.side = .Source
			n.pid = info.pid
			n.name_len = plat.copy_str_to_buf(n.name[:], plat.buf_to_str(info.name[:], info.name_len))
			n.device_id_len = plat.copy_str_to_buf(n.device_id[:], plat.buf_to_str(info.endpoint_id[:], info.endpoint_id_len))
			n.format = {sample_rate = 48000, channels = 2}
			n.peak_level = info.peak_level
			n.alive = info.is_active
			n.present = true
			sb.node_count += 1
			sb.graph_version += 1
			return n.id
		}
	}
	return INVALID_NODE
}

sync_from_platform :: proc(sb: ^Switchboard, backend: ^plat.Audio_Backend) {
	if backend == nil || backend.enumerate_endpoints == nil {
		return
	}

	for i in 0 ..< MAX_NODES {
		if sb.nodes[i].present {
			sb.nodes[i].alive = false
		}
	}

	endpoints: [plat.MAX_ENDPOINTS]plat.Audio_Endpoint_Info
	ep_count := backend.enumerate_endpoints(backend.ctx, endpoints[:])
	for i in 0 ..< ep_count {
		upsert_endpoint_node(sb, &endpoints[i])
	}

	if backend.enumerate_app_sessions != nil {
		sessions: [plat.MAX_APP_SESSIONS]plat.App_Session_Info
		sess_count := backend.enumerate_app_sessions(backend.ctx, sessions[:])
		for i in 0 ..< sess_count {
			upsert_app_node(sb, &sessions[i])
		}
	}

	for i in 0 ..< MAX_NODES {
		n := &sb.nodes[i]
		if n.present && !n.alive {
			for c_idx in 0 ..< MAX_CABLES {
				c := &sb.cables[c_idx]
				if c.active && (c.source_id == n.id || c.dest_id == n.id) {
					c.active = false
					sb.cable_count -= 1
					sb.graph_version += 1
				}
			}
			n.present = false
			sb.node_count -= 1
			sb.graph_version += 1
		}
	}
}

connect_cable :: proc(sb: ^Switchboard, source_id: Node_ID, dest_id: Node_ID) -> (Cable_ID, bool) {
	if source_id == dest_id {
		return INVALID_CABLE, false
	}
	src := find_node(sb, source_id)
	dst := find_node(sb, dest_id)
	if src == nil || dst == nil || !src.alive || !dst.alive {
		return INVALID_CABLE, false
	}
	if src.side != .Source || dst.side != .Destination {
		return INVALID_CABLE, false
	}

	for i in 0 ..< MAX_CABLES {
		c := &sb.cables[i]
		if c.active && c.source_id == source_id && c.dest_id == dest_id {
			return c.id, false
		}
	}

	for i in 0 ..< MAX_CABLES {
		if !sb.cables[i].active {
			c := &sb.cables[i]
			c^ = {}
			c.id = Cable_ID(sb.next_cable_id)
			sb.next_cable_id += 1
			c.source_id = source_id
			c.dest_id = dest_id
			c.gain = 1.0
			c.muted = false
			c.color_index = sb.next_color % 6
			sb.next_color += 1
			c.active = true
			sb.cable_count += 1
			sb.graph_version += 1
			return c.id, true
		}
	}
	return INVALID_CABLE, false
}

find_cable :: proc(sb: ^Switchboard, id: Cable_ID) -> ^Cable {
	if id == INVALID_CABLE {
		return nil
	}
	for i in 0 ..< MAX_CABLES {
		if sb.cables[i].active && sb.cables[i].id == id {
			return &sb.cables[i]
		}
	}
	return nil
}

disconnect_cable :: proc(sb: ^Switchboard, id: Cable_ID) -> bool {
	c := find_cable(sb, id)
	if c == nil {
		return false
	}
	c.active = false
	sb.cable_count -= 1
	sb.graph_version += 1
	return true
}

disconnect_pair :: proc(sb: ^Switchboard, source_id: Node_ID, dest_id: Node_ID) -> bool {
	for i in 0 ..< MAX_CABLES {
		c := &sb.cables[i]
		if c.active && c.source_id == source_id && c.dest_id == dest_id {
			c.active = false
			sb.cable_count -= 1
			sb.graph_version += 1
			return true
		}
	}
	return false
}

set_cable_gain :: proc(sb: ^Switchboard, id: Cable_ID, gain: f32) -> bool {
	c := find_cable(sb, id)
	if c == nil {
		return false
	}
	c.gain = clamp(gain, 0.0, 2.0)
	sb.graph_version += 1
	return true
}

toggle_cable_mute :: proc(sb: ^Switchboard, id: Cable_ID) -> bool {
	c := find_cable(sb, id)
	if c == nil {
		return false
	}
	c.muted = !c.muted
	sb.graph_version += 1
	return true
}

count_cables_from_source :: proc(sb: ^Switchboard, source_id: Node_ID) -> int {
	count := 0
	for i in 0 ..< MAX_CABLES {
		if sb.cables[i].active && sb.cables[i].source_id == source_id {
			count += 1
		}
	}
	return count
}

count_cables_to_dest :: proc(sb: ^Switchboard, dest_id: Node_ID) -> int {
	count := 0
	for i in 0 ..< MAX_CABLES {
		if sb.cables[i].active && sb.cables[i].dest_id == dest_id {
			count += 1
		}
	}
	return count
}

serialize_preset :: proc(sb: ^Switchboard, allocator := context.allocator) -> string {
	b := strings.builder_make(allocator)
	strings.write_string(&b, "# PatchCable Preset v1\n")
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
		fmt.sbprintf(&b, "CABLE|%s|%s|%.3f|%d\n", node_name(src), node_name(dst), c.gain, c.muted ? 1 : 0)
	}
	return strings.to_string(b)
}

deserialize_preset :: proc(sb: ^Switchboard, text: string) -> int {
	for i in 0 ..< MAX_CABLES {
		sb.cables[i].active = false
	}
	sb.cable_count = 0
	sb.graph_version += 1

	restored := 0
	remaining := text
	for len(remaining) > 0 {
		line: string
		if nl := strings.index_byte(remaining, '\n'); nl >= 0 {
			line = remaining[:nl]
			remaining = remaining[nl + 1:]
		} else {
			line = remaining
			remaining = ""
		}

		line = strings.trim_space(line)
		if len(line) == 0 || line[0] == '#' {
			continue
		}
		if !strings.has_prefix(line, "CABLE|") {
			continue
		}
		body := line[len("CABLE|"):]
		parts := strings.split(body, "|", context.temp_allocator)
		if len(parts) < 4 {
			continue
		}
		src := find_node_by_name_and_side(sb, parts[0], .Source)
		dst := find_node_by_name_and_side(sb, parts[1], .Destination)
		if src == nil || dst == nil {
			continue
		}

		cid, ok := connect_cable(sb, src.id, dst.id)
		if !ok {
			continue
		}
		if g, g_ok := strconv.parse_f32(parts[2]); g_ok {
			set_cable_gain(sb, cid, g)
		}
		if parts[3] == "1" {
			toggle_cable_mute(sb, cid)
		}
		restored += 1
	}
	return restored
}
