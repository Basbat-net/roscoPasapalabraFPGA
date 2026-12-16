-- =============================================================================
-- tb_sistema_rebote: el JUEGO COMPLETO (top_pasapalabra) en modo 1 contra 1
-- CON REBOTE (SW1 y SW0 arriba), tocando solo los pines:
--   * J1 (teclado) acierta la A y falla la B -> rebote: J2 (UART) la acierta.
--     Se ve el rosco de J2 y el display muestra un 2.
--   * J2 juega ya desde la C, sin pantalla de turno, y la falla -> rebote:
--     J1 la acierta por teclado.
--   * J1 juega ya desde la D.
-- Mismos tiempos acelerados que tb_sistema_2j.
-- =============================================================================
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.pasapalabra_pkg.all;
use work.datos_preguntas_pkg.all;
use work.tb_utilidades_pkg.all;

entity tb_sistema_rebote is end entity;

architecture sim of tb_sistema_rebote is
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
    alias fase     is <<signal .tb_sistema_rebote.dut.fase     : t_fase>>;
    alias letra    is <<signal .tb_sistema_rebote.dut.letra    : unsigned(4 downto 0)>>;
    alias rosco    is <<signal .tb_sistema_rebote.dut.rosco    : t_rosco>>;
    alias segundos is <<signal .tb_sistema_rebote.dut.segundos : unsigned(7 downto 0)>>;
    alias modo     is <<signal .tb_sistema_rebote.dut.modo     : t_modo>>;
    alias turno    is <<signal .tb_sistema_rebote.dut.turno    : std_logic>>;
    alias a1       is <<signal .tb_sistema_rebote.dut.a1       : unsigned(4 downto 0)>>;
    alias f1       is <<signal .tb_sistema_rebote.dut.f1       : unsigned(4 downto 0)>>;
    alias a2       is <<signal .tb_sistema_rebote.dut.a2       : unsigned(4 downto 0)>>;
    alias f2       is <<signal .tb_sistema_rebote.dut.f2       : unsigned(4 downto 0)>>;
    alias ganador  is <<signal .tb_sistema_rebote.dut.ganador  : t_ganador>>;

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
    sw <= "11";                         -- SW1 y SW0 arriba: 1 contra 1 con rebote
    wait for 1 us;
    resetn <= '1';
    wait for 10 us;
    assert fase = F_INICIO and modo = "11" report "FALLO: INICIO en modo rebote" severity failure;
    pulsar_btnc;

    -- J1 acierta la A y falla la B -> rebote para J2, que la acierta por UART
    esperar_letra(0, '0'); teclear(0); intro; esperar_resultado(ACERTADA, 0);
    esperar_letra(1, '0'); teclear(1, 'X'); intro;
    wait for 5 us;
    assert fase = F_REBOTE and turno = '1' and rosco(1) = PENDIENTE
      report "FALLO: deberia haber rebote para J2 (se ve su rosco)" severity failure;
    digito4(s7);
    assert s7 = not "1011011" report "FALLO: en el rebote el display muestra al 2" severity failure;
    uart_contestar(1, 0); esperar_resultado(ACERTADA, 1);   -- pregunta de J1
    assert fase = F_ACIERTO and a2 = 1 and f1 = 1
      report "FALLO: rebote acertado: B de J2 verde y +1 para J2" severity failure;
    report "Rebote acertado por J2";

    -- J2 juega ya desde la C (sin pantalla de turno) y la falla
    esperar_letra(2, '1');
    uart_byte(rx, x"51", T_BIT); uart_byte(rx, x"0D", T_BIT);   -- "Q" + CR: mal
    wait for 5 us;
    assert fase = F_REBOTE and turno = '0' report "FALLO: rebote para J1" severity failure;
    -- J1 rebota por teclado y acierta la C
    teclear(2, NUL, 1); intro; esperar_resultado(ACERTADA, 2);   -- pregunta de J2
    assert a1 = 2 and f2 = 1 report "FALLO: rebote acertado por J1" severity failure;
    report "Rebote acertado por J1";

    -- J1 juega ya desde la D
    esperar_letra(3, '0');
    report "J1 sigue desde la D";

    report "tb_sistema_rebote: REBOTE OK";
    fin <= true;
    wait;
  end process;
end architecture;
