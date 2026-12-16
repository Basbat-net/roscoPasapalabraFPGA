-- Testbench de cronometro: carga, cuenta solo con habilitar, se para en 0.
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity tb_cronometro is end entity;

architecture sim of tb_cronometro is
  signal clk : std_logic := '0';
  signal rst, ce_1hz, cargar, habilitar, fin_tiempo : std_logic := '0';
  signal segundos : unsigned(7 downto 0);
  signal fin_sim : boolean := false;

  -- un "segundo" de simulacion = un pulso de ce_1hz
  procedure tic(signal ce : out std_logic; signal c : in std_logic) is
  begin
    wait until rising_edge(c); ce <= '1';
    wait until rising_edge(c); ce <= '0';
  end procedure;
begin
  clk <= not clk after 5 ns when not fin_sim;   -- 100 MHz

  dut : entity work.cronometro
    generic map ( T_INI => 5 )
    port map ( clk, rst, ce_1hz, cargar, habilitar, segundos, fin_tiempo );

  estimulos : process
  begin
    rst <= '1'; wait until rising_edge(clk); rst <= '0';
    wait until rising_edge(clk);
    assert segundos = 5 report "tras reset deberia valer T_INI" severity error;

    -- sin habilitar no cuenta
    tic(ce_1hz, clk); tic(ce_1hz, clk);
    assert segundos = 5 report "cuenta sin habilitar" severity error;

    -- habilitado: 5 -> 2
    habilitar <= '1';
    for i in 1 to 3 loop tic(ce_1hz, clk); end loop;
    wait until rising_edge(clk);
    assert segundos = 2 report "deberia valer 2" severity error;
    assert fin_tiempo = '0' report "fin_tiempo antes de tiempo" severity error;

    -- pausa: no cambia
    habilitar <= '0'; tic(ce_1hz, clk); wait until rising_edge(clk);
    assert segundos = 2 report "cuenta en pausa" severity error;

    -- llega a 0 y se queda en 0
    habilitar <= '1';
    for i in 1 to 4 loop tic(ce_1hz, clk); end loop;
    wait until rising_edge(clk);
    assert segundos = 0 and fin_tiempo = '1' report "no se para en 0" severity error;

    -- cargar reinicia
    cargar <= '1'; wait until rising_edge(clk); cargar <= '0';
    wait until rising_edge(clk);
    assert segundos = 5 and fin_tiempo = '0' report "cargar no reinicia" severity error;

    report "tb_cronometro: FIN de la simulacion" severity note;
    fin_sim <= true; wait;
  end process;
end architecture;
