"""Generacion del informe y del grafico SVG de la simulacion."""
import os

PHASE_COLORS = {
    "idle": "#616161", "monitoring": "#2e7d32", "watchDetached": "#f9a825",
    "hapticPrompt": "#ef6c00", "finalWarning": "#d32f2f", "dispatching": "#8e0000",
    "resolved": "#1565c0", "cancelled": "#6a1b9a", "pulselessStill": "#5d4037",
}


def build_svg(results):
    width, row_h, left = 1180, 40, 250
    height = 60 + row_h * len(results)
    parts = ['<svg xmlns="http://www.w3.org/2000/svg" width="%d" height="%d" viewBox="0 0 %d %d">'
             % (width, height, width, height),
             '<rect width="%d" height="%d" fill="#ffffff"/>' % (width, height),
             '<style>text{font-family:Segoe UI,Roboto,Helvetica,Arial,sans-serif}</style>',
             '<text x="16" y="30" font-size="17" font-weight="600">'
             'HeartGuard - linea de tiempo de los escenarios</text>']
    for i, item in enumerate(results):
        scenario, result = item
        y = 60 + i * row_h
        parts.append('<text x="16" y="%d" font-size="12">%d. %s</text>'
                     % (y + 16, scenario["id"], scenario["name"]))
        seg_start = None
        seg_phase = None
        for (t, phase) in result["timeline"] + [(scenario["duration"] + 1, None)]:
            if phase != seg_phase:
                if seg_phase is not None and seg_start is not None:
                    x0 = left + seg_start * 4
                    x1 = left + t * 4
                    parts.append('<rect x="%.1f" y="%d" width="%.1f" height="20" fill="%s"/>'
                                 % (x0, y, max(1.0, x1 - x0), PHASE_COLORS.get(seg_phase, "#999")))
                seg_start = t
                seg_phase = phase
        if result["alert_time"] is not None:
            x = left + result["alert_time"] * 4
            parts.append('<polygon points="%.1f,%d %.1f,%d %.1f,%d" fill="#ef6c00"/>'
                         % (x, y + 22, x - 5, y + 30, x + 5, y + 30))
        if result["dispatch_time"] is not None:
            x = left + result["dispatch_time"] * 4
            parts.append('<polygon points="%.1f,%d %.1f,%d %.1f,%d" fill="#8e0000"/>'
                         % (x, y - 2, x - 5, y - 10, x + 5, y - 10))
            parts.append('<text x="%.1f" y="%d" font-size="10" fill="#8e0000">llamada</text>'
                         % (x + 8, y + 9))
    legend = [("monitoring", "vigilando"), ("watchDetached", "reloj caido/suelto"),
              ("hapticPrompt", "etapa 1 hapticos"), ("finalWarning", "etapa 2 aviso"),
              ("dispatching", "etapa 3 llamada"), ("resolved", "resuelto"),
              ("cancelled", "cancelado")]
    lx = left
    for key, label in legend:
        parts.append('<rect x="%d" y="%d" width="12" height="12" fill="%s"/>'
                     % (lx, height - 30, PHASE_COLORS[key]))
        parts.append('<text x="%d" y="%d" font-size="10">%s</text>' % (lx + 16, height - 20, label))
        lx += 24 + len(label) * 6
    parts.append('<text x="16" y="%d" font-size="11" fill="#555">'
                 'Triangulo naranja = arranque de la alerta. '
                 'Triangulo rojo = llamada a emergencias.</text>' % (height - 8))
    parts.append('</svg>')
    return "\n".join(parts)


def write_report(root, results, check_fn):
    os.makedirs(os.path.join(root, "docs"), exist_ok=True)
    with open(os.path.join(root, "docs", "linea_tiempo.svg"), "w", encoding="utf-8") as f:
        f.write(build_svg(results))

    lines = ["# Simulacion de referencia - HeartGuard", "",
             "Generado por tools/simulate_guard.py. Es un puerto 1:1 del motor",
             "LossOfPulseDetector de la app watchOS, con senales sinteticas de pulso y",
             "acelerometro a 1 Hz (la misma cadencia que el tick de la app).", "",
             "| # | Escenario | Pulso perdido | Alerta | Llamada | Fase final | Resultado |",
             "|---|---|---|---|---|---|---|"]
    for scenario, result in results:
        problems = check_fn(scenario, result)
        lines.append("| %d | %s | t=%s | t=%s | t=%s | %s | %s |" % (
            scenario["id"], scenario["name"], result["pulse_loss_time"],
            result["alert_time"], result["dispatch_time"], result["final_phase"],
            "OK" if not problems else "FALLO: " + "; ".join(problems)))
    lines += ["", "## Diagrama", "", "![linea de tiempo](linea_tiempo.svg)", "",
              "## Nota sobre el escenario 2", "",
              "Un reloj caido en una mesa es indistinguible de una persona inconsciente para",
              "un sensor en la muñeca: en los dos casos falta el pulso y hay inmovilidad.",
              "La app no puede resolverlo desde el reloj, asi que el movimiento durante la",
              "ausencia de pulso se trata como senal de reloj suelto (no se escala) y, si la",
              "inmovilidad se mantiene, se exige un margen extra antes de llamar.",
              "El paper de Nature 2025 mide 1 llamada no deseada cada 21,67 anos-usuario con",
              "su detector (mucho mas complejo que este filtro por reglas).", ""]
    with open(os.path.join(root, "docs", "simulacion.md"), "w", encoding="utf-8") as f:
        f.write("\n".join(lines))
