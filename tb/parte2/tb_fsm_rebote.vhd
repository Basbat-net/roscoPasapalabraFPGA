-- Testbench de fsm_juego en modo REBOTE (unitario). Como tb_fsm_2j, el
-- testbench hace de buscador, comparador, cronometro y monoestable.
-- Caminos:
--   1) fallo con rebote posible -> el otro acierta: CARGA y ACIERTO van al
--      otro (al_otro), pantalla del otro (ver_otro), luego cambio de turno
--      directo, sin pantalla de TURNO
--   2) el otro contesta mal  -> solucion 2 s y cambio de turno
--   3) el otro dice pasapalabra -> igual que 2
--   4) se acaban los 10 s    -> igual que 2
--   5) fallo SIN rebote posible -> FALLO normal y pantalla de TURNO
--   6) un acierto nunca da rebote
-- En todo el rebote los cronometros estan parados.
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.pasapalabra_pkg.all;

entity tb_fsm_rebote is end entity;

architecture sim of tb_fsm_rebote is
  signal clk : std_logic := '0';
  signal fin_sim : boolean := false;
  signal rst, btn, enter, pasar, iguales, hecho, encontrada, fin_tiempo, fin_pausa : std_logic := '0';
  signal dos_jugadores, otro_terminado, rebote_posible : std_logic := '0';
  signal limpiar_juego, cargar_crono, crono_en, buscar, cargar_letra, lanzar_audio,
         limpiar_buffer, escribir_rosco, inc_acierto, inc_fallo, disparo_pausa : std_logic;
  signal marcar_terminado, cambiar_turno, al_otro, ver_otro, pausa_rebote : std_logic;
  signal nuevo_estado : t_estado;
  signal pausa_ms : unsigned(11 downto 0);
  signal fase : t_fase;
  signal n_crono_rebote, n_turno : natural := 0;
begin
  clk <= not clk after 5 ns when not fin_sim;

  dut : entity work.fsm_juego
    port map ( clk => clk, rst => rst, btn_inicio => btn, tecla_enter => enter,
               tecla_pasar => pasar, iguales => iguales, busqueda_hecha => hecho,
               encontrada => encontrada, fin_tiempo => fin_tiempo, fin_pausa => fin_pausa,
               limpiar_juego => limpiar_juego, cargar_crono => cargar_crono,
               crono_en => crono_en, buscar => buscar, cargar_letra => cargar_letra,
               lanzar_audio => lanzar_audio, limpiar_buffer => limpiar_buffer,
               escribir_rosco => escribir_rosco, nuevo_estado => nuevo_estado,
               inc_acierto => inc_acierto, inc_fallo => inc_fallo,
               disparo_pausa => disparo_pausa, pausa_ms => pausa_ms, fase => fase,
               dos_jugadores => dos_jugadores, otro_terminado => otro_terminado,
               marcar_terminado => marcar_terminado, cambiar_turno => cambiar_turno,
               rebote_posible => rebote_posible, al_otro => al_otro,
               ver_otro => ver_otro, pausa_rebote => pausa_rebote );

  vigilar : process (clk)
  begin
    if rising_edge(clk) then
      if ver_otro = '1' and crono_en = '1' then n_crono_rebote <= n_crono_rebote + 1; end if;
      if fase = F_TURNO and cambiar_turno = '0' then n_turno <= n_turno + 1; end if;
    end if;
  end process;

  estimulos : process
    procedure ciclo is begin wait until rising_edge(clk); wait for 1 ns; end procedure;
    procedure pulso(signal s : out std_logic) is
    begin s <= '1'; ciclo; s <= '0'; end procedure;
    procedure nueva_pregunta is
    begin
      ciclo; ciclo; encontrada <= '1'; pulso(hecho); ciclo; ciclo; ciclo;
      assert fase = F_JUEGO report "deberia estar en RESPUESTA" severity error;
    end procedure;
    -- falla la pregunta con rebote posible y llega a REBOTE_RESP
    procedure fallar_con_rebote(que : string) is
    begin
      rebote_posible <= '1'; iguales <= '0';
      pulso(enter); ciclo; ciclo;      -- COMPROBAR, DECIDIR -> FALLO_REB
      assert escribir_rosco = '1' and nuevo_estado = FALLADA and inc_fallo = '1' and
             al_otro = '0' and ver_otro = '1' and fase = F_REBOTE and disparo_pausa = '0'
        report que & ": FALLO_REB marca el fallo del jugador del turno" severity error;
      ciclo;                            -- REBOTE
      assert limpiar_buffer = '1' and disparo_pausa = '1' and pausa_rebote = '1' and
             fase = F_REBOTE and ver_otro = '1'
        report que & ": REBOTE vacia el buffer y dispara 10 s" severity error;
      ciclo; ciclo; ciclo;              -- REBOTE_RESP
      assert fase = F_REBOTE and escribir_rosco = '0' report que & ": espera respuesta" severity error;
    end procedure;
    -- tras REB_FALLO: solucion 2 s y cambio de turno directo
    procedure rebote_fallido(que : string) is
    begin
      assert fase = F_FALLO and disparo_pausa = '1' and pausa_ms = 2000 and
             escribir_rosco = '0' and inc_fallo = '0' and ver_otro = '1'
        report que & ": REB_FALLO ensena la solucion y no penaliza" severity error;
      ciclo; ciclo; pulso(fin_pausa);
      assert cambiar_turno = '1' report que & ": despues, cambio de turno directo" severity error;
      ciclo;
      assert buscar = '1' report que & ": y busca letra del otro" severity error;
    end procedure;
  begin
    rst <= '1'; ciclo; rst <= '0';
    dos_jugadores <= '1';
    pulso(btn); nueva_pregunta;

    -- 1) rebote acertado
    fallar_con_rebote("rebote acertado");
    iguales <= '1'; pulso(enter); ciclo; ciclo;   -- REBOTE_COMP, REBOTE_DEC -> REB_CARGA
    assert cargar_letra = '1' and al_otro = '1' and escribir_rosco = '0'
      report "REB_CARGA: la letra se copia al otro" severity error;
    ciclo;                                         -- REB_ACIERTO
    assert escribir_rosco = '1' and nuevo_estado = ACERTADA and inc_acierto = '1' and
           al_otro = '1' and disparo_pausa = '1' and pausa_ms = 1000 and fase = F_ACIERTO
      report "REB_ACIERTO: acierto para el otro" severity error;
    ciclo; ciclo; pulso(fin_pausa);
    assert cambiar_turno = '1' report "tras el rebote acertado, cambio de turno" severity error;
    ciclo; nueva_pregunta;

    -- 2) rebote con respuesta mala
    fallar_con_rebote("rebote malo");
    iguales <= '0'; pulso(enter); ciclo; ciclo;
    rebote_fallido("rebote malo");
    nueva_pregunta;

    -- 3) pasapalabra en el rebote
    fallar_con_rebote("rebote pasado");
    pulso(pasar);
    rebote_fallido("rebote pasado");
    nueva_pregunta;

    -- 4) se acaban los 10 s
    fallar_con_rebote("rebote sin tiempo");
    pulso(fin_pausa);
    rebote_fallido("rebote sin tiempo");
    nueva_pregunta;

    assert n_turno = 0 report "tras un rebote no debe salir la pantalla de TURNO" severity error;
    assert n_crono_rebote = 0 report "el crono no debe correr en el rebote" severity error;

    -- 6) acierto con rebote posible: no hay rebote
    rebote_posible <= '1'; iguales <= '1';
    pulso(enter); ciclo; ciclo;
    assert fase = F_ACIERTO and al_otro = '0' report "un acierto no da rebote" severity error;
    ciclo; pulso(fin_pausa); nueva_pregunta;

    -- 5) fallo sin rebote posible: FALLO normal y TURNO
    rebote_posible <= '0'; iguales <= '0';
    pulso(enter); ciclo; ciclo;
    assert fase = F_FALLO and inc_fallo = '1' and ver_otro = '0'
      report "sin rebote posible: FALLO normal" severity error;
    ciclo; pulso(fin_pausa);
    assert fase = F_TURNO report "sin rebote posible: pantalla de TURNO" severity error;

    report "tb_fsm_rebote: FIN de la simulacion" severity note;
    fin_sim <= true; wait;
  end process;
end architecture;
