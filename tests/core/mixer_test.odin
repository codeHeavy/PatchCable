package core_tests

import "core:math"
import "core:testing"
import core "../../src/core"
import plat "../../src/platform"

@(test)
test_mixer_mono_to_stereo_and_gain :: proc(t: ^testing.T) {
	rs: core.Resampler
	core.resampler_reset(&rs)

	src := [4]f32{0.5, -0.5, 0.25, -0.25}
	dst: [8]f32

	src_fmt := plat.Audio_Format{sample_rate = 48000, channels = 1}
	dst_fmt := plat.Audio_Format{sample_rate = 48000, channels = 2}

	written, consumed, peak := core.mix_add_resampled(&rs, raw_data(src[:]), 4, src_fmt, raw_data(dst[:]), 4, dst_fmt, 0.5, false)
	testing.expect_value(t, written, u32(4))
	testing.expect_value(t, consumed, u32(4))
	testing.expect(t, abs(peak - 0.25) < 0.0001, "Expected peak ~0.25 after 0.5 gain")

	testing.expect(t, abs(dst[0] - 0.25) < 0.0001, "L0 mismatch")
	testing.expect(t, abs(dst[1] - 0.25) < 0.0001, "R0 mismatch")
	testing.expect(t, abs(dst[2] - (-0.25)) < 0.0001, "L1 mismatch")
	testing.expect(t, abs(dst[3] - (-0.25)) < 0.0001, "R1 mismatch")
}

@(test)
test_mixer_mute_produces_silence :: proc(t: ^testing.T) {
	rs: core.Resampler
	src := [4]f32{1.0, 1.0, -1.0, -1.0}
	dst: [4]f32
	fmt := plat.Audio_Format{sample_rate = 48000, channels = 2}

	_, _, peak := core.mix_add_resampled(&rs, raw_data(src[:]), 2, fmt, raw_data(dst[:]), 2, fmt, 1.0, true)
	testing.expect_value(t, peak, f32(0))
	for s in dst {
		testing.expect_value(t, s, f32(0))
	}
}

@(test)
test_mixer_resample_44100_to_48000_sine :: proc(t: ^testing.T) {
	rs: core.Resampler
	core.resampler_reset(&rs)

	SRC_FRAMES :: 441
	DST_FRAMES :: 480
	src: [SRC_FRAMES * 2]f32
	for i in 0 ..< SRC_FRAMES {
		s := math.sin(2.0 * math.PI * 440.0 * f32(i) / 44100.0) * 0.8
		src[i * 2]     = s
		src[i * 2 + 1] = s
	}

	dst: [DST_FRAMES * 2]f32
	src_fmt := plat.Audio_Format{sample_rate = 44100, channels = 2}
	dst_fmt := plat.Audio_Format{sample_rate = 48000, channels = 2}

	written, consumed, peak := core.mix_add_resampled(&rs, raw_data(src[:]), SRC_FRAMES, src_fmt, raw_data(dst[:]), DST_FRAMES, dst_fmt, 1.0, false)

	testing.expect(t, written >= 475, "Expected ~479 resampled frames from 441 source frames")
	testing.expect(t, consumed >= 438, "Expected ~440 source frames consumed")
	testing.expect(t, peak > 0.75 && peak <= 0.81, "Expected resampled sine peak near 0.8")

	sum_sq: f64 = 0
	for i in 0 ..< int(written) * 2 {
		sum_sq += f64(dst[i]) * f64(dst[i])
	}
	rms := math.sqrt(sum_sq / f64(written * 2))
	testing.expect(t, rms > 0.50 && rms < 0.62, "Expected resampled sine RMS near 0.565")
}

@(test)
test_mixer_summing_and_clamp :: proc(t: ^testing.T) {
	buf := [4]f32{0.8, 1.5, -1.7, -0.4}
	core.clamp_audio_buffer(buf[:])
	testing.expect_value(t, buf[0], f32(0.8))
	testing.expect_value(t, buf[1], f32(1.0))
	testing.expect_value(t, buf[2], f32(-1.0))
	testing.expect_value(t, buf[3], f32(-0.4))
}
