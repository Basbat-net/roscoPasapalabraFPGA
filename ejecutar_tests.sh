#!/bin/sh
# Compila TODO el proyecto y ejecuta los testbenches con GHDL (VHDL-2008).
# Uso:  sh ejecutar_tests.sh            -> tests de las 3 partes + partida completa (~3 min)
#       sh ejecutar_tests.sh capturas   -> ademas saca las 5 capturas de pantalla (~20 min)
set -e
cd "$(dirname "$0")"
mkdir -p build && cd build
S=../src; T=../tb
OPC="--std=08"
RUN="--assert-level=error --ieee-asserts=disable"

ghdl -a $OPC \
  $S/parte2/pasapalabra_pkg.vhd $S/parte2/datos_preguntas_pkg.vhd $S/parte2/rom_preguntas.vhd \
  $S/parte2/cronometro.vhd $S/parte2/monoestable.vhd $S/parte2/marcador.vhd \
  $S/parte2/reg_letra.vhd $S/parte2/registro_rosco.vhd $S/parte2/comparador_respuesta.vhd \
  $S/parte2/buscador_siguiente.vhd $S/parte2/arbitro.vhd $S/parte2/fsm_juego.vhd $S/parte2/nucleo_juego.vhd \
  $S/parte1/rom_fuente.vhd $S/parte1/vga_sync.vhd $S/parte1/renderizador_vga.vhd \
  $S/parte1/display_7seg.vhd \
  $S/parte3/generador_enables.vhd $S/parte3/antirrebote.vhd $S/parte3/receptor_ps2.vhd \
  $S/parte3/decodificador_teclado.vhd $S/parte3/receptor_uart.vhd \
  $S/parte3/decodificador_uart.vhd $S/parte3/buffer_respuesta.vhd $S/parte3/entrada_jugador.vhd \
  ../placa/top_pasapalabra.vhd ../placa/top_prueba_vga.vhd \
  $T/parte2/*.vhd $T/parte1/*.vhd $T/parte3/tb_utilidades_pkg.vhd \
  $T/parte3/tb_entrada_jugador.vhd $T/parte3/tb_sistema.vhd $T/parte3/tb_sistema_2j.vhd $T/parte3/tb_sistema_rebote.vhd

for tb in tb_cronometro tb_monoestable tb_rom_preguntas tb_buscador_siguiente \
          tb_pequenos tb_fsm_juego tb_nucleo_juego \
          tb_arbitro tb_fsm_2j tb_nucleo_2j tb_fsm_rebote tb_nucleo_rebote \
          tb_vga_sync tb_display_7seg tb_display_jugador \
          tb_entrada_jugador tb_sistema tb_sistema_2j tb_sistema_rebote; do
  echo "== $tb"
  ghdl -r $OPC $tb $RUN
done

if [ "$1" = "capturas" ]; then
  for f in 0 1 2 3 4; do
    echo "== tb_pantalla fase $f"
    ghdl -r $OPC tb_pantalla -gFASE_G=$f -gFICHERO=fase$f.ppm $RUN
  done
  # Modos de juego: inicio 1 contra 1, juego J2, cambio de turno a J2,
  # fin con ganador J1 y fin con empate
  echo "== tb_pantalla modos de juego"
  ghdl -r $OPC tb_pantalla -gFASE_G=0 -gMODO_G=1 -gFICHERO=2j_inicio.ppm $RUN
  ghdl -r $OPC tb_pantalla -gFASE_G=1 -gMODO_G=1 -gTURNO_G=1 -gFICHERO=2j_juego.ppm $RUN
  ghdl -r $OPC tb_pantalla -gFASE_G=5 -gMODO_G=1 -gTURNO_G=0 -gFICHERO=2j_turno.ppm $RUN
  ghdl -r $OPC tb_pantalla -gFASE_G=4 -gMODO_G=1 -gGANADOR_G=1 -gFICHERO=2j_fin.ppm $RUN
  ghdl -r $OPC tb_pantalla -gFASE_G=4 -gMODO_G=3 -gGANADOR_G=0 -gFICHERO=2j_empate.ppm $RUN
  ghdl -r $OPC tb_pantalla -gFASE_G=6 -gMODO_G=3 -gTURNO_G=1 -gFICHERO=2j_rebote.ppm $RUN
fi
echo "TODOS LOS TESTBENCHES PASAN"
