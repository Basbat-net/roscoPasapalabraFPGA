-- Testbench de los modulos pequeños del nucleo: marcador, reg_letra,
-- registro_rosco y comparador_respuesta.
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.pasapalabra_pkg.all;

entity tb_pequenos is end entity;

architecture sim of tb_pequenos is
  signal clk : std_logic := '0';
  signal fin_sim : boolean := false;
  signal rst, limpiar : std_logic := '0';
  -- marcador
  signal inc_a, inc_f : std_logic := '0';
  signal aciertos, fallos : unsigned(4 downto 0);
  -- reg_letra
  signal cargar : std_logic := '0';
  signal d, q : unsigned(4 downto 0) := (others => '0');
  -- registro_rosco
  signal escribir : std_logic := '0';
  signal letra : unsigned(4 downto 0) := (others => '0');
  signal nuevo : t_estado := PENDIENTE;
  signal rosco : t_rosco;
  -- comparador
  signal resp, sol : t_texto := (others => '0');
  signal iguales : std_logic;

  procedure ciclo(signal c : in std_logic) is
  begin wait until rising_edge(c); wait for 1 ns; end procedure;
begin
  clk <= not clk after 5 ns when not fin_sim;

  u_marc : entity work.marcador port map ( clk, rst, limpiar, inc_a, inc_f, aciertos, fallos );
  u_letra : entity work.reg_letra port map ( clk, rst, limpiar, cargar, d, q );
  u_rosco : entity work.registro_rosco port map ( clk, rst, limpiar, escribir, letra, nuevo, rosco );
  u_comp : entity work.comparador_respuesta port map ( clk, resp, sol, iguales );

  estimulos : process
  begin
    rst <= '1'; ciclo(clk); rst <= '0';
    assert aciertos = 0 and fallos = 0 report "marcador tras reset" severity error;
    assert q = 24 report "reg_letra tras reset deberia valer 24" severity error;
    assert rosco = (t_rosco'range => PENDIENTE) report "rosco tras reset" severity error;

    -- marcador
    inc_a <= '1'; ciclo(clk); ciclo(clk); inc_a <= '0';
    inc_f <= '1'; ciclo(clk); inc_f <= '0';
    assert aciertos = 2 and fallos = 1 report "marcador 2-1" severity error;

    -- reg_letra
    d <= to_unsigned(7, 5); cargar <= '1'; ciclo(clk); cargar <= '0';
    assert q = 7 report "reg_letra no carga" severity error;

    -- registro_rosco
    letra <= to_unsigned(13, 5); nuevo <= ACERTADA; escribir <= '1'; ciclo(clk);
    letra <= to_unsigned(0, 5);  nuevo <= PASADA;   ciclo(clk); escribir <= '0';
    assert rosco(13) = ACERTADA and rosco(0) = PASADA and rosco(1) = PENDIENTE
      report "registro_rosco no escribe bien" severity error;

    -- limpiar lo devuelve todo al estado inicial
    limpiar <= '1'; ciclo(clk); limpiar <= '0';
    assert aciertos = 0 and fallos = 0 and q = 24 and rosco(13) = PENDIENTE
      report "limpiar" severity error;

    -- comparador (1 ciclo de latencia)
    resp <= a_texto("~U"); sol <= a_texto("~U"); ciclo(clk);
    assert iguales = '1' report "comparador: iguales" severity error;
    resp <= a_texto("~"); ciclo(clk);
    assert iguales = '0' report "comparador: prefijo no es igual" severity error;
    resp <= a_texto("NU"); ciclo(clk);
    assert iguales = '0' report "comparador: N no es ENIE" severity error;

    report "tb_pequenos: FIN de la simulacion" severity note;
    fin_sim <= true; wait;
  end process;
end architecture;
