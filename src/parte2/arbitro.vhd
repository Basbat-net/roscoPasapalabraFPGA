-- =============================================================================
-- arbitro: decide quien gana el modo 1 contra 1 (combinacional).
--   1) gana quien tenga MAS aciertos
--   2) si empatan, gana quien tenga MENOS fallos
--   3) si siguen empatados, EMPATE
-- =============================================================================
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.pasapalabra_pkg.all;

entity arbitro is
  port ( aciertos_j1, fallos_j1 : in  unsigned(4 downto 0);
         aciertos_j2, fallos_j2 : in  unsigned(4 downto 0);
         ganador                : out t_ganador );
end entity;

architecture rtl of arbitro is
begin
  ganador <= GANA_J1 when aciertos_j1 > aciertos_j2 else
             GANA_J2 when aciertos_j2 > aciertos_j1 else
             GANA_J1 when fallos_j1 < fallos_j2 else
             GANA_J2 when fallos_j2 < fallos_j1 else
             EMPATE;
end architecture;
