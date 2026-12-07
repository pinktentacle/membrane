// Engine_Membrane -- a drum skin's modes.
//
// One persistent bank of forty resonators, one per mode of the skin: the
// script finds the modes (the eigenpairs of the skin's lattice), and sends
// their frequencies and ring times after each solve. A strike is an
// impulse into every resonator at once, each with its own amplitude: the
// script works them out (the mode's shape at the struck point, the
// mallet's spectrum) and sends them with the strike, so the bank keeps
// ringing and a new strike adds to what is already sounding, as on a real
// head. A finger resting on the skin adds damping to each mode, by how much
// the mode moves under it; the script sends that too.
//
// A Ringz answers a unit impulse with a decaying cosine of amplitude 1, so
// an amplitude sent is the amplitude heard. The bank costs little and never
// pauses: it is silent until struck.
//
//   tune(f1..f40, t1..t40)       frequencies (Hz), 60 dB ring times (s)
//   strike(a1..a40, click, contact)
//                                an amplitude per mode, the stick's click
//                                and the contact time (s)
//   damp(d1..d40)                added damping per mode (1/s), the fingers
//   level(x)

Engine_Membrane : CroneEngine {
	classvar <nModes = 40;
	var bank;

	*new { arg context, doneCallback;
		^super.new(context, doneCallback);
	}

	*defs {
		var n = nModes;
		^[
			SynthDef(\membrane, {
				var freqs = \freqs.kr(Array.fill(n, 200)).lag(0.05);
				var rings = \rings.kr(Array.fill(n, 1));
				var damp = \damp.kr(Array.fill(n, 0)).lag(0.03);
				var amps = \amps.kr(Array.fill(n, 0));
				// one control block late: `imp * amps` ramps a control-rate
				// input across the block from its last value, so an impulse
				// at the block's first sample met the PREVIOUS strike's
				// amplitudes (the first strike, zeros: silence). A block on,
				// the new ones are steady. 1.3 ms.
				var imp = DelayN.ar(T2A.ar(\t_strike.tr(0)), 0.01, ControlDur.ir);
				var contact = \contact.kr(0.001).clip(0.0001, 0.02);
				// ring time with the fingers' damping added to the material's
				var dec = 6.9078 / ((6.9078 / rings.max(0.005)) + damp.max(0));
				var modes = Ringz.ar(imp * amps, freqs.clip(20, 16000), dec);
				// a little width: the even and the odd modes lean apart
				var even = Mix(modes.select({ arg m, i; i.even }));
				var odd = Mix(modes.select({ arg m, i; i.odd }));
				// the stick on the skin: a puff of noise as long as the contact,
				// as bright as the contact is short
				var click = LPF.ar(WhiteNoise.ar(1), (1.2 / contact).clip(150, 14000))
					* Decay2.ar(imp, contact * 0.25, contact * 2) * \click.kr(0);
				var sig = ([even + (odd * 0.6), odd + (even * 0.6)] * 0.62) + click;
				sig = Limiter.ar(sig * \level.kr(1).lag(0.1), 0.95, 0.01);
				Out.ar(\out.kr(0), sig);
			})
		]
	}

	alloc {
		var s = context.server;
		Engine_Membrane.defs.do(_.add);
		s.sync;
		bank = Synth.tail(context.xg, \membrane, [\out, context.out_b]);

		this.addCommand("tune", String.fill(nModes * 2, $f), { arg msg;
			bank.setn(\freqs, msg[1..nModes], \rings, msg[(nModes + 1)..(nModes * 2)]);
		});

		// the amplitudes and the trigger in one bundle: the same control block
		this.addCommand("strike", String.fill(nModes + 2, $f), { arg msg;
			context.server.makeBundle(nil, {
				bank.setn(\amps, msg[1..nModes]);
				bank.set(\click, msg[nModes + 1], \contact, msg[nModes + 2], \t_strike, 1);
			});
		});

		this.addCommand("damp", String.fill(nModes, $f), { arg msg;
			bank.setn(\damp, msg[1..nModes]);
		});

		this.addCommand("level", "f", { arg msg; bank.set(\level, msg[1]) });
	}

	free {
		if (bank.notNil) { bank.free; bank = nil };
	}
}
