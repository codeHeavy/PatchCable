package core_tests

import "core:testing"
import core "../../src/core"
import plat "../../src/platform"

@(private="file")
make_ep :: proc(id, name: string, kind: plat.Endpoint_Kind) -> plat.Audio_Endpoint_Info {
	ep: plat.Audio_Endpoint_Info
	ep.id_len = plat.copy_str_to_buf(ep.id[:], id)
	ep.name_len = plat.copy_str_to_buf(ep.name[:], name)
	ep.kind = kind
	ep.format = {sample_rate = 48000, channels = 2}
	ep.is_active = true
	return ep
}

@(private="file")
make_app :: proc(pid: u32, name: string) -> plat.App_Session_Info {
	app: plat.App_Session_Info
	app.pid = pid
	app.name_len = plat.copy_str_to_buf(app.name[:], name)
	app.is_active = true
	return app
}

@(test)
test_graph_cable_validation_and_fanout :: proc(t: ^testing.T) {
	sb: core.Switchboard
	core.switchboard_init(&sb)

	mic_ep := make_ep("dev-mic", "USB Mic", .Hardware_Input)
	spk_ep := make_ep("dev-spk", "Speakers", .Hardware_Output)
	hp_ep  := make_ep("dev-hp",  "Headphones", .Hardware_Output)
	vb_ep  := make_ep("dev-vb",  "VB-Cable Input", .Virtual_Output)
	chrome := make_app(1001, "chrome.exe")

	mic_id    := core.upsert_endpoint_node(&sb, &mic_ep)
	spk_id    := core.upsert_endpoint_node(&sb, &spk_ep)
	hp_id     := core.upsert_endpoint_node(&sb, &hp_ep)
	vb_id     := core.upsert_endpoint_node(&sb, &vb_ep)
	chrome_id := core.upsert_app_node(&sb, &chrome)

	c1, ok1 := core.connect_cable(&sb, mic_id, hp_id)
	testing.expect(t, ok1, "Mic -> Headphones should succeed")
	testing.expect(t, c1 != core.INVALID_CABLE, "Valid cable ID expected")

	_, dup_ok := core.connect_cable(&sb, mic_id, hp_id)
	testing.expect(t, !dup_ok, "Duplicate cable should be rejected")

	_, self_ok := core.connect_cable(&sb, mic_id, mic_id)
	testing.expect(t, !self_ok, "Self-loop should be rejected")

	_, rev_ok := core.connect_cable(&sb, spk_id, mic_id)
	testing.expect(t, !rev_ok, "Dest -> Source should be rejected")
	_, ss_ok := core.connect_cable(&sb, mic_id, chrome_id)
	testing.expect(t, !ss_ok, "Source -> Source should be rejected")
	_, dd_ok := core.connect_cable(&sb, spk_id, hp_id)
	testing.expect(t, !dd_ok, "Dest -> Dest should be rejected")

	_, ok2 := core.connect_cable(&sb, chrome_id, vb_id)
	_, ok3 := core.connect_cable(&sb, chrome_id, hp_id)
	testing.expect(t, ok2 && ok3, "Fan-out cables should succeed")
	testing.expect_value(t, core.count_cables_from_source(&sb, chrome_id), 2)
	testing.expect_value(t, core.count_cables_to_dest(&sb, hp_id), 2)
	testing.expect_value(t, sb.cable_count, 3)

	testing.expect(t, core.disconnect_cable(&sb, c1), "Disconnect should succeed")
	testing.expect_value(t, sb.cable_count, 2)
	testing.expect_value(t, core.count_cables_to_dest(&sb, hp_id), 1)
}

@(test)
test_graph_preset_roundtrip :: proc(t: ^testing.T) {
	sb: core.Switchboard
	core.switchboard_init(&sb)

	vlc_app := make_app(2002, "vlc.exe")
	chr_app := make_app(3003, "chrome.exe")
	spk_ep  := make_ep("dev-spk", "Speakers", .Hardware_Output)
	hp_ep   := make_ep("dev-hp",  "Headphones", .Hardware_Output)

	vlc_id := core.upsert_app_node(&sb, &vlc_app)
	chr_id := core.upsert_app_node(&sb, &chr_app)
	spk_id := core.upsert_endpoint_node(&sb, &spk_ep)
	hp_id  := core.upsert_endpoint_node(&sb, &hp_ep)

	c1, _ := core.connect_cable(&sb, vlc_id, spk_id)
	c2, _ := core.connect_cable(&sb, chr_id, hp_id)
	core.set_cable_gain(&sb, c1, 0.75)
	core.toggle_cable_mute(&sb, c2)

	preset := core.serialize_preset(&sb, context.temp_allocator)

	restored := core.deserialize_preset(&sb, preset)
	testing.expect_value(t, restored, 2)
	testing.expect_value(t, sb.cable_count, 2)

	found_vlc := false
	found_chr := false
	for i in 0 ..< core.MAX_CABLES {
		c := &sb.cables[i]
		if !c.active {
			continue
		}
		if c.source_id == vlc_id && c.dest_id == spk_id {
			found_vlc = true
			testing.expect(t, abs(c.gain - 0.75) < 0.01, "VLC cable gain mismatch")
			testing.expect(t, !c.muted, "VLC cable should not be muted")
		}
		if c.source_id == chr_id && c.dest_id == hp_id {
			found_chr = true
			testing.expect(t, c.muted, "Chrome cable should be muted")
		}
	}
	testing.expect(t, found_vlc && found_chr, "Both cables should be restored")
}
