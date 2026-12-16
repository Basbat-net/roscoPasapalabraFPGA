-- =============================================================================
-- tb_display_jugador: como tb_display_7seg pero en modo 1 contra 1: con
-- jugador = 2 el digito 4 (que en modo 1 jugador esta apagado) muestra un 2.
-- Para no esperar milisegundos, ce_1khz se pone a '1' siempre.
-- =============================================================================
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity tb_display_jugador is
end entity;

architecture sim of tb_display_jugador is
  signal clk : std_logic := '0';
  signal rst : std_logic := '1';
  signal an  : std_logic_vector(7 downto 0);
  signal seg : std_logic_vector(6 downto 0);
  signal fin : boolean := false;

  -- Lo que deberia verse: digitos 7..0 = "15020712" (el 4 = jugador 2)
  type t_esperado is array (0 to 7) of std_logic_vector(6 downto 0);  -- activo a nivel bajo, gfedcba
  constant APAGADO : std_logic_vector(6 downto 0) := "1111111";
  constant ESPERADO : t_esperado := (
    0 => not "1011011",   -- 2
    1 => not "0000110",   -- 1
    2 => not "0000111",   -- 7
    3 => not "0111111",   -- 0
    4 => not "1011011",   -- 2 (jugador del turno)
    5 => not "0111111",   -- 0
    6 => not "1101101",   -- 5
    7 => not "0000110");  -- 1
begin
  clk <= not clk after 5 ns when not fin;

  dut : entity work.display_7seg
    port map ( clk => clk, rst => rst, ce_1khz => '1',
               segundos => to_unsigned(150, 8), aciertos => to_unsigned(7, 5),
               fallos => to_unsigned(12, 5), an => an, seg => seg,
               jugador => to_unsigned(2, 2) );

  process
    variable vistos : std_logic_vector(7 downto 0) := (others => '0');
    variable n_on   : natural;
  begin
    wait for 50 ns;
    wait until rising_edge(clk);
    rst <= '0';
    for i in 0 to 40 loop
      wait until rising_edge(clk);
      wait for 1 ns;
      n_on := 0;
      for d in 0 to 7 loop
        if an(d) = '0' then
          n_on := n_on + 1;
          vistos(d) := '1';
          assert seg = ESPERADO(d)
            report "digito " & integer'image(d) & " muestra mal" severity error;
        end if;
      end loop;
      if i > 3 then
        assert n_on = 1 report "hay " & integer'image(n_on) & " anodos encendidos" severity error;
      end if;
    end loop;
    assert vistos = x"FF" report "no se han encendido todos los digitos" severity error;
    report "tb_display_jugador OK: 150 2 07 12 en los 8 digitos";
    fin <= true;
    wait;
  end process;
end architecture;
