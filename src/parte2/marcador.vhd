-- =============================================================================
-- marcador: dos contadores de 5 bits (0..25) con puesta a cero.
-- =============================================================================
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity marcador is
  port ( clk, rst    : in  std_logic;
         limpiar     : in  std_logic;
         inc_acierto : in  std_logic;
         inc_fallo   : in  std_logic;
         aciertos    : out unsigned(4 downto 0);
         fallos      : out unsigned(4 downto 0) );
end entity;

architecture rtl of marcador is
  signal a, f : unsigned(4 downto 0);
begin
  process (clk)
  begin
    if rising_edge(clk) then
      if rst = '1' or limpiar = '1' then
        a <= (others => '0');
        f <= (others => '0');
      else
        if inc_acierto = '1' then a <= a + 1; end if;
        if inc_fallo   = '1' then f <= f + 1; end if;
      end if;
    end if;
  end process;
  aciertos <= a;
  fallos   <= f;
end architecture;
