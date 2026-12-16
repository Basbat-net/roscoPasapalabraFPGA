-- =============================================================================
-- tb_entrada_jugador: prueba la parte 3 de entrada (teclado + UART + buffer +
-- boton) sin el resto del juego.
--   1) PS/2: escribe H O L A, borra una letra, escribe la Ñ -> "HOLÑ"
--   2) Una trama con paridad mala se descarta
--   3) Intro del teclado numerico (E0 5A) da pulso de enter y de btn_inicio
--   4) Espacio -> pasar
--   5) limpiar_buffer vacia; Intro con el buffer vacio NO llega como tecla_enter
--   6) UART: "ab" + UTF-8 ñ + DEL + "c" + CR LF -> "ABC", UN solo enter
--   7) Buffer lleno: la letra 17 se ignora
--   8) Antirrebote: un rebote corto no da pulso; una pulsacion larga da UNO
-- =============================================================================
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.pasapalabra_pkg.all;
use work.tb_utilidades_pkg.all;

entity tb_entrada_jugador is end entity;

architecture sim of tb_entrada_jugador is
  constant SEMI  : time := 1 us;        -- PS/2 acelerado (real: ~40 us)
  constant T_BIT : time := 1 us;        -- UART a 1 Mbaudio en simulacion
  signal clk : std_logic := '0';
  signal fin : boolean := false;
  signal rst : std_logic := '1';
  signal ce_1khz : std_logic := '0';
  signal ps2c, ps2d, rx : std_logic := '1';
  signal btnc, limpiar : std_logic := '0';
  signal btn_inicio, enter, pasar : std_logic;
  signal respuesta : t_texto;
  signal ultimo : std_logic_vector(7 downto 0);
  signal act_ps2, act_uart : std_logic;
  signal longitud : unsigned(4 downto 0);
  signal n_enter, n_inicio, n_pasar : natural := 0;
begin
  clk <= not clk after 5 ns when not fin;

  process   -- ce_1khz acelerado: cada 10 ciclos
    variable n : natural := 0;
  begin
    wait until rising_edge(clk);
    n := (n + 1) mod 10;
    if n = 0 then ce_1khz <= '1'; else ce_1khz <= '0'; end if;
  end process;

  dut : entity work.entrada_jugador
    generic map ( CLK_HZ => 100_000_000, BAUD => 1_000_000, PS2_TIMEOUT => 20_000 )
    port map ( clk => clk, rst => rst, ce_1khz => ce_1khz, ps2_clk => ps2c,
               ps2_data => ps2d, uart_rx => rx, btnc => btnc,
               limpiar_buffer => limpiar, btn_inicio => btn_inicio,
               tecla_enter => enter, tecla_pasar => pasar, respuesta => respuesta,
               ultimo_ps2 => ultimo, actividad_ps2 => act_ps2,
               actividad_uart => act_uart, longitud => longitud );

  -- cuenta pulsos
  process (clk)
  begin
    if rising_edge(clk) then
      if enter = '1' then n_enter <= n_enter + 1; end if;
      if btn_inicio = '1' then n_inicio <= n_inicio + 1; end if;
      if pasar = '1' then n_pasar <= n_pasar + 1; end if;
    end if;
  end process;

  estimulos : process
    procedure comprobar(s : string; msg : string) is
    begin
      assert respuesta = a_texto(s)
        report "FALLO (" & msg & "): el buffer no contiene '" & s & "'" severity error;
    end procedure;
    constant HOLA : string(1 to 4) := "HOLA";
    procedure vaciar is
    begin
      wait until rising_edge(clk); limpiar <= '1';
      wait until rising_edge(clk); limpiar <= '0';
      wait until rising_edge(clk);
    end procedure;
  begin
    wait for 100 ns; rst <= '0'; wait for 100 ns;

    -- 1) HOLA, retroceso, enie
    for i in 1 to 4 loop
      ps2_tecla(ps2c, ps2d, codigo_ps2(HOLA(i)), SEMI);
    end loop;
    comprobar("HOLA", "PS2 HOLA");
    ps2_tecla(ps2c, ps2d, x"66", SEMI);                    -- retroceso
    comprobar("HOL", "PS2 retroceso");
    ps2_tecla(ps2c, ps2d, x"4C", SEMI);                    -- enie
    comprobar("HOL~", "PS2 enie");
    assert ultimo = x"4C" report "FALLO: LED de ultimo codigo" severity error;
    report "1) PS2 letras, retroceso y enie: OK";

    -- 2) paridad mala: se descarta
    ps2_byte(ps2c, ps2d, x"1C", SEMI, paridad_mala => true);
    comprobar("HOL~", "paridad mala");
    report "2) trama con paridad mala descartada: OK";

    -- 3) Intro del teclado numerico
    ps2_tecla(ps2c, ps2d, x"5A", SEMI, extendida => true);
    assert n_enter = 1 and n_inicio = 1
      report "FALLO: Intro extendido" severity error;
    report "3) Intro (E0 5A): OK";

    -- 4) Espacio = pasapalabra; las flechas (E0 xx) se ignoran
    ps2_tecla(ps2c, ps2d, x"29", SEMI);
    ps2_tecla(ps2c, ps2d, x"6B", SEMI, extendida => true); -- flecha izquierda
    assert n_pasar = 1 report "FALLO: espacio" severity error;
    comprobar("HOL~", "flecha ignorada");
    report "4) Espacio = pasar, flechas ignoradas: OK";

    -- 5) limpiar y Intro con buffer vacio
    vaciar;
    comprobar("", "limpiar");
    ps2_tecla(ps2c, ps2d, x"5A", SEMI);
    assert n_enter = 1 and n_inicio = 2
      report "FALLO: Intro con buffer vacio no debe ir a la FSM" severity error;
    report "5) limpiar e Intro con buffer vacio: OK";

    -- 6) UART
    uart_byte(rx, x"61", T_BIT);  -- a
    uart_byte(rx, x"62", T_BIT);  -- b
    uart_byte(rx, x"C3", T_BIT);  -- enie en UTF-8
    uart_byte(rx, x"B1", T_BIT);
    comprobar("AB~", "UART ab enie");
    uart_byte(rx, x"7F", T_BIT);  -- DEL
    uart_byte(rx, x"63", T_BIT);  -- c
    comprobar("ABC", "UART borrar");
    uart_byte(rx, x"0D", T_BIT);  -- CR
    uart_byte(rx, x"0A", T_BIT);  -- LF (se ignora tras CR)
    assert n_enter = 2 report "FALLO: CR LF debe dar un solo enter" severity error;
    uart_byte(rx, x"20", T_BIT);
    assert n_pasar = 2 report "FALLO: espacio por UART" severity error;
    report "6) UART (minusculas, enie UTF-8, DEL, CR LF, espacio): OK";

    -- 7) buffer lleno
    vaciar;
    for i in 1 to 17 loop uart_byte(rx, x"5A", T_BIT); end loop;
    comprobar("ZZZZZZZZZZZZZZZZ", "buffer lleno");
    assert longitud = 16 report "FALLO: longitud" severity error;
    report "7) buffer lleno (16): OK";

    -- 8) antirrebote: pico de 2 "ms" (20 ciclos) no cuenta; 30 "ms" si
    btnc <= '1'; wait for 200 ns; btnc <= '0'; wait for 2 us;
    assert n_inicio = 3 report "FALLO: un rebote ha dado pulso" severity error;
    btnc <= '1'; wait for 3 us; btnc <= '0'; wait for 3 us;
    assert n_inicio = 4 report "FALLO: pulsacion larga sin pulso (o mas de uno)" severity error;
    report "8) antirrebote: OK";

    report "tb_entrada_jugador: TODO OK";
    fin <= true;
    wait;
  end process;
end architecture;
