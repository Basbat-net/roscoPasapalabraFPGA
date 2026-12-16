-- =============================================================================
-- Testbench de integracion del nucleo en MODO 1 CONTRA 1 (SW0 arriba).
-- Partida con el guion:
--   * J1 acierta la A (sigue J1), falla la B -> turno de J2
--     (en la partida se mueve el switch: no debe cambiar el modo)
--   * J2 empieza por SU A con el reloj entero; dice pasapalabra -> turno de J1
--   * J1 sigue por la C (su rosco y su letra se conservan); no contesta y se le
--     acaba el tiempo -> J1 terminado -> turno de J2
--   * J2 sigue por la B y acierta todo (incluida la A en la 2a vuelta)
--     -> J2 completa el rosco -> FIN (no hay mas cambios de turno)
--   * Ganador: J2 (25-0 contra 1-1)
--   * J2 juega con SU banco de preguntas (PREGUNTAS_J2)
-- Despues, otra partida con SW0 abajo: un fallo NO cambia el turno.
-- Mismos clock enables acelerados que tb_nucleo_juego.
-- =============================================================================
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.pasapalabra_pkg.all;
use work.datos_preguntas_pkg.all;

entity tb_nucleo_2j is end entity;

architecture sim of tb_nucleo_2j is
  constant T_INI : natural := 30;
  signal clk : std_logic := '0';
  signal fin_sim : boolean := false;
  signal rst, ce_1hz, ce_1khz, btn, enter, pasar : std_logic := '0';
  signal respuesta, solucion : t_texto := (others => '0');
  signal limpiar_buffer, lanzar_audio : std_logic;
  signal rosco : t_rosco;
  signal letra_actual, aciertos, fallos : unsigned(4 downto 0);
  signal a1, f1, a2, f2 : unsigned(4 downto 0);
  signal fase : t_fase;
  signal segundos : unsigned(7 downto 0);
  signal txt_col : unsigned(5 downto 0) := (others => '0');
  signal txt_char : t_char;
  signal modo_sw, modo : t_modo := "00";
  signal turno : std_logic;
  signal ganador : t_ganador;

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
               ganador => ganador );

  estimulos : process
    procedure ciclos(n : natural) is
    begin for i in 1 to n loop wait until rising_edge(clk); end loop; wait for 1 ns; end procedure;
    procedure pulso(signal s : out std_logic) is
    begin s <= '1'; ciclos(1); s <= '0'; end procedure;

    -- espera la siguiente pregunta y devuelve su letra
    procedure esperar_pregunta(l : out natural) is
    begin
      wait until rising_edge(clk) and lanzar_audio = '1';
      ciclos(3);
      l := to_integer(letra_actual);
    end procedure;

    procedure contestar(s : string; acierto_esperado : boolean) is
    begin
      ciclos(300);
      respuesta <= a_texto(s); ciclos(2);
      pulso(enter);
      ciclos(3);
      if acierto_esperado then
        assert fase = F_ACIERTO report "esperaba ACIERTO con " & s severity error;
      else
        assert fase = F_FALLO report "esperaba FALLO con " & s severity error;
      end if;
      wait until rising_edge(clk) and fase /= F_ACIERTO and fase /= F_FALLO;
      wait for 1 ns;
    end procedure;

    -- pantalla de cambio de turno: espera la pausa y pulsa BTNC
    procedure pasar_turno(de : std_logic; que : string) is
      variable s : unsigned(7 downto 0);
    begin
      assert fase = F_TURNO report que & ": esperaba pantalla de TURNO" severity error;
      assert turno = de report que & ": el turno no cambia hasta pulsar BTNC" severity error;
      s := segundos;
      ciclos(3000);                     -- 1,5 "s" (pausa de 1 s y algo mas)
      assert fase = F_TURNO and segundos = s
        report que & ": en TURNO el crono esta parado y se espera BTNC" severity error;
      pulso(btn);
      ciclos(2);
      assert turno = not de report que & ": BTNC deberia pasar el turno" severity error;
    end procedure;

    variable l : natural;
    variable vueltas : natural := 0;
  begin
    rst <= '1'; ciclos(2); rst <= '0'; ciclos(2);

    ---------------------------------------------------------- partida 1 (1 contra 1)
    modo_sw <= "01"; ciclos(2);
    assert modo = "01" report "en INICIO el modo sigue al switch" severity error;
    pulso(btn);
    modo_sw <= "00";                    -- mover el switch en la partida no hace nada
    esperar_pregunta(l);
    assert modo = "01" and turno = '0' and l = 0 report "empieza J1 por la A" severity error;

    contestar(recortar(PREGUNTAS(0).solucion), true);       -- J1 acierta la A
    esperar_pregunta(l);
    assert turno = '0' and l = 1 report "tras acertar sigue J1 con la B" severity error;
    contestar("XXXXX", false);                               -- J1 falla la B
    pasar_turno('0', "J1 falla");

    esperar_pregunta(l);
    assert l = 0 and segundos = T_INI and aciertos = 0 and rosco(0) = PENDIENTE
      report "J2 empieza por SU A, con su reloj entero y su rosco limpio" severity error;
    ciclos(300);
    pulso(pasar);                                            -- J2 pasa la A
    ciclos(2);
    assert rosco(0) = PASADA report "la A de J2 deberia estar PASADA" severity error;
    pasar_turno('1', "J2 pasa");

    esperar_pregunta(l);
    assert l = 2 and rosco(0) = ACERTADA and rosco(1) = FALLADA and aciertos = 1 and fallos = 1
      report "J1 sigue por la C con su rosco y su marcador" severity error;
    wait until rising_edge(clk) and fase = F_TURNO;         -- J1 no contesta
    wait for 1 ns;
    assert segundos = 0 report "J1 se ha quedado sin tiempo" severity error;
    pasar_turno('0', "J1 sin tiempo");

    loop                                                     -- J2 acierta todo
      wait until rising_edge(clk) and (lanzar_audio = '1' or fase = F_FIN or fase = F_TURNO);
      exit when fase = F_FIN or fase = F_TURNO;
      ciclos(3);
      l := to_integer(letra_actual);
      if vueltas = 0 then
        assert l = 1 report "J2 sigue por la B" severity error;
      end if;
      assert turno = '1' report "con J1 terminado solo juega J2" severity error;
      txt_col <= to_unsigned(20, 6); ciclos(2);              -- enunciado del banco de J2
      assert txt_char = a_char(PREGUNTAS_J2(l).enunciado(21))
        report "J2 deberia ver SUS preguntas (preguntas_j2.csv)" severity error;
      contestar(recortar(PREGUNTAS_J2(l).solucion), true);
      vueltas := vueltas + 1;
      assert vueltas < 40 report "la partida no termina" severity failure;
    end loop;
    ciclos(2);                          -- TERMINA_JUGADOR dura 1 ciclo
    assert fase = F_FIN report "J2 completa el rosco con J1 terminado: FIN" severity error;
    assert vueltas = 25 report "J2 deberia contestar 25 preguntas" severity error;
    assert a1 = 1 and f1 = 1 and a2 = 25 and f2 = 0
      report "marcadores finales J1 " & integer'image(to_integer(a1)) & "-" &
             integer'image(to_integer(f1)) & ", J2 " & integer'image(to_integer(a2)) &
             "-" & integer'image(to_integer(f2)) severity error;
    assert ganador = GANA_J2 report "deberia ganar J2" severity error;
    report "partida 1 (1 contra 1) OK";

    ---------------------------------------------------------- partida 2 (1 jugador)
    pulso(btn); ciclos(2);
    assert fase = F_INICIO and modo = "00" and turno = '0' and a1 = 0 and a2 = 0
      report "nueva partida no limpia" severity error;
    pulso(btn);
    esperar_pregunta(l);
    contestar("XXXXX", false);                               -- falla la A
    esperar_pregunta(l);
    assert l = 1 and turno = '0' report "modo 1 jugador: el fallo no cambia el turno" severity error;
    report "partida 2 (1 jugador) OK";

    report "tb_nucleo_2j: FIN de la simulacion" severity note;
    fin_sim <= true; wait;
  end process;
end architecture;
