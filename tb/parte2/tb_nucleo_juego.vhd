-- =============================================================================
-- Testbench de integracion de toda la parte 2 (nucleo_juego).
-- Juega dos partidas reales escribiendo respuestas como lo haria el teclado:
--  Partida 1: falla la B, pasa la C, acierta el resto; en la 2a vuelta
--             acierta la C. Debe acabar 24 aciertos, 1 fallo, rosco completo.
--  Partida 2: no contesta nada y se acaba el tiempo.
-- Los clock enables van acelerados para que la simulacion sea corta:
-- ce_1khz cada 2 ciclos (1 s de pausa = 2000 ciclos) y ce_1hz cada 500 ciclos.
-- =============================================================================
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.pasapalabra_pkg.all;
use work.datos_preguntas_pkg.all;

entity tb_nucleo_juego is end entity;

architecture sim of tb_nucleo_juego is
  constant T_INI : natural := 30;
  signal clk : std_logic := '0';
  signal fin_sim : boolean := false;
  signal rst, ce_1hz, ce_1khz, btn, enter, pasar : std_logic := '0';
  signal respuesta, solucion : t_texto := (others => '0');
  signal limpiar_buffer, lanzar_audio : std_logic;
  signal rosco : t_rosco;
  signal letra_actual, aciertos, fallos : unsigned(4 downto 0);
  signal fase : t_fase;
  signal segundos : unsigned(7 downto 0);
  signal txt_col : unsigned(5 downto 0) := (others => '0');
  signal txt_char : t_char;
  signal audio_ini : unsigned(18 downto 0);
  signal audio_len : unsigned(15 downto 0);

  -- respuesta correcta = solucion de datos_preguntas_pkg hasta el primer NUL
  -- (asi el test sigue valiendo si cambiais las preguntas)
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

  -- buffer de respuesta "de mentira": se vacia cuando la FSM lo pide
  -- (el de verdad es de P3; aqui el testbench escribe 'respuesta' directamente)

  dut : entity work.nucleo_juego
    generic map ( T_INI => T_INI )
    port map ( clk => clk, rst => rst, ce_1hz => ce_1hz, ce_1khz => ce_1khz,
               btn_inicio => btn, tecla_enter => enter, tecla_pasar => pasar,
               respuesta => respuesta, limpiar_buffer => limpiar_buffer,
               rosco => rosco, letra_actual => letra_actual, fase => fase,
               segundos => segundos, aciertos => aciertos, fallos => fallos,
               solucion => solucion, txt_col => txt_col, txt_char => txt_char,
               lanzar_audio => lanzar_audio, audio_ini => audio_ini, audio_len => audio_len );

  estimulos : process
    procedure ciclos(n : natural) is
    begin for i in 1 to n loop wait until rising_edge(clk); end loop; wait for 1 ns; end procedure;
    procedure pulso(signal s : out std_logic) is
    begin s <= '1'; ciclos(1); s <= '0'; end procedure;

    -- espera a que aparezca una pregunta y devuelve su letra
    procedure esperar_pregunta(l : out natural) is
    begin
      wait until rising_edge(clk) and lanzar_audio = '1';
      ciclos(3);
      l := to_integer(letra_actual);
    end procedure;

    -- escribe una respuesta y pulsa enter; espera a que termine la pausa
    procedure contestar(s : string; acierto_esperado : boolean) is
    begin
      ciclos(300);                      -- "tiempo de pensar": corre el crono
      respuesta <= a_texto(s); ciclos(2);
      pulso(enter);
      ciclos(3);
      if acierto_esperado then
        assert fase = F_ACIERTO report "esperaba ACIERTO con " & s severity error;
      else
        assert fase = F_FALLO report "esperaba FALLO con " & s severity error;
        assert solucion /= respuesta report "la VGA deberia tener la solucion" severity error;
      end if;
      wait until rising_edge(clk) and fase /= F_ACIERTO and fase /= F_FALLO;
    end procedure;

    variable l : natural;
    variable vueltas : natural := 0;
  begin
    rst <= '1'; ciclos(2); rst <= '0'; ciclos(2);
    assert fase = F_INICIO and segundos = T_INI report "estado inicial" severity error;

    ---------------------------------------------------------------- partida 1
    pulso(btn);
    loop
      wait until rising_edge(clk) and (lanzar_audio = '1' or fase = F_FIN);
      exit when fase = F_FIN;
      ciclos(3);
      l := to_integer(letra_actual);
      -- el enunciado de la letra actual esta en la ROM (columna 12 = la letra)
      txt_col <= to_unsigned(12, 6); ciclos(2);
      assert txt_char = a_char(PREGUNTAS(l).enunciado(13)) report "enunciado de otra letra" severity error;
      assert audio_len = 4000 report "audio_len" severity error;

      if l = 1 then
        contestar("XXXXX", false);                     -- falla la B
      elsif l = 2 and rosco(2) = PENDIENTE then
        respuesta <= a_texto("CEB"); ciclos(2);
        pulso(pasar);                                   -- pasa la C
        ciclos(2);
        assert rosco(2) = PASADA report "la C deberia estar PASADA" severity error;
      else
        contestar(recortar(PREGUNTAS(l).solucion), true);
      end if;
      vueltas := vueltas + 1;
      assert vueltas < 40 report "la partida no termina" severity failure;
    end loop;

    assert aciertos = 24 and fallos = 1
      report "marcador final " & integer'image(to_integer(aciertos)) & "-" &
             integer'image(to_integer(fallos)) severity error;
    assert rosco(1) = FALLADA and rosco(2) = ACERTADA and rosco(13) = ACERTADA
      report "rosco final" severity error;
    assert vueltas = 26 report "deberia haber 26 preguntas (25 + la C otra vez)" severity error;
    assert segundos > 0 report "no deberia haberse acabado el tiempo" severity error;
    report "partida 1 OK: " & integer'image(T_INI - to_integer(segundos)) & " s usados";

    ---------------------------------------------------------------- partida 2
    pulso(btn); ciclos(2);
    assert fase = F_INICIO and aciertos = 0 and segundos = T_INI
      report "nueva partida no limpia" severity error;
    pulso(btn);
    esperar_pregunta(l);
    assert l = 0 report "la partida debe empezar por la A" severity error;
    wait until rising_edge(clk) and fase = F_FIN;      -- no contesta nada
    assert segundos = 0 and aciertos = 0 and fallos = 0 report "fin por tiempo" severity error;
    report "partida 2 OK: fin por tiempo";

    report "tb_nucleo_juego: FIN de la simulacion" severity note;
    fin_sim <= true; wait;
  end process;
end architecture;
