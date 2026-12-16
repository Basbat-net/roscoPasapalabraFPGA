-- =============================================================================
-- tb_sistema_2j: el JUEGO COMPLETO (top_pasapalabra) en modo 1 CONTRA 1.
-- Igual que tb_sistema, solo toca los pines de la placa: SW, BTNC, PS/2 (J1
-- juega con el teclado) y UART (J2 juega desde el PC, que es mas rapido de
-- simular). Mira dentro con external names para comprobar.
--
-- Guion:
--   * SW0 arriba -> la pantalla de inicio dice 1 contra 1. BTNC empieza.
--   * J1: acierta la A, falla la B -> cambio de turno.
--     Un Intro durante el segundo de pausa no cuenta; BTNC pasa el turno.
--   * J2: el display muestra un 2. Acierta su A, pasa la B -> turno de J1
--     (esta vez con Intro en vez de BTNC).
--   * J1: sigue por la C y no contesta: se le acaba el tiempo -> turno de J2.
--   * J2: acierta de la C a la Z y la B en la 2a vuelta -> rosco completo
--     -> FIN sin mas cambios de turno. Gana J2 (25-0 contra 1-1).
--   * Intro vuelve a INICIO; con SW0 abajo el modo vuelve a 1 jugador.
-- Tiempo acelerado como tb_sistema: 1 "s" = 0,5 ms simulados, 60 s por jugador.
-- =============================================================================
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.pasapalabra_pkg.all;
use work.datos_preguntas_pkg.all;
use work.tb_utilidades_pkg.all;

entity tb_sistema_2j is end entity;

architecture sim of tb_sistema_2j is
  constant SEMI  : time := 1 us;
  constant T_BIT : time := 1 us;
  constant T_J   : natural := 60;    -- segundos por jugador
  signal clk : std_logic := '0';
  signal fin : boolean := false;
  signal resetn : std_logic := '0';
  signal btnc : std_logic := '0';
  signal sw : std_logic_vector(1 downto 0) := "00";
  signal ps2c, ps2d, rx : std_logic := '1';
  signal vga_r, vga_g, vga_b : std_logic_vector(3 downto 0);
  signal vga_hs, vga_vs, dp : std_logic;
  signal an : std_logic_vector(7 downto 0);
  signal seg : std_logic_vector(6 downto 0);
  signal led : std_logic_vector(15 downto 0);
begin
  clk <= not clk after 5 ns when not fin;

  dut : entity work.top_pasapalabra
    generic map ( DIV_1KHZ => 50, DIV_1HZ => 1000, BAUD => 1_000_000,
                  PS2_TIMEOUT => 20_000, T_INI => T_J )
    port map ( CLK100MHZ => clk, CPU_RESETN => resetn, BTNC => btnc, SW => sw,
               PS2_CLK => ps2c, PS2_DATA => ps2d, UART_TXD_IN => rx,
               VGA_R => vga_r, VGA_G => vga_g, VGA_B => vga_b,
               VGA_HS => vga_hs, VGA_VS => vga_vs, AN => an, SEG => seg,
               DP => dp, LED => led );

  partida : process
    alias fase     is <<signal .tb_sistema_2j.dut.fase     : t_fase>>;
    alias letra    is <<signal .tb_sistema_2j.dut.letra    : unsigned(4 downto 0)>>;
    alias rosco    is <<signal .tb_sistema_2j.dut.rosco    : t_rosco>>;
    alias segundos is <<signal .tb_sistema_2j.dut.segundos : unsigned(7 downto 0)>>;
    alias modo     is <<signal .tb_sistema_2j.dut.modo     : t_modo>>;
    alias turno    is <<signal .tb_sistema_2j.dut.turno    : std_logic>>;
    alias a1       is <<signal .tb_sistema_2j.dut.a1       : unsigned(4 downto 0)>>;
    alias f1       is <<signal .tb_sistema_2j.dut.f1       : unsigned(4 downto 0)>>;
    alias a2       is <<signal .tb_sistema_2j.dut.a2       : unsigned(4 downto 0)>>;
    alias f2       is <<signal .tb_sistema_2j.dut.f2       : unsigned(4 downto 0)>>;
    alias ganador  is <<signal .tb_sistema_2j.dut.ganador  : t_ganador>>;

    function largo(s : string) return natural is
    begin
      for i in s'range loop
        if s(i) = NUL then return i - s'left; end if;
      end loop;
      return s'length;
    end function;

    procedure esperar_letra(n : natural; j : std_logic) is
    begin
      if not (fase = F_JUEGO and letra = n) then
        wait until fase = F_JUEGO and letra = n for 40 ms;
      end if;
      assert fase = F_JUEGO and letra = n and turno = j
        report "FALLO: no se pregunta la letra " & integer'image(n) & " al jugador " &
               std_logic'image(j) severity failure;
      wait for 2 us;
    end procedure;

    -- b = banco de preguntas: 0 = PREGUNTAS (J1), 1 = PREGUNTAS_J2 (J2)
    procedure teclear(n : natural; extra : character := NUL; b : natural := 0) is
      constant s : string := BANCOS(b)(n).solucion;
    begin
      for i in 1 to largo(s) loop
        ps2_tecla(ps2c, ps2d, codigo_ps2(s(i)), SEMI);
      end loop;
      if extra /= NUL then ps2_tecla(ps2c, ps2d, codigo_ps2(extra), SEMI); end if;
    end procedure;

    -- respuesta correcta por la UART (en minusculas) + CR
    procedure uart_contestar(n : natural; b : natural := 1) is
      constant s : string := BANCOS(b)(n).solucion;
    begin
      for i in 1 to largo(s) loop
        if s(i) = '~' then
          uart_byte(rx, x"C3", T_BIT); uart_byte(rx, x"B1", T_BIT);
        else
          uart_byte(rx, std_logic_vector(to_unsigned(character'pos(s(i)) + 32, 8)), T_BIT);
        end if;
      end loop;
      uart_byte(rx, x"0D", T_BIT);
    end procedure;

    procedure intro is begin ps2_tecla(ps2c, ps2d, x"5A", SEMI); end procedure;
    procedure pulsar_btnc is begin btnc <= '1'; wait for 20 us; btnc <= '0'; end procedure;

    procedure esperar_resultado(esperado : t_estado; n : natural) is
    begin
      wait for 5 us;
      assert rosco(n) = esperado
        report "FALLO: estado incorrecto en la letra " & integer'image(n) severity failure;
    end procedure;

    -- espera a que el display encienda el digito 4 y devuelve sus segmentos
    procedure digito4(s : out std_logic_vector(6 downto 0)) is
    begin
      wait until an(4) = '0' for 1 ms;
      assert an(4) = '0' report "FALLO: el digito 4 no se enciende" severity failure;
      wait for 20 ns;
      s := seg;
    end procedure;

    procedure esperar_turno is
    begin
      if fase /= F_TURNO then wait until fase = F_TURNO for 40 ms; end if;
      assert fase = F_TURNO report "FALLO: no sale la pantalla de TURNO" severity failure;
    end procedure;

    variable s7 : std_logic_vector(6 downto 0);
  begin
    sw <= "01";                         -- SW0 arriba: 1 contra 1
    wait for 1 us;
    resetn <= '1';
    wait for 10 us;
    assert fase = F_INICIO and modo = "01" report "FALLO: INICIO en 1 contra 1" severity failure;
    pulsar_btnc;

    -- J1 -------------------------------------------------------------------
    esperar_letra(0, '0'); teclear(0); intro; esperar_resultado(ACERTADA, 0);
    digito4(s7);
    assert s7 = not "0000110" report "FALLO: el display deberia mostrar el jugador 1" severity failure;
    esperar_letra(1, '0'); teclear(1, 'X'); intro; esperar_resultado(FALLADA, 1);
    report "J1: acierta la A y falla la B";

    esperar_turno;
    wait for 100 us;                    -- dentro del segundo de pausa (0,5 ms)
    intro; wait for 10 us;
    assert fase = F_TURNO and turno = '0'
      report "FALLO: un Intro durante la pausa no debe pasar el turno" severity failure;
    wait for 600 us;                    -- se acaba la pausa
    assert fase = F_TURNO report "FALLO: TURNO espera a BTNC" severity failure;
    pulsar_btnc;

    -- J2 -------------------------------------------------------------------
    esperar_letra(0, '1');
    assert rosco(0) = PENDIENTE and segundos = T_J
      report "FALLO: J2 tiene su rosco y su reloj enteros" severity failure;
    digito4(s7);
    assert s7 = not "1011011" report "FALLO: el display deberia mostrar el jugador 2" severity failure;
    uart_contestar(0); esperar_resultado(ACERTADA, 0);
    esperar_letra(1, '1'); uart_byte(rx, x"20", T_BIT);   -- espacio = pasapalabra
    esperar_resultado(PASADA, 1);
    report "J2: acierta la A y pasa la B";
    esperar_turno; wait for 700 us; intro;                  -- esta vez con Intro

    -- J1 se queda sin tiempo -------------------------------------------------
    esperar_letra(2, '0');
    assert rosco(0) = ACERTADA and rosco(1) = FALLADA
      report "FALLO: J1 recupera su rosco" severity failure;
    esperar_turno;
    assert segundos = 0 report "FALLO: J1 deberia estar sin tiempo" severity failure;
    report "J1: sin tiempo";
    wait for 700 us; pulsar_btnc;

    -- J2 termina el rosco ----------------------------------------------------
    for n in 2 to N_LETRAS-1 loop
      esperar_letra(n, '1'); uart_contestar(n); esperar_resultado(ACERTADA, n);
    end loop;
    esperar_letra(1, '1'); uart_contestar(1); esperar_resultado(ACERTADA, 1);
    report "J2: rosco completo";

    wait until fase = F_FIN for 5 ms;
    assert fase = F_FIN report "FALLO: no llega a FIN" severity failure;
    assert a1 = 1 and f1 = 1 and a2 = 25 and f2 = 0
      report "FALLO: marcadores J1 " & integer'image(to_integer(a1)) & "-" &
             integer'image(to_integer(f1)) & ", J2 " & integer'image(to_integer(a2)) &
             "-" & integer'image(to_integer(f2)) severity failure;
    assert ganador = GANA_J2 report "FALLO: deberia ganar J2" severity failure;
    wait until an(4) = '0' for 1 ms;
    wait for 20 ns;
    assert seg = "1111111" report "FALLO: en FIN el digito 4 va apagado" severity failure;
    report "FIN: gana J2 (25-0 contra 1-1)";

    -- Vuelta a INICIO y modo 1 jugador --------------------------------------
    intro; wait for 5 us;
    assert fase = F_INICIO report "FALLO: Intro no vuelve a INICIO" severity failure;
    sw <= "00"; wait for 1 us;
    assert modo = "00" report "FALLO: con SW0 abajo deberia ser 1 jugador" severity failure;

    report "tb_sistema_2j: PARTIDA 1 CONTRA 1 COMPLETA OK";
    fin <= true;
    wait;
  end process;
end architecture;
