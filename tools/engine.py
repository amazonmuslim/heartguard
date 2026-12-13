"""Port 1:1 de LossOfPulseDetector.swift (HeartGuardCore).

Sirve para validar la maquina de estados en un PC, sin necesidad de compilar
para watchOS. Los valores por defecto son identicos a los de la app.
"""
from dataclasses import dataclass, field


@dataclass
class GuardConfig:
    loss_of_pulse_confirm_seconds: float = 10.0
    wear_window_seconds: float = 300.0
    movement_activity_threshold: float = 0.030
    movement_peak_to_peak_threshold: float = 0.120
    rotation_threshold: float = 0.400
    stillness_activity_threshold: float = 0.010
    stillness_peak_to_peak_threshold: float = 0.040
    stillness_rotation_threshold: float = 0.150
    stillness_confirm_seconds: float = 10.0
    drop_impulse_threshold: float = 0.450
    detached_stillness_seconds: float = 60.0
    response_motion_threshold: float = 0.020
    haptic_prompt_seconds: float = 15.0
    final_warning_seconds: float = 20.0
    call_after_detected_drop: bool = False


@dataclass
class Motion:
    activity_energy: float = 0.0
    peak_to_peak: float = 0.0
    rotation_magnitude: float = 0.0
    max_impulse: float = 0.0


STILL = Motion(0.001, 0.004, 0.010, 0.010)
WALKING = Motion(0.055, 0.180, 0.500, 0.300)
MOVING = Motion(0.120, 0.400, 1.200, 0.900)


class Detector:
    """Maquina de estados equivalente a la de Swift."""

    def __init__(self, config: GuardConfig = None):
        self.config = config or GuardConfig()
        self.phase = "idle"
        self.last_pulse_at = None
        self.last_update_at = None
        self.no_pulse_duration = 0.0
        self.stillness_duration = 0.0
        self.moving_duration = 0.0
        self.drop_impact_detected = False
        self.max_impulse_since_pulse = 0.0
        self.last_reason = ""
        self.stage_started_at = None

    # -- utilidades -------------------------------------------------------
    def _delta(self, t):
        if self.last_update_at is None:
            self.last_update_at = t
            return 0.0
        dt = max(0.0, min(t - self.last_update_at, 5.0))
        self.last_update_at = t
        return dt

    def _elapsed_stage(self, t):
        if self.stage_started_at is None:
            return 0.0
        return t - self.stage_started_at

    def _is_moving(self, m):
        return (m.activity_energy >= self.config.movement_activity_threshold
                or m.peak_to_peak >= self.config.movement_peak_to_peak_threshold
                or m.rotation_magnitude >= self.config.rotation_threshold)

    def _is_still(self, m):
        return (m.activity_energy <= self.config.stillness_activity_threshold
                and m.peak_to_peak <= self.config.stillness_peak_to_peak_threshold
                and m.rotation_magnitude <= self.config.stillness_rotation_threshold)

    def _is_responsive(self, m):
        return (m.activity_energy >= self.config.response_motion_threshold
                or m.rotation_magnitude >= self.config.rotation_threshold)

    def _transition(self, new_phase, previous, t, reason):
        self.phase = new_phase
        self.last_reason = reason
        if new_phase in ("hapticPrompt", "finalWarning"):
            self.stage_started_at = t
        if new_phase in ("monitoring", "resolved"):
            self.no_pulse_duration = 0.0
            self.stillness_duration = 0.0
            self.moving_duration = 0.0
            self.drop_impact_detected = False
        return {"phase": new_phase, "previous": previous, "transitioned": True, "reason": reason}

    # -- bucle principal --------------------------------------------------
    def update(self, pulse, motion, t):
        """pulse: bpm (float) o None. motion: Motion. t: segundos."""
        previous = self.phase
        dt = self._delta(t)

        # El impulso de una caida puede ocurrir mucho antes de que se confirme la
        # perdida de pulso, asi que se acumula desde la ultima lectura con pulso.
        self.max_impulse_since_pulse = max(self.max_impulse_since_pulse, motion.max_impulse)

        # Etapas de alerta en curso.
        if self.phase == "hapticPrompt":
            if pulse is not None and pulse > 0:
                self.last_pulse_at = t
                return self._transition("cancelled", previous, t, "pulse-restored")
            if self._is_responsive(motion):
                return self._transition("cancelled", previous, t, "user-response")
            if self._elapsed_stage(t) >= self.config.haptic_prompt_seconds:
                self.stage_started_at = t
                return self._transition("finalWarning", previous, t, "stage-final-warning")
            return {"phase": self.phase, "previous": previous, "transitioned": False, "reason": "haptic-prompt"}

        if self.phase == "finalWarning":
            if pulse is not None and pulse > 0:
                self.last_pulse_at = t
                return self._transition("cancelled", previous, t, "pulse-restored")
            if self._elapsed_stage(t) >= self.config.final_warning_seconds:
                self.stage_started_at = t
                return self._transition("dispatching", previous, t, "stage-dispatch")
            return {"phase": self.phase, "previous": previous, "transitioned": False, "reason": "final-warning"}

        if self.phase == "dispatching":
            return {"phase": self.phase, "previous": previous, "transitioned": False, "reason": "dispatching"}

        # Vigilancia normal.
        if pulse is not None and pulse > 0:
            self.last_pulse_at = t
            self.no_pulse_duration = 0.0
            self.stillness_duration = 0.0
            self.moving_duration = 0.0
            self.drop_impact_detected = False
            self.max_impulse_since_pulse = 0.0
            if self.phase in ("watchDetached", "pulselessStill"):
                return self._transition("resolved", previous, t, "pulse-restored")
            if self.phase == "idle":
                return self._transition("monitoring", previous, t, "monitoring")
            return {"phase": self.phase, "previous": previous, "transitioned": False, "reason": "pulse-ok"}

        # Tras una cancelacion el protocolo queda desarmado: hace falta un pulso
        # nuevo para volver a vigilar una perdida de pulso.
        if self.phase == "cancelled":
            return {"phase": self.phase, "previous": previous, "transitioned": False, "reason": "disarmed"}

        # Ausencia de pulso.
        self.no_pulse_duration += dt

        if self.last_pulse_at is None or (t - self.last_pulse_at) > self.config.wear_window_seconds:
            self.stillness_duration = 0.0
            self.moving_duration = 0.0
            self.drop_impact_detected = False
            self.max_impulse_since_pulse = 0.0
            if self.phase != "monitoring":
                return self._transition("monitoring", previous, t, "not-worn")
            return {"phase": self.phase, "previous": previous, "transitioned": False, "reason": "not-worn"}

        if self.no_pulse_duration < self.config.loss_of_pulse_confirm_seconds:
            if self.phase in ("watchDetached", "pulselessStill"):
                return self._transition("monitoring", previous, t, "confirming-loss")
            if self.phase == "idle":
                return self._transition("monitoring", previous, t, "monitoring")
            return {"phase": self.phase, "previous": previous, "transitioned": False, "reason": "confirming-loss"}

        if self.max_impulse_since_pulse >= self.config.drop_impulse_threshold:
            self.drop_impact_detected = True

        # Filtro multimodal.
        if self._is_moving(motion):
            self.moving_duration += dt
            self.stillness_duration = 0.0
            if self.phase != "watchDetached":
                return self._transition("watchDetached", previous, t, "watch-loose-or-fallen")
            return {"phase": self.phase, "previous": previous, "transitioned": False, "reason": "watch-loose-or-fallen"}

        if self._is_still(motion):
            self.moving_duration = 0.0
            self.stillness_duration += dt
            required = (self.config.detached_stillness_seconds
                        if self.drop_impact_detected and not self.config.call_after_detected_drop
                        else self.config.stillness_confirm_seconds)
            if self.stillness_duration >= required:
                self.stage_started_at = t
                self.phase = "hapticPrompt"
                reason = "stillness-confirmed-after-drop" if self.drop_impact_detected else "stillness-confirmed"
                self.last_reason = reason
                return {"phase": "hapticPrompt", "previous": previous, "transitioned": True, "reason": reason}
            return {"phase": self.phase, "previous": previous, "transitioned": False, "reason": "stillness-accumulating"}

        self.moving_duration += dt
        self.stillness_duration = 0.0
        if self.phase != "watchDetached":
            return self._transition("watchDetached", previous, t, "ambiguous-motion")
        return {"phase": self.phase, "previous": previous, "transitioned": False, "reason": "ambiguous-motion"}

    def cancel(self, t=0.0, reason="user-cancel"):
        previous = self.phase
        if self.phase in ("hapticPrompt", "finalWarning", "dispatching", "pulselessStill"):
            self.stage_started_at = None
            return self._transition("cancelled", previous, t, reason)
        return {"phase": self.phase, "previous": previous, "transitioned": False, "reason": "cancel-noop"}
