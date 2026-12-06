use raylib::prelude::Color;

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum AvatarState {
    Idle,
    Talking,
    Loud,
}

impl AvatarState {
    pub const ALL: [Self; 3] = [Self::Idle, Self::Talking, Self::Loud];

    pub fn index(self) -> usize {
        match self {
            Self::Idle => 0,
            Self::Talking => 1,
            Self::Loud => 2,
        }
    }

    pub fn file_stem(self) -> &'static str {
        match self {
            Self::Idle => "idle",
            Self::Talking => "talking",
            Self::Loud => "loud",
        }
    }

    pub fn label(self) -> &'static str {
        match self {
            Self::Idle => "Idle",
            Self::Talking => "Talking",
            Self::Loud => "Loud talking",
        }
    }

    pub fn placeholder_color(self) -> Color {
        match self {
            Self::Idle => Color::new(60, 95, 155, 255),
            Self::Talking => Color::new(70, 170, 125, 255),
            Self::Loud => Color::new(230, 105, 65, 255),
        }
    }
}

pub fn rms(samples: &[f32]) -> f32 {
    if samples.is_empty() {
        return 0.0;
    }
    let mean = samples.iter().sum::<f32>() / samples.len() as f32;
    (samples.iter().map(|s| (s - mean).powi(2)).sum::<f32>() / samples.len() as f32).sqrt()
}

pub fn amplitude_to_db(amplitude: f32) -> f32 {
    20.0 * amplitude.max(1e-9).log10()
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum VoiceBand {
    Default,
    Low,
    Mid,
    High,
    Unknown,
}

impl VoiceBand {
    pub const ALL: [Self; 4] = [Self::Default, Self::Low, Self::Mid, Self::High];

    pub fn from_frequency(frequency_hz: Option<f32>) -> Self {
        let frequency = frequency_hz
            .filter(|frequency| frequency.is_finite() && *frequency > 0.0)
            .map(f32::round);
        match frequency {
            Some(frequency) if frequency < 160.0 => Self::Low,
            Some(frequency) if (160.0..=220.0).contains(&frequency) => Self::Default,
            Some(frequency) if frequency > 220.0 && frequency <= 300.0 => Self::Mid,
            Some(frequency) if frequency > 300.0 => Self::High,
            _ => Self::Unknown,
        }
    }

    pub fn label(self) -> &'static str {
        match self {
            Self::Default => "Default",
            Self::Low => "Low",
            Self::Mid => "Mid",
            Self::High => "High",
            Self::Unknown => "Unpitched",
        }
    }

    pub fn cli_name(self) -> &'static str {
        match self {
            Self::Default => "default",
            Self::Low => "low",
            Self::Mid => "mid",
            Self::High => "high",
            Self::Unknown => "unpitched",
        }
    }

    pub fn range_label(self) -> &'static str {
        match self {
            Self::Default => "160-220 Hz",
            Self::Low => "below 160 Hz",
            Self::Mid => "above 220 to 300 Hz",
            Self::High => "above 300 Hz",
            Self::Unknown => "no stable pitch",
        }
    }

    pub fn from_cli_name(name: &str) -> Option<Self> {
        match name.to_ascii_lowercase().as_str() {
            "default" => Some(Self::Default),
            "low" => Some(Self::Low),
            "mid" => Some(Self::Mid),
            "high" => Some(Self::High),
            _ => None,
        }
    }

    pub fn index(self) -> Option<usize> {
        match self {
            Self::Default => Some(0),
            Self::Low => Some(1),
            Self::Mid => Some(2),
            Self::High => Some(3),
            Self::Unknown => None,
        }
    }

    pub fn gain_db(self, default: f32, low: f32, mid: f32, high: f32) -> f32 {
        match self {
            Self::Default => default,
            Self::Low => low,
            Self::Mid => mid,
            Self::High => high,
            Self::Unknown => 0.0,
        }
    }
}

#[derive(Default)]
pub struct VoiceBandTracker {
    pub extra_low_hold_seconds: f32,
    band: Option<VoiceBand>,
    candidate_band: Option<VoiceBand>,
    candidate_elapsed: f32,
    unpitched_elapsed: f32,
}

impl VoiceBandTracker {
    pub fn update(&mut self, frequency_hz: Option<f32>, dt: f32) -> VoiceBand {
        self.update_for_state(frequency_hz, dt, AvatarState::Talking)
    }

    pub fn update_for_state(
        &mut self,
        frequency_hz: Option<f32>,
        dt: f32,
        state: AvatarState,
    ) -> VoiceBand {
        let detected = match (self.band, frequency_hz) {
            (Some(VoiceBand::Low), Some(hz)) if hz.is_finite() && hz > 0.0 && hz < 175.0 => {
                VoiceBand::Low
            }
            (Some(VoiceBand::Default), Some(hz)) if (145.0..=235.0).contains(&hz) => {
                VoiceBand::Default
            }
            (Some(VoiceBand::Mid), Some(hz)) if (205.0..=315.0).contains(&hz) => VoiceBand::Mid,
            (Some(VoiceBand::High), Some(hz)) if hz.is_finite() && hz > 285.0 => VoiceBand::High,
            _ => VoiceBand::from_frequency(frequency_hz),
        };
        if detected != VoiceBand::Unknown {
            self.unpitched_elapsed = 0.0;
            if self.band == Some(detected) {
                self.candidate_band = None;
                self.candidate_elapsed = 0.0;
            } else if self.band.is_none() && detected != VoiceBand::Low {
                self.band = Some(detected);
                self.candidate_band = None;
                self.candidate_elapsed = 0.0;
            } else {
                if self.candidate_band == Some(detected) {
                    self.candidate_elapsed += dt.max(0.0);
                } else {
                    self.candidate_band = Some(detected);
                    self.candidate_elapsed = 0.0;
                }
                let mut confirmation = if detected == VoiceBand::Low {
                    0.75
                } else if state == AvatarState::Loud {
                    0.4
                } else {
                    0.25
                };
                if self.band == Some(VoiceBand::Low) {
                    confirmation += self.extra_low_hold_seconds;
                }
                if self.candidate_elapsed >= confirmation {
                    self.band = Some(detected);
                    self.candidate_band = None;
                    self.candidate_elapsed = 0.0;
                }
            }
        } else {
            self.unpitched_elapsed += dt.max(0.0);
            self.candidate_band = None;
            self.candidate_elapsed = 0.0;
            if self.unpitched_elapsed >= 0.35 {
                self.band = None;
            }
        }
        self.band.unwrap_or(VoiceBand::Unknown)
    }

    pub fn reset(&mut self) {
        *self = Self {
            extra_low_hold_seconds: self.extra_low_hold_seconds,
            ..Self::default()
        };
    }

    pub fn active_for_state(&mut self, state: AvatarState, muted: bool) -> VoiceBand {
        if muted {
            self.reset();
        }
        if muted || state == AvatarState::Idle {
            VoiceBand::Unknown
        } else {
            self.band.unwrap_or(VoiceBand::Unknown)
        }
    }
}

pub fn frequency_adjusted_db(
    db: f32,
    frequency_hz: Option<f32>,
    default_gain_db: f32,
    low_gain_db: f32,
    mid_gain_db: f32,
    high_gain_db: f32,
) -> (f32, VoiceBand, f32) {
    let band = VoiceBand::from_frequency(frequency_hz);
    let gain = band.gain_db(default_gain_db, low_gain_db, mid_gain_db, high_gain_db);
    (db + gain, band, gain)
}

#[derive(Default)]
pub struct VoicePitchTracker {
    frequency_hz: Option<f32>,
    dropout_elapsed: f32,
    confidence: f32,
}

impl VoicePitchTracker {
    pub fn update(&mut self, frequency_hz: Option<f32>, dt: f32) -> Option<f32> {
        let dt = dt.clamp(0.0, 0.1);
        match frequency_hz
            .filter(|frequency| frequency.is_finite() && (50.0..=2_000.0).contains(frequency))
        {
            Some(frequency) => {
                self.dropout_elapsed = 0.0;
                match self.frequency_hz {
                    Some(previous) => {
                        let previous_band = VoiceBand::from_frequency(Some(previous));
                        let next_band = VoiceBand::from_frequency(Some(frequency));
                        if previous_band != next_band {
                            self.confidence = 0.0;
                            self.frequency_hz = Some(frequency);
                        } else {
                            let ratio = frequency / previous;
                            self.confidence = (self.confidence + dt * 12.0).min(1.0);
                            if (0.90..=1.10).contains(&ratio) {
                                self.frequency_hz = Some(previous + (frequency - previous) * 0.35);
                            } else {
                                self.frequency_hz = Some(frequency);
                            }
                        }
                    }
                    None => self.frequency_hz = Some(frequency),
                }
            }
            None => {
                self.dropout_elapsed += dt;
                if self.dropout_elapsed > 0.25 {
                    self.frequency_hz = None;
                    self.confidence = 0.0;
                }
            }
        }
        self.frequency_hz
    }

    pub fn reset(&mut self) {
        *self = Self::default();
    }
}

#[derive(Default)]
pub struct AvatarMotion {
    phase: f32,
    amplitude: f32,
}

impl AvatarMotion {
    pub fn update(&mut self, state: AvatarState, dt: f32, strength: f32) -> f32 {
        let dt = dt.clamp(0.0, 0.1);
        let (height, frequency) = match state {
            AvatarState::Idle => (3.0, 0.65),
            AvatarState::Talking => (16.0, 3.0),
            AvatarState::Loud => (30.0, 4.5),
        };
        self.phase = (self.phase + dt * frequency * std::f32::consts::TAU) % std::f32::consts::TAU;
        let target = height * strength.clamp(0.0, 2.0);
        self.amplitude += (target - self.amplitude) * (1.0 - (-14.0 * dt).exp());
        -self.amplitude * (0.5 - 0.5 * self.phase.cos())
    }
}

pub struct VoiceState {
    pub gate_db: f32,
    pub loud_delta_db: f32,
    state: AvatarState,
    smoothed_db: Option<f32>,
    loud_elapsed: f32,
}

const LOUD_CONFIRMATION_SECONDS: f32 = 1.0;

impl Default for VoiceState {
    fn default() -> Self {
        Self {
            gate_db: -45.0,
            loud_delta_db: 24.0,
            state: AvatarState::Idle,
            smoothed_db: None,
            loud_elapsed: 0.0,
        }
    }
}

impl VoiceState {
    pub fn current(&self) -> AvatarState {
        self.state
    }

    pub fn update(&mut self, db: f32, dt: f32) -> AvatarState {
        // Smooth in decibels to avoid switching frames on brief pauses and plosives.
        let previous = self.smoothed_db.unwrap_or(db);
        let rate = if db > previous { 20.0 } else { 8.0 };
        let level = previous + (db - previous) * (1.0 - (-rate * dt.max(0.0)).exp());
        self.smoothed_db = Some(level);
        let loud_threshold = self.gate_db + self.loud_delta_db;
        let elapsed = dt.clamp(0.0, 0.1);
        if self.state == AvatarState::Talking && level >= loud_threshold {
            if db >= loud_threshold {
                self.loud_elapsed += elapsed;
            } else {
                // A short dip between syllables costs time without erasing the preceding syllable.
                self.loud_elapsed = (self.loud_elapsed - elapsed).max(0.0);
            }
        } else {
            self.loud_elapsed = 0.0;
        }
        self.state = match self.state {
            AvatarState::Idle if level >= self.gate_db + 4.0 => AvatarState::Talking,
            AvatarState::Talking if self.loud_elapsed >= LOUD_CONFIRMATION_SECONDS => {
                AvatarState::Loud
            }
            AvatarState::Talking if level < self.gate_db => AvatarState::Idle,
            AvatarState::Loud if level < self.gate_db + self.loud_delta_db - 4.0 => {
                AvatarState::Talking
            }
            state => state,
        };
        self.state
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn confirm_low_band(tracker: &mut VoiceBandTracker, dt: f32) {
        for _ in 0..(1.0 / dt).ceil() as usize {
            tracker.update(Some(120.0), dt);
        }
    }

    fn settle(voice: &mut VoiceState, db: f32) -> AvatarState {
        let mut state = AvatarState::Idle;
        for _ in 0..90 {
            state = voice.update(db, 1.0 / 60.0);
        }
        state
    }

    #[test]
    fn short_loud_peaks_do_not_skip_the_talking_pose() {
        let mut voice = VoiceState::default();
        assert_eq!(voice.update(-5.0, 1.0 / 60.0), AvatarState::Talking);
        for _ in 0..6 {
            assert_eq!(voice.update(-5.0, 1.0 / 60.0), AvatarState::Talking);
        }
        for _ in 0..12 {
            assert_ne!(voice.update(-35.0, 1.0 / 60.0), AvatarState::Loud);
        }
        for _ in 0..6 {
            assert_eq!(voice.update(-5.0, 1.0 / 60.0), AvatarState::Talking);
        }
        assert_eq!(settle(&mut voice, -5.0), AvatarState::Loud);
    }

    #[test]
    fn loud_entry_requires_sustained_input_at_different_frame_rates() {
        for fps in [30, 60, 120] {
            let mut voice = VoiceState::default();
            let dt = 1.0 / fps as f32;
            assert_eq!(voice.update(-5.0, dt), AvatarState::Talking);
            for _ in 0..fps - 1 {
                assert_eq!(voice.update(-5.0, dt), AvatarState::Talking);
            }
            for _ in 0..3 {
                voice.update(-5.0, dt);
            }
            assert_eq!(voice.current(), AvatarState::Loud);
        }
    }

    #[test]
    fn default_loud_confirmation_requires_sustained_input() {
        let mut voice = VoiceState::default();
        assert_eq!(voice.update(-5.0, 0.05), AvatarState::Talking);
        for _ in 0..17 {
            assert_eq!(voice.update(-5.0, 0.05), AvatarState::Talking);
        }
        for _ in 0..5 {
            voice.update(-5.0, 0.05);
        }
        assert_eq!(voice.current(), AvatarState::Loud);
    }

    #[test]
    fn low_pitch_does_not_bypass_loud_confirmation_while_band_is_unknown() {
        let mut tracker = VoiceBandTracker::default();
        let mut voice = VoiceState::default();
        for _ in 0..19 {
            let pitch = Some(100.0);
            tracker.update(pitch, 0.05);
            assert_eq!(voice.update(-5.0, 0.05), AvatarState::Talking);
        }
        for _ in 0..5 {
            voice.update(-5.0, 0.05);
        }
        assert_eq!(voice.current(), AvatarState::Loud);
    }

    #[test]
    fn a_brief_syllable_dip_does_not_restart_loud_entry() {
        let mut voice = VoiceState::default();
        let dt = 0.02;
        settle(&mut voice, -30.0);
        for _ in 0..35 {
            assert_eq!(voice.update(-12.0, dt), AvatarState::Talking);
        }
        assert_eq!(voice.update(-25.0, dt), AvatarState::Talking);
        for _ in 0..15 {
            assert_eq!(voice.update(-12.0, dt), AvatarState::Talking);
        }
        for _ in 0..3 {
            voice.update(-12.0, dt);
        }
        assert_eq!(voice.current(), AvatarState::Loud);
    }

    #[test]
    fn a_stalled_frame_cannot_instantly_trigger_loud() {
        let mut voice = VoiceState::default();
        voice.update(-5.0, 1.0 / 60.0);
        assert_eq!(voice.update(-5.0, 2.0), AvatarState::Talking);
        assert_eq!(voice.update(-5.0, -1.0), AvatarState::Talking);
    }

    #[test]
    fn motion_bounces_in_all_states_without_exceeding_headroom() {
        for state in AvatarState::ALL {
            let mut motion = AvatarMotion::default();
            let mut highest = 0.0_f32;
            for _ in 0..600 {
                let offset = motion.update(state, 1.0 / 60.0, 1.0);
                assert!((-30.0..=0.0).contains(&offset));
                highest = highest.min(offset);
            }
            let expected = [3.0, 16.0, 30.0][state.index()];
            assert!(highest < -expected * 0.9);
        }
    }

    #[test]
    fn motion_can_be_disabled_and_ignores_negative_time() {
        let mut motion = AvatarMotion::default();
        assert_eq!(motion.update(AvatarState::Loud, 1.0, 0.0), 0.0);
        assert_eq!(motion.update(AvatarState::Loud, -1.0, 1.0), 0.0);
    }

    #[test]
    fn rms_of_silence_and_constant_signal() {
        assert_eq!(rms(&[]), 0.0);
        assert_eq!(rms(&[0.5, -0.5]), 0.5);
        assert_eq!(rms(&[0.5, 0.5]), 0.0);
    }

    #[test]
    fn pitch_tracking_holds_dropouts_and_smooths_changes() {
        let mut tracker = VoicePitchTracker::default();
        assert_eq!(tracker.update(Some(218.0), 0.05), Some(218.0));
        assert_eq!(tracker.update(Some(220.0), 0.05), Some(218.7));
        assert_eq!(tracker.update(None, 0.1), Some(218.7));
        assert_eq!(tracker.update(None, 0.1), Some(218.7));
        assert_eq!(tracker.update(None, 0.1), None);

        let mut stable = VoicePitchTracker::default();
        stable.update(Some(218.0), 0.05);
        assert_eq!(stable.update(Some(440.0), 0.05), Some(440.0));
        assert!((stable.update(Some(440.0), 0.05).unwrap() - 440.0).abs() < 20.0);
    }

    #[test]
    fn voice_switches_between_all_three_states() {
        let mut voice = VoiceState::default();
        assert_eq!(voice.update(-90.0, 1.0), AvatarState::Idle);
        assert_eq!(voice.update(-35.0, 1.0), AvatarState::Talking);
        assert_eq!(settle(&mut voice, -10.0), AvatarState::Loud);
        assert_eq!(voice.update(-26.0, 1.0), AvatarState::Talking);
        assert_eq!(voice.update(-50.0, 1.0), AvatarState::Idle);
    }

    #[test]
    fn hysteresis_prevents_threshold_flicker() {
        let mut voice = VoiceState::default();
        voice.update(-35.0, 1.0);
        assert_eq!(voice.update(-43.0, 1.0), AvatarState::Talking);
        settle(&mut voice, -10.0);
        assert_eq!(voice.update(-23.0, 1.0), AvatarState::Loud);
    }

    #[test]
    fn loud_sensitivity_can_be_adjusted_independently() {
        let mut voice = VoiceState {
            loud_delta_db: 12.0,
            ..Default::default()
        };
        assert_eq!(settle(&mut voice, -32.0), AvatarState::Loud);
        assert_eq!(voice.update(-36.0, 1.0), AvatarState::Loud);
        assert_eq!(voice.update(-39.0, 1.0), AvatarState::Talking);
    }

    #[test]
    fn expanded_gate_and_loud_thresholds_control_pose_transitions() {
        let mut quiet = VoiceState {
            gate_db: -120.0,
            loud_delta_db: 4.0,
            ..Default::default()
        };
        assert_eq!(settle(&mut quiet, -115.0), AvatarState::Loud);
        assert_eq!(settle(&mut quiet, -130.0), AvatarState::Idle);

        let mut loud = VoiceState {
            gate_db: -120.0,
            loud_delta_db: 120.0,
            ..Default::default()
        };
        assert_eq!(settle(&mut loud, -1.0), AvatarState::Talking);
        assert_eq!(settle(&mut loud, 1.0), AvatarState::Loud);

        let mut high_gate = VoiceState {
            gate_db: 0.0,
            ..Default::default()
        };
        assert_eq!(settle(&mut high_gate, 3.0), AvatarState::Idle);
        assert_eq!(settle(&mut high_gate, 5.0), AvatarState::Talking);
    }

    #[test]
    fn gate_adjustment_changes_sensitivity() {
        let mut voice = VoiceState {
            gate_db: -30.0,
            ..Default::default()
        };
        assert_eq!(voice.update(-35.0, 1.0), AvatarState::Idle);
        voice.gate_db = -45.0;
        assert_eq!(voice.update(-35.0, 1.0), AvatarState::Talking);
    }

    #[test]
    fn voice_frequency_bands_apply_independent_gain() {
        for (frequency, expected) in [
            (159.0, VoiceBand::Low),
            (160.0, VoiceBand::Default),
            (220.0, VoiceBand::Default),
            (220.376, VoiceBand::Default),
            (221.0, VoiceBand::Mid),
            (300.0, VoiceBand::Mid),
            (301.0, VoiceBand::High),
        ] {
            assert_eq!(VoiceBand::from_frequency(Some(frequency)), expected);
        }
        assert_eq!(VoiceBand::from_frequency(Some(0.0)), VoiceBand::Unknown);
        assert_eq!(
            VoiceBand::from_frequency(Some(f32::NAN)),
            VoiceBand::Unknown
        );
        assert_eq!(VoiceBand::from_frequency(None), VoiceBand::Unknown);
        assert_eq!(
            frequency_adjusted_db(-30.0, Some(125.0), 2.0, 6.0, 0.0, -4.0),
            (-24.0, VoiceBand::Low, 6.0)
        );
        assert_eq!(
            frequency_adjusted_db(-30.0, Some(180.0), 2.0, 6.0, 0.0, -4.0),
            (-28.0, VoiceBand::Default, 2.0)
        );
        assert_eq!(
            frequency_adjusted_db(-30.0, Some(440.0), 2.0, 6.0, 0.0, -4.0),
            (-34.0, VoiceBand::High, -4.0)
        );
        assert_eq!(
            frequency_adjusted_db(-30.0, None, 2.0, 6.0, 0.0, -4.0),
            (-30.0, VoiceBand::Unknown, 0.0)
        );
    }

    #[test]
    fn band_changes_ignore_pitch_jitter_until_a_new_band_is_sustained() {
        let mut tracker = VoiceBandTracker::default();
        assert_eq!(tracker.update(Some(150.0), 0.05), VoiceBand::Unknown);
        confirm_low_band(&mut tracker, 0.05);
        assert_eq!(tracker.update(Some(150.0), 0.05), VoiceBand::Low);

        for hz in [160.0, 178.0, 158.0, 172.0] {
            assert_eq!(tracker.update(Some(hz), 0.05), VoiceBand::Low);
        }
        assert_eq!(tracker.update(Some(180.0), 0.05), VoiceBand::Low);
        assert_eq!(tracker.update(Some(180.0), 0.05), VoiceBand::Low);
        assert_eq!(tracker.update(Some(180.0), 0.05), VoiceBand::Low);
        assert_eq!(tracker.update(Some(180.0), 0.05), VoiceBand::Low);
        assert_eq!(tracker.update(Some(180.0), 0.05), VoiceBand::Low);
        assert_eq!(tracker.update(Some(180.0), 0.05), VoiceBand::Default);

        for hz in [220.0, 230.0, 235.0] {
            assert_eq!(tracker.update(Some(hz), 0.05), VoiceBand::Default);
        }
        for _ in 0..6 {
            tracker.update(Some(240.0), 0.05);
        }
        assert_eq!(tracker.update(Some(240.0), 0.05), VoiceBand::Mid);
        for hz in [299.0, 310.0, 301.0, 314.0] {
            assert_eq!(tracker.update(Some(hz), 0.05), VoiceBand::Mid);
        }
    }

    #[test]
    fn low_band_requires_longer_confirmation_than_other_bands() {
        let mut tracker = VoiceBandTracker::default();
        assert_eq!(tracker.update(Some(220.0), 0.05), VoiceBand::Default);

        for _ in 0..8 {
            assert_eq!(tracker.update(Some(120.0), 0.05), VoiceBand::Default);
        }
        for _ in 0..20 {
            tracker.update(Some(120.0), 0.05);
        }
        assert_eq!(
            tracker.active_for_state(AvatarState::Talking, false),
            VoiceBand::Low
        );
    }

    #[test]
    fn low_gain_changes_whether_low_voice_reaches_talking() {
        let mut quiet_gain = VoiceState::default();
        assert_eq!(quiet_gain.update(-52.0, 1.0 / 60.0), AvatarState::Idle);

        let mut boosted = VoiceState::default();
        let base_db = -52.0;
        let boosted_db = base_db + VoiceBand::Low.gain_db(0.0, 12.0, 0.0, 0.0);
        assert_eq!(boosted.update(boosted_db, 1.0 / 60.0), AvatarState::Talking);
    }

    #[test]
    fn low_reaches_loud_even_with_negative_gain_and_boundary_drift() {
        let mut tracker = VoiceBandTracker::default();
        let mut voice = VoiceState::default();
        for hz in [155.0, 174.9] {
            for _ in 0..90 {
                let band = tracker.update_for_state(Some(hz), 1.0 / 60.0, voice.current());
                let state = voice.update(-1.0 + band.gain_db(0.0, -18.0, 0.0, 0.0), 1.0 / 60.0);
                let active_band = tracker.active_for_state(state, false);
                if band != VoiceBand::Unknown {
                    assert_eq!(active_band, VoiceBand::Low);
                }
            }
            assert_eq!(voice.current(), AvatarState::Loud);
        }
        for (hz, expected) in [(175.0, VoiceBand::Default), (400.0, VoiceBand::High)] {
            for _ in 0..30 {
                tracker.update_for_state(Some(hz), 1.0 / 60.0, voice.current());
            }
            let band = tracker.active_for_state(voice.current(), false);
            assert_eq!(band, expected);
        }
    }

    #[test]
    fn extra_hold_delays_only_exiting_low() {
        let mut tracker = VoiceBandTracker::default();
        tracker.extra_low_hold_seconds = 0.5;
        confirm_low_band(&mut tracker, 0.05);
        for _ in 0..15 {
            assert_eq!(tracker.update(Some(180.0), 0.05), VoiceBand::Low);
        }
        assert_eq!(tracker.update(Some(180.0), 0.05), VoiceBand::Default);
        for _ in 0..6 {
            tracker.update(Some(400.0), 0.05);
        }
        assert_eq!(
            tracker.active_for_state(AvatarState::Talking, false),
            VoiceBand::High
        );
    }

    #[test]
    fn loud_ignores_brief_pitch_jitter_but_follows_sustained_high_pitch() {
        let mut tracker = VoiceBandTracker::default();
        confirm_low_band(&mut tracker, 0.05);
        assert_eq!(
            tracker.update_for_state(Some(120.0), 0.05, AvatarState::Talking),
            VoiceBand::Low
        );
        assert_eq!(
            tracker.update_for_state(Some(220.0), 0.05, AvatarState::Talking),
            VoiceBand::Low
        );

        assert_eq!(
            tracker.update_for_state(Some(120.0), 0.05, AvatarState::Loud),
            VoiceBand::Low
        );
        for _ in 0..3 {
            assert_eq!(
                tracker.update_for_state(Some(220.0), 0.05, AvatarState::Loud),
                VoiceBand::Low
            );
        }
        assert_eq!(
            tracker.update_for_state(Some(120.0), 0.05, AvatarState::Loud),
            VoiceBand::Low
        );
        for _ in 0..10 {
            tracker.update_for_state(Some(400.0), 0.05, AvatarState::Loud);
        }
        assert_eq!(
            tracker.active_for_state(AvatarState::Loud, false),
            VoiceBand::High
        );
    }

    #[test]
    fn pitch_dropouts_keep_the_same_gain_briefly_then_expire() {
        for (frequency, band, gain) in [
            (180.0, VoiceBand::Default, -3.0),
            (120.0, VoiceBand::Low, 6.0),
            (260.0, VoiceBand::Mid, 0.0),
            (440.0, VoiceBand::High, 12.0),
        ] {
            let mut tracker = VoiceBandTracker::default();
            if band == VoiceBand::Low {
                confirm_low_band(&mut tracker, 0.05);
            } else {
                assert_eq!(tracker.update(Some(frequency), 0.1), band);
            }
            assert_eq!(tracker.update(None, 0.1), band);
            assert_eq!(
                tracker.update(None, 0.1).gain_db(-3.0, 6.0, 0.0, 12.0),
                gain
            );
            assert_eq!(tracker.update(None, 0.36), VoiceBand::Unknown);
            if band == VoiceBand::Low {
                assert_eq!(tracker.update(Some(frequency), 0.1), VoiceBand::Unknown);
                confirm_low_band(&mut tracker, 0.05);
            } else {
                assert_eq!(tracker.update(Some(frequency), 0.1), band);
            }
            tracker.reset();
            assert_eq!(tracker.update(None, 0.01), VoiceBand::Unknown);
        }
    }

    #[test]
    fn idle_and_mute_restore_global_artwork_and_animation() {
        let mut tracker = VoiceBandTracker::default();
        confirm_low_band(&mut tracker, 0.05);
        assert_eq!(tracker.update(Some(120.0), 0.1), VoiceBand::Low);
        assert_eq!(
            tracker.active_for_state(AvatarState::Talking, false),
            VoiceBand::Low
        );
        assert_eq!(
            tracker.active_for_state(AvatarState::Idle, false),
            VoiceBand::Unknown
        );
        assert_eq!(tracker.update(None, 0.01), VoiceBand::Low);
        tracker.update(Some(440.0), 0.1);
        assert_eq!(
            tracker.active_for_state(AvatarState::Loud, true),
            VoiceBand::Unknown
        );
        assert_eq!(tracker.update(None, 0.01), VoiceBand::Unknown);
    }

    #[test]
    fn loud_voice_preserves_band_gain_across_short_pitch_dropouts() {
        let mut tracker = VoiceBandTracker::default();
        let mut voice = VoiceState::default();
        confirm_low_band(&mut tracker, 1.0 / 60.0);
        for frame in 0..60 {
            let pitch = if frame % 12 < 6 { Some(120.0) } else { None };
            let band = tracker.update(pitch, 1.0 / 60.0);
            assert_eq!(band, VoiceBand::Low);
            voice.update(-25.0 + band.gain_db(0.0, 8.0, 0.0, 0.0), 1.0 / 60.0);
        }
        assert_eq!(settle(&mut voice, -17.0), AvatarState::Loud);
        assert_eq!(settle(&mut voice, -90.0), AvatarState::Idle);
        tracker.reset();
        assert_eq!(tracker.update(None, 1.0 / 60.0), VoiceBand::Unknown);
    }

    #[test]
    fn pitch_band_is_detected_for_quiet_and_loud_input() {
        let sample_rate = 48_000.0;
        for (frequency, expected) in [
            (120.0, VoiceBand::Low),
            (180.0, VoiceBand::Default),
            (260.0, VoiceBand::Mid),
            (440.0, VoiceBand::High),
        ] {
            for amplitude in [0.02_f32, 0.9, 1.8] {
                let samples: Vec<f32> = (0..2048)
                    .map(|index| {
                        ((index as f32 * frequency * std::f32::consts::TAU / sample_rate).sin()
                            * amplitude)
                            .clamp(-1.0, 1.0)
                    })
                    .collect();
                let analysis = crate::analysis::try_analyze_samples(&samples, sample_rate).unwrap();
                assert_eq!(VoiceBand::from_frequency(analysis.fundamental_hz), expected);
            }
        }
    }
}
