-- =============================================================================
-- cronometro: contador DESCENDENTE cargable, en segundos.
--   cargar    : pone el contador a T_INI (prioridad sobre todo lo demas)
--   habilitar : si vale '1', resta 1 en cada pulso ce_1hz hasta llegar a 0
--   fin_tiempo: NIVEL a '1' mientras el contador vale 0
-- No es un reloj nuevo: todo va con clk (100 MHz) y ce_1hz es un pulso de
-- 1 ciclo por segundo que genera div_reloj (clock enable).
-- =============================================================================
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.pasapalabra_pkg.all;

entity cronometro is
  generic ( T_INI : natural := T_PARTIDA );
  port ( clk, rst   : in  std_logic;
         ce_1hz     : in  std_logic;
         cargar     : in  std_logic;
         habilitar  : in  std_logic;
         segundos   : out unsigned(7 downto 0);
         fin_tiempo : out std_logic );
end entity;

architecture rtl of cronometro is
  signal cuenta : unsigned(7 downto 0);
begin
  process (clk)
  begin
    if rising_edge(clk) then
      if rst = '1' or cargar = '1' then
        cuenta <= to_unsigned(T_INI, 8);
      elsif habilitar = '1' and ce_1hz = '1' and cuenta /= 0 then
        cuenta <= cuenta - 1;
      end if;
    end if;
  end process;

  segundos   <= cuenta;
  fin_tiempo <= '1' when cuenta = 0 else '0';
end architecture;
