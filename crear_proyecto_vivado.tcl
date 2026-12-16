# =============================================================================
# Crea el proyecto de Vivado del Pasapalabra con TODOS los ficheros.
# Uso: en Vivado, ventana "Tcl Console" (abajo):
#        cd C:/ruta/donde/descomprimiste/pasapalabra
#        source crear_proyecto_vivado.tcl
# Luego: Generate Bitstream (Flow Navigator, abajo a la izquierda).
#
# Placa: Nexys4 DDR o Nexys A7-100T -> xc7a100tcsg324-1  (por defecto)
#        Nexys A7-50T               -> cambia PARTE a xc7a50ticsg324-1L
# =============================================================================
set PARTE xc7a100tcsg324-1
set raiz [file normalize [file dirname [info script]]]

create_project pasapalabra $raiz/vivado -part $PARTE -force
set_property target_language VHDL [current_project]

# Fuentes de diseno (VHDL-93 basta, pero las marcamos 2008 igual que la simulacion)
add_files [glob $raiz/src/parte1/*.vhd $raiz/src/parte2/*.vhd $raiz/src/parte3/*.vhd]
add_files $raiz/placa/top_pasapalabra.vhd
set_property file_type {VHDL 2008} [get_files *.vhd]

# Restricciones (pines)
add_files -fileset constrs_1 $raiz/placa/top_pasapalabra.xdc

# Testbenches (solo simulacion)
add_files -fileset sim_1 [glob $raiz/tb/parte3/*.vhd]
set_property file_type {VHDL 2008} [get_files -of_objects [get_filesets sim_1] *.vhd]
set_property top tb_sistema [get_filesets sim_1]
set_property -name {xsim.simulate.runtime} -value {all} -objects [get_filesets sim_1]

set_property top top_pasapalabra [current_fileset]
update_compile_order -fileset sources_1
puts "Proyecto creado. Ahora: Run Synthesis -> Run Implementation -> Generate Bitstream"
