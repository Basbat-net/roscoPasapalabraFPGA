-- Testbench de fsm_juego en MODO 1 CONTRA 1 (unitario). El testbench hace de
-- buscador, comparador, cronometro y monoestable, igual que tb_fsm_juego, y
-- comprueba los caminos nuevos:
--   * acierto: sigue el mismo jugador (no hay cambio de turno)
--   * fallo y pasapalabra: cambio de turno (TURNO -> pausa -> espera BTNC)
--   * un BTNC durante el segundo de pausa NO cuenta
--   * fallo/pasapalabra con el otro ya terminado: sigue el mismo, sin turno
--   * rosco completo y fin de tiempo: TERMINA_JUGADOR -> turno o FIN
-- (el modo 1 jugador lo sigue comprobando tb_fsm_juego, sin tocarlo)
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.pasapalabra_pkg.all;

entity tb_fsm_2j is end entity;

architecture sim of tb_fsm_2j is
  signal clk : std_logic := '0';
  signal fin_sim : boolean := false;
  signal rst, btn, enter, pasar, iguales, hecho, encontrada, fin_tiempo, fin_pausa : std_logic := '0';
  signal dos_jugadores, otro_terminado : std_logic := '0';
  signal limpiar_juego, cargar_crono, crono_en, buscar, cargar_letra, lanzar_audio,
         limpiar_buffer, escribir_rosco, inc_acierto, inc_fallo, disparo_pausa : std_logic;
  signal marcar_terminado, cambiar_turno : std_logic;
  signal nuevo_estado : t_estado;
  signal pausa_ms : unsigned(11 downto 0);
  signal fase : t_fase;
  signal n_cambios, n_terminado : natural := 0;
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
               marcar_terminado => marcar_terminado, cambiar_turno => cambiar_turno );

  contar : process (clk)
  begin
    if rising_edge(clk) then
      if cambiar_turno = '1' then n_cambios <= n_cambios + 1; end if;
      if marcar_terminado = '1' then n_terminado <= n_terminado + 1; end if;
    end if;
  end process;

  estimulos : process
    procedure ciclo is begin wait until rising_edge(clk); wait for 1 ns; end procedure;
    procedure pulso(signal s : out std_logic) is
    begin s <= '1'; ciclo; s <= '0'; end procedure;
    procedure responder_busqueda(enc : std_logic) is
    begin
      ciclo; ciclo; encontrada <= enc; pulso(hecho);
    end procedure;
    -- de BUSCA_ESPERA con letra encontrada hasta RESPUESTA
    procedure nueva_pregunta is
    begin
      responder_busqueda('1'); ciclo; ciclo; ciclo;
      assert fase = F_JUEGO and crono_en = '1' report "deberia estar en RESPUESTA" severity error;
    end procedure;
    -- pantalla de cambio de turno completa: comprueba la pausa y pulsa BTNC
    procedure cambio_de_turno(que : string) is
      variable n : natural;
    begin
      assert fase = F_TURNO report que & ": deberia estar en TURNO" severity error;
      assert disparo_pausa = '1' and pausa_ms = 1000 and crono_en = '0'
        report que & ": TURNO dispara 1 s de pausa y para el crono" severity error;
      ciclo; ciclo;
      pulso(btn);                       -- BTNC durante la pausa: no cuenta
      ciclo;
      assert fase = F_TURNO and cambiar_turno = '0' and buscar = '0'
        report que & ": un BTNC durante la pausa no debe contar" severity error;
      pulso(fin_pausa);                 -- TURNO_ESPERA
      ciclo; ciclo; ciclo;
      assert fase = F_TURNO and crono_en = '0' report que & ": espera BTNC" severity error;
      n := n_cambios;
      pulso(btn);                       -- CAMBIA_TURNO
      assert cambiar_turno = '1' and limpiar_buffer = '1'
        report que & ": CAMBIA_TURNO" severity error;
      ciclo;
      assert buscar = '1' and n_cambios = n + 1
        report que & ": tras cambiar el turno se busca letra (1 cambio)" severity error;
    end procedure;
  begin
    rst <= '1'; ciclo; rst <= '0';
    dos_jugadores <= '1';
    assert marcar_terminado = '0' and cambiar_turno = '0' report "salidas nuevas en reposo" severity error;

    -- J1 empieza
    pulso(btn); nueva_pregunta;

    -- 1) acierto: sigue el mismo jugador
    iguales <= '1'; pulso(enter); ciclo; ciclo;
    assert fase = F_ACIERTO report "acierto" severity error;
    ciclo; pulso(fin_pausa);
    assert buscar = '1' and n_cambios = 0 report "tras acertar sigue el mismo jugador" severity error;
    nueva_pregunta;

    -- 2) fallo: 2 s de solucion y luego cambio de turno
    iguales <= '0'; pulso(enter); ciclo; ciclo;
    assert fase = F_FALLO and inc_fallo = '1' report "fallo" severity error;
    ciclo; pulso(fin_pausa);
    cambio_de_turno("tras fallo");
    nueva_pregunta;

    -- 3) pasapalabra: cambio de turno
    pulso(pasar);
    assert escribir_rosco = '1' and nuevo_estado = PASADA report "pasapalabra" severity error;
    ciclo;
    cambio_de_turno("tras pasapalabra");
    nueva_pregunta;

    -- 4) fin de tiempo con el otro en juego: TERMINA_JUGADOR -> TURNO
    fin_tiempo <= '1'; ciclo; fin_tiempo <= '0';
    assert marcar_terminado = '1' and fase = F_TURNO report "fin de tiempo: TERMINA_JUGADOR" severity error;
    ciclo;
    assert n_terminado = 1 report "marcar_terminado dura 1 ciclo" severity error;
    cambio_de_turno("tras fin de tiempo");

    -- 5) el otro ya ha terminado: fallo y pasapalabra NO cambian el turno
    otro_terminado <= '1';
    nueva_pregunta;
    iguales <= '0'; pulso(enter); ciclo; ciclo; ciclo; pulso(fin_pausa);
    assert buscar = '1' and fase /= F_TURNO report "fallo con el otro terminado: sigue" severity error;
    nueva_pregunta;
    pulso(pasar); ciclo;
    assert buscar = '1' and fase /= F_TURNO report "pasa con el otro terminado: sigue" severity error;

    -- 6) rosco completo con el otro terminado: TERMINA_JUGADOR -> FIN
    responder_busqueda('0');
    assert marcar_terminado = '1' report "rosco completo: TERMINA_JUGADOR" severity error;
    ciclo;
    assert fase = F_FIN and n_terminado = 2 report "los dos terminados: FIN" severity error;
    assert n_cambios = 3 report "deberia haber 3 cambios de turno" severity error;

    -- 7) rosco completo con el otro en juego: TERMINA_JUGADOR -> TURNO
    otro_terminado <= '0';
    pulso(btn); ciclo;                  -- FIN -> INICIO -> BUSCA
    assert fase = F_INICIO or buscar = '1' report "nueva partida" severity error;
    pulso(btn);
    responder_busqueda('0');
    assert marcar_terminado = '1' report "rosco completo con el otro en juego" severity error;
    ciclo;
    assert fase = F_TURNO and disparo_pausa = '1' report "-> TURNO" severity error;

    report "tb_fsm_2j: FIN de la simulacion" severity note;
    fin_sim <= true; wait;
  end process;
end architecture;
