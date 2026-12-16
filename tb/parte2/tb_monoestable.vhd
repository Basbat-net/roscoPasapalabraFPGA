-- Testbench de monoestable: un disparo de N ms da exactamente un pulso 'fin'
-- tras N pulsos de ce_1khz.
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity tb_monoestable is end entity;

architecture sim of tb_monoestable is
  signal clk : std_logic := '0';
  signal rst, ce, disparo, activo, fin : std_logic := '0';
  signal duracion : unsigned(11 downto 0) := (others => '0');
  signal fin_sim : boolean := false;
  signal n_fin : natural := 0;
  signal n_ce  : natural := 0;
begin
  clk <= not clk after 5 ns when not fin_sim;

  -- ce_1khz "acelerado": un pulso cada 4 ciclos
  gen_ce : process
  begin
    wait until rising_edge(clk); ce <= '0';
    wait until rising_edge(clk);
    wait until rising_edge(clk);
    wait until rising_edge(clk); ce <= '1';
  end process;

  dut : entity work.monoestable port map ( clk, rst, ce, disparo, duracion, activo, fin );

  contar : process (clk)
  begin
    if rising_edge(clk) then
      if fin = '1' then n_fin <= n_fin + 1; end if;
      if ce = '1' and activo = '1' then n_ce <= n_ce + 1; end if;
    end if;
  end process;

  estimulos : process
  begin
    rst <= '1'; wait until rising_edge(clk); rst <= '0';
    for k in 1 to 3 loop wait until rising_edge(clk); end loop;
    assert activo = '0' and fin = '0' report "activo tras reset" severity error;

    duracion <= to_unsigned(10, 12);
    disparo <= '1'; wait until rising_edge(clk); disparo <= '0';
    wait until rising_edge(clk);
    assert activo = '1' report "no se activa con el disparo" severity error;

    wait until fin = '1';
    wait until rising_edge(clk);
    assert n_ce = 10 report "duracion incorrecta: " & integer'image(n_ce) & " ms" severity error;
    assert activo = '0' report "sigue activo tras fin" severity error;

    for k in 1 to 100 loop wait until rising_edge(clk); end loop;
    assert n_fin = 1 report "fin no es un unico pulso" severity error;

    report "tb_monoestable: FIN de la simulacion" severity note;
    fin_sim <= true; wait;
  end process;
end architecture;
