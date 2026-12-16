-- =============================================================================
-- tb_sistema: el JUEGO COMPLETO (top_pasapalabra) jugando una partida.
-- El testbench solo toca los pines de la placa: BTNC, PS2_CLK/PS2_DATA (hace de
-- teclado) y UART_TXD_IN (hace de PC). Para comprobar resultados mira dentro
-- del diseno con "external names" de VHDL-2008 (<<signal .tb_sistema.dut...>>).
--
-- Guion de la partida (las respuestas se sacan de datos_preguntas_pkg, asi que
-- el test sigue valiendo si cambiais las preguntas):
--   * Empieza con BTNC.
--   * A: respuesta correcta por teclado                       -> acertada
--   * B: respuesta mal escrita (se anade una X)               -> fallada
--   * C: barra espaciadora                                    -> pasada
--   * D: escribe una letra de mas, la borra con Retroceso     -> acertada
--   * E: respuesta por la UART en minusculas + CR LF (plan B) -> acertada
--   * Resto (incluida la Ñ): por teclado                      -> acertadas
--   * Segunda vuelta: vuelve a la C y se acierta por la UART
--   * Fin: 24 aciertos, 1 fallo, fase FIN, rosco sin pendientes, el tiempo no
--     se ha agotado. Intro vuelve a la pantalla de inicio.
-- Ademas comprueba que la VGA genera sincronismos y el display multiplexa.
--
-- Tiempo acelerado: 1 "ms" = 50 ciclos, 1 "s" = 50 000 ciclos (0,5 ms simulados).
-- =============================================================================
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.pasapalabra_pkg.all;
use work.datos_preguntas_pkg.all;
use work.tb_utilidades_pkg.all;

entity tb_sistema is end entity;

architecture sim of tb_sistema is
  constant SEMI  : time := 1 us;     -- PS/2 acelerado
  constant T_BIT : time := 1 us;     -- UART a 1 Mbaudio
  signal clk : std_logic := '0';
  signal fin : boolean := false;
  signal resetn : std_logic := '0';
  signal btnc : std_logic := '0';
  signal ps2c, ps2d, rx : std_logic := '1';
  signal vga_r, vga_g, vga_b : std_logic_vector(3 downto 0);
  signal vga_hs, vga_vs, dp : std_logic;
  signal an : std_logic_vector(7 downto 0);
  signal seg : std_logic_vector(6 downto 0);
  signal led : std_logic_vector(15 downto 0);
  signal n_hs, n_vs : natural := 0;
begin
  clk <= not clk after 5 ns when not fin;

  dut : entity work.top_pasapalabra
    generic map ( DIV_1KHZ => 50, DIV_1HZ => 1000, BAUD => 1_000_000,
                  PS2_TIMEOUT => 20_000, T_INI => T_PARTIDA )
    port map ( CLK100MHZ => clk, CPU_RESETN => resetn, BTNC => btnc,
               PS2_CLK => ps2c, PS2_DATA => ps2d, UART_TXD_IN => rx,
               VGA_R => vga_r, VGA_G => vga_g, VGA_B => vga_b,
               VGA_HS => vga_hs, VGA_VS => vga_vs, AN => an, SEG => seg,
               DP => dp, LED => led );

  -- cuenta pulsos de sincronismo VGA
  process (vga_hs) begin if falling_edge(vga_hs) then n_hs <= n_hs + 1; end if; end process;
  process (vga_vs) begin if falling_edge(vga_vs) then n_vs <= n_vs + 1; end if; end process;

  jugador : process
    alias fase     is <<signal .tb_sistema.dut.fase     : t_fase>>;
    alias letra    is <<signal .tb_sistema.dut.letra    : unsigned(4 downto 0)>>;
    alias rosco    is <<signal .tb_sistema.dut.rosco    : t_rosco>>;
    alias aciertos is <<signal .tb_sistema.dut.aciertos : unsigned(4 downto 0)>>;
    alias fallos   is <<signal .tb_sistema.dut.fallos   : unsigned(4 downto 0)>>;
    alias segundos is <<signal .tb_sistema.dut.segundos : unsigned(7 downto 0)>>;
    alias resp     is <<signal .tb_sistema.dut.respuesta: t_texto>>;

    -- longitud real de una solucion (hasta el primer NUL)
    function largo(s : string) return natural is
    begin
      for i in s'range loop
        if s(i) = NUL then return i - s'left; end if;
      end loop;
      return s'length;
    end function;

    -- espera a que la FSM este preguntando la letra n
    procedure esperar_letra(n : natural) is
    begin
      if not (fase = F_JUEGO and letra = n) then
        wait until fase = F_JUEGO and letra = n for 20 ms;
      end if;
      assert fase = F_JUEGO and letra = n
        report "FALLO: la FSM no pregunta la letra " & integer'image(n) severity failure;
      wait for 2 us;
    end procedure;

    -- escribe la solucion de la letra n por el teclado PS/2
    procedure teclear(n : natural; extra : character := NUL) is
      constant s : string := PREGUNTAS(n).solucion;
    begin
      for i in 1 to largo(s) loop
        ps2_tecla(ps2c, ps2d, codigo_ps2(s(i)), SEMI);
      end loop;
      if extra /= NUL then ps2_tecla(ps2c, ps2d, codigo_ps2(extra), SEMI); end if;
    end procedure;

    -- escribe la solucion de la letra n por la UART, en minusculas
    procedure uart_escribir(n : natural) is
      constant s : string := PREGUNTAS(n).solucion;
      variable c : natural;
    begin
      for i in 1 to largo(s) loop
        c := character'pos(s(i));
        if s(i) = '~' then
          uart_byte(rx, x"C3", T_BIT); uart_byte(rx, x"B1", T_BIT);   -- ñ UTF-8
        else
          uart_byte(rx, std_logic_vector(to_unsigned(c + 32, 8)), T_BIT);
        end if;
      end loop;
    end procedure;

    procedure intro is
    begin
      ps2_tecla(ps2c, ps2d, x"5A", SEMI);
    end procedure;

    procedure esperar_resultado(esperado : t_estado; n : natural) is
    begin
      wait for 5 us;
      assert rosco(n) = esperado
        report "FALLO: estado incorrecto en la letra " & integer'image(n) severity failure;
    end procedure;
  begin
    wait for 1 us;
    resetn <= '1';
    wait for 10 us;
    assert fase = F_INICIO report "FALLO: no arranca en INICIO" severity failure;

    -- Empieza la partida con BTNC (pulsacion de 40 "ms")
    btnc <= '1'; wait for 20 us; btnc <= '0';

    -- A: bien por teclado
    esperar_letra(0); teclear(0);
    intro; esperar_resultado(ACERTADA, 0);
    assert fase = F_ACIERTO report "FALLO: no muestra ACIERTO" severity failure;
    report "A: acierto por teclado OK";

    -- B: mal (sobra una X)
    esperar_letra(1); teclear(1, 'X'); intro; esperar_resultado(FALLADA, 1);
    assert fase = F_FALLO report "FALLO: no muestra FALLO" severity failure;
    report "B: fallo OK";

    -- C: pasapalabra con la barra espaciadora
    esperar_letra(2); ps2_tecla(ps2c, ps2d, codigo_ps2(' '), SEMI);
    esperar_resultado(PASADA, 2);
    report "C: pasapalabra OK";

    -- D: letra de mas + Retroceso
    esperar_letra(3); teclear(3, 'Q'); ps2_tecla(ps2c, ps2d, x"66", SEMI);
    intro; esperar_resultado(ACERTADA, 3);
    report "D: retroceso OK";

    -- E: por la UART (plan B), minusculas y CR LF
    esperar_letra(4); uart_escribir(4);
    uart_byte(rx, x"0D", T_BIT); uart_byte(rx, x"0A", T_BIT);
    esperar_resultado(ACERTADA, 4);
    report "E: respuesta por UART OK";

    -- Resto de la primera vuelta por teclado
    for n in 5 to N_LETRAS-1 loop
      esperar_letra(n); teclear(n); intro; esperar_resultado(ACERTADA, n);
    end loop;
    report "Primera vuelta completa (incluida la enie)";

    -- Segunda vuelta: solo queda la C
    esperar_letra(2); uart_escribir(2); uart_byte(rx, x"0D", T_BIT);
    esperar_resultado(ACERTADA, 2);
    report "Segunda vuelta: C acertada por UART";

    -- Final
    wait until fase = F_FIN for 20 ms;
    assert fase = F_FIN report "FALLO: no llega a FIN" severity failure;
    assert aciertos = 24 and fallos = 1
      report "FALLO: marcador " & integer'image(to_integer(aciertos)) & "-" &
             integer'image(to_integer(fallos)) severity failure;
    for n in 0 to N_LETRAS-1 loop
      assert rosco(n) /= PENDIENTE and rosco(n) /= PASADA
        report "FALLO: letra sin resolver " & integer'image(n) severity failure;
    end loop;
    assert segundos > 0 report "FALLO: se agoto el tiempo" severity failure;
    report "FIN: 24 aciertos, 1 fallo, quedan " &
           integer'image(to_integer(segundos)) & " s";

    -- Salidas fisicas
    assert n_hs > 100 and n_vs >= 1
      report "FALLO: la VGA no genera sincronismos" severity failure;
    assert an /= "11111111" report "FALLO: display apagado" severity failure;
    report "VGA: " & integer'image(n_hs) & " lineas, " & integer'image(n_vs) & " cuadros";

    -- Intro vuelve a INICIO
    intro; wait for 5 us;
    assert fase = F_INICIO report "FALLO: Intro no vuelve a INICIO" severity failure;

    report "tb_sistema: PARTIDA COMPLETA OK";
    fin <= true;
    wait;
  end process;
end architecture;
