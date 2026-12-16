-- Testbench de fsm_juego (unitario): el testbench hace de buscador, comparador,
-- cronometro y monoestable, y comprueba las salidas de cada estado.
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.pasapalabra_pkg.all;

entity tb_fsm_juego is end entity;

architecture sim of tb_fsm_juego is
  signal clk : std_logic := '0';
  signal fin_sim : boolean := false;
  signal rst, btn, enter, pasar, iguales, hecho, encontrada, fin_tiempo, fin_pausa : std_logic := '0';
  signal limpiar_juego, cargar_crono, crono_en, buscar, cargar_letra, lanzar_audio,
         limpiar_buffer, escribir_rosco, inc_acierto, inc_fallo, disparo_pausa : std_logic;
  signal nuevo_estado : t_estado;
  signal pausa_ms : unsigned(11 downto 0);
  signal fase : t_fase;

  -- cuenta cuantos ciclos dura a '1' cada pulso, para comprobar que son de 1 ciclo
  signal n_buscar, n_escribir, n_disparo, n_audio : natural := 0;
begin
  clk <= not clk after 5 ns when not fin_sim;

  dut : entity work.fsm_juego
    port map ( clk, rst, btn, enter, pasar, iguales, hecho, encontrada, fin_tiempo, fin_pausa,
               limpiar_juego, cargar_crono, crono_en, buscar, cargar_letra, lanzar_audio,
               limpiar_buffer, escribir_rosco, nuevo_estado, inc_acierto, inc_fallo,
               disparo_pausa, pausa_ms, fase );

  contar : process (clk)
  begin
    if rising_edge(clk) then
      if buscar = '1' then n_buscar <= n_buscar + 1; end if;
      if escribir_rosco = '1' then n_escribir <= n_escribir + 1; end if;
      if disparo_pausa = '1' then n_disparo <= n_disparo + 1; end if;
      if lanzar_audio = '1' then n_audio <= n_audio + 1; end if;
    end if;
  end process;

  estimulos : process
    procedure ciclo is begin wait until rising_edge(clk); wait for 1 ns; end procedure;
    procedure pulso(signal s : out std_logic) is
    begin s <= '1'; ciclo; s <= '0'; end procedure;
    -- simula al buscador: responde 3 ciclos despues de la peticion
    procedure responder_busqueda(enc : std_logic) is
    begin
      ciclo; ciclo; encontrada <= enc; pulso(hecho);
    end procedure;
  begin
    rst <= '1'; ciclo; rst <= '0';

    -- INICIO
    assert fase = F_INICIO and limpiar_juego = '1' and cargar_crono = '1'
           and limpiar_buffer = '1' and crono_en = '0'
      report "salidas de INICIO" severity error;
    ciclo; ciclo;
    assert fase = F_INICIO report "se va de INICIO sin boton" severity error;

    -- boton -> BUSCA (1 ciclo) -> BUSCA_ESPERA
    pulso(btn);
    assert buscar = '1' report "BUSCA deberia activar buscar" severity error;
    ciclo;
    assert buscar = '0' and n_buscar = 1 report "buscar debe ser pulso de 1 ciclo" severity error;
    responder_busqueda('1');

    -- PREGUNTA -> LEER_ROM -> AUDIO -> RESPUESTA
    assert cargar_letra = '1' and limpiar_buffer = '1' and crono_en = '1'
      report "salidas de PREGUNTA" severity error;
    ciclo; assert lanzar_audio = '0' report "audio antes de leer la ROM" severity error;
    ciclo; assert lanzar_audio = '1' report "AUDIO deberia lanzar el audio" severity error;
    ciclo; assert lanzar_audio = '0' and crono_en = '1' and fase = F_JUEGO
      report "salidas de RESPUESTA" severity error;

    -- acierto: enter -> COMPROBAR -> DECIDIR -> ACIERTO
    iguales <= '1';
    pulso(enter);   -- ahora en COMPROBAR
    ciclo;          -- DECIDIR
    ciclo;          -- ACIERTO
    assert escribir_rosco = '1' and nuevo_estado = ACERTADA and inc_acierto = '1'
           and disparo_pausa = '1' and pausa_ms = 1000 and fase = F_ACIERTO and crono_en = '0'
      report "salidas de ACIERTO" severity error;
    ciclo; ciclo; ciclo;   -- ACIERTO_ESPERA
    assert n_escribir = 1 and n_disparo = 1 and fase = F_ACIERTO
      report "ACIERTO_ESPERA: pulsos de mas o fase mal" severity error;
    pulso(fin_pausa);
    assert buscar = '1' report "tras la pausa deberia buscar" severity error;
    responder_busqueda('1');
    ciclo; ciclo; ciclo;   -- RESPUESTA

    -- fallo
    iguales <= '0';
    pulso(enter); ciclo; ciclo;
    assert escribir_rosco = '1' and nuevo_estado = FALLADA and inc_fallo = '1'
           and pausa_ms = 2000 and fase = F_FALLO
      report "salidas de FALLO" severity error;
    ciclo; pulso(fin_pausa);
    responder_busqueda('1');
    ciclo; ciclo; ciclo;

    -- pasapalabra
    pulso(pasar);
    assert escribir_rosco = '1' and nuevo_estado = PASADA and inc_acierto = '0' and inc_fallo = '0'
      report "salidas de PASAPALABRA" severity error;
    ciclo;
    assert buscar = '1' report "tras PASAPALABRA deberia buscar" severity error;

    -- rosco completo -> FIN
    responder_busqueda('0');
    assert fase = F_FIN report "sin letras deberia ir a FIN" severity error;
    pulso(btn);
    assert fase = F_INICIO report "de FIN con boton a INICIO" severity error;

    -- fin de tiempo en RESPUESTA (tiene prioridad sobre enter)
    pulso(btn); ciclo; responder_busqueda('1'); ciclo; ciclo; ciclo;
    fin_tiempo <= '1'; enter <= '1'; ciclo; enter <= '0'; fin_tiempo <= '0';
    assert fase = F_FIN report "fin_tiempo deberia ir a FIN" severity error;
    assert n_audio = 4 report "lanzar_audio una vez por pregunta" severity error;

    report "tb_fsm_juego: FIN de la simulacion" severity note;
    fin_sim <= true; wait;
  end process;
end architecture;
