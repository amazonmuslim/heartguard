# Simulacion de referencia - HeartGuard

Generado por tools/simulate_guard.py. Es un puerto 1:1 del motor
LossOfPulseDetector de la app watchOS, con senales sinteticas de pulso y
acelerometro a 1 Hz (la misma cadencia que el tick de la app).

| # | Escenario | Pulso perdido | Alerta | Llamada | Fase final | Resultado |
|---|---|---|---|---|---|---|
| 1 | Dia normal (caminando con pulso) | t=None | t=None | t=None | monitoring | OK |
| 2 | El reloj se cae de la muñeca | t=20.0 | t=88.0 | t=123.0 | dispatching | OK |
| 3 | Paro cardiaco con la persona inmovil | t=10.0 | t=28.0 | t=63.0 | dispatching | OK |
| 4 | Paro cardiaco con caida | t=10.0 | t=78.0 | t=113.0 | dispatching | OK |
| 5 | El usuario se quita el reloj | t=30.0 | t=None | t=None | resolved | OK |
| 6 | El usuario responde a los hapticos | t=10.0 | t=28.0 | t=None | cancelled | OK |
| 7 | El reloj nunca estuvo en la muñeca | t=0.0 | t=None | t=None | monitoring | OK |

## Diagrama

![linea de tiempo](linea_tiempo.svg)

## Nota sobre el escenario 2

Un reloj caido en una mesa es indistinguible de una persona inconsciente para
un sensor en la muñeca: en los dos casos falta el pulso y hay inmovilidad.
La app no puede resolverlo desde el reloj, asi que el movimiento durante la
ausencia de pulso se trata como senal de reloj suelto (no se escala) y, si la
inmovilidad se mantiene, se exige un margen extra antes de llamar.
El paper de Nature 2025 mide 1 llamada no deseada cada 21,67 anos-usuario con
su detector (mucho mas complejo que este filtro por reglas).
