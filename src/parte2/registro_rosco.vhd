-- =============================================================================
-- registro_rosco: estado de las 25 letras (25 x 2 bits = 50 biestables).
-- =============================================================================
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.pasapalabra_pkg.all;

entity registro_rosco is
  port ( clk, rst     : in  std_logic;
         limpiar      : in  std_logic;   -- todas a PENDIENTE
         escribir     : in  std_logic;
         letra        : in  unsigned(4 downto 0);
         nuevo_estado : in  t_estado;
         rosco        : out t_rosco );
end entity;

architecture rtl of registro_rosco is
  signal r : t_rosco;
begin
  process (clk)
  begin
    if rising_edge(clk) then
      if rst = '1' or limpiar = '1' then
        r <= (others => PENDIENTE);
      elsif escribir = '1' and to_integer(letra) < N_LETRAS then
        r(to_integer(letra)) <= nuevo_estado;
      end if;
    end if;
  end process;
  rosco <= r;
end architecture;
