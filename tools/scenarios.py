"""Escenarios sinteticos para validar el motor de HeartGuard."""
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)

from engine import Detector, GuardConfig, Motion, STILL, WALKING, MOVING  # noqa: E402


def _normal(t):
    return 78 + (3 if t % 7 == 0 else 0), WALKING


def _fell(t):
    if t < 20:
        return 78, WALKING
    if t < 26:                        # el reloj se desliza y golpea el suelo
        m = Motion(0.11, 0.42, 1.10, 0.95 if t < 22 else 0.30)
        return None, m
    return None, STILL                # el reloj quieto sobre la mesa


def _arrest_still(t):
    if t < 10:
        return 82, STILL
    return None, STILL


def _arrest_fall(t):
    if t < 10:
        return 82, STILL
    if t < 14:                        # caida: impacto y movimiento del cuerpo
        return None, MOVING
    return None, STILL


def _removed(t):
    if t < 30:
        return 74, WALKING
    if t < 45:
        return None, WALKING
    if t < 52:
        return None, STILL
    return 76, STILL


def _responds(t):
    if t < 10:
        return 82, STILL
    if t < 30:
        return None, STILL
    if t < 34:                        # el usuario se mueve al notar los hapticos
        return None, WALKING
    return None, STILL


def _never_worn(t):
    return None, STILL


def build_scenarios():
    return [
        {
            "id": 1, "name": "Dia normal (caminando con pulso)",
            "signals": _normal, "duration": 120,
            "expect": {"alert": None, "dispatch": None, "final": "monitoring"},
            "why": "El filtro no debe molestar con pulso normal y movimiento.",
        },
        {
            "id": 2, "name": "El reloj se cae de la muñeca",
            "signals": _fell, "duration": 200,
            "expect": {"alert_min_delay": 60, "dispatch_min_delay": 60},
            "why": "Sin pulso + movimiento = reloj suelto: no se dispara nada mientras se mueve.",
        },
        {
            "id": 3, "name": "Paro cardiaco con la persona inmovil",
            "signals": _arrest_still, "duration": 140,
            "expect": {"alert_delay": 18, "dispatch_delay": 53},
            "why": "Sin pulso + inmovilidad absoluta = protocolo completo.",
        },
        {
            "id": 4, "name": "Paro cardiaco con caida",
            "signals": _arrest_fall, "duration": 200,
            "expect": {"alert_min_delay": 60, "dispatch_min_delay": 60},
            "why": "Tras un impacto se exige mas inmovilidad antes de escalar.",
        },
        {
            "id": 5, "name": "El usuario se quita el reloj",
            "signals": _removed, "duration": 120,
            "expect": {"alert": None, "dispatch": None, "final": "resolved"},
            "why": "Si vuelve el pulso, el evento se resuelve sin llamar.",
        },
        {
            "id": 6, "name": "El usuario responde a los hapticos",
            "signals": _responds, "duration": 90,
            "expect": {"alert_delay": 18, "dispatch": None, "final": "cancelled"},
            "why": "Movimiento durante la etapa 1 = el usuario esta bien: se cancela y no se rearma.",
        },
        {
            "id": 7, "name": "El reloj nunca estuvo en la muñeca",
            "signals": _never_worn, "duration": 90,
            "expect": {"alert": None, "dispatch": None, "final": "monitoring"},
            "why": "Sin un pulso previo reciente no se puede concluir nada.",
        },
    ]


def run_scenario(scenario):
    det = Detector(GuardConfig())
    timeline = []
    events = []
    alert_time = None
    dispatch_time = None
    pulse_loss_time = None
    last_phase = None

    for t in range(0, scenario["duration"] + 1):
        pulse, motion = scenario["signals"](t)
        if pulse is None and pulse_loss_time is None:
            pulse_loss_time = float(t)
        out = det.update(pulse, motion, float(t))
        timeline.append((t, out["phase"]))
        if out["transitioned"]:
            events.append({"t": t, "phase": out["phase"], "reason": out["reason"]})
        if alert_time is None and out["phase"] == "hapticPrompt":
            alert_time = float(t)
        if dispatch_time is None and out["phase"] == "dispatching":
            dispatch_time = float(t)
        last_phase = out["phase"]

    return {
        "timeline": timeline,
        "events": events,
        "alert_time": alert_time,
        "dispatch_time": dispatch_time,
        "pulse_loss_time": pulse_loss_time,
        "final_phase": last_phase,
    }


def check(scenario, result):
    exp = scenario["expect"]
    problems = []
    al, dp, pl = result["alert_time"], result["dispatch_time"], result["pulse_loss_time"]

    def delay(value):
        return None if (value is None or pl is None) else value - pl

    if "alert" in exp:
        if exp["alert"] is None and al is not None:
            problems.append("se activo la alerta (t=%s)" % al)
        if exp["alert"] is not None and al is None:
            problems.append("no se activo la alerta")
    if "dispatch" in exp:
        if exp["dispatch"] is None and dp is not None:
            problems.append("se llamo a emergencias (t=%s)" % dp)
        if exp["dispatch"] is not None and dp is None:
            problems.append("no se llamo a emergencias")
    if "alert_delay" in exp:
        d = delay(al)
        if d is None or abs(d - exp["alert_delay"]) > 1.5:
            problems.append("aviso a los %s s (esperado %s)" % (d, exp["alert_delay"]))
    if "dispatch_delay" in exp:
        d = delay(dp)
        if d is None or abs(d - exp["dispatch_delay"]) > 1.5:
            problems.append("llamada a los %s s (esperado %s)" % (d, exp["dispatch_delay"]))
    if "alert_min_delay" in exp:
        d = delay(al)
        if d is None or d < exp["alert_min_delay"]:
            problems.append("alerta a los %s s, menos de %s s" % (d, exp["alert_min_delay"]))
    if "dispatch_min_delay" in exp:
        d = delay(dp)
        if d is None or d < exp["dispatch_min_delay"]:
            problems.append("llamada a los %s s, menos de %s s" % (d, exp["dispatch_min_delay"]))
    if "final" in exp and result["final_phase"] != exp["final"]:
        problems.append("fase final %s (esperado %s)" % (result["final_phase"], exp["final"]))
    return problems
