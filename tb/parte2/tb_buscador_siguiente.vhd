-- Testbench de buscador_siguiente: salto de letras resueltas, vuelta al
-- principio, la propia letra pasada y rosco completo.
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.pasapalabra_pkg.all;

entity tb_buscador_siguiente is end entity;

architecture sim of tb_buscador_siguiente is
  signal clk : std_logic := '0';
  signal rst, buscar, encontrada, hecho : std_logic := '0';
  signal actual, siguiente : unsigned(4 downto 0) := (others => '0');
  signal rosco : t_rosco := (others => PENDIENTE);
  signal fin_sim : boolean := false;
begin
  clk <= not clk after 5 ns when not fin_sim;

  dut : entity work.buscador_siguiente
    port map ( clk, rst, buscar, actual, rosco, siguiente, encontrada, hecho );

  estimulos : process
    procedure probar(act : natural; esp_enc : std_logic; esp_sig : natural; msg : string) is
      variable ciclos : natural := 0;
    begin
      actual <= to_unsigned(act, 5);
      wait until rising_edge(clk); buscar <= '1';
      wait until rising_edge(clk); buscar <= '0';
      while hecho /= '1' loop
        wait until rising_edge(clk); ciclos := ciclos + 1;
        assert ciclos < 30 report msg & ": no termina" severity failure;
      end loop;
      assert encontrada = esp_enc report msg & ": encontrada" severity error;
      if esp_enc = '1' then
        assert siguiente = esp_sig
          report msg & ": siguiente = " & integer'image(to_integer(siguiente)) severity error;
      end if;
    end procedure;
  begin
    rst <= '1'; wait until rising_edge(clk); rst <= '0';

    probar(24, '1', 0, "inicio de partida (24 -> A)");
    probar(0,  '1', 1, "todo pendiente (A -> B)");

    rosco(1) <= ACERTADA; rosco(2) <= FALLADA;
    probar(0,  '1', 3, "salta B y C resueltas");

    rosco <= (others => ACERTADA); rosco(3) <= PASADA;
    probar(20, '1', 3, "vuelta al principio hasta la D pasada");
    probar(3,  '1', 3, "solo queda la propia letra (pasada)");

    rosco <= (others => FALLADA); rosco(5) <= ACERTADA;
    probar(10, '0', 0, "rosco completo");

    report "tb_buscador_siguiente: FIN de la simulacion" severity note;
    fin_sim <= true; wait;
  end process;
end architecture;
