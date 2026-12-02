//! Per-25 ms features of a whole track for the notch (`nutsty-bridge onsets <raw> <rate>`).
//!
//! Input: raw mono s16le PCM decoded by mpv (backend/bass_envelope.py). Output, per slot:
//! - `bass`: RMS after two one-pole low-passes at 150 Hz, the same level backend/bass_envelope.py
//!   computes in Python at 1 kHz; Python still turns it into the hit/body channels.
//! - `treble`: 0..255, how sharply the highs (two biquad high-passes at 6 kHz: hi-hats, shakers,
//!   cymbal ticks) just rose. One slot per tick (a peak against its neighbours), judged against the
//!   sharpest rise within 1 s either side and weighted by how loud the highs are in that stretch, so
//!   a busy verse ticks lighter than a chorus and a washed-out ride does not tick at all.
//! The per-sample work is here because Python takes ~20x longer at the rate the highs need.

use std::io::Read;

pub const SLOTS_PER_SECOND: u32 = 40;
const BASS_CUTOFF_HZ: f64 = 150.0;
const TREBLE_CUTOFF_HZ: f64 = 6000.0;
const RISE_BASE_SLOTS: usize = 2; // a tick rises from the quieter of the last 50 ms
const WINDOW_SLOTS: usize = 40; // compared with the sharpest rise within 1 s either side
const PEAK_HALF_SLOTS: usize = 2; // one tick per 50 ms either side: its strongest slot
const HIT_FLOOR: f64 = 0.3;
const RISE_FULL: f64 = 0.5;
const SECTION_MIN: f64 = 0.4;
const QUIET_SHARE: f64 = 0.12;
const JUMP_MIN: f64 = 1.6; // a tick at least 1.6x the dip before it (+4 dB): hiss and wash wobble less
const SILENT: f64 = 3e-4; // highs this quiet (about -70 dBFS) are rounding noise, not a hat
const REFERENCE_PERCENTILE: f64 = 0.95;
pub const MAX_SLOTS: usize = 6 * 3600 * SLOTS_PER_SECOND as usize;

pub struct Features {
    pub bass: Vec<f32>,
    pub treble: Vec<u8>,
    pub samples: u64,
}

/// RBJ high-pass biquad, Q = 1/sqrt(2)
struct HighPass {
    b0: f64,
    b1: f64,
    b2: f64,
    a1: f64,
    a2: f64,
    x1: f64,
    x2: f64,
    y1: f64,
    y2: f64,
}

impl HighPass {
    fn new(rate: f64, cutoff: f64) -> Self {
        let w = 2.0 * std::f64::consts::PI * cutoff.min(rate * 0.45) / rate;
        let alpha = w.sin() / (2.0 * std::f64::consts::FRAC_1_SQRT_2);
        let cos = w.cos();
        let a0 = 1.0 + alpha;
        Self {
            b0: (1.0 + cos) / 2.0 / a0,
            b1: -(1.0 + cos) / a0,
            b2: (1.0 + cos) / 2.0 / a0,
            a1: -2.0 * cos / a0,
            a2: (1.0 - alpha) / a0,
            x1: 0.0,
            x2: 0.0,
            y1: 0.0,
            y2: 0.0,
        }
    }

    #[inline]
    fn step(&mut self, x: f64) -> f64 {
        let y = self.b0 * x + self.b1 * self.x1 + self.b2 * self.x2 - self.a1 * self.y1 - self.a2 * self.y2;
        self.x2 = self.x1;
        self.x1 = x;
        self.y2 = self.y1;
        self.y1 = y;
        y
    }
}

/// Streams s16le mono samples from `input` at `rate` Hz
pub fn measure<R: Read>(mut input: R, rate: u32) -> std::io::Result<Features> {
    let rate_f = rate.max(1) as f64;
    let alpha = 1.0 - (-2.0 * std::f64::consts::PI * BASS_CUTOFF_HZ / rate_f).exp();
    let (mut l1, mut l2) = (0.0f64, 0.0f64);
    let mut hp1 = HighPass::new(rate_f, TREBLE_CUTOFF_HZ);
    let mut hp2 = HighPass::new(rate_f, TREBLE_CUTOFF_HZ);
    let per_slot = rate_f / SLOTS_PER_SECOND as f64;
    let (mut bass_sum, mut treble_sum, mut count) = (0.0f64, 0.0f64, 0u64);
    let mut bass: Vec<f32> = Vec::new();
    let mut highs: Vec<f64> = Vec::new();
    let mut n: u64 = 0;
    let mut slot: usize = 0;
    // the first sample of the next slot (slots are 551.25 samples at 22050 Hz: rounded up, not down)
    let mut boundary = per_slot.ceil() as u64;
    let mut buf = vec![0u8; 1 << 16];
    let mut pending: Vec<u8> = Vec::with_capacity(1);

    fn store(slot: usize, b: f64, t: f64, c: u64, bass: &mut Vec<f32>, highs: &mut Vec<f64>) {
        if c == 0 || slot >= MAX_SLOTS {
            return;
        }
        bass.resize(slot, 0.0);
        highs.resize(slot, 0.0);
        bass.push((b / c as f64).sqrt() as f32);
        highs.push((t / c as f64).sqrt());
    }

    loop {
        let got = input.read(&mut buf)?;
        if got == 0 {
            break;
        }
        pending.extend_from_slice(&buf[..got]);
        let whole = pending.len() / 2 * 2;
        for pair in pending[..whole].chunks_exact(2) {
            let x = i16::from_le_bytes([pair[0], pair[1]]) as f64 / 32768.0;
            if n >= boundary {
                store(slot, bass_sum, treble_sum, count, &mut bass, &mut highs);
                bass_sum = 0.0;
                treble_sum = 0.0;
                count = 0;
                slot += 1;
                boundary = ((slot + 1) as f64 * per_slot).ceil() as u64;
            }
            l1 += alpha * (x - l1);
            l2 += alpha * (l1 - l2);
            let h = hp2.step(hp1.step(x));
            bass_sum += l2 * l2;
            treble_sum += h * h;
            count += 1;
            n += 1;
        }
        pending.drain(..whole);
    }
    store(slot, bass_sum, treble_sum, count, &mut bass, &mut highs);
    Ok(Features { treble: treble_ticks(&highs), bass, samples: n })
}

fn percentile(values: &[f64], p: f64) -> f64 {
    let mut v: Vec<f64> = values.iter().copied().filter(|x| *x > 0.0 && x.is_finite()).collect();
    if v.is_empty() {
        return 0.0;
    }
    v.sort_by(|a, b| a.partial_cmp(b).unwrap());
    v[((v.len() - 1) as f64 * p) as usize]
}

/// max over [i-half, i+half] for every i (monotonic deque, O(n))
fn window_max(values: &[f64], half: usize) -> Vec<f64> {
    let n = values.len();
    let mut out = vec![0.0; n];
    let mut q: std::collections::VecDeque<usize> = std::collections::VecDeque::new();
    let mut next = 0;
    for i in 0..n {
        let hi = (i + half).min(n.saturating_sub(1));
        while next <= hi && next < n {
            while q.back().is_some_and(|&b| values[b] <= values[next]) {
                q.pop_back();
            }
            q.push_back(next);
            next += 1;
        }
        while q.front().is_some_and(|&f| f + half < i) {
            q.pop_front();
        }
        out[i] = q.front().map_or(0.0, |&f| values[f]);
    }
    out
}

/// One byte per slot: a tick's strength on its peak slot, 0 elsewhere (see the module docs)
pub fn treble_ticks(levels: &[f64]) -> Vec<u8> {
    let n = levels.len();
    let reference = percentile(levels, REFERENCE_PERCENTILE);
    if n == 0 || reference <= SILENT {
        return vec![0; n];
    }
    let rises: Vec<f64> = (0..n)
        .map(|i| {
            let base = levels[i.saturating_sub(RISE_BASE_SLOTS)..i].iter().copied().fold(f64::INFINITY, f64::min);
            if !base.is_finite() || levels[i] < SILENT || levels[i] < base * JUMP_MIN {
                return 0.0;
            }
            levels[i] - base
        })
        .collect();
    let local_rise = window_max(&rises, WINDOW_SLOTS);
    let local_level = window_max(levels, WINDOW_SLOTS);
    let neighbours = window_max(&rises, PEAK_HALF_SLOTS);
    let quiet = reference * QUIET_SHARE;
    (0..n)
        .map(|i| {
            // its own peak only: a tick that spills into the next slot counts once
            if rises[i] <= 0.0 || rises[i] < neighbours[i] || (i > 0 && rises[i - 1] == rises[i]) {
                return 0;
            }
            let norm = quiet.max(local_rise[i].min(reference * RISE_FULL));
            let sharp = ((rises[i] / norm - HIT_FLOOR) / (1.0 - HIT_FLOOR)).clamp(0.0, 1.0);
            let section = SECTION_MIN + (1.0 - SECTION_MIN) * (local_level[i] / reference).min(1.0);
            ((sharp * section).clamp(0.0, 1.0) * 255.0).round() as u8
        })
        .collect()
}

#[cfg(test)]
mod tests {
    use super::*;

    const RATE: u32 = 22050;

    fn pcm(samples: &[f64]) -> Vec<u8> {
        samples.iter().flat_map(|x| ((x.clamp(-1.0, 1.0) * 32767.0) as i16).to_le_bytes()).collect()
    }

    /// deterministic white noise
    fn noise(state: &mut u64) -> f64 {
        // splitmix64
        *state = state.wrapping_add(0x9e3779b97f4a7c15);
        let mut z = *state;
        z = (z ^ (z >> 30)).wrapping_mul(0xbf58476d1ce4e5b9);
        z = (z ^ (z >> 27)).wrapping_mul(0x94d049bb133111eb);
        z ^= z >> 31;
        (z >> 11) as f64 / (1u64 << 53) as f64 * 2.0 - 1.0
    }

    /// a 30 ms noise burst (a closed hat) every `every_ms`, 60 Hz kick on every 500 ms
    fn groove(seconds: f64, every_ms: u64, hat: f64) -> Vec<f64> {
        let mut st = 0x9e3779b97f4a7c15u64;
        (0..(RATE as f64 * seconds) as u64)
            .map(|n| {
                let ms = n * 1000 / RATE as u64;
                let t = n as f64 / RATE as f64;
                let mut x = 0.0;
                if ms % every_ms < 30 {
                    x += hat * noise(&mut st) * (-((ms % every_ms) as f64) / 12.0).exp();
                }
                if ms % 500 < 100 {
                    x += 0.6 * (2.0 * std::f64::consts::PI * 60.0 * t).sin();
                }
                x
            })
            .collect()
    }

    fn ticks(f: &Features) -> Vec<usize> {
        f.treble.iter().enumerate().filter(|(_, v)| **v > 64).map(|(i, _)| i).collect()
    }

    #[test]
    fn each_hat_ticks_once() {
        let f = measure(&pcm(&groove(4.0, 250, 0.4))[..], RATE).unwrap();
        let t = ticks(&f);
        // 16 hats in 4 s: every one, once
        assert!((15..=16).contains(&t.len()), "{t:?}");
        for w in t.windows(2) {
            assert!((9..=11).contains(&(w[1] - w[0])), "{t:?}");
        }
    }

    #[test]
    fn kicks_alone_do_not_tick() {
        let f = measure(&pcm(&groove(4.0, 250, 0.0))[..], RATE).unwrap();
        assert!(ticks(&f).is_empty(), "{:?}", ticks(&f));
        // ...but the bass is there
        assert!(f.bass.iter().cloned().fold(0.0f32, f32::max) > 0.1);
    }

    #[test]
    fn steady_hiss_does_not_tick() {
        let mut st = 7u64;
        let hiss: Vec<f64> = (0..RATE as usize * 3).map(|_| 0.3 * noise(&mut st)).collect();
        let f = measure(&pcm(&hiss)[..], RATE).unwrap();
        // the first slot rises from silence; nothing after it
        assert!(ticks(&f).iter().all(|&i| i < 3), "{:?}", ticks(&f));
    }

    #[test]
    fn quiet_hats_tick_lighter_than_loud_ones() {
        let mut s = groove(3.0, 250, 0.08);
        s.extend(groove(3.0, 250, 0.5));
        let f = measure(&pcm(&s)[..], RATE).unwrap();
        let avg = |a: usize, b: usize| {
            let v: Vec<f64> = f.treble[a..b].iter().filter(|x| **x > 0).map(|x| *x as f64).collect();
            v.iter().sum::<f64>() / v.len().max(1) as f64
        };
        let (quiet, loud) = (avg(10, 110), avg(130, 230));
        assert!(quiet > 20.0 && loud > quiet * 1.3, "quiet {quiet} loud {loud}");
    }

    #[test]
    fn odd_reads_and_empty_input() {
        struct OneByte<'a>(&'a [u8]);
        impl Read for OneByte<'_> {
            fn read(&mut self, buf: &mut [u8]) -> std::io::Result<usize> {
                if self.0.is_empty() || buf.is_empty() {
                    return Ok(0);
                }
                buf[0] = self.0[0];
                self.0 = &self.0[1..];
                Ok(1)
            }
        }
        let data = pcm(&groove(1.0, 250, 0.4));
        let a = measure(&data[..], RATE).unwrap();
        let b = measure(OneByte(&data), RATE).unwrap();
        assert_eq!(a.treble, b.treble);
        assert_eq!(a.samples, RATE as u64);
        let e = measure(&[][..], RATE).unwrap();
        assert!(e.bass.is_empty() && e.treble.is_empty());
    }
}
