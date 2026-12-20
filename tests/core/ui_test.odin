package core_tests

import "core:testing"
import core "../../src/core"
import plat "../../src/platform"

@(test)
test_ui_drag_to_plug_and_right_click_unplug :: proc(t: ^testing.T) {
	sb := new(core.Switchboard)
	defer free(sb)
	core.switchboard_init(sb)

	mic_ep: plat.Audio_Endpoint_Info
	mic_ep.id_len = plat.copy_str_to_buf(mic_ep.id[:], "mic-1")
	mic_ep.name_len = plat.copy_str_to_buf(mic_ep.name[:], "USB Mic")
	mic_ep.kind = .Hardware_Input
	mic_ep.format = {48000, 1}
	mic_ep.is_active = true

	spk_ep: plat.Audio_Endpoint_Info
	spk_ep.id_len = plat.copy_str_to_buf(spk_ep.id[:], "spk-1")
	spk_ep.name_len = plat.copy_str_to_buf(spk_ep.name[:], "Speakers")
	spk_ep.kind = .Hardware_Output
	spk_ep.format = {48000, 2}
	spk_ep.is_active = true

	mic_id := core.upsert_endpoint_node(sb, &mic_ep)
	spk_id := core.upsert_endpoint_node(sb, &spk_ep)

	W :: i32(960)
	H :: i32(600)
	pixels := make([]u32, int(W * H))
	defer delete(pixels)
	fb := plat.Frame_Buffer{pixels = pixels, width = W, height = H}

	ui: core.UI_State
	core.ui_compute_layout(&ui, sb, W, H)
	testing.expect_value(t, ui.layout_count, 2)

	mic_l := core.find_layout(&ui, mic_id)
	spk_l := core.find_layout(&ui, spk_id)
	testing.expect(t, mic_l != nil && spk_l != nil, "Layouts should exist for both nodes")

	inp := plat.Input_State{
		mouse_x      = i32(mic_l.jack_x),
		mouse_y      = i32(mic_l.jack_y),
		left_down    = true,
		left_pressed = true,
	}
	core.ui_update_and_render(&ui, sb, &fb, &inp)
	testing.expect(t, ui.dragging, "Dragging should start on mouse down over Source node")

	inp2 := plat.Input_State{
		mouse_x       = i32(spk_l.jack_x),
		mouse_y       = i32(spk_l.jack_y),
		left_released = true,
	}
	core.ui_update_and_render(&ui, sb, &fb, &inp2)
	testing.expect(t, !ui.dragging, "Dragging should end on release")
	testing.expect_value(t, sb.cable_count, 1)

	mid_x, mid_y := core.eval_cable_bezier(mic_l.jack_x, mic_l.jack_y, spk_l.jack_x, spk_l.jack_y, 0.5)
	inp3 := plat.Input_State{
		mouse_x       = i32(mid_x),
		mouse_y       = i32(mid_y),
		right_pressed = true,
	}
	core.ui_update_and_render(&ui, sb, &fb, &inp3)
	testing.expect_value(t, sb.cable_count, 0)
}

@(test)
test_ui_help_overlay_and_tray_action :: proc(t: ^testing.T) {
	sb := new(core.Switchboard)
	defer free(sb)
	core.switchboard_init(sb)

	W :: i32(960)
	H :: i32(600)
	pixels := make([]u32, int(W * H))
	defer delete(pixels)
	fb := plat.Frame_Buffer{pixels = pixels, width = W, height = H}

	ui: core.UI_State
	testing.expect(t, !ui.show_help, "Help should start closed")

	inp_f1 := plat.Input_State{key_help = true}
	core.ui_update_and_render(&ui, sb, &fb, &inp_f1)
	testing.expect(t, ui.show_help, "F1 should open Help modal")

	inp_esc := plat.Input_State{key_escape = true}
	core.ui_update_and_render(&ui, sb, &fb, &inp_esc)
	testing.expect(t, !ui.show_help, "Esc should close Help modal")

	inp_tray := plat.Input_State{
		mouse_x      = W - 432 + 20,
		mouse_y      = 20,
		left_pressed = true,
	}
	action := core.ui_update_and_render(&ui, sb, &fb, &inp_tray)
	testing.expect_value(t, action, core.UI_Action.Minimize_To_Tray)
}

@(test)
test_ui_scroll_clamps_to_content_extents :: proc(t: ^testing.T) {
	sb := new(core.Switchboard)
	defer free(sb)
	core.switchboard_init(sb)

	for i in 0 ..< 2 {
		ep: plat.Audio_Endpoint_Info
		ep.id_len = plat.copy_str_to_buf(ep.id[:], i == 0 ? "mic-0" : "mic-1")
		ep.name_len = plat.copy_str_to_buf(ep.name[:], "Mic")
		ep.kind = .Hardware_Input
		ep.is_active = true
		core.upsert_endpoint_node(sb, &ep)
	}

	W :: i32(960)
	H :: i32(600)
	pixels := make([]u32, int(W * H))
	defer delete(pixels)
	fb := plat.Frame_Buffer{pixels = pixels, width = W, height = H}

	ui: core.UI_State
	inp_scroll := plat.Input_State{
		mouse_x      = 100,
		mouse_y      = 200,
		scroll_delta = -5.0,
	}
	core.ui_update_and_render(&ui, sb, &fb, &inp_scroll)
	testing.expect_value(t, ui.left_scroll, i32(0))

	for i in 2 ..< 14 {
		ep: plat.Audio_Endpoint_Info
		id_buf: [16]u8
		id_buf[0] = 'm'
		id_buf[1] = u8('a' + i)
		ep.id_len = 2
		for k in 0 ..< 2 { ep.id[k] = id_buf[k] }
		ep.name_len = plat.copy_str_to_buf(ep.name[:], "Extra Mic")
		ep.kind = .Hardware_Input
		ep.is_active = true
		core.upsert_endpoint_node(sb, &ep)
	}

	inp_big := plat.Input_State{
		mouse_x      = 100,
		mouse_y      = 200,
		scroll_delta = -100.0,
	}
	core.ui_update_and_render(&ui, sb, &fb, &inp_big)
	testing.expect(t, ui.left_scroll > 0, "Overflowing rack should allow scrolling")
	testing.expect(t, ui.left_scroll < 1000, "Overflowing rack scroll should clamp to exact content extent")
}
