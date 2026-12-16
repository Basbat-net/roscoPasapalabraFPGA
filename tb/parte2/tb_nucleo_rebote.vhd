-- =============================================================================
-- Testbench de integracion del nucleo en modo 1 CONTRA 1 CON REBOTE (SW1 SW0
-- arriba). Guion:
--   1) J1 acierta la A y falla la B -> rebote para J2, que la acierta: la B de
--      J2 se pone ACERTADA, J2 suma 1 y juega YA (sin pantalla de turno) desde
--      la C. Durante el rebote se ve el rosco y el marcador de J2.
--   2) J2 falla la C -> rebote para J1, que contesta mal: sin penalizacion,
--      J1 juega ya desde SU C.
--   3) J1 falla la C -> la C de J2 ya esta resuelta: NO hay rebote, fallo
--      normal y pantalla de turno.
--   4) J2 pasa la D; J1 falla la D -> la D de J2 esta PASADA: hay rebote. J2
--      no contesta y se acaban los 10 s -> J2 juega desde la E.
-- Mismos clock enables acelerados que tb_nucleo_juego (10 s = 20 000 ciclos).
-- =============================================================================
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.pasapalabra_pkg.all;
use work.datos_preguntas_pkg.all;

entity tb_nucleo_rebote is end entity;

architecture sim of tb_nucleo_rebote is
  constant T_INI : natural := 60;
  signal clk : std_logic := '0';
  signal fin_sim : boolean := false;
  signal rst, ce_1hz, ce_1khz, btn, enter, pasar : std_logic := '0';
  signal respuesta, solucion : t_texto := (others => '0');
  signal limpiar_buffer, lanzar_audio : std_logic;
  signal rosco : t_rosco;
  signal letra_actual, aciertos, fallos : unsigned(4 downto 0);
  signal a1, f1, a2, f2 : unsigned(4 downto 0);
  signal fase, fase_ant : t_fase;
  signal segundos : unsigned(7 downto 0);
  signal txt_col : unsigned(5 downto 0) := (others => '0');
  signal txt_char : t_char;
  signal modo_sw, modo : t_modo := "00";
  signal turno : std_logic;
  -- ciclos con la pantalla de TURNO (CAMBIA_TURNO tambien da F_TURNO, pero solo
  -- 1 ciclo por cambio; una pantalla de turno de verdad son miles)
  signal n_turnos : natural := 0;

  function recortar(s : string) return string is
  begin
    for i in s'range loop
      if s(i) = NUL then return s(s'left to i-1); end if;
    end loop;
    return s;
  end function;
begin
  clk <= not clk after 5 ns when not fin_sim;

  gen_ce : process
    variable n : natural := 0;
  begin
    wait until rising_edge(clk);
    n := n + 1;
    ce_1khz <= '1' when n mod 2 = 0 else '0';
    ce_1hz  <= '1' when n mod 500 = 0 else '0';
  end process;

  contar_turnos : process (clk)
  begin
    if rising_edge(clk) then
      fase_ant <= fase;
      if fase = F_TURNO then n_turnos <= n_turnos + 1; end if;
    end if;
  end process;

  dut : entity work.nucleo_juego
    generic map ( T_INI => T_INI )
    port map ( clk => clk, rst => rst, ce_1hz => ce_1hz, ce_1khz => ce_1khz,
               btn_inicio => btn, tecla_enter => enter, tecla_pasar => pasar,
               respuesta => respuesta, limpiar_buffer => limpiar_buffer,
               rosco => rosco, letra_actual => letra_actual, fase => fase,
               segundos => segundos, aciertos => aciertos, fallos => fallos,
               solucion => solucion, txt_col => txt_col, txt_char => txt_char,
               lanzar_audio => lanzar_audio, audio_ini => open, audio_len => open,
               modo_sw => modo_sw, modo => modo, turno => turno,
               aciertos_j1 => a1, fallos_j1 => f1, aciertos_j2 => a2, fallos_j2 => f2,
               ganador => open );

  estimulos : process
    procedure ciclos(n : natural) is
    begin for i in 1 to n loop wait until rising_edge(clk); end loop; wait for 1 ns; end procedure;
    procedure pulso(signal s : out std_logic) is
    begin s <= '1'; ciclos(1); s <= '0'; end procedure;

    -- espera la siguiente pregunta y comprueba letra y jugador
    procedure pregunta(l : natural; j : std_logic; que : string) is
    begin
      wait until rising_edge(clk) and lanzar_audio = '1';
      ciclos(3);
      assert to_integer(letra_actual) = l and turno = j
        report que & ": esperaba la letra " & integer'image(l) & " del jugador " &
               std_logic'image(j) & " y es la " & integer'image(to_integer(letra_actual)) &
               " del " & std_logic'image(turno) severity error;
    end procedure;

    -- escribe y pulsa Intro; devuelve tras 3 ciclos (ya decidido)
    procedure responder(s : string) is
    begin
      ciclos(300);
      respuesta <= a_texto(s); ciclos(2);
      pulso(enter);
      ciclos(4);
    end procedure;

    procedure esperar_fase(f : t_fase; que : string) is
    begin
      if fase /= f then wait until fase = f for 1 ms; end if;
      wait for 1 ns;
      assert fase = f report que severity error;
    end procedure;

    procedure pasar_turno is
    begin
      esperar_fase(F_TURNO, "esperaba pantalla de TURNO");
      ciclos(3000); pulso(btn);
    end procedure;

    constant SOL_B : string := recortar(PREGUNTAS(1).solucion);
    constant SOL_C : string := recortar(PREGUNTAS(2).solucion);
  begin
    rst <= '1'; ciclos(2); rst <= '0'; ciclos(2);
    modo_sw <= "11"; ciclos(2);
    assert modo = "11" report "modo rebote" severity error;
    pulso(btn);

    -- 1) rebote acertado -------------------------------------------------------
    pregunta(0, '0', "inicio");
    responder(recortar(PREGUNTAS(0).solucion));
    pregunta(1, '0', "J1 sigue tras acertar");
    responder("XXXXX");                                    -- J1 falla la B
    assert fase = F_REBOTE report "1) deberia haber rebote" severity error;
    assert turno = '1' and rosco(1) = PENDIENTE and aciertos = 0 and letra_actual = 1
      report "1) en el rebote se ve a J2 (su rosco, su marcador) y la B" severity error;
    assert f1 = 1 report "1) el fallo de J1 cuenta" severity error;
    responder(SOL_B);                                      -- J2 acierta la B de J1
    assert fase = F_ACIERTO and rosco(1) = ACERTADA and a2 = 1
      report "1) el rebote acertado ilumina la B de J2 y le suma 1" severity error;
    pregunta(2, '1', "1) J2 juega ya desde la C");
    assert n_turnos <= 1 report "1) tras el rebote no hay pantalla de turno" severity error;
    assert a1 = 1 and f1 = 1 and a2 = 1 and f2 = 0 report "1) marcadores" severity error;

    -- 2) rebote fallado -------------------------------------------------------
    responder("XXXXX");                                    -- J2 falla la C
    assert fase = F_REBOTE and turno = '0' report "2) rebote para J1" severity error;
    responder("YYYYY");                                    -- J1 contesta mal
    assert fase = F_FALLO and solucion /= respuesta report "2) se ve la solucion" severity error;
    pregunta(2, '0', "2) J1 juega ya desde SU C");
    assert f1 = 1 and f2 = 1 and a1 = 1 and a2 = 1
      report "2) el rebote fallado no penaliza" severity error;
    assert n_turnos <= 2 report "2) tras el rebote no hay pantalla de turno" severity error;

    -- 3) sin rebote: la C de J2 ya esta FALLADA ----------------------------------
    responder("XXXXX");                                    -- J1 falla la C
    assert fase = F_FALLO report "3) sin rebote: fallo normal" severity error;
    assert f1 = 2 report "3) fallo de J1" severity error;
    pasar_turno;
    pregunta(3, '1', "3) turno de J2 en la D");

    -- 4) rebote sobre una letra PASADA y sin respuesta en 10 s -----------------
    ciclos(300); pulso(pasar);                             -- J2 pasa la D
    pasar_turno;
    pregunta(3, '0', "4) J1 en la D");
    responder("XXXXX");                                    -- J1 falla la D
    assert fase = F_REBOTE and turno = '1' and rosco(3) = PASADA
      report "4) rebote sobre la D pasada de J2" severity error;
    ciclos(19000);
    assert fase = F_REBOTE report "4) los 10 s no han pasado aun" severity error;
    esperar_fase(F_FALLO, "4) a los 10 s se acaba el rebote");
    assert rosco(3) = PASADA and f2 = 1 report "4) sin respuesta: nada cambia" severity error;
    pregunta(4, '1', "4) J2 juega ya desde la E");

    report "tb_nucleo_rebote: FIN de la simulacion" severity note;
    fin_sim <= true; wait;
  end process;
end architecture;
