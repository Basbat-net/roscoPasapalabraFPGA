-- =============================================================================
-- reg_letra: indice (0..24) de la letra que se esta jugando.
-- Al limpiar vale 24 (la Z) para que la primera busqueda (desde actual+1) de la A.
-- =============================================================================
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.pasapalabra_pkg.all;

entity reg_letra is
  port ( clk, rst : in  std_logic;
         limpiar  : in  std_logic;
         cargar   : in  std_logic;
         d        : in  unsigned(4 downto 0);
         q        : out unsigned(4 downto 0) );
end entity;

architecture rtl of reg_letra is
  signal r : unsigned(4 downto 0);
begin
  process (clk)
  begin
    if rising_edge(clk) then
      if rst = '1' or limpiar = '1' then
        r <= to_unsigned(N_LETRAS-1, 5);
      elsif cargar = '1' then
        r <= d;
      end if;
    end if;
  end process;
  q <= r;
end architecture;
