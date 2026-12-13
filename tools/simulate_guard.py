"""Simulador de referencia de HeartGuard.

Ejecuta la maquina de estados sobre senales sinteticas de pulso y acelerometro
y comprueba los siete escenarios clave.

Uso:  python tools/simulate_guard.py
Salida: informe en consola, docs/simulacion.md y docs/linea_tiempo.svg
"""
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
sys.path.insert(0, HERE)

from scenarios import build_scenarios, run_scenario, check  # noqa: E402
from report import write_report  # noqa: E402


def main():
    scenarios = build_scenarios()
    results = []
    all_ok = True

    print("=" * 78)
    print("HeartGuard - simulador de referencia (motor identico al de la app watchOS)")
    print("=" * 78)

    for scenario in scenarios:
        result = run_scenario(scenario)
        problems = check(scenario, result)
        ok = len(problems) == 0
        all_ok = all_ok and ok
        results.append((scenario, result))

        pl = result["pulse_loss_time"]
        al = result["alert_time"]
        dp = result["dispatch_time"]
        d_al = None if (al is None or pl is None) else al - pl
        d_dp = None if (dp is None or pl is None) else dp - pl

        print("")
        print("[%d] %s" % (scenario["id"], scenario["name"]))
        print("    %s" % scenario["why"])
        print("    pulso perdido t=%s | alerta t=%s (+%s s) | llamada t=%s (+%s s) | fase final: %s"
              % (pl, al, d_al, dp, d_dp, result["final_phase"]))
        for ev in result["events"]:
            print("      t=%3d  %-14s (%s)" % (ev["t"], ev["phase"], ev["reason"]))
        print("    RESULTADO: %s%s" % ("OK" if ok else "FALLO",
                                       "" if ok else " -> " + "; ".join(problems)))

    write_report(ROOT, results, check)

    print("")
    print("=" * 78)
    print("TODOS LOS ESCENARIOS OK" if all_ok else "HAY ESCENARIOS QUE FALLAN")
    print("Informe: docs/simulacion.md | Grafico: docs/linea_tiempo.svg")
    print("=" * 78)
    return 0 if all_ok else 1


if __name__ == "__main__":
    sys.exit(main())
