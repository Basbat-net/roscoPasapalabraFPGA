#!/usr/bin/env python3
"""
generar_preguntas.py: convierte preguntas.csv y preguntas_j2.csv en
src/parte2/datos_preguntas_pkg.vhd

  preguntas.csv    -> banco 1: modo 1 jugador y jugador 1 en el 1 contra 1
  preguntas_j2.csv -> banco 2: jugador 2 en el 1 contra 1 (si no existe, el
                      jugador 2 usa las mismas preguntas que el 1)

Uso (desde la carpeta del proyecto):
    python herramientas/generar_preguntas.py                  -> los dos de arriba
    python herramientas/generar_preguntas.py j1.csv j2.csv    -> otros ficheros

preguntas.csv (se puede editar con Excel, LibreOffice o el Bloc de notas):
    letra;enunciado;solucion
    A;Empieza por A: Insecto que fabrica miel y cera;ABEJA
    ...
  * Separador ';' (asi el enunciado puede llevar comas). Primera fila = cabecera.
  * Exactamente una fila por letra del rosco: A..Z con Ñ, sin K ni W (25 filas).
  * Puedes escribir con tildes y Ñ: el script quita las tildes (la fuente de la
    pantalla solo tiene ASCII + Ñ) y pone la solucion en MAYUSCULAS.
  * Enunciado: como mucho 64 caracteres.
  * Solucion: como mucho 16 letras, SIN espacios (la barra espaciadora es
    pasapalabra) y solo letras A-Z o Ñ (es lo que el jugador teclea).
Si algo no cumple las reglas, el script dice que fila falla y NO escribe nada.
"""
import sys, os, csv, unicodedata

LETRAS = list("ABCDEFGHIJLMNÑOPQRSTUVXYZ")
LONG_ENUN, LONG_RESP = 64, 16
RAIZ = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SALIDA = os.path.join(RAIZ, "src", "parte2", "datos_preguntas_pkg.vhd")


def quitar_tildes(texto):
    """Quita tildes y dieresis pero conserva la Ñ (que pasa a '~')."""
    texto = texto.replace("ñ", "\0n").replace("Ñ", "\0N")
    texto = unicodedata.normalize("NFD", texto)
    texto = "".join(c for c in texto if unicodedata.category(c) != "Mn")
    texto = unicodedata.normalize("NFC", texto)
    return texto.replace("\0n", "~").replace("\0N", "~")


def leer(ruta):
    for cod in ("utf-8-sig", "cp1252"):          # Excel en Windows guarda en cp1252
        try:
            with open(ruta, encoding=cod, newline="") as f:
                return list(csv.reader(f, delimiter=";"))
        except UnicodeDecodeError:
            pass
    sys.exit("No puedo leer el fichero (codificacion desconocida). Guardalo como CSV UTF-8.")


def lineas_vhdl(datos):
    lineas = []
    for i, l in enumerate(LETRAS):
        enun, sol = datos[l]
        enun = enun.replace('"', '""')                    # comillas en VHDL
        coma = "," if i < len(LETRAS) - 1 else ");"
        lineas.append(f'    P("{enun}",'.ljust(70) + f' "{sol}"){coma}')
    return "\n".join(lineas)


def main():
    ruta1 = sys.argv[1] if len(sys.argv) > 1 else os.path.join(RAIZ, "preguntas.csv")
    ruta2 = sys.argv[2] if len(sys.argv) > 2 else os.path.join(RAIZ, "preguntas_j2.csv")
    datos1 = comprobar(ruta1)
    if os.path.exists(ruta2):
        datos2 = comprobar(ruta2)
    else:
        print(f"Aviso: no existe {os.path.basename(ruta2)}; el jugador 2 usara las preguntas del 1.")
        datos2 = datos1

    vhdl = (PLANTILLA.replace("@PREGUNTAS@", lineas_vhdl(datos1))
                     .replace("@PREGUNTAS_J2@", lineas_vhdl(datos2)))
    with open(SALIDA, "w", encoding="ascii", newline="\n") as f:
        f.write(vhdl)
    print(f"OK: 2 bancos de {len(LETRAS)} preguntas escritos en {os.path.relpath(SALIDA, RAIZ)}")
    print("Ahora: en Vivado vuelve a generar el bitstream (y si quieres, sh ejecutar_tests.sh).")


def comprobar(ruta):
    """Lee un CSV, comprueba todas las reglas y devuelve {letra: (enunciado, solucion)}."""
    filas = leer(ruta)
    errores, datos = [], {}
    for n, fila in enumerate(filas[1:], start=2):
        if not fila or all(not c.strip() for c in fila):
            continue                                       # fila vacia
        if len(fila) < 3:
            errores.append(f"fila {n}: faltan columnas (letra;enunciado;solucion)")
            continue
        letra = fila[0].strip().upper()
        enun = quitar_tildes(fila[1].strip())
        sol = quitar_tildes(fila[2].strip()).upper()
        if letra not in LETRAS:
            errores.append(f"fila {n}: letra '{letra}' no es del rosco")
            continue
        if letra in datos:
            errores.append(f"fila {n}: la letra {letra} esta repetida")
        for c in enun:
            if not (32 <= ord(c) <= 126):
                errores.append(f"fila {n} ({letra}): caracter no permitido en el enunciado: '{c}' "
                               "(quita signos como ¿ ¡ º)")
                break
        if len(enun) > LONG_ENUN:
            errores.append(f"fila {n} ({letra}): enunciado de {len(enun)} caracteres (maximo {LONG_ENUN})")
        if not sol:
            errores.append(f"fila {n} ({letra}): solucion vacia")
        elif " " in sol:
            errores.append(f"fila {n} ({letra}): la solucion '{sol}' tiene espacios (el espacio es pasapalabra)")
        elif not all(c == "~" or "A" <= c <= "Z" for c in sol):
            errores.append(f"fila {n} ({letra}): la solucion '{sol}' solo puede tener letras")
        if len(sol) > LONG_RESP:
            errores.append(f"fila {n} ({letra}): solucion de {len(sol)} letras (maximo {LONG_RESP})")
        datos[letra] = (enun, sol)
    faltan = [l for l in LETRAS if l not in datos]
    if faltan:
        errores.append("faltan letras: " + " ".join(faltan))
    if errores:
        print("NO se ha generado nada. Corrige esto en", os.path.basename(ruta) + ":")
        for e in errores:
            print("  -", e)
        sys.exit(1)
    return datos


PLANTILLA = '''-- =============================================================================
-- datos_preguntas_pkg: las preguntas del rosco, en dos bancos de 25.
--   PREGUNTAS    (preguntas.csv)   : 1 jugador y jugador 1 del 1 contra 1
--   PREGUNTAS_J2 (preguntas_j2.csv): jugador 2 del 1 contra 1
-- FICHERO GENERADO por herramientas/generar_preguntas.py a partir de los
-- dos CSV. Para cambiar preguntas, edita el CSV y vuelve a ejecutar el
-- script (o edita este fichero a mano respetando las reglas de abajo).
--   * Enunciado: <= 64 caracteres, sin tildes (la fuente solo tiene ASCII + la enie).
--   * Solucion : <= 16 caracteres, MAYUSCULAS, sin tildes ni espacios.
--   * '~' representa la enie en ambos.
--   * audio_ini / audio_len: provisionales (tono de prueba de 4000 muestras).
-- =============================================================================
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.pasapalabra_pkg.all;

package datos_preguntas_pkg is
  type t_pregunta is record
    enunciado : string(1 to LONG_ENUN);
    solucion  : string(1 to LONG_RESP);
    audio_ini : natural;   -- direccion de la primera muestra en rom_audio
    audio_len : natural;   -- numero de muestras
  end record;
  type t_preguntas is array (0 to N_LETRAS-1) of t_pregunta;

  -- Rellena una cadena con espacios (enunciado) o con NUL (solucion) hasta n.
  function pad(s : string; n : natural; relleno : character) return string;

  constant PREGUNTAS    : t_preguntas;   -- banco 1
  constant PREGUNTAS_J2 : t_preguntas;   -- banco 2
  type t_bancos is array (0 to 1) of t_preguntas;
  constant BANCOS : t_bancos;            -- BANCOS(0) = PREGUNTAS, BANCOS(1) = PREGUNTAS_J2
end package;

package body datos_preguntas_pkg is
  function pad(s : string; n : natural; relleno : character) return string is
    variable r : string(1 to n) := (others => relleno);
  begin
    assert s'length <= n report "pad: texto demasiado largo: " & s severity failure;
    r(1 to s'length) := s;
    return r;
  end function;

  function P(enun, sol : string) return t_pregunta is
  begin
    return (enunciado => pad(enun, LONG_ENUN, ' '),
            solucion  => pad(sol, LONG_RESP, NUL),
            audio_ini => 0, audio_len => 4000);
  end function;

  constant PREGUNTAS : t_preguntas := (
@PREGUNTAS@

  constant PREGUNTAS_J2 : t_preguntas := (
@PREGUNTAS_J2@

  constant BANCOS : t_bancos := (PREGUNTAS, PREGUNTAS_J2);
end package body;
'''

if __name__ == "__main__":
    main()
